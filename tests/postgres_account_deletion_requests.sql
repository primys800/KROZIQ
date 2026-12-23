begin;
do $$
begin
 if has_table_privilege('authenticated','kroziq_private.account_deletion_requests','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('anon','kroziq_private.account_deletion_requests','SELECT,INSERT,UPDATE,DELETE') then raise exception 'private deletion requests exposed'; end if;
 if has_function_privilege('anon','public.kroziq_request_deletion(boolean)','EXECUTE') or has_function_privilege('anon','public.kroziq_deletion_status()','EXECUTE') then raise exception 'anonymous deletion request'; end if;
end $$;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; r jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 if public.kroziq_deletion_status()->>'status'<>'none' then raise exception 'unexpected pending request'; end if;
 begin
   perform public.kroziq_request_deletion(false); raise exception 'unconfirmed request accepted';
 exception when raise_exception then if sqlerrm<>'CONFIRM_DELETION' then raise; end if; end;
 r:=public.kroziq_request_deletion(true);
 if r->>'status'<>'pending' or r->>'request_id' is null then raise exception 'request not saved'; end if;
 if public.kroziq_request_deletion(true)<>r or public.kroziq_deletion_status()<>r then raise exception 'duplicate request or inconsistent status'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_deletion_status()->>'status'<>'none' then raise exception 'other request visible'; end if;
 perform set_config('request.jwt.claim.sub','',true);
 begin
   perform public.kroziq_request_deletion(true); raise exception 'unauthenticated request accepted';
 exception when raise_exception or sqlstate 'PT401' then if sqlerrm<>'AUTH_REQUIRED' then raise; end if; end;
end $$;
reset role;
do $$
begin
 if (select count(*) from kroziq_private.account_deletion_requests)<>1 or (select count(*) from auth.users)<>3 then raise exception 'incorrect request count or deleted auth user'; end if;
 raise notice 'PASS: explicit deletion requests, owner isolation, idempotency and no premature deletion';
end $$;
rollback;
