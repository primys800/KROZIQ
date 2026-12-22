-- Fresh online boards are generated only on the database. Old matches retain their original puzzle IDs.
begin;
create table kroziq_private.online_vocabulary (
 answer text primary key check(char_length(answer) between 2 and 12),
 clue_text text not null, image text not null default '',
 check(clue_text<>'' or image<>'')
);
alter table kroziq_private.online_vocabulary enable row level security;
revoke all on kroziq_private.online_vocabulary from public,anon,authenticated;
create index online_vocabulary_length on kroziq_private.online_vocabulary(char_length(answer));

-- The public training vocabulary is a bootstrap, not a private dictionary.
-- New editorially reviewed vocabulary can be imported privately without rebuilding the APK.
insert into kroziq_private.online_vocabulary(answer,clue_text,image)
select distinct on (answer) answer,coalesce(clue->>'text',''),coalesce(clue->>'image','')
from (
 select p.clues->(w.ord::int-1) as clue,
 (select string_agg(p.solution->>x.cell,'' order by x.ord) from jsonb_array_elements_text(w.cells) with ordinality x(cell,ord)) as answer
 from kroziq_private.puzzles p cross join lateral jsonb_array_elements(p.words) with ordinality w(cells,ord)
 where p.id ~ '^uk14_[0-9]{3}$'
) s
where char_length(answer) between 2 and 12 and (coalesce(clue->>'text','')<>'' or coalesce(clue->>'image','')<>'')
order by answer,(coalesce(clue->>'text','')=''),clue::text
on conflict(answer) do nothing;
create index puzzle_solution_digest on kroziq_private.puzzles(md5(solution::text));
create unique index unique_generated_online_solution on kroziq_private.puzzles(md5(solution::text)) where id like 'online_%';

create function kroziq_private.new_online_puzzle() returns kroziq_private.puzzles
language plpgsql volatile set search_path='' as $$
declare p kroziq_private.puzzles; slot record; candidate kroziq_private.online_vocabulary;
 original_solution jsonb; fixed_cells text[]; used_answers text[]; mask text; original_answer text;
 changed_words int; changed_cells int; new_id text; i int;
begin
 for attempt in 1..12 loop
   select * into p from kroziq_private.puzzles where id ~ '^uk14_[0-9]{3}$' order by random() limit 1;
   if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
   original_solution:=p.solution;
   -- All letters at intersections are held constant; only compatible whole words can be swapped.
   select coalesce(array_agg(cell),'{}'::text[]) into fixed_cells from (
     select x.cell from jsonb_array_elements(p.words) w(cells)
     cross join lateral jsonb_array_elements_text(w.cells) x(cell) group by x.cell having count(*)>1
   ) s;
   select coalesce(array_agg(answer),'{}'::text[]) into used_answers from (
     select (select string_agg(original_solution->>x.cell,'' order by x.ord) from jsonb_array_elements_text(w.cells) with ordinality x(cell,ord)) as answer
     from jsonb_array_elements(p.words) w(cells)
   ) s;
   changed_words:=0;
   for slot in select w.cells,w.ord from jsonb_array_elements(p.words) with ordinality w(cells,ord) order by random() loop
     select string_agg(case when x.cell=any(fixed_cells) then original_solution->>x.cell else '_' end,'' order by x.ord),
            string_agg(original_solution->>x.cell,'' order by x.ord)
       into mask,original_answer from jsonb_array_elements_text(slot.cells) with ordinality x(cell,ord);
     select * into candidate from kroziq_private.online_vocabulary v
       where char_length(v.answer)=char_length(original_answer) and v.answer like mask
       and not(v.answer=any(used_answers)) order by random() limit 1;
     if not found then continue; end if;
     used_answers:=array_append(used_answers,candidate.answer);
     for i in 0..jsonb_array_length(slot.cells)-1 loop
       p.solution:=jsonb_set(p.solution,array[slot.cells->>i],to_jsonb(substr(candidate.answer,i+1,1)),false);
     end loop;
     p.clues:=jsonb_set(p.clues,array[(slot.ord::int-1)::text],
       (p.clues->(slot.ord::int-1))||jsonb_build_object('text',candidate.clue_text,'image',candidate.image),false);
     changed_words:=changed_words+1;
   end loop;
   select count(*) into changed_cells from jsonb_each_text(p.solution) x where x.value is distinct from original_solution->>x.key;
   if changed_words<6 or changed_cells<8 then continue; end if;
   -- Reject a full answer grid already in either the training bank or the online bank.
   if exists(select 1 from kroziq_private.puzzles q where md5(q.solution::text)=md5(p.solution::text)) then continue; end if;
   new_id:='online_'||replace(gen_random_uuid()::text,'-','');
   insert into kroziq_private.puzzles(id,width,height,clues,solution,words)
     values(new_id,p.width,p.height,p.clues,p.solution,p.words) on conflict do nothing;
   if found then p.id:=new_id; return p; end if;
 end loop;
 raise exception 'PUZZLE_BANK_NOT_LOADED';
end $$;
revoke execute on function kroziq_private.new_online_puzzle() from public,anon,authenticated;

create or replace function public.kroziq_create_mode(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; b jsonb;
begin
 if mode is null or mode not in ('quick','daily') then raise exception 'INVALID_MODE'; end if;
 perform kroziq_private.require_fields(u);
 select * into p from kroziq_private.new_online_puzzle();
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,puzzle_id,bonus_cells,mode)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),u,p.id,b,kroziq_create_mode.mode) returning * into m;
 return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode);
end $$;

create or replace function public.kroziq_invite_reply(invite_id uuid,accept boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); i kroziq_private.invitations; p kroziq_private.puzzles; m public.kroziq_matches; b jsonb;
begin
 if u is null or accept is null then raise exception 'INVALID_REQUEST'; end if;
 select * into i from kroziq_private.invitations where id=invite_id and recipient=u for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if i.status='accepted' then
   select * into m from public.kroziq_matches where id=i.match_id;
   return jsonb_build_object('status','accepted','id',m.id,'code',m.code);
 end if;
 if i.status<>'pending' then raise exception 'INVITE_CLOSED'; end if;
 if not accept then update kroziq_private.invitations set status='declined' where id=i.id; return jsonb_build_object('status','declined'); end if;
 if i.rematch_of is null and not exists(select 1 from kroziq_private.friendships where low_id=least(u,i.sender) and high_id=greatest(u,i.sender) and accepted) then raise exception 'NOT_FRIENDS'; end if;
 perform kroziq_private.require_fields(least(u,i.sender)); perform kroziq_private.require_fields(greatest(u,i.sender));
 select * into p from kroziq_private.new_online_puzzle();
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,bonus_cells,mode,status,turn_player,turn_no,deadline)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),i.sender,u,p.id,b,i.mode,'playing',i.sender,1,clock_timestamp()+kroziq_private.turn_duration(i.mode)) returning * into m;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 update kroziq_private.invitations set status='accepted',match_id=m.id where id=i.id;
 return jsonb_build_object('status','accepted','id',m.id,'code',m.code);
end $$;

-- Preserve existing RPC ACLs, explicitly forbid unauthenticated access.
revoke execute on function public.kroziq_create_mode(text),public.kroziq_invite_reply(uuid,boolean) from public,anon;
grant execute on function public.kroziq_create_mode(text),public.kroziq_invite_reply(uuid,boolean) to authenticated;
commit;
