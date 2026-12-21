-- 24-hour match lifetime, 60-second turns; upgrade without resetting accounts.
begin;
alter table public.kroziq_matches add column if not exists session_deadline timestamptz;
alter table public.kroziq_matches drop constraint if exists kroziq_matches_finish_reason_check;
alter table public.kroziq_matches add constraint kroziq_matches_finish_reason_check
 check(finish_reason in('completed','surrender','timeout','session_expired'));
-- Existing unfinished matches get a full session from migration; finished results are untouched.
update public.kroziq_matches set session_deadline=clock_timestamp()+interval '24 hours',
 deadline=least(coalesce(deadline,clock_timestamp()+interval '60 seconds'),clock_timestamp()+interval '60 seconds')
 where status='playing' and session_deadline is null;
create or replace function kroziq_private.turn_duration(mode text) returns interval
language sql immutable set search_path='' as $$ select interval '60 seconds' $$;

create or replace function kroziq_private.session_clock() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.status='playing' then
   if new.session_deadline is null then new.session_deadline:=clock_timestamp()+interval '24 hours'; end if;
   if new.deadline is not null then new.deadline:=least(new.deadline,new.session_deadline); end if;
 end if;
 return new;
end $$;
drop trigger if exists kroziq_session_clock on public.kroziq_matches;
create trigger kroziq_session_clock before insert or update of status,deadline,session_deadline on public.kroziq_matches
 for each row execute function kroziq_private.session_clock();

create or replace function kroziq_private.apply_saved_turn(match_id uuid, expected_turn int, request_id uuid, placements jsonb, u uuid, from_clock boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool; solved bool; consumed int[] := '{}'; kept jsonb; prior jsonb; review jsonb := '{}';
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
 solved := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
  finished := solved or clock_timestamp()>=m.session_deadline;
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 missed1=case when m.turn_player=m.p1 then 0 else missed1 end,missed2=case when m.turn_player=m.p2 then 0 else missed2 end,
 finish_reason=case when solved then 'completed' when finished then 'session_expired' else null end,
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
 if clock_timestamp()>=m.session_deadline then
   update public.kroziq_matches set status='finished',finish_reason='session_expired',turn_player=null,deadline=null,turn_no=m.turn_no+1 where id=m.id returning * into m;
   perform kroziq_private.settle_match(m);
   return jsonb_build_object('finished',true,'points',0,'turn_no',m.turn_no,'reason','session_expired','review','{}'::jsonb);
 end if;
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

create or replace function public.kroziq_match_list() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by (s.status='finished'),s.created_at desc) from (
   select m.id,m.code,m.mode,m.status,m.turn_no,m.turn_player,m.deadline,m.session_deadline,m.created_at,u as you,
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

-- Keep one unread turn alert per match and player, rather than generating a new
-- unread notification every minute while both players are away.
create or replace function kroziq_private.match_notification() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.status='playing' and new.turn_player is not null then
   if tg_op='INSERT' or old.status is distinct from new.status or old.turn_no is distinct from new.turn_no then
     update kroziq_private.notifications n set event_key='turn:'||new.id||':'||new.turn_no,
       payload=jsonb_build_object('match_id',new.id,'code',new.code,'turn_no',new.turn_no),created_at=clock_timestamp()
       where n.id=(select x.id from kroziq_private.notifications x where x.user_id=new.turn_player and x.kind='turn'
       and x.read_at is null and x.payload->>'match_id'=new.id::text order by x.id desc limit 1);
     if not found then perform kroziq_private.notify(new.turn_player,'turn','turn:'||new.id||':'||new.turn_no,
       jsonb_build_object('match_id',new.id,'code',new.code,'turn_no',new.turn_no)); end if;
   end if;
 end if;
 return new;
end $$;
revoke execute on function kroziq_private.session_clock() from public,anon,authenticated;
commit;
