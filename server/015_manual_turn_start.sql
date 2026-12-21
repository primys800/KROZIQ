-- Explicit server-authoritative start for each turn, and participant-only result avatars.
begin;
create or replace function kroziq_private.session_clock() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.status='playing' then
   if new.session_deadline is null then new.session_deadline:=clock_timestamp()+interval '24 hours'; end if;
   if tg_op='INSERT' then
     new.deadline:=null;
   elsif old.status is distinct from new.status or old.turn_no is distinct from new.turn_no or old.turn_player is distinct from new.turn_player then
     new.deadline:=null;
   end if;
   if new.deadline is not null then new.deadline:=least(new.deadline,new.session_deadline); end if;
 end if;
 return new;
end $$;
-- Existing matches keep scores, players, lifetime and drafts. Give the current
-- player an explicit start on the next visit, rather than silently timing them out.
update public.kroziq_matches set deadline=null where status='playing';
create index if not exists matches_session_due on public.kroziq_matches(session_deadline) where status='playing';
create or replace function public.kroziq_start_turn(match_id uuid,expected_turn int) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if m.status<>'playing' or expected_turn is null or m.turn_no<>expected_turn then raise exception 'STALE_TURN'; end if;
 if m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if m.session_deadline<=clock_timestamp() then raise exception 'SESSION_EXPIRED'; end if;
 if m.deadline is null then
   update public.kroziq_matches set deadline=least(clock_timestamp()+interval '60 seconds',m.session_deadline) where id=m.id returning * into m;
 elsif m.deadline<=clock_timestamp() then raise exception 'TURN_EXPIRED';
 end if;
 return jsonb_build_object('turn_no',m.turn_no,'deadline',m.deadline,'server_time',clock_timestamp());
end $$;
revoke execute on function public.kroziq_start_turn(uuid,int) from public,anon;
grant execute on function public.kroziq_start_turn(uuid,int) to authenticated;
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
create or replace function kroziq_private.expire_one() returns boolean
language plpgsql set search_path='' as $$
declare m public.kroziq_matches;
begin
 select * into m from public.kroziq_matches where status='playing' and (deadline<=clock_timestamp() or session_deadline<=clock_timestamp()) order by least(deadline,session_deadline) limit 1 for update skip locked;
 if not found then return false; end if;
 perform kroziq_private.expire_locked(m); return true;
end $$;
create or replace function public.kroziq_save_draft(match_id uuid,expected_turn int,placements jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; hand jsonb; a jsonb; idx int; k text; used int[]:='{}'; seen text[]:='{}';
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if m.status<>'playing' or expected_turn is null or m.turn_no<>expected_turn then raise exception 'STALE_TURN'; end if;
 if m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if m.deadline is null then raise exception 'TURN_NOT_STARTED'; end if;
 if clock_timestamp()>=m.deadline or clock_timestamp()>=m.session_deadline then raise exception 'TURN_EXPIRED'; end if;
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
create or replace function public.kroziq_booster(match_id uuid,expected_turn int,request_id uuid,item text,target text default '',drafts jsonb default '[]') returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; acc kroziq_private.accounts;
 prior kroziq_private.booster_uses; hand jsonb; updated jsonb; d jsonb; idx int; k text; chosen int:=-1;
 kept_indices int[]:='{}'; kept_cells text[]:='{}'; kept jsonb:='[]'; drawn jsonb; result jsonb:='{}'; pos int:=0;
begin
 if u is null or request_id is null or expected_turn is null or item is null or item not in('hint','time','replace','super') then raise exception 'INVALID_BOOSTER'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select * into prior from kroziq_private.booster_uses b where b.user_id=u and b.request_id=kroziq_booster.request_id;
 if found then
   if prior.match_id<>m.id or prior.turn_no<>expected_turn or prior.item<>item then raise exception 'REQUEST_CONFLICT'; end if;
   return prior.result;
 end if;
 if m.status<>'playing' or m.turn_no<>expected_turn then raise exception 'STALE_TURN'; end if;
 if m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if m.deadline is null then raise exception 'TURN_NOT_STARTED'; end if;
 if clock_timestamp()>=m.deadline or clock_timestamp()>=m.session_deadline then raise exception 'TURN_EXPIRED'; end if;
 if exists(select 1 from kroziq_private.booster_uses b where b.match_id=m.id and b.turn_no=m.turn_no) then raise exception 'BOOSTER_ALREADY_USED'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select tiles into hand from kroziq_private.turns t where t.match_id=m.id and t.turn_no=m.turn_no;
 if hand is null then raise exception 'TURN_HAND_MISSING'; end if;
 if drafts is null or jsonb_typeof(drafts)<>'array' then raise exception 'INVALID_DRAFTS'; end if;
 if jsonb_array_length(drafts)>5 then raise exception 'INVALID_DRAFTS'; end if;
 for d in select value from jsonb_array_elements(drafts) loop
   if jsonb_typeof(d->'tile') is distinct from 'number' or coalesce(d->>'tile','') not in('0','1','2','3','4') or jsonb_typeof(d->'cell') is distinct from 'string' then raise exception 'INVALID_DRAFTS'; end if;
   idx:=(d->>'tile')::int; k:=d->>'cell';
   if idx>=jsonb_array_length(hand) or idx=any(kept_indices) or k=any(kept_cells) or not(p.solution?k) or m.board?k then raise exception 'INVALID_DRAFTS'; end if;
   kept_indices:=array_append(kept_indices,idx); kept_cells:=array_append(kept_cells,k);
   kept:=kept||jsonb_build_array(hand->idx);
 end loop;
 acc:=kroziq_private.refresh_account(u);
 if coalesce((acc.stock->>item)::int,0)<1 then raise exception 'NO_BOOSTER'; end if;
 if item='hint' then
   if target is null or not(p.solution?target) or m.board?target or target=any(kept_cells) then raise exception 'INVALID_TARGET'; end if;
   if exists(select 1 from kroziq_private.reveals r where r.match_id=m.id and r.user_id=u and r.cell=target) then raise exception 'ALREADY_REVEALED'; end if;
   insert into kroziq_private.reveals values(m.id,u,target,p.solution->>target);
   result:=jsonb_build_object('cell',target,'letter',p.solution->>target);
 elsif item='time' then
   update public.kroziq_matches set deadline=deadline+interval '15 seconds' where id=m.id returning deadline into m.deadline;
   result:=jsonb_build_object('deadline',m.deadline);
 elsif item='replace' then
   if cardinality(kept_indices)>=jsonb_array_length(hand) then raise exception 'NO_FREE_TILES'; end if;
   drawn:=kroziq_private.refill(p.solution,m.board,kept);
   updated:=hand; pos:=jsonb_array_length(kept);
   for idx in 0..jsonb_array_length(hand)-1 loop
     if not(idx=any(kept_indices)) then
       updated:=jsonb_set(updated,array[idx::text],drawn->pos); pos:=pos+1;
     end if;
   end loop;
   if updated=hand then raise exception 'NO_DIFFERENT_TILES'; end if;
   update kroziq_private.turns t set tiles=updated where t.match_id=m.id and t.turn_no=m.turn_no;
   result:=jsonb_build_object('tiles',updated);
 else
   select (x.ord-1)::int,s.key into chosen,k
   from jsonb_array_elements_text(hand) with ordinality x(letter,ord)
   join jsonb_each_text(p.solution) s on s.value=x.letter
   where not((x.ord-1)::int=any(kept_indices)) and not(m.board?s.key) and not(s.key=any(kept_cells))
   order by x.ord,s.key limit 1;
   if not found then raise exception 'NO_FREE_TILES'; end if;
   result:=jsonb_build_object('tile',chosen,'cell',k);
 end if;
 acc.stock:=jsonb_set(acc.stock,array[item],to_jsonb((acc.stock->>item)::int-1));
 update kroziq_private.accounts set stock=acc.stock where user_id=u;
 result:=result||jsonb_build_object('item',item,'turn_no',m.turn_no,'stock',acc.stock);
 insert into kroziq_private.booster_uses values(m.id,m.turn_no,u,request_id,item,result);
 return result;
end $$;
create or replace function public.kroziq_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb:='[]'; cells jsonb; hints jsonb; boosted bool; saved jsonb;
begin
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
 return to_jsonb(m)||jsonb_build_object('width',p.width,'height',p.height,'clues',p.clues,'cells',cells,'tiles',coalesce(t,'[]'),'server_time',clock_timestamp(),'manual_turn_start',true,'you',u,'hints',hints,'booster_used',boosted,'saved_drafts',coalesce(saved,'[]'::jsonb));
end $$;

-- Only direct, allowlisted public image URLs; never return other user metadata,
-- OAuth tokens, arbitrary hosts or Graph endpoints. Access via match result only.
create or replace function kroziq_private.match_avatar(uid uuid) returns text
language sql stable security definer set search_path='' as $$
 select coalesce((select v.url from auth.users u cross join lateral
 (values (to_jsonb(u)->'raw_user_meta_data'->>'picture',1),
         (to_jsonb(u)->'raw_user_meta_data'->>'avatar_url',2)) v(url,priority)
 where u.id=uid and length(v.url)<=2048
 and v.url !~ '[@#[:space:]]' and strpos(v.url,chr(92))=0
 and lower(v.url) not like '%access_token%' and lower(v.url) not like '%id_token%'
 and (v.url ~ '^https://lh[3-6]\.googleusercontent\.com/' or
      v.url ~ '^https://[a-zA-Z0-9.-]+\.(fbcdn\.net|fbsbx\.com)/')
 order by v.priority limit 1),'')
$$;
revoke execute on function kroziq_private.match_avatar(uuid) from public,anon,authenticated;
create or replace function kroziq_private.result_side(m public.kroziq_matches,uid uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('nickname',coalesce(a.nickname,'Гравець'),'avatar',coalesce(a.avatar,0),'photo',kroziq_private.match_avatar(uid),
 'score',case when m.p1=uid then m.score1 else m.score2 end,
 'rating',r.after_rating,'delta',r.delta,
 'letters',(select count(*) from jsonb_each(m.board) b where b.value->>'player'=uid::text),
 'words',case when m.detailed_stats then coalesce(t.words,0) end,
 'average',case when m.detailed_stats then coalesce(t.average,0) end,
 'full_percent',case when m.detailed_stats then coalesce(t.full_percent,0) end,
 'best',case when m.detailed_stats then coalesce(t.best,0) end)
 from (select uid as id) x left join kroziq_private.accounts a on a.user_id=x.id
 left join kroziq_private.rating_events r on r.user_id=x.id and r.match_id=m.id
 left join lateral(select sum(words) words,round(avg(letters),1) average,round(100*avg(full_hand::int)) full_percent,max(points) best from kroziq_private.turn_metrics t where t.match_id=m.id and t.player=x.id) t on true
$$;
commit;
