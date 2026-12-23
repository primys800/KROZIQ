-- Reject JWTs of deleted users at every authenticated game RPC.
begin;
create function kroziq_private.require_live_user() returns void
language plpgsql stable set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from auth.users where id=u) then
   raise sqlstate 'PT401' using message='AUTH_REQUIRED';
 end if;
end $$;
revoke execute on function kroziq_private.require_live_user() from public,anon,authenticated;
-- Existing client APIs are JSON-returning security-definer functions.
-- Preserve argument names/defaults, volatility, grants and function OIDs.
create or replace function public.kroziq_create() returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform kroziq_private.require_live_user();
 return public.kroziq_create_mode('quick');
end $$;
create or replace function public.kroziq_join(room_code text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform kroziq_private.require_live_user();
 return kroziq_private.join_room(room_code,false);
end $$;
do $$
declare f record; src text; changed int:=0;
begin
 for f in select p.oid,p.prosrc,p.proname,p.prosecdef,l.lanname
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_language l on l.oid=p.prolang
 where n.nspname='public' and p.proname like 'kroziq\_%' escape '\' and has_function_privilege('authenticated',p.oid,'execute')
 loop
   if not f.prosecdef or f.lanname<>'plpgsql' then raise exception 'UNEXPECTED_RPC %',f.proname; end if;
   if position('perform kroziq_private.require_live_user();' in f.prosrc)>0 then continue; end if;
   src:=regexp_replace(f.prosrc,'(^|\n)([ \t]*begin[ \t]*)(\n|$)',E'\\1\\2\\3 perform kroziq_private.require_live_user();\n','i');
   if src=f.prosrc then raise exception 'RPC_GUARD_NOT_INSERTED %',f.proname; end if;
   execute replace(pg_get_functiondef(f.oid),f.prosrc,src);
   changed:=changed+1;
 end loop;
 if changed<35 then raise exception 'RPC_GUARD_INCOMPLETE %',changed; end if;
end $$;
-- Membership already denies deleted users because the FK-backed matches are removed.
-- The guard is also applied to client reads, including leaderboard and search.
commit;
