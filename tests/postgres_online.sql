-- Test actual migrations with isolated mock auth. No network credentials.
begin;
do $$
begin
 if (select count(*) from kroziq_private.puzzles where id like 'uk14_%')<>500 then raise exception 'missing bank'; end if;
 if exists(select 1 from kroziq_private.puzzles where id like 'uk14_%' and (width<>8 or height<>14 or jsonb_array_length(words)<30)) then raise exception 'invalid bank'; end if;
 if kroziq_private.refill('{"a":"К","b":"І","c":"Т"}','{"c":{}}','["К","К","Т","І"]') <> '["К","І"]'::jsonb then raise exception 'refill duplicate/bounds'; end if;
end $$;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; outsider uuid:='00000000-0000-4000-8000-000000000003'; room jsonb; mid uuid; daily uuid; s jsonb; first_hand jsonb; r jsonb; req uuid:=gen_random_uuid();
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 s:=public.kroziq_account();
 if (s->>'coins')::int<>200 or (s->>'fields')::int<>5 then raise exception 'initial economy'; end if;
 r:=public.kroziq_purchase(req,'hint',2);
 if (r->>'coins')::int<>140 or (r->'stock'->>'hint')::int<>2 or r<>public.kroziq_purchase(req,'hint',2) then raise exception 'purchase idempotency'; end if;
 begin
   perform public.kroziq_purchase(req,'field',1); raise exception 'reused purchase id';
 exception when raise_exception then if sqlerrm<>'REQUEST_CONFLICT' then raise; end if; end;
 r:=public.kroziq_purchase(gen_random_uuid(),'field',1);
 if (r->>'extra_fields')::int<>1 or (r->>'coins')::int<>40 then raise exception 'field purchase'; end if;
 room:=public.kroziq_create_mode('daily'); daily:=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 s:=public.kroziq_state(daily);
 if s->>'mode'<>'daily' then raise exception 'daily mode'; end if;
  if s?'session_deadline' then
   if (s->>'deadline')::timestamptz-clock_timestamp()>interval '60 seconds' or (s->>'session_deadline')::timestamptz-clock_timestamp()<interval '23 hours 59 minutes' then raise exception 'session deadline'; end if;
  elsif (s->>'deadline')::timestamptz-clock_timestamp()<interval '23 hours 59 minutes' then raise exception 'daily deadline'; end if;
 if jsonb_array_length(s->'tiles')<>0 or s?'solution' then raise exception 'private hand/solution leaked'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_create(); mid:=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 perform set_config('request.jwt.claim.sub',a::text,true);
 s:=public.kroziq_state(mid);
 if (s->>'width')::int<>8 or (s->>'height')::int<>14 or s->>'mode'<>'quick' then raise exception 'full board'; end if;
 if (s->>'deadline')::timestamptz-clock_timestamp()>interval '60 seconds' then raise exception 'quick deadline'; end if;
 first_hand:=s->'tiles';
 perform public.kroziq_submit(mid,1,gen_random_uuid(),'[]');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_submit(mid,2,gen_random_uuid(),'[]');
 perform set_config('request.jwt.claim.sub',a::text,true);
 s:=public.kroziq_state(mid);
 if s->'tiles'<>first_hand then raise exception 'pass changed hand'; end if;
 if jsonb_array_length(public.kroziq_my_matches())<>2 then raise exception 'multiple rooms'; end if;
 if (public.kroziq_account()->>'coins')::int<>40 then raise exception 'mid-game credit'; end if;
 perform set_config('request.jwt.claim.sub',outsider::text,true);
 if public.kroziq_my_matches()<>'[]'::jsonb then raise exception 'outsider match leak'; end if;
 begin
   perform public.kroziq_state(mid); raise exception 'outsider state allowed';
 exception when raise_exception then if sqlerrm<>'ACCESS_DENIED' then raise; end if; end;
 raise notice 'PASS: online economy, 500 boards, modes, private hand, pass retention, parallel match discovery';
end $$;
reset role;
-- Deterministic accounting and recovery, with privileged fixture only.
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; m public.kroziq_matches; acc kroziq_private.accounts;
begin
 select * into m from public.kroziq_matches where p1=a and mode='quick' limit 1;
 update public.kroziq_matches set status='finished',score1=20,score2=40,turn_player=null,deadline=null where id=m.id returning * into m;
 perform kroziq_private.settle_match(m); perform kroziq_private.settle_match(m);
 select * into acc from kroziq_private.accounts where user_id=a;
 if acc.coins<>60 or acc.fields<>4 or acc.games<>1 then raise exception 'loss settlement/idempotency'; end if;
 select * into acc from kroziq_private.accounts where user_id=b;
 if acc.coins<>240 or acc.fields<>5 or acc.wins<>1 then raise exception 'win settlement'; end if;
 update kroziq_private.accounts set fields=1,next_field_at=clock_timestamp()-interval '61 minutes' where user_id=a;
 acc:=kroziq_private.refresh_account(a);
 if acc.fields<>4 then raise exception 'server recovery'; end if;
 raise notice 'PASS: match-only rewards, one field per loss, no duplicate settlement, server-time recovery';
end $$;
rollback;
