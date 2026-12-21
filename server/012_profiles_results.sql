-- Online profile statistics, match summary and consent-based rematches.
begin;
create table if not exists kroziq_private.turn_metrics(
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 turn_no int not null, player uuid not null, letters int not null, words int not null,
 points int not null, full_hand bool not null, primary key(match_id,turn_no)
);
alter table public.kroziq_matches add column if not exists detailed_stats boolean not null default false;
alter table public.kroziq_matches alter column detailed_stats set default true;
alter table kroziq_private.invitations add column if not exists rematch_of uuid references public.kroziq_matches(id);
create unique index if not exists kroziq_rematch_once on kroziq_private.invitations(rematch_of,sender) where rematch_of is not null;
revoke all on kroziq_private.turn_metrics from public,anon,authenticated;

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
 if m.status<>'playing' or m.deadline is null or m.deadline>clock_timestamp() then raise exception 'NOT_EXPIRED'; end if;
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

create or replace function public.kroziq_player_profile(player_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; history jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into a from kroziq_private.accounts where user_id=player_id;
 if not found then raise exception 'INVALID_PLAYER'; end if;
 select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at desc),'[]'::jsonb) into history from (
 select m.created_at,coalesce(o.nickname,'Гравець') as opponent,
 case when m.p1=player_id then m.score1 else m.score2 end as own_score,
 case when m.p1=player_id then m.score2 else m.score1 end as rival_score,
 case when m.forfeited_by=player_id then 'loss' when m.forfeited_by is not null then 'win'
 when m.score1=m.score2 then 'draw' when (m.p1=player_id and m.score1>m.score2) or (m.p2=player_id and m.score2>m.score1) then 'win' else 'loss' end as outcome,
 m.random_room as rated
 from public.kroziq_matches m left join kroziq_private.accounts o on o.user_id=case when m.p1=player_id then m.p2 else m.p1 end
 where player_id in(m.p1,m.p2) and m.status='finished' order by m.created_at desc limit 10
 ) s;
 return jsonb_build_object('nickname',a.nickname,'avatar',a.avatar,'rating',a.rating,'league',kroziq_private.league(a.rating),'level',1+a.xp/200,
 'games',a.games,'wins',a.wins,'draws',a.draws,'losses',greatest(0,a.games-a.wins-a.draws),'rated_games',a.rated_games,'history',history);
end $$;

create or replace function kroziq_private.result_side(m public.kroziq_matches,uid uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('nickname',coalesce(a.nickname,'Гравець'),'avatar',coalesce(a.avatar,0),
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

create or replace function public.kroziq_match_result(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; rival uuid; outcome text;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) and status='finished';
 if not found then raise exception 'ACCESS_DENIED'; end if;
 rival:=case when m.p1=u then m.p2 else m.p1 end;
 outcome:=case when m.forfeited_by=u then 'loss' when m.forfeited_by is not null then 'win' when m.score1=m.score2 then 'draw'
 when (m.p1=u and m.score1>m.score2) or (m.p2=u and m.score2>m.score1) then 'win' else 'loss' end;
 return jsonb_build_object('own',kroziq_private.result_side(m,u),'rival',kroziq_private.result_side(m,rival),'outcome',outcome,'rated',m.random_room,'reason',m.finish_reason,'detailed',m.detailed_stats);
end $$;

create or replace function public.kroziq_rematch(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; rival uuid; i kroziq_private.invitations;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in(p1,p2) and status='finished' for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 rival:=case when m.p1=u then m.p2 else m.p1 end;
 if rival is null then raise exception 'INVALID_PLAYER'; end if;
 select * into i from kroziq_private.invitations where rematch_of=m.id and sender=u;
 if found then return jsonb_build_object('status',i.status,'id',i.id); end if;
 perform kroziq_private.require_fields(u);
 insert into kroziq_private.invitations(sender,recipient,mode,rematch_of) values(u,rival,'quick',m.id) on conflict do nothing returning * into i;
 if not found then raise exception 'INVITE_ALREADY_PENDING'; end if;
 return jsonb_build_object('status',i.status,'id',i.id);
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
 select * into p from kroziq_private.puzzles where id like 'uk14_%' order by case when i.rematch_of is not null and id=(select puzzle_id from public.kroziq_matches where id=i.rematch_of) then 1 else 0 end,random() limit 1;
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,bonus_cells,mode,status,turn_player,turn_no,deadline)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),i.sender,u,p.id,b,i.mode,'playing',i.sender,1,clock_timestamp()+kroziq_private.turn_duration(i.mode)) returning * into m;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 update kroziq_private.invitations set status='accepted',match_id=m.id where id=i.id;
 return jsonb_build_object('status','accepted','id',m.id,'code',m.code);
end $$;
create or replace function public.kroziq_invitations() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (
 select i.id,i.mode,i.status,i.match_id,i.created_at,(i.rematch_of is not null) as rematch,(i.recipient=u) as incoming,a.nickname,a.avatar
 from kroziq_private.invitations i join kroziq_private.accounts a on a.user_id=case when i.sender=u then i.recipient else i.sender end
 where u in(i.sender,i.recipient) and i.status='pending'
 ) s),'[]'::jsonb);
end $$;
revoke execute on function public.kroziq_player_profile(uuid),public.kroziq_match_result(uuid),public.kroziq_rematch(uuid) from public,anon;
grant execute on function public.kroziq_player_profile(uuid),public.kroziq_match_result(uuid),public.kroziq_rematch(uuid) to authenticated;
revoke execute on function kroziq_private.result_side(public.kroziq_matches,uuid) from public,anon,authenticated;
commit;
