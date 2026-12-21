-- Match capacity, explicit forfeits and authoritative inactivity handling.
begin;
alter table public.kroziq_matches add column forfeited_by uuid references auth.users(id),
 add column finish_reason text check(finish_reason in('completed','surrender','timeout')),
 add column missed1 int not null default 0 check(missed1>=0),
 add column missed2 int not null default 0 check(missed2>=0),
 add constraint forfeit_participant check(forfeited_by is null or (forfeited_by in(p1,p2) and status='finished'));
alter table kroziq_private.requests add column payload jsonb;
create index matches_due on public.kroziq_matches(deadline) where status='playing';
-- An active or waiting match reserves a field, but does not spend it.
-- The reservation is released by completion/cancellation. Unlimited pass cap 20.
create function kroziq_private.check_capacity(uid uuid,exclude_id uuid default null) returns void
language plpgsql set search_path='' as $$
declare a kroziq_private.accounts; occupied int; capacity int;
begin
 a:=kroziq_private.refresh_account(uid);
 select count(*) into occupied from public.kroziq_matches where uid in(p1,p2) and status in('waiting','playing') and id is distinct from exclude_id;
 capacity:=case when a.unlimited_until>clock_timestamp() then greatest(20,a.fields+a.extra_fields) else a.fields+a.extra_fields end;
 if occupied>=capacity then raise exception 'NO_FREE_FIELDS'; end if;
end $$;
create function kroziq_private.reserve_match() returns trigger
language plpgsql set search_path='' as $$
declare uid uuid;
begin
 if new.status not in('waiting','playing') then return new; end if;
 if tg_op='UPDATE' then
   if new.p1=old.p1 and new.p2 is not distinct from old.p2 then return new; end if;
 end if;
 for uid in select distinct x from unnest(array[new.p1,new.p2]) x where x is not null order by x loop
   perform kroziq_private.check_capacity(uid,new.id);
 end loop;
 return new;
end $$;
create trigger kroziq_reserve_match before insert or update of p1,p2,status on public.kroziq_matches for each row execute function kroziq_private.reserve_match();
create or replace function kroziq_private.settle_rating(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare a int; b int; expected numeric; actual numeric; d int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null or not m.random_room then return; end if;
 if exists(select 1 from kroziq_private.rating_events r where r.match_id=m.id) then return; end if;
 select rating into a from kroziq_private.accounts where user_id=m.p1;
 select rating into b from kroziq_private.accounts where user_id=m.p2;
 if a is null or b is null then raise exception 'MISSING_RATING_ACCOUNT'; end if;
 expected:=1/(1+power(10::numeric,greatest(-20::numeric,least(20::numeric,(b::numeric-a)/400))));
 actual:=case when m.forfeited_by=m.p1 then 0 when m.forfeited_by=m.p2 then 1 when m.score1>m.score2 then 1 when m.score1=m.score2 then 0.5 else 0 end;
 d:=greatest(-a,least(b,round(32*(actual-expected))::int));
 update kroziq_private.accounts set rating=rating+d,rated_games=rated_games+1 where user_id=m.p1;
 update kroziq_private.accounts set rating=rating-d,rated_games=rated_games+1 where user_id=m.p2;
 insert into kroziq_private.rating_events values
 (m.id,m.p1,a,d,a+d,case when actual=1 then 'win' when actual=0 then 'loss' else 'draw' end,n),
 (m.id,m.p2,b,-d,b-d,case when actual=0 then 'win' when actual=1 then 'loss' else 'draw' end,n);
end $$;

create or replace function kroziq_private.settle_match(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare uid uuid; a kroziq_private.accounts; own_score int; rival_score int; spent int; lost bool; won bool; tied bool; reward int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null then raise exception 'MATCH_NOT_FINISHED'; end if;
 for uid in select unnest(array[m.p1,m.p2]) order by 1 loop
   a:=kroziq_private.refresh_account(uid);
   if exists(select 1 from kroziq_private.match_rewards r where r.match_id=m.id and r.user_id=uid) then continue; end if;
   own_score:=case when uid=m.p1 then m.score1 else m.score2 end;
   rival_score:=case when uid=m.p1 then m.score2 else m.score1 end;
   lost:=case when m.forfeited_by is not null then uid=m.forfeited_by else own_score<rival_score end;
   won:=case when m.forfeited_by is not null then uid<>m.forfeited_by else own_score>rival_score end;
   tied:=not lost and not won;
   reward:=case when m.forfeited_by=uid then 0 else own_score end;
   spent:=0;
   if lost and coalesce(a.unlimited_until<=n,true) then
     if a.fields>0 then
       if a.fields=5 or a.next_field_at is null then a.next_field_at:=n+interval '30 minutes'; end if;
       a.fields:=a.fields-1; spent:=1;
     elsif a.extra_fields>0 then a.extra_fields:=a.extra_fields-1; spent:=1;
     end if;
   end if;
   update kroziq_private.accounts set coins=coins+reward,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,
     games=games+1,wins=wins+won::int,draws=draws+tied::int,
     xp=xp+20+case when won then 30 else 0 end
   where user_id=uid;
   insert into kroziq_private.match_rewards values(m.id,uid,reward,spent);
 end loop;
 if m.random_room then perform kroziq_private.settle_rating(m); end if;
end $$;


create or replace function kroziq_private.result_notification() returns trigger
language plpgsql set search_path='' as $$
declare m public.kroziq_matches; own_score int; rival_score int;
begin
 select * into m from public.kroziq_matches where id=new.match_id;
 own_score:=case when new.user_id=m.p1 then m.score1 else m.score2 end;
 rival_score:=case when new.user_id=m.p1 then m.score2 else m.score1 end;
 perform kroziq_private.notify(new.user_id,'result','result:'||new.match_id,jsonb_build_object('match_id',new.match_id,'code',m.code,'outcome',case when m.forfeited_by=new.user_id then 'loss' when m.forfeited_by is not null then 'win' when own_score>rival_score then 'win' when own_score<rival_score then 'loss' else 'draw' end,'reason',m.finish_reason,'score',own_score,'rival',rival_score,'coins',new.coins,'field_spent',new.field_spent));
 return new;
end $$;

create function kroziq_private.finish_forfeit(m public.kroziq_matches,loser uuid,reason text) returns jsonb
language plpgsql set search_path='' as $$
begin
 if m.status<>'playing' or loser is null or loser not in(m.p1,m.p2) or reason not in('surrender','timeout') then raise exception 'INVALID_FORFEIT'; end if;
 update public.kroziq_matches set status='finished',forfeited_by=loser,finish_reason=reason,turn_player=null,deadline=null,turn_no=turn_no+1 where id=m.id returning * into m;
 perform kroziq_private.settle_match(m);
 return jsonb_build_object('finished',true,'points',0,'turn_no',m.turn_no,'reason',reason,'forfeited_by',loser,'review','{}'::jsonb);
end $$;
create function public.kroziq_surrender(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches;
begin
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if m.status='finished' then return jsonb_build_object('finished',true,'forfeited_by',m.forfeited_by,'reason',m.finish_reason); end if;
 return kroziq_private.finish_forfeit(m,u,'surrender');
end $$;
create function public.kroziq_cancel_room(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches;
begin
 select * into m from public.kroziq_matches where id=match_id and p1=u for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if m.status<>'waiting' then raise exception 'ROOM_ALREADY_STARTED'; end if;
 delete from public.kroziq_matches where id=m.id;
 return jsonb_build_object('cancelled',true);
end $$;
-- First missed deadline skips the turn. Two consecutive missed deadlines by the same player forfeit.
create function kroziq_private.expire_locked(m public.kroziq_matches) returns jsonb
language plpgsql set search_path='' as $$
declare p kroziq_private.puzzles; hand jsonb; prior jsonb; next_player uuid; missed int;
begin
 if m.status<>'playing' or m.deadline is null or m.deadline>clock_timestamp() then raise exception 'NOT_EXPIRED'; end if;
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
-- Trusted scheduler worker processes one row per transaction; no client clock or impersonation.
create function kroziq_private.expire_one() returns boolean
language plpgsql set search_path='' as $$
declare m public.kroziq_matches;
begin
 select * into m from public.kroziq_matches where status='playing' and deadline<=clock_timestamp() order by deadline limit 1 for update skip locked;
 if not found then return false; end if;
 perform kroziq_private.expire_locked(m); return true;
end $$;
create or replace function public.kroziq_submit(match_id uuid, expected_turn int, request_id uuid, placements jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool; consumed int[] := '{}'; kept jsonb; prior jsonb; review jsonb := '{}';
begin
 if u is null or request_id is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in (p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select r.result into old_result from kroziq_private.requests r where r.match_id=m.id and r.player=u and r.request_id=kroziq_submit.request_id;
 if found then
   if exists(select 1 from kroziq_private.requests r where r.match_id=m.id and r.player=u and r.request_id=kroziq_submit.request_id and r.payload is not null and r.payload<>jsonb_build_object('turn',expected_turn,'placements',placements)) then raise exception 'REQUEST_CONFLICT'; end if;
   return old_result;
 end if;
 if expected_turn is null or m.status <> 'playing' or m.turn_no <> expected_turn then raise exception 'STALE_TURN'; end if;
 expired := clock_timestamp()>=m.deadline;
 if not expired and m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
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


create or replace function public.kroziq_account() returns jsonb
language plpgsql security definer set search_path='' as $$
declare a kroziq_private.accounts; occupied int; capacity int;
begin
 a:=kroziq_private.refresh_account(auth.uid());
 select count(*) into occupied from public.kroziq_matches where a.user_id in(p1,p2) and status in('waiting','playing');
 capacity:=case when a.unlimited_until>clock_timestamp() then greatest(20,a.fields+a.extra_fields) else a.fields+a.extra_fields end;
 return to_jsonb(a)||jsonb_build_object('server_time',clock_timestamp(),'level',1+a.xp/200,'league',kroziq_private.league(a.rating),'occupied_fields',occupied,'available_fields',greatest(0,capacity-occupied));
end $$;
revoke execute on function public.kroziq_surrender(uuid),public.kroziq_cancel_room(uuid) from public,anon;
grant execute on function public.kroziq_surrender(uuid),public.kroziq_cancel_room(uuid) to authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
commit;
