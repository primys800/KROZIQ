-- New ranked, continuous 45-second mode. Ordinary quick/daily modes remain unchanged.
begin;
alter table public.kroziq_matches drop constraint kroziq_matches_mode_check;
alter table public.kroziq_matches add constraint kroziq_matches_mode_check check(mode in ('quick','daily','blitz'));
alter table public.kroziq_matches add constraint blitz_ranked_only check(mode<>'blitz' or random_room);
create table kroziq_private.blitz_presence(
 match_id uuid primary key references public.kroziq_matches(id) on delete cascade,
 p1_seen timestamptz not null,
 p2_seen timestamptz
);
alter table kroziq_private.blitz_presence enable row level security;
revoke all on kroziq_private.blitz_presence from public,anon,authenticated,service_role;
create or replace function kroziq_private.turn_duration(mode text) returns interval
language sql immutable set search_path='' as $$ select case when mode='blitz' then interval '45 seconds' else interval '60 seconds' end $$;

create or replace function kroziq_private.session_clock() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.status='playing' then
   if new.session_deadline is null then new.session_deadline:=clock_timestamp()+interval '24 hours'; end if;
   if new.mode='blitz' then
     if tg_op='INSERT' then new.deadline:=clock_timestamp()+interval '45 seconds';
     elsif old.status is distinct from new.status or old.turn_no is distinct from new.turn_no or old.turn_player is distinct from new.turn_player then
       new.deadline:=clock_timestamp()+interval '45 seconds';
     end if;
   elsif tg_op='INSERT' then
     new.deadline:=null;
   elsif old.status is distinct from new.status or old.turn_no is distinct from new.turn_no or old.turn_player is distinct from new.turn_player then
     new.deadline:=null;
   end if;
   if new.deadline is not null then new.deadline:=least(new.deadline,new.session_deadline); end if;
 end if;
 return new;
end $$;

-- Own waiting room can be reopened; separate ranked queue, never a private invitation.
create function kroziq_private.find_blitz(u uuid) returns jsonb
language plpgsql set search_path='' as $$
declare m public.kroziq_matches; p kroziq_private.puzzles; b jsonb; own_rating int; n timestamptz;
begin
 if u is null or u is distinct from auth.uid() then raise exception 'AUTH_REQUIRED'; end if;
 perform pg_advisory_xact_lock(74128,3);
 n:=clock_timestamp();
 select x.* into m from public.kroziq_matches x where x.mode='blitz' and x.status in ('waiting','playing') and u in(x.p1,x.p2) order by (x.status='playing') desc,x.created_at limit 1 for update;
 if found then
   if m.status='waiting' then update kroziq_private.blitz_presence set p1_seen=n where match_id=m.id; end if;
   return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status',m.status);
 end if;
 select coalesce((select rating from kroziq_private.accounts where user_id=u),1000) into own_rating;
 select x.* into m from public.kroziq_matches x join kroziq_private.accounts a on a.user_id=x.p1 join kroziq_private.blitz_presence bp on bp.match_id=x.id
 where x.p1<>u and x.mode='blitz' and x.status='waiting' and bp.p1_seen>clock_timestamp()-interval '30 seconds'
 and (a.fields+a.extra_fields>0 or a.unlimited_until>clock_timestamp() or a.next_field_at<=clock_timestamp())
 and abs(a.rating-own_rating)<=200
 order by abs(a.rating-own_rating),x.created_at limit 1 for update of x skip locked;
 if found then
   perform kroziq_private.join_room(m.code,true);
   update kroziq_private.blitz_presence set p1_seen=clock_timestamp(),p2_seen=clock_timestamp() where match_id=m.id;
   return jsonb_build_object('id',m.id,'code',m.code,'mode','blitz','status','playing');
 end if;
 perform kroziq_private.require_fields(u);
 select * into p from kroziq_private.new_online_puzzle();
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,puzzle_id,bonus_cells,mode,random_room)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),u,p.id,b,'blitz',true) returning * into m;
 insert into kroziq_private.blitz_presence(match_id,p1_seen) values(m.id,clock_timestamp());
 return jsonb_build_object('id',m.id,'code',m.code,'mode','blitz','status','waiting');
end $$;
revoke execute on function kroziq_private.find_blitz(uuid) from public,anon,authenticated,service_role;
create or replace function public.kroziq_find_match(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; r jsonb; own_rating int;
begin
 perform kroziq_private.require_live_user();
 if mode='blitz' then return kroziq_private.find_blitz(u); end if;
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if mode is null or mode not in('quick','daily') then raise exception 'INVALID_MODE'; end if;
 perform pg_advisory_xact_lock(74128,case when mode='daily' then 2 else 1 end);
 select * into m from public.kroziq_matches x where x.p1=u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting' order by x.created_at limit 1;
 if found then return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','waiting'); end if;
 -- Do not acquire the account lock before the selected match row.
 select coalesce((select rating from kroziq_private.accounts where user_id=u),1000) into own_rating;
 select x.* into m from public.kroziq_matches x join kroziq_private.accounts a on a.user_id=x.p1
 where x.p1<>u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting'
 and (a.fields+a.extra_fields>0 or a.unlimited_until>clock_timestamp() or a.next_field_at<=clock_timestamp())
 and abs(a.rating-own_rating)<=200
 order by abs(a.rating-own_rating),x.created_at limit 1 for update of x skip locked;
 if found then
   perform kroziq_private.join_room(m.code,true);
   return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','playing');
 end if;
 r:=public.kroziq_create_mode(mode);
 update public.kroziq_matches set random_room=true where id=(r->>'id')::uuid;
 return r||jsonb_build_object('status','waiting');
end $$;

-- All callers hold the match row lock before reading/updating its presence.
create function kroziq_private.blitz_offline_loser(m public.kroziq_matches,n timestamptz) returns uuid
language plpgsql stable set search_path='' as $$
declare bp kroziq_private.blitz_presence;
begin
 if m.mode<>'blitz' or m.status<>'playing' then return null; end if;
 select * into bp from kroziq_private.blitz_presence where match_id=m.id;
 if not found or bp.p2_seen is null then raise exception 'BLITZ_PRESENCE_MISSING'; end if;
 if bp.p1_seen>n-interval '30 seconds' and bp.p2_seen>n-interval '30 seconds' then return null; end if;
 if bp.p1_seen=bp.p2_seen then return m.turn_player; end if;
 return case when bp.p1_seen<bp.p2_seen then m.p1 else m.p2 end;
end $$;
revoke execute on function kroziq_private.blitz_offline_loser(public.kroziq_matches,timestamptz) from public,anon,authenticated,service_role;

create or replace function kroziq_private.apply_saved_turn(match_id uuid, expected_turn int, request_id uuid, placements jsonb, u uuid, from_clock boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool; solved bool; consumed int[] := '{}'; kept jsonb; prior jsonb; review jsonb := '{}'; completed_words int:=0;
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
 if m.deadline is null then raise exception 'TURN_NOT_STARTED'; end if;
 expired := (clock_timestamp()>=m.deadline or clock_timestamp()>=m.session_deadline) and not from_clock;
 if (from_clock or not expired) and m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if placements is null or jsonb_typeof(placements)<>'array' then raise exception 'INVALID_PLACEMENTS'; end if;
 if jsonb_array_length(placements)>5 then raise exception 'INVALID_PLACEMENTS'; end if;
 if expired and jsonb_array_length(placements)>0 then raise exception 'TURN_EXPIRED'; end if;
 if expired then
   res:=kroziq_private.expire_locked(m);
   insert into kroziq_private.requests(match_id,player,request_id,result,payload) values(m.id,u,request_id,res,jsonb_build_object('turn',expected_turn,'placements',placements));
   return res;
 end if;
 -- Empty confirmation uses one of the two lifetime skip allowances.
 if m.mode='blitz' and jsonb_array_length(placements)=0 then
   update public.kroziq_matches set missed1=missed1+(m.turn_player=m.p1)::int,missed2=missed2+(m.turn_player=m.p2)::int where id=m.id returning * into m;
   if (case when m.turn_player=m.p1 then m.missed1 else m.missed2 end)>=3 then
     insert into kroziq_private.turn_metrics(match_id,turn_no,player,letters,words,points,full_hand) values(m.id,m.turn_no,u,0,0,0,false) on conflict do nothing;
     res:=kroziq_private.finish_forfeit(m,u,'timeout');
     insert into kroziq_private.requests(match_id,player,request_id,result,payload) values(m.id,u,request_id,res,jsonb_build_object('turn',expected_turn,'placements',placements));
     return res;
   end if;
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
   if not exists(select 1 from jsonb_array_elements_text(w) c where not (new_board ? c.value)) and exists(select 1 from jsonb_array_elements_text(w) c where not (m.board ? c.value)) then gain:=gain+jsonb_array_length(w); completed_words:=completed_words+1; end if;
 end loop;
 select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into kept
 from jsonb_array_elements(t) with ordinality x(value,ord) where not ((ord-1)::int=any(consumed));
 update kroziq_private.turns tr set remaining=kept where tr.match_id=m.id and tr.turn_no=m.turn_no;
 insert into kroziq_private.turn_metrics(match_id,turn_no,player,letters,words,points,full_hand)
 values(m.id,m.turn_no,u,cardinality(consumed),completed_words,gain,jsonb_array_length(t)>0 and cardinality(consumed)=jsonb_array_length(t));
 solved := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
  finished := solved or clock_timestamp()>=m.session_deadline;
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 missed1=case when m.mode<>'blitz' and m.turn_player=m.p1 then 0 else missed1 end,missed2=case when m.mode<>'blitz' and m.turn_player=m.p2 then 0 else missed2 end,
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
 if m.status<>'playing' or (m.session_deadline>clock_timestamp() and (m.deadline is null or m.deadline>clock_timestamp())) then raise exception 'NOT_EXPIRED'; end if;
 -- An unstarted turn is never scored or counted as missed; only the match's 24h lifetime can finish it.
 if m.deadline is null then
   update public.kroziq_matches set status='finished',finish_reason='session_expired',turn_player=null,deadline=null,turn_no=m.turn_no+1 where id=m.id returning * into m;
   perform kroziq_private.settle_match(m);
   return jsonb_build_object('finished',true,'points',0,'turn_no',m.turn_no,'reason','session_expired','review','{}'::jsonb);
 end if;
 select d.placements into saved from kroziq_private.turn_drafts d where d.match_id=m.id and d.turn_no=m.turn_no and d.player=m.turn_player;
 if saved is not null and jsonb_array_length(saved)>0 then
   return kroziq_private.apply_saved_turn(m.id,m.turn_no,gen_random_uuid(),saved,m.turn_player,true);
 end if;
 insert into kroziq_private.turn_metrics(match_id,turn_no,player,letters,words,points,full_hand) values(m.id,m.turn_no,m.turn_player,0,0,0,false) on conflict do nothing;
 missed:=case when m.turn_player=m.p1 then m.missed1 else m.missed2 end+1;
 if m.mode='blitz' and missed>=3 then
   update public.kroziq_matches set missed1=case when m.turn_player=m.p1 then missed else missed1 end,missed2=case when m.turn_player=m.p2 then missed else missed2 end where id=m.id returning * into m;
   return kroziq_private.finish_forfeit(m,m.turn_player,'timeout');
 end if;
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
create or replace function public.kroziq_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb:='[]'; cells jsonb; hints jsonb; boosted bool; saved jsonb;
begin
 perform kroziq_private.require_live_user();
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for share;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select jsonb_agg(key order by key) into cells from jsonb_each(p.solution);
 if m.turn_player=u and m.status='playing' and m.deadline is not null then
   select tiles into t from kroziq_private.turns x where x.match_id=m.id and x.turn_no=m.turn_no;
 end if;
 select coalesce(jsonb_object_agg(r.cell,r.letter),'{}') into hints from kroziq_private.reveals r
 where r.match_id=m.id and r.user_id=u and not(m.board?r.cell);
 select exists(select 1 from kroziq_private.booster_uses b where b.match_id=m.id and b.turn_no=m.turn_no and b.user_id=u) into boosted;
 if m.turn_player=u and m.status='playing' and m.deadline is not null then
   select d.placements into saved from kroziq_private.turn_drafts d where d.match_id=m.id and d.turn_no=m.turn_no and d.player=u;
 end if;
 return to_jsonb(m)||jsonb_build_object('width',p.width,'height',p.height,'clues',p.clues,'cells',cells,'tiles',coalesce(t,'[]'),'server_time',clock_timestamp(),'manual_turn_start',m.mode<>'blitz','you',u,'hints',hints,'booster_used',boosted,'saved_drafts',coalesce(saved,'[]'::jsonb));
end $$;

-- Foreground game-screen heartbeat only. Normal state reads do not renew presence.
create function public.kroziq_blitz_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; loser uuid; n timestamptz;
begin
 perform kroziq_private.require_live_user();
 select * into m from public.kroziq_matches x where x.id=kroziq_blitz_state.match_id and u in(x.p1,x.p2) and x.mode='blitz' for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 n:=clock_timestamp();
 if m.status='playing' then
   loser:=kroziq_private.blitz_offline_loser(m,n);
   if loser is not null then
     perform kroziq_private.finish_forfeit(m,loser,'timeout');
     return public.kroziq_state(m.id);
   end if;
 end if;
 if m.status in('playing','waiting') then
   update kroziq_private.blitz_presence bp set p1_seen=case when u=m.p1 then n else bp.p1_seen end,p2_seen=case when u=m.p2 then n else bp.p2_seen end where bp.match_id=m.id;
   if not found then raise exception 'BLITZ_PRESENCE_MISSING'; end if;
 end if;
 return public.kroziq_state(m.id);
end $$;
revoke execute on function public.kroziq_blitz_state(uuid) from public,anon;
grant execute on function public.kroziq_blitz_state(uuid) to authenticated;

-- Existing 10-second cron processes both clocks and abandoned quick-game screens.
create or replace function kroziq_private.expire_one() returns boolean
language plpgsql set search_path='' as $$
declare m public.kroziq_matches; loser uuid;
begin
 select x.* into m from public.kroziq_matches x left join kroziq_private.blitz_presence bp on bp.match_id=x.id
 where (x.status='playing' and (x.deadline<=clock_timestamp() or x.session_deadline<=clock_timestamp()
    or (x.mode='blitz' and least(bp.p1_seen,bp.p2_seen)<=clock_timestamp()-interval '30 seconds')))
    or (x.mode='blitz' and x.status='waiting' and bp.p1_seen<=clock_timestamp()-interval '30 seconds')
 order by x.created_at limit 1 for update of x skip locked;
 if not found then return false; end if;
 if m.status='waiting' then delete from public.kroziq_matches where id=m.id; return true; end if;
 loser:=kroziq_private.blitz_offline_loser(m,clock_timestamp());
 if loser is not null then perform kroziq_private.finish_forfeit(m,loser,'timeout');
 else perform kroziq_private.expire_locked(m); end if;
 return true;
end $$;
commit;
