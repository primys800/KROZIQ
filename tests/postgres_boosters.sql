begin;
-- Seed exact balances only in the disposable CI database.
insert into kroziq_private.accounts(user_id,coins,stock)
select id,1000,'{"hint":3,"time":3,"replace":3,"super":3}'::jsonb from auth.users;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; outsider uuid:='00000000-0000-4000-8000-000000000003';
 r jsonb; room jsonb; mid uuid; s jsonb; target text; req uuid:=gen_random_uuid(); before_deadline timestamptz; first_hand jsonb; d jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_find_match('daily'); mid:=(room->>'id')::uuid;
 if room->>'status'<>'waiting' or public.kroziq_find_match('daily')->>'id'<>mid::text then raise exception 'duplicate queue'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 r:=public.kroziq_find_match('quick');
 if r->>'id'=mid::text or r->>'status'<>'waiting' then raise exception 'mixed modes'; end if;
 perform public.kroziq_cancel_search((r->>'id')::uuid);
 r:=public.kroziq_find_match('daily');
 if r->>'id'<>mid::text or r->>'status'<>'playing' then raise exception 'pairing'; end if;
 begin
  perform public.kroziq_booster(mid,1,gen_random_uuid(),'time'); raise exception 'opponent booster';
 exception when raise_exception then if sqlerrm<>'NOT_YOUR_TURN' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 s:=public.kroziq_state(mid); first_hand:=s->'tiles'; target:=s->'cells'->>0;
 r:=public.kroziq_booster(mid,1,req,'hint',target);
 if r->>'cell'<>target or char_length(r->>'letter')<>1 or r<>public.kroziq_booster(mid,1,req,'hint',target) then raise exception 'hint replay'; end if;
 s:=public.kroziq_state(mid);
 if s->'hints'->>target<>r->>'letter' or s->'tiles'<>first_hand or s->'board'<>'{}' or not(s->>'booster_used')::bool or (public.kroziq_account()->'stock'->>'hint')::int<>2 then raise exception 'hint state'; end if;
 begin
  perform public.kroziq_booster(mid,1,gen_random_uuid(),'time'); raise exception 'second booster';
 exception when raise_exception then if sqlerrm<>'BOOSTER_ALREADY_USED' then raise; end if; end;
 perform public.kroziq_submit(mid,1,gen_random_uuid(),'[]');
 perform set_config('request.jwt.claim.sub',b::text,true);
 s:=public.kroziq_state(mid); before_deadline:=(s->>'deadline')::timestamptz;
 if s->'hints'<>'{}' or (s->>'booster_used')::bool then raise exception 'private hint leaked'; end if;
 r:=public.kroziq_booster(mid,2,gen_random_uuid(),'time');
 if (r->>'deadline')::timestamptz<>before_deadline+interval '15 seconds' then raise exception 'time booster'; end if;
 perform public.kroziq_submit(mid,2,gen_random_uuid(),'[]');
 perform set_config('request.jwt.claim.sub',a::text,true);
 s:=public.kroziq_state(mid);
 if not(s->'hints'?target) then raise exception 'hint lost after turn'; end if;
 r:=public.kroziq_booster(mid,3,gen_random_uuid(),'super');
 if s->'tiles'->>(r->>'tile')::int is null then raise exception 'super tile'; end if;
 d:=jsonb_build_array(jsonb_build_object('tile',(r->>'tile')::int,'cell',r->>'cell'));
 r:=public.kroziq_submit(mid,3,gen_random_uuid(),d);
 if (r->>'points')::int<=0 then raise exception 'super incorrect'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 s:=public.kroziq_state(mid); first_hand:=s->'tiles';
 d:=jsonb_build_array(jsonb_build_object('tile',0,'cell',(select value from jsonb_array_elements_text(s->'cells') where not(s->'board'?value) limit 1)));
 begin
   r:=public.kroziq_booster(mid,4,gen_random_uuid(),'replace','',d);
   if r->'tiles'->>0<>first_hand->>0 or jsonb_array_length(r->'tiles')<>jsonb_array_length(first_hand) then raise exception 'replace lost draft'; end if;
 exception when raise_exception then if sqlerrm<>'NO_DIFFERENT_TILES' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',outsider::text,true);
 begin
  perform public.kroziq_booster(mid,4,gen_random_uuid(),'hint',target); raise exception 'outsider booster';
 exception when raise_exception then if sqlerrm<>'ACCESS_DENIED' then raise; end if; end;
 raise notice 'PASS: matchmaking, cancellation, four server boosters, private hints, one per turn, replay protection';
end $$;
rollback;
