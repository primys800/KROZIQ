-- Server-owned boosters and same-mode matchmaking. Apply after 002 and the puzzle seed.
begin;
alter table public.kroziq_matches add column random_room boolean not null default false;
create table kroziq_private.booster_uses (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 turn_no int not null, user_id uuid not null references auth.users(id),
 request_id uuid not null, item text not null, result jsonb not null,
 primary key(match_id,turn_no), unique(user_id,request_id)
);
create table kroziq_private.reveals (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 user_id uuid not null references auth.users(id), cell text not null, letter text not null,
 primary key(match_id,user_id,cell)
);
create or replace function public.kroziq_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb:='[]'; cells jsonb; hints jsonb; boosted bool;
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
 return to_jsonb(m)||jsonb_build_object('width',p.width,'height',p.height,'clues',p.clues,'cells',cells,'tiles',coalesce(t,'[]'),'server_time',clock_timestamp(),'you',u,'hints',hints,'booster_used',boosted);
end $$;
create function public.kroziq_booster(match_id uuid,expected_turn int,request_id uuid,item text,target text default '',drafts jsonb default '[]') returns jsonb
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
 if clock_timestamp()>=m.deadline then raise exception 'TURN_EXPIRED'; end if;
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
-- One waiting random room per user/mode. Serialize matching per mode, not per device.
create function public.kroziq_find_match(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; r jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if mode is null or mode not in('quick','daily') then raise exception 'INVALID_MODE'; end if;
 perform pg_advisory_xact_lock(74128,case when mode='daily' then 2 else 1 end);
 select * into m from public.kroziq_matches x where x.p1=u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting' order by x.created_at limit 1;
 if found then return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','waiting'); end if;
 select x.* into m from public.kroziq_matches x join kroziq_private.accounts a on a.user_id=x.p1
 where x.p1<>u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting'
 and (a.fields+a.extra_fields>0 or a.unlimited_until>clock_timestamp() or a.next_field_at<=clock_timestamp())
 order by x.created_at limit 1 for update of x skip locked;
 if found then
   perform public.kroziq_join(m.code);
   return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','playing');
 end if;
 r:=public.kroziq_create_mode(mode);
 update public.kroziq_matches set random_room=true where id=(r->>'id')::uuid;
 return r||jsonb_build_object('status','waiting');
end $$;
create function public.kroziq_cancel_search(match_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches;
begin
 select * into m from public.kroziq_matches where id=match_id and p1=u for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if not m.random_room or m.status<>'waiting' then raise exception 'SEARCH_ALREADY_MATCHED'; end if;
 delete from public.kroziq_matches where id=m.id;
 return jsonb_build_object('cancelled',true);
end $$;
revoke execute on function public.kroziq_booster(uuid,int,uuid,text,text,jsonb),public.kroziq_find_match(text),public.kroziq_cancel_search(uuid) from public,anon;
grant execute on function public.kroziq_booster(uuid,int,uuid,text,text,jsonb),public.kroziq_find_match(text),public.kroziq_cancel_search(uuid) to authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
commit;
