begin;
do $$
declare u uuid:=gen_random_uuid(); missing int;
begin
 select count(*) into missing from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname like 'kroziq_%' and has_function_privilege('authenticated',p.oid,'execute')
 and position('perform kroziq_private.require_live_user();' in p.prosrc)=0;
 if missing<>0 then raise exception 'unguarded client RPCs %',missing; end if;
 insert into auth.users(id) values(u);
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform public.kroziq_account();
 perform public.kroziq_leaderboard('all');
 perform public.kroziq_request_deletion(true);
 perform kroziq_private.process_account_deletion((public.kroziq_deletion_status()->>'request_id')::uuid);
 if exists(select 1 from auth.users where id=u) then raise exception 'fixture not removed'; end if;
 begin perform public.kroziq_leaderboard('all'); raise exception 'deleted token read'; exception when sqlstate 'PT401' then null; end;
 begin perform public.kroziq_player_search('test'); raise exception 'deleted token search'; exception when sqlstate 'PT401' then null; end;
 begin perform public.kroziq_account(); raise exception 'deleted token account'; exception when sqlstate 'PT401' then null; end;
 begin perform public.kroziq_create(); raise exception 'deleted token room'; exception when sqlstate 'PT401' then null; end;
 begin perform public.kroziq_join('FAKE'); raise exception 'deleted token join'; exception when sqlstate 'PT401' then null; end;
 raise notice 'PASS: every client RPC checks account existence; stale deleted-user claims rejected';
end $$;
rollback;
