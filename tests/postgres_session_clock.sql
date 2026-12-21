begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; room jsonb; m public.kroziq_matches; expires timestamptz; sol jsonb; hand jsonb; cell_id text;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_create_mode('daily');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 select * into m from public.kroziq_matches where id=(room->>'id')::uuid;
 expires:=m.session_deadline;
 if expires-clock_timestamp()<interval '23 hours 59 minutes' or m.deadline-clock_timestamp()>interval '60 seconds' then raise exception 'clock durations'; end if;
 for i in 1..4 loop
   update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=m.id returning * into m;
   perform kroziq_private.expire_locked(m);
   select * into m from public.kroziq_matches where id=m.id;
   if m.status<>'playing' or m.session_deadline<>expires then raise exception 'early finish or reset session'; end if;
 end loop;
 perform set_config('request.jwt.claim.sub',m.turn_player::text,true);
 select p.solution into sol from kroziq_private.puzzles p where p.id=m.puzzle_id;
 select t.tiles into hand from kroziq_private.turns t where t.match_id=m.id and t.turn_no=m.turn_no;
 select s.key into cell_id from jsonb_each_text(sol) s where s.value=hand->>0 and not(m.board?s.key) limit 1;
 perform public.kroziq_save_draft(m.id,m.turn_no,jsonb_build_array(jsonb_build_object('tile',0,'cell',cell_id)));
 update public.kroziq_matches set session_deadline=clock_timestamp()-interval '1 second' where id=m.id returning * into m;
 perform kroziq_private.expire_locked(m);
 select * into m from public.kroziq_matches where id=m.id;
 if m.status<>'finished' or m.finish_reason<>'session_expired' or m.forfeited_by is not null or not(m.board?cell_id) then raise exception 'session final draft or outcome'; end if;
 if (select count(*) from kroziq_private.match_rewards where match_id=m.id)<>2 then raise exception 'settlement'; end if;
 raise notice 'PASS: 24 hour session, 60 second turns, repeated passes, final saved draft, score settlement';
end $$;
rollback;
