-- Rated rooms are joined only by server matchmaking; private code rooms are unchanged.
begin;
create function kroziq_private.join_room(room_code text, allow_random boolean) returns jsonb
language plpgsql set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; a kroziq_private.accounts; b kroziq_private.accounts;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where code=upper(trim(room_code)) for update;
 if not found then raise exception 'ROOM_NOT_FOUND'; end if;
 if u=m.p1 or u=m.p2 then return jsonb_build_object('id',m.id,'mode',m.mode); end if;
 if m.status<>'waiting' then raise exception 'ROOM_FULL'; end if;
 if m.random_room and allow_random is distinct from true then raise exception 'RANDOM_MATCH_ONLY'; end if;
 if u<m.p1 then
   perform kroziq_private.require_fields(u); perform kroziq_private.require_fields(m.p1);
 else
   perform kroziq_private.require_fields(m.p1); perform kroziq_private.require_fields(u);
 end if;
 if m.random_room then
   select * into a from kroziq_private.accounts where user_id=u;
   select * into b from kroziq_private.accounts where user_id=m.p1;
   if abs(a.rating-b.rating)>200 then raise exception 'RATING_RANGE'; end if;
 end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 update public.kroziq_matches set p2=u,status='playing',turn_player=m.p1,turn_no=1,deadline=clock_timestamp()+kroziq_private.turn_duration(m.mode) where id=m.id;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 return jsonb_build_object('id',m.id,'mode',m.mode);
end $$;
revoke execute on function kroziq_private.join_room(text,boolean) from public,anon,authenticated;
create or replace function public.kroziq_join(room_code text) returns jsonb
language sql security definer set search_path='' as $$
 select kroziq_private.join_room(room_code,false)
$$;
create or replace function public.kroziq_find_match(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; r jsonb; own_rating int;
begin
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
revoke execute on function public.kroziq_join(text),public.kroziq_find_match(text) from public,anon;
grant execute on function public.kroziq_join(text),public.kroziq_find_match(text) to authenticated;
commit;
