begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); r jsonb; rid uuid; room jsonb; mid uuid; sid uuid; sid2 uuid; tx text:='fixture-'||gen_random_uuid()::text; other_before jsonb;
begin
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='kroziq_private' and p.proname='process_account_deletion' and (has_function_privilege('authenticated',p.oid,'execute') or has_function_privilege('anon',p.oid,'execute') or has_function_privilege('service_role',p.oid,'execute'))) then raise exception 'processor exposed'; end if;
 insert into auth.users(id) values(a),(b);
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_account();
 r:=public.kroziq_request_deletion(true); rid:=(r->>'request_id')::uuid;
 room:=public.kroziq_create_mode('quick'); mid:=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 begin
   perform kroziq_private.process_account_deletion(rid); raise exception 'active match deleted';
 exception when raise_exception then if sqlerrm<>'ACTIVE_MATCHES_REMAIN' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_surrender(mid);
 insert into kroziq_private.ad_sessions(user_id,item,completed_at) values(a,'hint',clock_timestamp()) returning id into sid;
 insert into kroziq_private.ad_grants(transaction_id,session_id,user_id,item) values(tx,sid,a,'hint');
 select to_jsonb(x) into other_before from kroziq_private.accounts x where user_id=b;
 r:=kroziq_private.process_account_deletion(rid);
 if r->>'status'<>'deleted' or exists(select 1 from auth.users where id=a) or exists(select 1 from kroziq_private.accounts where user_id=a) or exists(select 1 from public.kroziq_matches where id=mid) or exists(select 1 from kroziq_private.account_deletion_requests where request_id=rid) or exists(select 1 from kroziq_private.ad_grants where user_id=a) then raise exception 'incomplete deletion'; end if;
 if other_before is distinct from (select to_jsonb(x) from kroziq_private.accounts x where user_id=b) then raise exception 'other account changed'; end if;
 insert into kroziq_private.ad_sessions(user_id,item,completed_at) values(b,'hint',clock_timestamp()) returning id into sid2;
 begin
   insert into kroziq_private.ad_grants(transaction_id,session_id,user_id,item) values(tx,sid2,b,'hint');
   raise exception 'deleted receipt replayed';
 exception when raise_exception then if sqlerrm<>'AD_RECEIPT_RETIRED' then raise; end if; end;
 if not exists(select 1 from kroziq_private.retired_ad_receipts where digest=sha256(convert_to(tx,'UTF8'))) then raise exception 'receipt digest missing'; end if;
 raise notice 'PASS: admin-only deletion, active-match guard, profile cleanup, opponent account unchanged, receipt replay blocked';
end $$;
rollback;
