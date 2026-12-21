begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; inst uuid:='00000000-0000-4000-8000-000000000011'; proof text:=repeat('a',64);
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_register_push(inst,proof,repeat('token_a_',8));
 begin perform public.kroziq_claim_push(1); raise exception 'claim exposed'; exception when insufficient_privilege then null; end;
 begin perform 1 from kroziq_private.push_devices; raise exception 'tokens exposed'; exception when insufficient_privilege then null; end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_unregister_push(inst,proof)->>'removed'<>'0' then raise exception 'foreign removal'; end if;
 begin
   perform public.kroziq_register_push(inst,repeat('b',64),repeat('token_b_',8));
   raise exception 'proof not checked';
 exception when raise_exception then if sqlerrm<>'DEVICE_PROOF_INVALID' then raise; end if; end;
end $$;
reset role;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; inst uuid:='00000000-0000-4000-8000-000000000011'; r jsonb; item jsonb; job bigint; lease uuid;
begin
 perform kroziq_private.notify(a,'turn','push-test-a','{}');
 perform kroziq_private.notify(a,'turn','push-test-a','{}');
 perform kroziq_private.notify(b,'friend','push-test-b','{}');
 r:=public.kroziq_claim_push(10);
 if jsonb_array_length(r)<>1 then raise exception 'queue isolation/deduplication'; end if;
 item:=r->0; job:=(item->>'id')::bigint; lease:=(item->>'lease')::uuid;
 if item->>'token'<>repeat('token_a_',8) or item->>'kind'<>'turn' then raise exception 'wrong recipient'; end if;
 if public.kroziq_claim_push(10)<>'[]' then raise exception 'duplicate lease'; end if;
 if public.kroziq_finish_push(job,gen_random_uuid(),'sent') then raise exception 'foreign lease'; end if;
 if not public.kroziq_finish_push(job,lease,'retry') then raise exception 'retry failed'; end if;
 if public.kroziq_claim_push(10)<>'[]' then raise exception 'retry delay'; end if;
 update kroziq_private.push_queue set next_at=clock_timestamp()-interval '1 second' where id=job;
 r:=public.kroziq_claim_push(10);
 if jsonb_array_length(r)<>1 then raise exception 'retry claim'; end if;
 if not public.kroziq_finish_push(job,(r->0->>'lease')::uuid,'sent') then raise exception 'finish failed'; end if;
 perform kroziq_private.notify(a,'friend','push-test-before-switch','{}');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_register_push(inst,repeat('a',64),repeat('token_a_',8));
 if public.kroziq_claim_push(10)<>'[]' then raise exception 'old account queue survived'; end if;
 perform kroziq_private.notify(b,'friend','push-test-after-switch','{}');
 r:=public.kroziq_claim_push(10);
 if jsonb_array_length(r)<>1 then raise exception 'new account not registered'; end if;
 perform public.kroziq_unregister_push(inst,repeat('a',64));
 if exists(select 1 from kroziq_private.push_queue) then raise exception 'logout cleanup'; end if;
 raise notice 'PASS: push ownership, proof, isolation, deduplication, leases, retry and logout';
end $$;
rollback;
