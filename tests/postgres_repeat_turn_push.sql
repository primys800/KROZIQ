begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001';
 inst uuid:='00000000-0000-4000-8000-000000000016';
 nid bigint; r jsonb; job bigint; old_lease uuid;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_register_push(inst,repeat('a',64),repeat('turn_token_',8));
 perform kroziq_private.notify(a,'turn','repeat-turn-1','{}');
 select id into nid from kroziq_private.notifications where user_id=a and event_key='repeat-turn-1';
 r:=public.kroziq_claim_push(10);
 if jsonb_array_length(r)<>1 then raise exception 'first turn not queued'; end if;
 job:=(r->0->>'id')::bigint; old_lease:=(r->0->>'lease')::uuid;
 if not public.kroziq_finish_push(job,old_lease,'sent') then raise exception 'first send failed'; end if;
 update kroziq_private.notifications set event_key='repeat-turn-2',created_at=clock_timestamp() where id=nid;
 r:=public.kroziq_claim_push(10);
 if jsonb_array_length(r)<>1 or (r->0->>'notification_id')::bigint<>nid then raise exception 'new unread turn not queued'; end if;
 if public.kroziq_finish_push(job,old_lease,'sent') then raise exception 'old lease accepted'; end if;
 if not public.kroziq_finish_push(job,(r->0->>'lease')::uuid,'sent') then raise exception 'second send failed'; end if;
 update kroziq_private.notifications set event_key='repeat-turn-2' where id=nid;
 if public.kroziq_claim_push(10)<>'[]'::jsonb then raise exception 'duplicate turn queued'; end if;
 perform public.kroziq_read_notifications(nid,null);
 if public.kroziq_claim_push(10)<>'[]'::jsonb then raise exception 'read notice queued'; end if;
 raise notice 'PASS: refreshed unread turn requeues push; old leases invalidated; no duplicates on unchanged event or read';
end $$;
rollback;
