begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; room jsonb; m public.kroziq_matches; hand jsonb; solution jsonb; draft jsonb; cell_id text;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_create_mode('quick');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 select * into m from public.kroziq_matches where id=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',m.turn_player::text,true);
 select p.solution into solution from kroziq_private.puzzles p where p.id=m.puzzle_id;
 select t.tiles into hand from kroziq_private.turns t where t.match_id=m.id and t.turn_no=m.turn_no;
 select s.key into cell_id from jsonb_each_text(solution) s where s.value=hand->>0 and not(m.board?s.key) limit 1;
 if cell_id is null then raise exception 'test fixture missing'; end if;
 draft:=jsonb_build_array(jsonb_build_object('tile',0,'cell',cell_id));
 perform public.kroziq_save_draft(m.id,m.turn_no,draft);
 if public.kroziq_state(m.id)->'saved_drafts'<>draft then raise exception 'draft restore'; end if;
 update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=m.id;
 begin perform public.kroziq_save_draft(m.id,m.turn_no,'[]'); raise exception 'late save accepted'; exception when raise_exception then if sqlerrm<>'TURN_EXPIRED' then raise; end if; end;
 perform kroziq_private.expire_one();
 if not (select board?cell_id from public.kroziq_matches where id=m.id) then raise exception 'saved tile not scored'; end if;
 if exists(select 1 from kroziq_private.turn_drafts d where d.match_id=m.id) then raise exception 'draft cleanup'; end if;
 if not exists(select 1 from jsonb_array_elements(public.kroziq_match_list()) e where e->>'id'=m.id::text) then raise exception 'match list'; end if;
 raise notice 'PASS: draft autosave, deadline scoring, late save rejected, match list';
end $$;
rollback;
