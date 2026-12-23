begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; room jsonb; private_room jsonb;
begin
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='kroziq_private' and p.proname='join_room' and (has_function_privilege('authenticated',p.oid,'execute') or has_function_privilege('anon',p.oid,'execute'))) then raise exception 'private join exposed'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_find_match('quick');
 if public.kroziq_join(room->>'code')->>'id'<>room->>'id' then raise exception 'owner cannot reopen'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 begin
   perform public.kroziq_join(room->>'code');
   raise exception 'targeted rated join succeeded';
 exception when raise_exception then
   if sqlerrm<>'RANDOM_MATCH_ONLY' then raise; end if;
 end;
 if public.kroziq_find_match('quick')->>'id'<>room->>'id' then raise exception 'matchmaking failed'; end if;
 if public.kroziq_join(room->>'code')->>'id'<>room->>'id' then raise exception 'participant cannot reopen'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 private_room:=public.kroziq_create_mode('quick');
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_join(private_room->>'code')->>'id'<>private_room->>'id' then raise exception 'private code join failed'; end if;
 raise notice 'PASS: rated room code bypass blocked, server pairing and private code join retained';
end $$;
rollback;
