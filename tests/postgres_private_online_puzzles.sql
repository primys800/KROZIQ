begin;
do $$
declare p kroziq_private.puzzles; prev text; n int; w jsonb; word_answer text; slot_clue jsonb; i int; r jsonb; mid uuid; u uuid:='00000000-0000-4000-8000-000000000022';
begin
 insert into auth.users(id) values(u);
 for k in 1..8 loop
   p:=kroziq_private.new_online_puzzle();
   if p.id !~ '^online_[0-9a-f]{32}$' or p.width<>8 or p.height<>14 or jsonb_array_length(p.words)<30 or (select count(*) from jsonb_object_keys(p.solution))<75 then raise exception 'invalid online shape'; end if;
   if exists(select 1 from kroziq_private.puzzles q where q.id<>p.id and q.solution=p.solution) then raise exception 'duplicate answer grid'; end if;
   if exists(select 1 from jsonb_array_elements(p.clues) x where p.solution?(x->>'cell')) then raise exception 'clue overlaps letter'; end if;
   for i in 0..jsonb_array_length(p.words)-1 loop
     w:=p.words->i; slot_clue:=p.clues->i;
     select string_agg(p.solution->>x.cell,'' order by x.ord) into word_answer from jsonb_array_elements_text(w) with ordinality x(cell,ord);
     if char_length(word_answer)<>jsonb_array_length(w) or not exists(select 1 from kroziq_private.online_vocabulary v where v.answer=word_answer and v.clue_text=coalesce(slot_clue->>'text','') and v.image=coalesce(slot_clue->>'image',''))
       and not exists(select 1 from kroziq_private.puzzles q cross join lateral jsonb_array_elements(q.words) with ordinality qw(cells,ord) where q.id ~ '^uk14_[0-9]{3}$' and q.clues->(qw.ord::int-1)=slot_clue and (select string_agg(q.solution->>x.cell,'' order by x.ord) from jsonb_array_elements_text(qw.cells) with ordinality x(cell,ord))=word_answer) then raise exception 'wrong word/clue pairing'; end if;
   end loop;
   if (select count(distinct x.answer) from (select (select string_agg(p.solution->>c.cell,'' order by c.ord) from jsonb_array_elements_text(wd.cells) with ordinality c(cell,ord)) answer from jsonb_array_elements(p.words) wd(cells)) x)<>jsonb_array_length(p.words) then raise exception 'duplicate words'; end if;
 end loop;
 perform set_config('request.jwt.claim.sub',u::text,true);
 r:=public.kroziq_create_mode('quick'); mid:=(r->>'id')::uuid;
 if not exists(select 1 from public.kroziq_matches where id=mid and puzzle_id like 'online_%') then raise exception 'public room did not use private generation'; end if;
 if has_function_privilege('authenticated','kroziq_private.new_online_puzzle()','execute') or has_table_privilege('authenticated','kroziq_private.online_vocabulary','select') then raise exception 'private answers exposed'; end if;
 if public.kroziq_state(mid)?'solution' then raise exception 'solution leaked'; end if;
 raise notice 'PASS: unique server-generated online grids, valid words, private answers and room routing';
end $$;
rollback;
