-- Additive migration: private device registry and leased push delivery queue.
begin;
create table kroziq_private.push_devices (
 id uuid primary key default gen_random_uuid(),
 installation_id uuid unique not null,
 proof_hash bytea not null,
 user_id uuid not null references auth.users(id) on delete cascade,
 token text unique not null,
 updated_at timestamptz not null default clock_timestamp()
);
create index push_devices_owner on kroziq_private.push_devices(user_id);
create table kroziq_private.push_queue (
 id bigint generated always as identity primary key,
 notification_id bigint not null references kroziq_private.notifications(id) on delete cascade,
 device_id uuid not null references kroziq_private.push_devices(id) on delete cascade,
 state text not null default 'pending' check(state in ('pending','leased','sent','discarded')),
 attempts int not null default 0,
 next_at timestamptz not null default clock_timestamp(),
 lease uuid,
 lease_until timestamptz,
 unique(notification_id,device_id)
);
create index push_queue_due on kroziq_private.push_queue(next_at,id) where state in ('pending','leased');
alter table kroziq_private.push_devices enable row level security;
alter table kroziq_private.push_queue enable row level security;
revoke all on kroziq_private.push_devices,kroziq_private.push_queue from public,anon,authenticated;
-- The app proves possession of an installation secret. A change of account invalidates its old queue.
create function public.kroziq_register_push(installation uuid,proof text,fcm_token text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); old_device kroziq_private.push_devices; h bytea;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if installation is null or proof is null or proof !~ '^[a-f0-9]{64}$' or fcm_token is null or length(fcm_token) not between 20 and 4096 or fcm_token !~ '^[A-Za-z0-9:_-]+$' then raise exception 'INVALID_DEVICE'; end if;
 h:=sha256(convert_to(proof,'UTF8'));
 perform pg_advisory_xact_lock(hashtextextended(installation::text,0));
 perform 1 from auth.users where id=u for update;
 select * into old_device from kroziq_private.push_devices where installation_id=installation for update;
 if found and old_device.proof_hash<>h then raise exception 'DEVICE_PROOF_INVALID'; end if;
 if old_device.id is not null and old_device.user_id=u then
   update kroziq_private.push_devices set token=fcm_token,updated_at=clock_timestamp() where id=old_device.id;
 else
   if (select count(*) from kroziq_private.push_devices where user_id=u)>=10 then raise exception 'DEVICE_LIMIT'; end if;
   if old_device.id is not null then delete from kroziq_private.push_devices where id=old_device.id; end if;
   insert into kroziq_private.push_devices(installation_id,proof_hash,user_id,token) values(installation,h,u,fcm_token);
 end if;
 return jsonb_build_object('ok',true,'binding',(select d.id from kroziq_private.push_devices d where d.installation_id=installation));
end $$;
create function public.kroziq_unregister_push(installation uuid,proof text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); n int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if installation is null or proof is null or proof !~ '^[a-f0-9]{64}$' then raise exception 'INVALID_DEVICE'; end if;
 perform pg_advisory_xact_lock(hashtextextended(installation::text,0));
 delete from kroziq_private.push_devices where installation_id=installation and user_id=u and proof_hash=sha256(convert_to(proof,'UTF8'));
 get diagnostics n=row_count;
 return jsonb_build_object('removed',n);
end $$;
create function kroziq_private.enqueue_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into kroziq_private.push_queue(notification_id,device_id)
 select new.id,d.id from kroziq_private.push_devices d where d.user_id=new.user_id
 and d.updated_at>clock_timestamp()-interval '60 days' on conflict do nothing;
 return new;
end $$;
create trigger kroziq_push_notification after insert on kroziq_private.notifications
for each row execute function kroziq_private.enqueue_push();
-- Dispatcher only: no player can read another player's token or lease messages.
create function public.kroziq_claim_push(batch_size int default 10) returns jsonb
language plpgsql security definer set search_path='' as $$
declare n timestamptz:=clock_timestamp(); result jsonb;
begin
 -- Keep queues bounded; an expired lease is eligible for a fresh attempt.
 delete from kroziq_private.push_devices where updated_at<n-interval '60 days';
 delete from kroziq_private.push_queue q using kroziq_private.notifications e where q.notification_id=e.id and e.created_at<n-interval '7 days';
 update kroziq_private.push_queue q set state='discarded',lease=null,lease_until=null
 from kroziq_private.notifications e where e.id=q.notification_id and q.state in ('pending','leased')
 and (q.state='pending' or q.lease_until<=n)
 and (e.read_at is not null or e.created_at<n-interval '24 hours' or q.attempts>=5);
 with due as (
  select q.id from kroziq_private.push_queue q join kroziq_private.notifications e on e.id=q.notification_id
  join kroziq_private.push_devices d on d.id=q.device_id and d.user_id=e.user_id
  where q.state in ('pending','leased') and q.next_at<=n and (q.state='pending' or q.lease_until<=n)
  and q.attempts<5 and e.read_at is null and e.created_at>=n-interval '24 hours'
  order by q.next_at,q.id limit least(25,greatest(1,coalesce(batch_size,10))) for update of q skip locked
 ), claimed as (
  update kroziq_private.push_queue q set state='leased',attempts=q.attempts+1,lease=gen_random_uuid(),lease_until=n+interval '2 minutes'
  from due where q.id=due.id returning q.*
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'lease',c.lease,'token',d.token,'binding',d.id,'kind',e.kind,'notification_id',e.id)),'[]'::jsonb)
 into result from claimed c join kroziq_private.push_devices d on d.id=c.device_id
 join kroziq_private.notifications e on e.id=c.notification_id;
 return result;
end $$;
create function public.kroziq_finish_push(job_id bigint,lease_id uuid,outcome text) returns boolean
language plpgsql security definer set search_path='' as $$
declare job kroziq_private.push_queue;
begin
 if outcome is null or outcome not in ('sent','retry','unregistered','discarded') then raise exception 'INVALID_OUTCOME'; end if;
 select * into job from kroziq_private.push_queue where id=job_id and lease=lease_id and state='leased' for update;
 if not found then return false; end if;
 -- Do not delete a token which may have rotated since the lease was issued.
 if outcome='unregistered' then outcome:='discarded'; end if;
 update kroziq_private.push_queue set state=case when outcome='sent' then 'sent' when outcome='retry' and job.attempts<5 then 'pending' else 'discarded' end,
 next_at=clock_timestamp()+make_interval(secs=>least(900,30*(2^job.attempts)::int)),lease=null,lease_until=null where id=job.id;
 return true;
end $$;
revoke execute on function kroziq_private.enqueue_push() from public,anon,authenticated;
revoke execute on function public.kroziq_register_push(uuid,text,text),public.kroziq_unregister_push(uuid,text) from public,anon;
grant execute on function public.kroziq_register_push(uuid,text,text),public.kroziq_unregister_push(uuid,text) to authenticated;
revoke execute on function public.kroziq_claim_push(int),public.kroziq_finish_push(bigint,uuid,text) from public,anon,authenticated;
grant execute on function public.kroziq_claim_push(int),public.kroziq_finish_push(bigint,uuid,text) to service_role;
commit;
 then raise exception 'INVALID_DEVICE'; end if;
 h:=sha256(convert_to(proof,'UTF8'));
 perform pg_advisory_xact_lock(hashtextextended(installation::text,0));
 perform 1 from auth.users where id=u for update;
 select * into old_device from kroziq_private.push_devices where installation_id=installation for update;
 if found and old_device.proof_hash<>h then raise exception 'DEVICE_PROOF_INVALID'; end if;
 if old_device.id is not null and old_device.user_id=u then
   update kroziq_private.push_devices set token=fcm_token,updated_at=clock_timestamp() where id=old_device.id;
 else
   if (select count(*) from kroziq_private.push_devices where user_id=u)>=10 then raise exception 'DEVICE_LIMIT'; end if;
   if old_device.id is not null then delete from kroziq_private.push_devices where id=old_device.id; end if;
   insert into kroziq_private.push_devices(installation_id,proof_hash,user_id,token) values(installation,h,u,fcm_token);
 end if;
 return jsonb_build_object('ok',true);
end $$;
create function public.kroziq_unregister_push(installation uuid,proof text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); n int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if installation is null or proof is null or proof !~ '^[a-f0-9]{64}$' then raise exception 'INVALID_DEVICE'; end if;
 perform pg_advisory_xact_lock(hashtextextended(installation::text,0));
 delete from kroziq_private.push_devices where installation_id=installation and user_id=u and proof_hash=sha256(convert_to(proof,'UTF8'));
 get diagnostics n=row_count;
 return jsonb_build_object('removed',n);
end $$;
create function kroziq_private.enqueue_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into kroziq_private.push_queue(notification_id,device_id)
 select new.id,d.id from kroziq_private.push_devices d where d.user_id=new.user_id
 and d.updated_at>clock_timestamp()-interval '60 days' on conflict do nothing;
 return new;
end $$;
create trigger kroziq_push_notification after insert on kroziq_private.notifications
for each row execute function kroziq_private.enqueue_push();
-- Dispatcher only: no player can read another player's token or lease messages.
create function public.kroziq_claim_push(batch_size int default 10) returns jsonb
language plpgsql security definer set search_path='' as $$
declare n timestamptz:=clock_timestamp(); result jsonb;
begin
 -- Keep queues bounded; an expired lease is eligible for a fresh attempt.
 delete from kroziq_private.push_devices where updated_at<n-interval '60 days';
 delete from kroziq_private.push_queue q using kroziq_private.notifications e where q.notification_id=e.id and e.created_at<n-interval '7 days';
 update kroziq_private.push_queue q set state='discarded',lease=null,lease_until=null
 from kroziq_private.notifications e where e.id=q.notification_id and q.state in ('pending','leased')
 and (q.state='pending' or q.lease_until<=n)
 and (e.read_at is not null or e.created_at<n-interval '24 hours' or q.attempts>=5);
 with due as (
  select q.id from kroziq_private.push_queue q join kroziq_private.notifications e on e.id=q.notification_id
  join kroziq_private.push_devices d on d.id=q.device_id and d.user_id=e.user_id
  where q.state in ('pending','leased') and q.next_at<=n and (q.state='pending' or q.lease_until<=n)
  and q.attempts<5 and e.read_at is null and e.created_at>=n-interval '24 hours'
  order by q.next_at,q.id limit least(25,greatest(1,coalesce(batch_size,10))) for update of q skip locked
 ), claimed as (
  update kroziq_private.push_queue q set state='leased',attempts=q.attempts+1,lease=gen_random_uuid(),lease_until=n+interval '2 minutes'
  from due where q.id=due.id returning q.*
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'lease',c.lease,'token',d.token,'kind',e.kind,'notification_id',e.id)),'[]'::jsonb)
 into result from claimed c join kroziq_private.push_devices d on d.id=c.device_id
 join kroziq_private.notifications e on e.id=c.notification_id;
 return result;
end $$;
create function public.kroziq_finish_push(job_id bigint,lease_id uuid,outcome text) returns boolean
language plpgsql security definer set search_path='' as $$
declare job kroziq_private.push_queue;
begin
 if outcome is null or outcome not in ('sent','retry','unregistered','discarded') then raise exception 'INVALID_OUTCOME'; end if;
 select * into job from kroziq_private.push_queue where id=job_id and lease=lease_id and state='leased' for update;
 if not found then return false; end if;
 -- Do not delete a token which may have rotated since the lease was issued.
 if outcome='unregistered' then outcome:='discarded'; end if;
 update kroziq_private.push_queue set state=case when outcome='sent' then 'sent' when outcome='retry' and job.attempts<5 then 'pending' else 'discarded' end,
 next_at=clock_timestamp()+make_interval(secs=>least(900,30*(2^job.attempts)::int)),lease=null,lease_until=null where id=job.id;
 return true;
end $$;
revoke execute on function kroziq_private.enqueue_push() from public,anon,authenticated;
revoke execute on function public.kroziq_register_push(uuid,text,text),public.kroziq_unregister_push(uuid,text) from public,anon;
grant execute on function public.kroziq_register_push(uuid,text,text),public.kroziq_unregister_push(uuid,text) to authenticated;
revoke execute on function public.kroziq_claim_push(int),public.kroziq_finish_push(bigint,uuid,text) from public,anon,authenticated;
grant execute on function public.kroziq_claim_push(int),public.kroziq_finish_push(bigint,uuid,text) to service_role;
commit;
