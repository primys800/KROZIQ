-- Deterministic fixture clock; do not sleep or manipulate a live project.
begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; m uuid; q uuid; d uuid; fresh uuid; r jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_create_mode('quick'); m:=(r->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(r->>'code');
 perform set_config('request.jwt.claim.sub',a::text,true);
 q:=(public.kroziq_create_mode('quick')->>'id')::uuid;
 d:=(public.kroziq_create_mode('daily')->>'id')::uuid;
 fresh:=(public.kroziq_create_mode('quick')->>'id')::uuid;
 update public.kroziq_matches set created_at=clock_timestamp()-interval '25 hours' where id in(q,d);
 update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=m;
 -- Both players offline: private clock progresses and emits a new turn.
 perform set_config('request.jwt.claim.sub','',true);
 if not kroziq_private.expire_one() then raise exception 'missing expired match'; end if;
 if (select turn_player from public.kroziq_matches where id=m)<>b then raise exception 'offline turn'; end if;
 if kroziq_private.expire_one() then raise exception 'unexpired match advanced'; end if;
 if not exists(select 1 from kroziq_private.notifications where user_id=b and kind='turn') then raise exception 'missing turn event'; end if;
 update kroziq_private.accounts set fields=2,next_field_at=clock_timestamp()-interval '31 minutes' where user_id=a;
 if not kroziq_private.recover_one() or kroziq_private.recover_one() then raise exception 'field clock duplicate'; end if;
 if (select fields from kroziq_private.accounts where user_id=a)<>4 then raise exception 'wrong recovery'; end if;
 if (select count(*) from kroziq_private.notifications where user_id=a and kind='fields')<>1 then raise exception 'recovery event'; end if;
 if not kroziq_private.clear_waiting_one() or not kroziq_private.clear_waiting_one() then raise exception 'waiting cleanup'; end if;
 if kroziq_private.clear_waiting_one() then raise exception 'fresh room removed'; end if;
 if exists(select 1 from public.kroziq_matches where id in(q,d)) or not exists(select 1 from public.kroziq_matches where id=fresh) then raise exception 'wrong cleanup'; end if;
 if (select fields from kroziq_private.accounts where user_id=a)<>4 then raise exception 'cleanup charged field'; end if;
 if exists(select 1 from kroziq_private.match_rewards) then raise exception 'cleanup settled match'; end if;
end $$;
do $$
begin
 if has_function_privilege('authenticated','kroziq_private.recover_one()','EXECUTE') or has_function_privilege('authenticated','kroziq_private.run_match_clock()','EXECUTE') then raise exception 'clock exposed'; end if;
end $$;
rollback;
-- Actual top-level procedure calls verify transaction control outside the fixture.
call kroziq_private.run_match_clock();
call kroziq_private.run_field_clock();
do $$ begin raise notice 'PASS: unattended turns, field recovery, stale waiting cleanup, private scheduler and top-level CALL'; end $$;
