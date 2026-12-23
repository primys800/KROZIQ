-- Administrator-reviewed deletion, only for an existing confirmed request.
-- No automatic job, no client grant, no deletion of paid-receipt accounts.
begin;
create table kroziq_private.retired_ad_receipts (
 digest bytea primary key check(octet_length(digest)=32)
);
alter table kroziq_private.retired_ad_receipts enable row level security;
revoke all on kroziq_private.retired_ad_receipts from public,anon,authenticated;
create function kroziq_private.reject_retired_ad_receipt() returns trigger
language plpgsql set search_path='' as $$
begin
 if exists(select 1 from kroziq_private.retired_ad_receipts r where r.digest=sha256(convert_to(new.transaction_id,'UTF8'))) then
   raise exception 'AD_RECEIPT_RETIRED';
 end if;
 return new;
end $$;
revoke execute on function kroziq_private.reject_retired_ad_receipt() from public,anon,authenticated;
create trigger kroziq_retired_ad_guard before insert on kroziq_private.ad_grants for each row execute function kroziq_private.reject_retired_ad_receipt();

create function kroziq_private.process_account_deletion(p_request_id uuid) returns jsonb
language plpgsql set search_path='' set lock_timeout='2s' as $$
declare u uuid; mids uuid[]; iids uuid[]; n int;
begin
 if p_request_id is null then raise exception 'REQUEST_REQUIRED'; end if;
 -- Short maintenance transaction. Fail/retry instead of contending with live gameplay.
 lock table public.kroziq_matches,kroziq_private.accounts,kroziq_private.ad_sessions,kroziq_private.ad_grants,kroziq_private.play_grants,kroziq_private.invitations,kroziq_private.friendships,kroziq_private.notifications,kroziq_private.account_deletion_requests in share row exclusive mode nowait;
 select user_id into u from kroziq_private.account_deletion_requests where request_id=p_request_id for update;
 if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
 perform 1 from auth.users where id=u for update;
 if not found then raise exception 'USER_NOT_FOUND'; end if;
 if exists(select 1 from public.kroziq_matches where u in(p1,p2) and status='playing') then raise exception 'ACTIVE_MATCHES_REMAIN'; end if;
 if exists(select 1 from kroziq_private.play_grants where user_id=u) then raise exception 'PAID_RECEIPT_REVIEW_REQUIRED'; end if;
 if exists(select 1 from kroziq_private.ad_sessions where user_id=u and completed_at is null and cancelled_at is null and expires_at>clock_timestamp()) then raise exception 'PENDING_AD_REWARD'; end if;
 -- Never remove Storage metadata with SQL. Operator must use Storage API first.
 if to_regclass('storage.objects') is not null then
   execute 'select count(*) from storage.objects where owner_id=$1::text or owner=$1' into n using u;
   if n>0 then raise exception 'STORAGE_REVIEW_REQUIRED'; end if;
 end if;
 select coalesce(array_agg(id),'{}'::uuid[]) into mids from public.kroziq_matches where u in(p1,p2);
 select coalesce(array_agg(id),'{}'::uuid[]) into iids from kroziq_private.invitations where sender=u or recipient=u or match_id=any(mids) or rematch_of=any(mids);
 -- Remove counterpart notification payloads that contain the deleted player's identity.
 delete from kroziq_private.notifications where user_id=u or
   (kind in('turn','result') and payload->>'match_id' in(select x::text from unnest(mids) x)) or
   (kind='invite' and payload->>'invite_id' in(select x::text from unnest(iids) x)) or
   (kind='friend' and event_key like 'friend:'||u::text||':%');
 delete from kroziq_private.invitations where id=any(iids);
 delete from kroziq_private.rating_events where match_id=any(mids);
 delete from public.kroziq_matches where id=any(mids);
 get diagnostics n=row_count;
 -- Unlinked digests prevent reusing prior provider transaction IDs.
 insert into kroziq_private.retired_ad_receipts(digest)
 select sha256(convert_to(transaction_id,'UTF8')) from kroziq_private.ad_grants where user_id=u on conflict do nothing;
 delete from kroziq_private.ad_grants where user_id=u;
 delete from kroziq_private.ad_sessions where user_id=u;
 -- Existing cascades remove profile, friendships, claims, devices, sessions, identities and queue.
 delete from auth.users where id=u;
 if found then return jsonb_build_object('status','deleted','matches_removed',n); end if;
 raise exception 'DELETE_FAILED';
end $$;
revoke execute on function kroziq_private.process_account_deletion(uuid) from public,anon,authenticated,service_role;
commit;
