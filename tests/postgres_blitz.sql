-- Rollback-only fixtures. No live user or match mutations.
begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); r jsonb; mid uuid; m public.kroziq_matches; rid uuid; v jsonb; h jsonb; sol jsonb; k text; d jsonb; own_rating int; n int;
begin
 insert into auth.users(id) values(a),(b),(c);
 perform set_config('request.jwt.claim.sub',a::text,true);
 if has_function_privilege('anon','public.kroziq_blitz_state(uuid)','execute') or has_function_privilege('authenticated','kroziq_private.find_blitz(uuid)','execute') then raise exception 'blitz ACL'; end if;
 r:=public.kroziq_find_match('blitz'); mid:=(r->>'id')::uuid;
 if r->>'status'<>'waiting' or public.kroziq_find_match('blitz')->>'id'<>mid::text then raise exception 'duplicate queue'; end if;
 perform set_config('request.jwt.claim.sub',c::text,true);
 begin perform public.kroziq_join(r->>'code'); raise exception 'direct join allowed'; exception when raise_exception then if sqlerrm<>'RANDOM_MATCH_ONLY' then raise; end if; end;
 begin perform public.kroziq_blitz_state(mid); raise exception 'presence IDOR'; exception when raise_exception then if sqlerrm<>'ACCESS_DENIED' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_find_match('blitz')->>'id'<>mid::text then raise exception 'separate ranked pairing'; end if;
 select * into m from public.kroziq_matches where id=mid;
 if not m.random_room or m.deadline-clock_timestamp() not between interval '44 seconds' and interval '45 seconds' then raise exception 'automatic 45s clock'; end if;
 if (public.kroziq_state(mid)->>'manual_turn_start')::bool then raise exception 'manual quick clock'; end if;
 select rating into own_rating from kroziq_private.accounts where user_id=a;
 for i in 1..3 loop
   perform set_config('request.jwt.claim.sub',a::text,true);
   select * into m from public.kroziq_matches where id=mid;
   rid:=gen_random_uuid();
   if i=2 then
     update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=mid returning * into m;
     perform kroziq_private.expire_locked(m);
   else
     v:=public.kroziq_submit(mid,m.turn_no,rid,'[]');
     if public.kroziq_submit(mid,m.turn_no,rid,'[]')<>v then raise exception 'skip replay'; end if;
   end if;
   select * into m from public.kroziq_matches where id=mid;
   if m.missed1<>i then raise exception 'skip counter % expected %',m.missed1,i; end if;
   if i<3 then
     if m.status<>'playing' or m.turn_player<>b or m.deadline is null then raise exception 'premature loss'; end if;
     perform set_config('request.jwt.claim.sub',b::text,true);
     h:=public.kroziq_blitz_state(mid)->'tiles';
     select solution into sol from kroziq_private.puzzles where id=m.puzzle_id;
     select key into k from jsonb_each_text(sol) where value=h->>0 and not(m.board?key) limit 1;
     if k is null then raise exception 'missing test tile'; end if;
     d:=jsonb_build_array(jsonb_build_object('tile',0,'cell',k));
     perform public.kroziq_submit(mid,m.turn_no,gen_random_uuid(),d);
   end if;
 end loop;
 select * into m from public.kroziq_matches where id=mid;
 if m.status<>'finished' or m.forfeited_by<>a or m.finish_reason<>'timeout' then raise exception 'third skip not loss'; end if;
 if (select count(*) from kroziq_private.rating_events where match_id=mid)<>2 or (select count(*) from kroziq_private.match_rewards where match_id=mid)<>2 or (select rating from kroziq_private.accounts where user_id=a)>=own_rating then raise exception 'rating/settlement'; end if;
 -- New match: disconnected player loses even during rival's turn.
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_find_match('blitz'); mid:=(r->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_find_match('blitz');
 update kroziq_private.blitz_presence set p2_seen=clock_timestamp()-interval '31 seconds' where match_id=mid;
 perform set_config('request.jwt.claim.sub',a::text,true);
 v:=public.kroziq_blitz_state(mid);
 if v->>'status'<>'finished' or v->>'forfeited_by'<>b::text then raise exception 'disconnect not loss'; end if;
 -- Cancelling while waiting has no rating result.
 r:=public.kroziq_find_match('blitz'); mid:=(r->>'id')::uuid;
 perform public.kroziq_cancel_room(mid);
 if exists(select 1 from public.kroziq_matches where id=mid) or exists(select 1 from kroziq_private.blitz_presence where match_id=mid) then raise exception 'cancel not cleaned'; end if;
 -- Ordinary mode retains manual start and 60-second duration.
 r:=public.kroziq_find_match('quick'); mid:=(r->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_find_match('quick');
 select * into m from public.kroziq_matches where id=mid;
 if m.deadline is not null or kroziq_private.turn_duration(m.mode)<>interval '60 seconds' then raise exception 'ordinary mode changed'; end if;
 raise notice 'PASS: separate ranked blitz queue, automatic 45s turns, two total skips, replay, third skip loss, disconnect and ordinary-mode compatibility';
end $$;
rollback;
