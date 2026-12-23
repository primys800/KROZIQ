"""Isolated PostgreSQL concurrency benchmark. Never connect to a live Supabase project.

Requires a clean kroziq_load database with the CI auth mock and migrations.
All users and boards are synthetic. The privileged fixture reader is not timed
and never participates in client-side RPC execution.
"""
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import statistics
import threading
import time
import uuid

import psycopg
from psycopg.types.json import Jsonb

PAIRS = 16
TURNS = 6
READS = 8
DB = dict(host="127.0.0.1", port=5432, dbname="kroziq_load", user="postgres",
          password=os.environ["PGPASSWORD"], connect_timeout=5, autocommit=True)
samples = {}
guard = threading.Lock()


def connect(user=None):
    conn = psycopg.connect(**DB)
    conn.execute("set statement_timeout = '15s'")
    conn.execute("set lock_timeout = '10s'")
    if user is not None:
        conn.execute("set role authenticated")
        conn.execute("select set_config('request.jwt.claim.sub', %s, false)", (str(user),))
    return conn


def rpc(conn, name, query, args=()):
    start = time.perf_counter()
    result = conn.execute(query, args).fetchone()[0]
    elapsed = (time.perf_counter() - start) * 1000
    with guard:
        samples.setdefault(name, []).append(elapsed)
    return result


def make_pair(index):
    a, b = uuid.uuid4(), uuid.uuid4()
    with connect() as admin:
        admin.execute("insert into auth.users(id) values (%s),(%s)", (a, b))
    with connect(a) as ca, connect(b) as cb:
        room = rpc(ca, "create", "select public.kroziq_create_mode('daily')")
        mid = uuid.UUID(room["id"])
        joined = rpc(cb, "join", "select public.kroziq_join(%s)", (room["code"],))
        assert joined["id"] == str(mid), "join returned another room"
    with connect() as admin:
        solution = admin.execute(
            "select p.solution from public.kroziq_matches m join kroziq_private.puzzles p on p.id=m.puzzle_id where m.id=%s",
            (mid,)).fetchone()[0]
    return (a,b,mid,solution)


def read_player(job):
    uid, mid = job
    with connect(uid) as conn:
        for _ in range(READS):
            s = rpc(conn, "state", "select public.kroziq_state(%s)", (mid,))
            assert s["you"] == str(uid) and s["status"] == "playing"
        rows = rpc(conn, "home_matches", "select public.kroziq_home_matches()")["rows"]
        assert any(x["id"] == str(mid) for x in rows), "home feed missing match"
        rpc(conn, "account", "select public.kroziq_account()")
        rpc(conn, "notifications", "select public.kroziq_notifications()")


def play_pair(pair):
    a,b,mid,solution = pair
    with connect(a) as ca, connect(b) as cb:
        before = rpc(ca, "state", "select public.kroziq_state(%s)", (mid,))
        original_turn = before["turn_no"]
        original_board = len(before["board"])
        total = 0
        for _ in range(TURNS):
            own = ca if before["turn_player"] == str(a) else cb
            other = cb if own is ca else ca
            turn = before["turn_no"]
            rpc(own, "start", "select public.kroziq_start_turn(%s,%s)", (mid,turn))
            s = rpc(own, "state", "select public.kroziq_state(%s)", (mid,))
            move = next(({"tile": i, "cell": cell}
                         for i, letter in enumerate(s["tiles"])
                         for cell, answer in solution.items()
                         if cell not in s["board"] and letter == answer), None)
            assert move is not None, "no usable tile"
            draft = [move]
            rpc(own, "draft", "select public.kroziq_save_draft(%s,%s,%s)", (mid,turn,Jsonb(draft)))
            restored = rpc(own, "state", "select public.kroziq_state(%s)", (mid,))
            assert restored["saved_drafts"] == draft, "draft not restored"
            rid = uuid.uuid4()
            args = (mid,turn,rid,Jsonb(draft))
            result = rpc(own, "submit", "select public.kroziq_submit(%s,%s,%s,%s)", args)
            replay = rpc(own, "replay", "select public.kroziq_submit(%s,%s,%s,%s)", args)
            assert result == replay, "idempotent replay mismatch"
            assert result["points"] >= 1 and not result["finished"], "unexpected score or finish"
            total += result["points"]
            before = rpc(other, "state", "select public.kroziq_state(%s)", (mid,))
            assert before["turn_no"] == turn+1 and before["board"][move["cell"]]["letter"] == solution[move["cell"]]
            assert before["turn_player"] == before["you"], "turn owner mismatch"
            assert before["deadline"] is None, "next timer started prematurely"
        assert before["turn_no"] == original_turn+TURNS
        assert len(before["board"]) == original_board+TURNS
        assert before["score1"]+before["score2"] == total, "duplicate or missing points"
        return total


def main():
    with connect() as admin:
        name, n, matches = admin.execute(
            "select current_database(),(select count(*) from auth.users),(select count(*) from public.kroziq_matches)").fetchone()
        mock = admin.execute("select pg_get_functiondef('auth.uid()'::regprocedure)").fetchone()[0]
        assert name == "kroziq_load" and n == 3 and matches == 0 and "request.jwt.claim.sub" in mock, "not a clean CI fixture"
    start = time.perf_counter()
    # Setup is deliberately serialized: creating puzzles is a separate workload.
    pairs = [make_pair(i) for i in range(PAIRS)]
    setup_seconds = time.perf_counter()-start
    with ThreadPoolExecutor(max_workers=PAIRS*2) as pool:
        t = time.perf_counter()
        list(pool.map(read_player, [(uid,mid) for a,b,mid,_ in pairs for uid in (a,b)]))
        reads_seconds = time.perf_counter()-t
    with ThreadPoolExecutor(max_workers=PAIRS) as pool:
        t = time.perf_counter()
        totals = list(pool.map(play_pair,pairs))
        turns_seconds = time.perf_counter()-t
    with connect() as admin:
        m, score = admin.execute("select count(*),sum(score1+score2) from public.kroziq_matches").fetchone()
        receipts = admin.execute("select count(*) from kroziq_private.requests").fetchone()[0]
        assert m == PAIRS and score == sum(totals) and receipts == PAIRS*TURNS
    report = {"players": PAIRS*2, "matches": PAIRS, "confirmed_turns": PAIRS*TURNS,
              "duplicate_replays": PAIRS*TURNS, "read_phase_seconds": round(reads_seconds,3),
              "turn_phase_seconds": round(turns_seconds,3), "setup_seconds": round(setup_seconds,3),
              "rpc": {}}
    for name, values in sorted(samples.items()):
        ordered = sorted(values)
        report["rpc"][name] = {"count": len(values), "median_ms": round(statistics.median(values),2),
                                "p95_ms": round(ordered[max(0, (95*len(values)+99)//100-1)],2),
                                "max_ms": round(max(values),2)}
    Path("load-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
    print("PASS: 32 synthetic players, 16 independent matches, 96 real moves, 96 replay checks; no duplicate points")


if __name__ == "__main__":
    main()
