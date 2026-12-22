begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002';
 day date:=(statement_timestamp() at time zone 'Europe/Kyiv')::date; r jsonb; initial bigint; mid uuid; i int;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_rewards(); initial:=(r->>'coins')::bigint;
 if jsonb_array_length(r->'tasks')<>14 then raise exception 'catalog missing'; end if;
 r:=public.kroziq_claim_reward('login',day);
 if (r->>'awarded')::int<>20 or (r->>'coins')::bigint<>initial+20 then raise exception 'login reward'; end if;
 r:=public.kroziq_claim_reward('login',day);
 if (r->>'awarded')::int<>0 or (r->>'coins')::bigint<>initial+20 then raise exception 'duplicate reward'; end if;
 begin perform public.kroziq_claim_reward('letters',day-1); raise exception 'stale period accepted';
 exception when raise_exception then if sqlerrm<>'REWARD_PERIOD_CHANGED' then raise; end if; end;
 -- Synthetic trusted server metrics, no client-provided progress or amount.
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,score1,score2,finish_reason)
 values('REWARD17',a,b,'demo_uk_01','finished',30,1,'completed') returning id into mid;
 for i in 1..6 loop
   insert into kroziq_private.turn_metrics(match_id,turn_no,player,letters,words,points,full_hand)
   values(mid,i,a,5,2,5,true);
 end loop;
 insert into kroziq_private.match_rewards(match_id,user_id,coins,field_spent) values(mid,a,30,0);
 r:=public.kroziq_claim_reward('letters',day);
 if (r->>'awarded')::int<>25 then raise exception 'letters reward'; end if;
 r:=public.kroziq_claim_reward('words',day);
 if (r->>'awarded')::int<>40 then raise exception 'words reward'; end if;
 r:=public.kroziq_claim_reward('win',day);
 if (r->>'awarded')::int<>25 then raise exception 'win reward'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 begin perform public.kroziq_claim_reward('letters',day); raise exception 'cross account claim accepted';
 exception when raise_exception then if sqlerrm<>'REWARD_NOT_READY' then raise; end if; end;
 insert into kroziq_private.reward_claims(user_id,task,period,amount,streak) values(b,'login',day-1,30,3);
 r:=public.kroziq_claim_reward('login',day);
 if (r->>'awarded')::int<>35 or (r->>'login_streak')::int<>4 then raise exception 'login streak'; end if;
 if has_function_privilege('anon','public.kroziq_claim_reward(text,date)','execute') or has_table_privilege('authenticated','kroziq_private.reward_claims','insert') then raise exception 'reward permissions'; end if;
 raise notice 'PASS: online rewards, day boundary, idempotence, streak, server metrics and isolation';
end $$;
rollback;
