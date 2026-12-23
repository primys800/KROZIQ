-- Accept authenticated, explicit deletion requests. No automatic destructive operation.
begin;
create table kroziq_private.account_deletion_requests (
 user_id uuid primary key references auth.users(id) on delete cascade,
 request_id uuid not null unique default gen_random_uuid(),
 requested_at timestamptz not null default clock_timestamp()
);
alter table kroziq_private.account_deletion_requests enable row level security;
revoke all on kroziq_private.account_deletion_requests from public,anon,authenticated;
create function public.kroziq_deletion_status() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); r kroziq_private.account_deletion_requests;
begin
 if u is null or not exists(select 1 from auth.users where id=u) then raise exception 'AUTH_REQUIRED'; end if;
 select * into r from kroziq_private.account_deletion_requests where user_id=u;
 if not found then return jsonb_build_object('status','none'); end if;
 return jsonb_build_object('status','pending','request_id',r.request_id,'requested_at',r.requested_at);
end $$;
create function public.kroziq_request_deletion(confirmed boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from auth.users where id=u) then raise exception 'AUTH_REQUIRED'; end if;
 if confirmed is distinct from true then raise exception 'CONFIRM_DELETION'; end if;
 insert into kroziq_private.account_deletion_requests(user_id) values(u) on conflict(user_id) do nothing;
 return public.kroziq_deletion_status();
end $$;
revoke execute on function public.kroziq_deletion_status(),public.kroziq_request_deletion(boolean) from public,anon;
grant execute on function public.kroziq_deletion_status(),public.kroziq_request_deletion(boolean) to authenticated;
commit;
