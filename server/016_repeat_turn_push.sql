-- Requeue a refreshed unread turn notice, without duplicating the inbox row.
begin;
create or replace function kroziq_private.enqueue_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.read_at is not null then return new; end if;
 if tg_op='UPDATE' then
   if old.event_key is not distinct from new.event_key then return new; end if;
 end if;
 insert into kroziq_private.push_queue(notification_id,device_id)
 select new.id,d.id from kroziq_private.push_devices d where d.user_id=new.user_id
 and d.updated_at>clock_timestamp()-interval '60 days'
 on conflict(notification_id,device_id) do update
 set state='pending',attempts=0,next_at=clock_timestamp(),lease=null,lease_until=null;
 return new;
end $$;
drop trigger if exists kroziq_push_notification on kroziq_private.notifications;
create trigger kroziq_push_notification after insert or update of event_key on kroziq_private.notifications
for each row execute function kroziq_private.enqueue_push();
revoke execute on function kroziq_private.enqueue_push() from public,anon,authenticated;
commit;
