begin;
insert into kroziq_private.accounts(user_id,rating) select id,case when id::text like '%003' then 1700 else 1000 end from auth.users;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; room jsonb; other jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 if public.kroziq_account()->>'league'<>'bronze' or (public.kroziq_account()->>'rating')::int<>1000 then raise exception 'initial rating'; end if;
 if public.kroziq_leaderboard('all')->'rows'<>'[]' then raise exception 'unrated player shown'; end if;
 room:=public.kroziq_find_match('quick');
 perform set_config('request.jwt.claim.sub',c::text,true);
 other:=public.kroziq_find_match('quick');
 if room->>'id'=other->>'id' or other->>'status'<>'waiting' then raise exception 'rating mismatch paired'; end if;
 begin
   perform public.kroziq_join(room->>'code'); raise exception 'rating bypass';
 exception when raise_exception then if sqlerrm<>'RATING_RANGE' then raise; end if; end;
 perform public.kroziq_cancel_search((other->>'id')::uuid);
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_find_match('quick')->>'id'<>room->>'id' then raise exception 'eligible pair'; end if;
end $$;
reset role;
do $$
declare m public.kroziq_matches; a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002';
begin
 select * into m from public.kroziq_matches where random_room and status='playing' limit 1;
 update public.kroziq_matches set status='finished',score1=50,score2=40,turn_player=null,deadline=null where id=m.id returning * into m;
 perform kroziq_private.settle_match(m); perform kroziq_private.settle_match(m);
 if (select rating from kroziq_private.accounts where user_id=a)<>1016 or (select rating from kroziq_private.accounts where user_id=b)<>984 then raise exception 'Elo win/loss'; end if;
 if (select count(*) from kroziq_private.rating_events)<>2 then raise exception 'duplicate rating'; end if;
 -- Private match with the opposite winner does not alter rating.
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,score1,score2)
 values('PRIVATE1',a,b,m.puzzle_id,'finished',0,10) returning * into m;
 perform kroziq_private.settle_match(m);
 if (select rating from kroziq_private.accounts where user_id=a)<>1016 then raise exception 'private match rated'; end if;
 if kroziq_private.league(1100)<>'silver' or kroziq_private.league(1300)<>'gold' or kroziq_private.league(1500)<>'platinum' or kroziq_private.league(1800)<>'diamond' then raise exception 'league boundaries'; end if;
end $$;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; r jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_leaderboard('all');
 if jsonb_array_length(r->'rows')<>2 or r->'you'->>'position'<>'1' or r->'rows'->0->>'points'<>'1016' or r->'rows'->0?'coins' then raise exception 'all-time leaderboard'; end if;
 r:=public.kroziq_leaderboard('week');
 if r->'you'->>'points'<>'16' or r->'rows'->1->>'points'<>'-16' then raise exception 'week deltas'; end if;
 if public.kroziq_leaderboard('month')->'you'->>'points'<>'16' then raise exception 'month deltas'; end if;
 if jsonb_array_length(public.kroziq_leaderboard('friends')->'rows')<>1 then raise exception 'friend filter'; end if;
 perform public.kroziq_friend_request(b);
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_friend_reply(a,true);
 if jsonb_array_length(public.kroziq_leaderboard('friends')->'rows')<>2 then raise exception 'friend filter accepted'; end if;
 begin
  perform 1 from kroziq_private.rating_events; raise exception 'rating ledger leaked';
 exception when insufficient_privilege then null; end;
 raise notice 'PASS: Elo, rating range, idempotent settlement, private-match exclusion, four leaderboards, league boundaries';
end $$;
rollback;
