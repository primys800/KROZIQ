begin;
do $$ begin if to_regprocedure('public.kroziq_start_turn(uuid,integer)') is null then raise exception 'RUN_PART_1_FIRST'; end if; end $$;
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
update public.kroziq_matches set deadline=null where status='playing';
create index if not exists matches_session_due on public.kroziq_matches(session_deadline) where status='playing';
commit;
