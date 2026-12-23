"""Concurrent blitz regression, using the disposable localhost CI database only."""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import threading
import time
import uuid

from postgres_load import connect, rpc
from psycopg.types.json import Jsonb

PLAYERS = 32

def race(calls):
    barrier = threading.Barrier(len(calls), timeout=15)
    def invoke(call):
        barrier.wait()
        return call()
    with ThreadPoolExecutor(max_workers=len(calls)) as pool:
        return list(pool.map(invoke, calls))

def search(uid):
    with connect(uid) as conn:
        return rpc(conn, "blitz_search", "select public.kroziq_find_match('blitz')")

def heartbeat(uid, mid):
    with connect(uid) as conn:
        return rpc(conn, "blitz_heartbeat", "select public.kroziq_blitz_state(%s)", (mid,))

def submit(uid, mid, turn, rid, draft):
    with connect(uid) as conn:
        return rpc(conn, "blitz_submit", "select public.kroziq_submit(%s,%s,%s,%s)", (mid,turn,rid,Jsonb(draft)))

def surrender(uid, mid):
    with connect(uid) as conn:
        return rpc(conn, "blitz_surrender", "select public.kroziq_surrender(%s)", (mid,))

def verify_pair(pair):
    mid,a,b,solution=pair
    s=heartbeat(a,mid)
    assert s["status"]=="playing" and s["turn_player"]==str(a)
    assert s["manual_turn_start"] is False and s["deadline"] is not None
    assert heartbeat(b,mid)["status"]=="playing"
    move=next({"tile":i,"cell":cell} for i,letter in enumerate(s["tiles"])
              for cell,answer in solution.items() if letter==answer and cell not in s["board"])
    rid=uuid.uuid4()
    # Two independent connections submit the identical request concurrently.
    results=race([lambda:submit(a,mid,s["turn_no"],rid,[move]) for _ in range(2)])
    assert results[0]==results[1] and results[0]["points"]>=1
    updated=heartbeat(b,mid)
    assert updated["turn_no"]==s["turn_no"]+1 and updated["score1"]==results[0]["points"]
    assert updated["turn_player"]==str(b) and len(updated["board"])==1
    # Both players surrender concurrently; one result wins the row lock.
    terminal=race([lambda:surrender(a,mid),lambda:surrender(b,mid)])
    assert all(r["finished"] for r in terminal)
    assert terminal[0]["forfeited_by"]==terminal[1]["forfeited_by"]
    with connect() as admin:
        row=admin.execute("select status,forfeited_by,turn_no from public.kroziq_matches where id=%s",(mid,)).fetchone()
        assert row[0]=="finished" and str(row[1])==terminal[0]["forfeited_by"] and row[2]==s["turn_no"]+2
        assert admin.execute("select count(*) from kroziq_private.requests where match_id=%s",(mid,)).fetchone()[0]==1
        assert admin.execute("select count(*) from kroziq_private.match_rewards where match_id=%s",(mid,)).fetchone()[0]==2
        ratings=admin.execute("select delta from kroziq_private.rating_events where match_id=%s",(mid,)).fetchall()
        assert len(ratings)==2 and sum(x[0] for x in ratings)==0
    return 1

def main():
    with connect() as admin:
        name,n,blitz=admin.execute("select current_database(),(select count(*) from auth.users),(select count(*) from public.kroziq_matches where mode='blitz')").fetchone()
        mock=admin.execute("select pg_get_functiondef('auth.uid()'::regprocedure)").fetchone()[0]
        assert name=="kroziq_load" and n==35 and blitz==0 and "request.jwt.claim.sub" in mock
        users=[uuid.uuid4() for _ in range(PLAYERS)]
        admin.execute("insert into auth.users(id) select unnest(%s::uuid[])",(users,))
    start=time.perf_counter()
    # First calls can create waiting rooms, later calls pair them.
    replies=race([lambda uid=u:search(uid) for u in users])
    paired_seconds=time.perf_counter()-start
    assert len({r["id"] for r in replies})==PLAYERS//2
    with connect() as admin:
        pairs=admin.execute("select m.id,m.p1,m.p2,p.solution from public.kroziq_matches m join kroziq_private.puzzles p on p.id=m.puzzle_id where m.mode='blitz' and m.status='playing'").fetchall()
        assert len(pairs)==PLAYERS//2
        assert {uid for _,a,b,_ in pairs for uid in (a,b)}==set(users)
    # Repeating matchmaking while playing must not consume another field.
    reopened=race([lambda uid=u:search(uid) for u in users])
    assert all(r["status"]=="playing" and r["id"] in {x["id"] for x in replies} for r in reopened)
    start=time.perf_counter()
    # Cap workers to avoid exceeding the CI server connection budget.
    with ThreadPoolExecutor(max_workers=8) as pool:
        assert sum(pool.map(verify_pair,pairs))==PLAYERS//2
    resolution_seconds=time.perf_counter()-start
    with connect() as admin:
        assert admin.execute("select count(*) from public.kroziq_matches where mode='blitz' and status='finished'").fetchone()[0]==PLAYERS//2
        rows=admin.execute("select games,rated_games from kroziq_private.accounts where user_id=any(%s::uuid[])",(users,)).fetchall()
        assert len(rows)==PLAYERS and all(g==1 and r==1 for g,r in rows)
    # Server clock, not a cooperating rival, must resolve a disconnected player.
    with connect() as admin:
        a,b=uuid.uuid4(),uuid.uuid4()
        admin.execute("insert into auth.users(id) values (%s),(%s)",(a,b))
    mid=uuid.UUID(search(a)["id"])
    assert search(b)["id"]==str(mid)
    with connect() as admin:
        admin.execute("update kroziq_private.blitz_presence set p2_seen=clock_timestamp()-interval '31 seconds' where match_id=%s",(mid,))
        assert admin.execute("select kroziq_private.expire_one()").fetchone()[0]
        assert admin.execute("select status,forfeited_by from public.kroziq_matches where id=%s",(mid,)).fetchone()==("finished",b)
        assert admin.execute("select count(*) from kroziq_private.rating_events where match_id=%s",(mid,)).fetchone()[0]==2
    # A stale unpaired room is removed without a defeat.
    waiting=uuid.UUID(search(a)["id"])
    with connect() as admin:
        before=admin.execute("select games,rating,fields from kroziq_private.accounts where user_id=%s",(a,)).fetchone()
        admin.execute("update kroziq_private.blitz_presence set p1_seen=clock_timestamp()-interval '31 seconds' where match_id=%s",(waiting,))
        assert admin.execute("select kroziq_private.expire_one()").fetchone()[0]
        assert admin.execute("select count(*) from public.kroziq_matches where id=%s",(waiting,)).fetchone()[0]==0
        assert admin.execute("select games,rating,fields from kroziq_private.accounts where user_id=%s",(a,)).fetchone()==before
    report={"concurrent_players":PLAYERS,"paired_matches":PLAYERS//2,"pairing_seconds":round(paired_seconds,3),"concurrent_duplicate_turns":PLAYERS//2,"concurrent_surrender_races":PLAYERS//2,"resolution_seconds":round(resolution_seconds,3),"server_disconnect_check":"pass","stale_waiting_cleanup":"pass"}
    Path("blitz-load-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
    print("PASS: concurrent blitz pairing, replay, surrender settlement, cron disconnect and free waiting cleanup")

if __name__=="__main__":
    main()
