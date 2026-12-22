-- Resolve an opaque notification ID and verify event and device ownership.
begin;
create function public.kroziq_open_push(notification_id bigint,device_binding uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); e kroziq_private.notifications; changed int:=0;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if notification_id is null or notification_id<=0 or device_binding is null then return jsonb_build_object('found',false); end if;
 if not exists(select 1 from kroziq_private.push_devices d where d.id=device_binding and d.user_id=u) then return jsonb_build_object('found',false); end if;
 select * into e from kroziq_private.notifications n where n.id=notification_id and n.user_id=u for update;
 if not found then return jsonb_build_object('found',false); end if;
 if e.read_at is null then
   update kroziq_private.notifications set read_at=clock_timestamp() where id=e.id and user_id=u;
   get diagnostics changed=row_count;
 end if;
 return jsonb_build_object('found',true,'id',e.id,'kind',e.kind,'payload',e.payload,'changed',changed);
end $$;
revoke execute on function public.kroziq_open_push(bigint,uuid) from public,anon;
grant execute on function public.kroziq_open_push(bigint,uuid) to authenticated;
commit;
