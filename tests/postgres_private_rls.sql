begin;
do $$
begin
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='kroziq_private' and c.relkind in('r','p') and (not c.relrowsecurity or has_table_privilege('authenticated',c.oid,'select,insert,update,delete') or has_table_privilege('anon',c.oid,'select,insert,update,delete'))) then raise exception 'private table access'; end if;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='kroziq_private' and (has_function_privilege('authenticated',p.oid,'execute') or has_function_privilege('anon',p.oid,'execute'))) then raise exception 'private executable'; end if;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'kroziq_%' and has_function_privilege('anon',p.oid,'execute')) then raise exception 'anon game RPC'; end if;
 if has_table_privilege('authenticated','public.kroziq_matches','insert,update,delete') then raise exception 'direct match writes'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
do $$
declare a jsonb;
begin
 a:=public.kroziq_account();
 if a->>'user_id'<>'00000000-0000-4000-8000-000000000001' then raise exception 'owner RPC broken'; end if;
 perform public.kroziq_rewards();
 if exists(select 1 from public.kroziq_matches where auth.uid() not in(p1,p2)) then raise exception 'foreign matches'; end if;
 raise notice 'PASS: private RLS, RPC-only economy and owner account';
end $$;
rollback;
