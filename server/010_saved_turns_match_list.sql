-- Upgrade existing database in place. No player data is reset.
begin;
create table if not exists kroziq_private.turn_drafts (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 turn_no int not null, player uuid not null references auth.users(id),
 placements jsonb not null, primary key(match_id,turn_no)
);
revoke all on kroziq_private.turn_drafts from public,anon,authenticated;

-- Save only the current participant's draft, BEFORE the authoritative deadline.
create or replace function public.kroziq_save_draft(match_id uuid,expected_turn int,placements jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; hand jsonb; a jsonb; idx int; k text; used int[]:='{}'; seen text[]:='{}';
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if m.status<>'playing' or expected_turn is null or m.turn_no<>expected_turn then raise exception 'STALE_TURN'; end if;
 if m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if clock_timestamp()>=m.deadline then raise exception 'TURN_EXPIRED'; end if;
 if placements is null or jsonb_typeof(placements)<>'array' then raise exception 'INVALID_PLACEMENTS'; end if;
 if jsonb_array_length(placements)>5 then raise exception 'INVALID_PLACEMENTS'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select tiles into hand from kroziq_private.turns t where t.match_id=m.id and t.turn_no=m.turn_no;
 if hand is null then raise exception 'TURN_HAND_MISSING'; end if;
 for a in select value from jsonb_array_elements(placements) loop
   if jsonb_typeof(a->'tile') is distinct from 'number' or coalesce(a->>'tile','') not in('0','1','2','3','4') or jsonb_typeof(a->'cell') is distinct from 'string' then raise exception 'INVALID_PLACEMENT'; end if;
   idx:=(a->>'tile')::int; k:=a->>'cell';
   if idx>=jsonb_array_length(hand) or idx=any(used) or k=any(seen) or not(p.solution?k) or m.board?k then raise exception 'INVALID_PLACEMENT'; end if;
   used:=array_append(used,idx); seen:=array_append(seen,k);
 end loop;
 insert into kroziq_private.turn_drafts as d(match_id,turn_no,player,placements)
 values(m.id,m.turn_no,u,placements) on conflict on constraint turn_drafts_pkey do update set placements=excluded.placements,player=excluded.player;
 return jsonb_build_object('saved',true,'turn_no',m.turn_no);
end $$;

create or replace function kroziq_private.apply_saved_turn(match_id uuid, expected_turn int, request_id uuid, placements jsonb, u uuid, from_clock boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool; consumed int[] := '{}'; kept jsonb; prior jsonb; review jsonb := '{}';
begin
 if u is null or request_id is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in (p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select r.result into old_result from kroziq_private.requests r where r.match_id=m.id and r.player=u and r.request_id=apply_saved_turn.request_id;
 if found then
   if exists(select 1 from kroziq_private.requests r where r.match_id=m.id and r.player=u and r.request_id=apply_saved_turn.request_id and r.payload is not null and r.payload<>jsonb_build_object('turn',expected_turn,'placements',placements)) then raise exception 'REQUEST_CONFLICT'; end if;
   return old_result;
 end if;
 if expected_turn is null or m.status <> 'playing' or m.turn_no <> expected_turn then raise exception 'STALE_TURN'; end if;
 expired := clock_timestamp()>=m.deadline and not from_clock;
 if (from_clock or not expired) and m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if placements is null or jsonb_typeof(placements)<>'array' then raise exception 'INVALID_PLACEMENTS'; end if;
 if jsonb_array_length(placements)>5 then raise exception 'INVALID_PLACEMENTS'; end if;
 if expired and jsonb_array_length(placements)>0 then raise exception 'TURN_EXPIRED'; end if;
 if expired then
   res:=kroziq_private.expire_locked(m);
   insert into kroziq_private.requests(match_id,player,request_id,result,payload) values(m.id,u,request_id,res,jsonb_build_object('turn',expected_turn,'placements',placements));
   return res;
 end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select tiles into t from kroziq_private.turns x where x.match_id=m.id and x.turn_no=m.turn_no;
 if t is null then raise exception 'TURN_HAND_MISSING'; end if;
 new_board:=m.board;
 for a in select value from jsonb_array_elements(placements) loop
   if jsonb_typeof(a->'tile') is distinct from 'number' or jsonb_typeof(a->'cell') is distinct from 'string' then raise exception 'INVALID_PLACEMENT'; end if;
   if (a->>'tile') not in ('0','1','2','3','4') then raise exception 'INVALID_PLACEMENT'; end if;
   idx := (a->>'tile')::int; k:=a->>'cell';
   if idx<0 or idx>=jsonb_array_length(t) or idx=any(used) or k=any(seen) or not (p.solution ? k) or (m.board ? k) then raise exception 'INVALID_PLACEMENT'; end if;
   used:=array_append(used,idx); seen:=array_append(seen,k); ch:=t->>idx;
   review:=review||jsonb_build_object(k,jsonb_build_object('letter',ch,'correct',ch=p.solution->>k));
   if ch=p.solution->>k then
     consumed:=array_append(consumed,idx);
     new_board:=new_board||jsonb_build_object(k,jsonb_build_object('letter',ch,'player',m.turn_player));
     gain:=gain+case when m.bonus_cells ? k then 2 else 1 end;
   end if;
 end loop;
 for w in select value from jsonb_array_elements(p.words) loop
   if not exists(select 1 from jsonb_array_elements_text(w) c where not (new_board ? c.value)) and exists(select 1 from jsonb_array_elements_text(w) c where not (m.board ? c.value)) then gain:=gain+jsonb_array_length(w); end if;
 end loop;
 select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into kept
 from jsonb_array_elements(t) with ordinality x(value,ord) where not ((ord-1)::int=any(consumed));
 update kroziq_private.turns tr set remaining=kept where tr.match_id=m.id and tr.turn_no=m.turn_no;
 finished := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 missed1=case when m.turn_player=m.p1 then 0 else missed1 end,missed2=case when m.turn_player=m.p2 then 0 else missed2 end,
 finish_reason=case when finished then 'completed' else null end,
 status=case when finished then 'finished' else 'playing' end,turn_player=case when finished then null else next_player end,turn_no=m.turn_no+1,deadline=case when finished then null else clock_timestamp()+kroziq_private.turn_duration(m.mode) end where id=m.id;
 if not finished then
   select tr.remaining into prior from kroziq_private.turns tr where tr.match_id=m.id and tr.player=next_player order by tr.turn_no desc limit 1;
   insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,m.turn_no+1,next_player,kroziq_private.refill(p.solution,new_board,coalesce(prior,'[]'::jsonb)));
 else
   select * into m from public.kroziq_matches where id=m.id;
   perform kroziq_private.settle_match(m);
 end if;
 res:=jsonb_build_object('points',gain,'finished',finished,'turn_no',expected_turn+1,'review',review);
 insert into kroziq_private.requests(match_id,player,request_id,result,payload) values(m.id,u,request_id,res,jsonb_build_object('turn',expected_turn,'placements',placements));
 return res;
end $$;

create or replace function kroziq_private.expire_locked(m public.kroziq_matches) returns jsonb
language plpgsql set search_path='' as $$
declare p kroziq_private.puzzles; hand jsonb; prior jsonb; next_player uuid; missed int; saved jsonb;
begin
 if m.status<>'playing' or m.deadline is null or m.deadline>clock_timestamp() then raise exception 'NOT_EXPIRED'; end if;
 select d.placements into saved from kroziq_private.turn_drafts d where d.match_id=m.id and d.turn_no=m.turn_no and d.player=m.turn_player;
 if saved is not null and jsonb_array_length(saved)>0 then
   return kroziq_private.apply_saved_turn(m.id,m.turn_no,gen_random_uuid(),saved,m.turn_player,true);
 end if;
 missed:=case when m.turn_player=m.p1 then m.missed1 else m.missed2 end+1;
 if missed>=2 then return kroziq_private.finish_forfeit(m,m.turn_player,'timeout'); end if;
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select tiles into hand from kroziq_private.turns t where t.match_id=m.id and t.turn_no=m.turn_no;
 update kroziq_private.turns t set remaining=hand where t.match_id=m.id and t.turn_no=m.turn_no;
 select t.remaining into prior from kroziq_private.turns t where t.match_id=m.id and t.player=next_player order by t.turn_no desc limit 1;
 update public.kroziq_matches set missed1=case when m.turn_player=m.p1 then missed else missed1 end,
 missed2=case when m.turn_player=m.p2 then missed else missed2 end,turn_player=next_player,turn_no=m.turn_no+1,deadline=clock_timestamp()+kroziq_private.turn_duration(m.mode) where id=m.id;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,m.turn_no+1,next_player,kroziq_private.refill(p.solution,m.board,coalesce(prior,'[]')));
 return jsonb_build_object('finished',false,'points',0,'turn_no',m.turn_no+1,'review','{}'::jsonb);
end $$;

create or replace function public.kroziq_submit(match_id uuid,expected_turn int,request_id uuid,placements jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 return kroziq_private.apply_saved_turn(match_id,expected_turn,request_id,placements,auth.uid(),false);
end $$;

create or replace function public.kroziq_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb:='[]'; cells jsonb; hints jsonb; boosted bool; saved jsonb;
begin
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for share;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select jsonb_agg(key order by key) into cells from jsonb_each(p.solution);
 if m.turn_player=u and m.status='playing' then
   select tiles into t from kroziq_private.turns x where x.match_id=m.id and x.turn_no=m.turn_no;
 end if;
 select coalesce(jsonb_object_agg(r.cell,r.letter),'{}') into hints from kroziq_private.reveals r
 where r.match_id=m.id and r.user_id=u and not(m.board?r.cell);
 select exists(select 1 from kroziq_private.booster_uses b where b.match_id=m.id and b.turn_no=m.turn_no and b.user_id=u) into boosted;
 if m.turn_player=u and m.status='playing' then
   select d.placements into saved from kroziq_private.turn_drafts d where d.match_id=m.id and d.turn_no=m.turn_no and d.player=u;
 end if;
 return to_jsonb(m)||jsonb_build_object('width',p.width,'height',p.height,'clues',p.clues,'cells',cells,'tiles',coalesce(t,'[]'),'server_time',clock_timestamp(),'you',u,'hints',hints,'booster_used',boosted,'saved_drafts',coalesce(saved,'[]'::jsonb));
end $$;

-- Remove obsolete drafts when the match advances or finishes.
create or replace function kroziq_private.cleanup_turn_drafts() returns trigger
language plpgsql set search_path='' as $$
begin
 delete from kroziq_private.turn_drafts d where d.match_id=new.id and (d.turn_no<>new.turn_no or new.status<>'playing');
 return new;
end $$;
drop trigger if exists kroziq_cleanup_drafts on public.kroziq_matches;
create trigger kroziq_cleanup_drafts after update of turn_no,status on public.kroziq_matches for each row execute function kroziq_private.cleanup_turn_drafts();

-- Keep the active-match RPC unchanged for old clients. New screen includes finished games.
create or replace function public.kroziq_match_list() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by (s.status='finished'),s.created_at desc) from (
   select m.id,m.code,m.mode,m.status,m.turn_no,m.turn_player,m.deadline,m.created_at,u as you,
     case when m.p1=u then m.score1 else m.score2 end as own_score,
     case when m.p1=u then m.score2 else m.score1 end as rival_score,
     coalesce(a.nickname,'Очікуємо суперника') as opponent,
     case when m.status<>'finished' then null when m.forfeited_by=u then 'loss' when m.forfeited_by is not null then 'win'
          when (case when m.p1=u then m.score1 else m.score2 end)>(case when m.p1=u then m.score2 else m.score1 end) then 'win'
          when m.score1=m.score2 then 'draw' else 'loss' end as outcome
   from public.kroziq_matches m left join kroziq_private.accounts a on a.user_id=case when m.p1=u then m.p2 else m.p1 end
   where u in(m.p1,m.p2) order by (m.status='finished'),m.created_at desc limit 200
 ) s),'[]'::jsonb);
end $$;
revoke execute on function kroziq_private.apply_saved_turn(uuid,int,uuid,jsonb,uuid,boolean),kroziq_private.cleanup_turn_drafts() from public,anon,authenticated;
revoke execute on function public.kroziq_save_draft(uuid,int,jsonb),public.kroziq_match_list() from public,anon;
grant execute on function public.kroziq_save_draft(uuid,int,jsonb),public.kroziq_match_list() to authenticated;
commit;
