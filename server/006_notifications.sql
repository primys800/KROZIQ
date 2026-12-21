-- Durable, account-private notifications. No external delivery is implied.
begin;
create table kroziq_private.notifications (
 id bigint generated always as identity primary key,
 user_id uuid not null references auth.users(id) on delete cascade,
 kind text not null check(kind in('turn','invite','friend','result','fields')),
 event_key text not null, payload jsonb not null default '{}',
 created_at timestamptz not null default clock_timestamp(),
 read_at timestamptz,
 unique(user_id,event_key)
);
create index notifications_user_id on kroziq_private.notifications(user_id,id desc);
create index notifications_unread on kroziq_private.notifications(user_id,id) where read_at is null;
create function kroziq_private.notify(uid uuid,kind text,event_key text,payload jsonb) returns void
language sql set search_path='' as $$
 insert into kroziq_private.notifications(user_id,kind,event_key,payload) values(uid,kind,event_key,payload) on conflict do nothing
$$;
create function kroziq_private.match_notification() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.status='playing' and new.turn_player is not null then
   if tg_op='INSERT' then
     perform kroziq_private.notify(new.turn_player,'turn','turn:'||new.id||':'||new.turn_no,jsonb_build_object('match_id',new.id,'code',new.code,'turn_no',new.turn_no));
   elsif old.status is distinct from new.status or old.turn_no is distinct from new.turn_no then
     perform kroziq_private.notify(new.turn_player,'turn','turn:'||new.id||':'||new.turn_no,jsonb_build_object('match_id',new.id,'code',new.code,'turn_no',new.turn_no));
   end if;
 end if;
 return new;
end $$;
create trigger kroziq_match_notification after insert or update on public.kroziq_matches for each row execute function kroziq_private.match_notification();
create function kroziq_private.result_notification() returns trigger
language plpgsql set search_path='' as $$
declare m public.kroziq_matches; own_score int; rival_score int;
begin
 select * into m from public.kroziq_matches where id=new.match_id;
 own_score:=case when new.user_id=m.p1 then m.score1 else m.score2 end;
 rival_score:=case when new.user_id=m.p1 then m.score2 else m.score1 end;
 perform kroziq_private.notify(new.user_id,'result','result:'||new.match_id,jsonb_build_object('match_id',new.match_id,'code',m.code,'outcome',case when own_score>rival_score then 'win' when own_score<rival_score then 'loss' else 'draw' end,'score',own_score,'rival',rival_score,'coins',new.coins,'field_spent',new.field_spent));
 return new;
end $$;
create trigger kroziq_result_notification after insert on kroziq_private.match_rewards for each row execute function kroziq_private.result_notification();
create function kroziq_private.invite_notification() returns trigger
language plpgsql set search_path='' as $$
declare nickname text;
begin
 select a.nickname into nickname from kroziq_private.accounts a where a.user_id=new.sender;
 perform kroziq_private.notify(new.recipient,'invite','invite:'||new.id,jsonb_build_object('invite_id',new.id,'nickname',coalesce(nickname,'Гравець'),'mode',new.mode));
 return new;
end $$;
create trigger kroziq_invite_notification after insert on kroziq_private.invitations for each row execute function kroziq_private.invite_notification();
create function kroziq_private.friend_notification() returns trigger
language plpgsql set search_path='' as $$
declare recipient uuid; nickname text;
begin
 recipient:=case when new.requester=new.low_id then new.high_id else new.low_id end;
 select a.nickname into nickname from kroziq_private.accounts a where a.user_id=new.requester;
 perform kroziq_private.notify(recipient,'friend','friend:'||new.requester||':'||new.created_at::text,jsonb_build_object('nickname',coalesce(nickname,'Гравець')));
 return new;
end $$;
create trigger kroziq_friend_notification after insert on kroziq_private.friendships for each row execute function kroziq_private.friend_notification();
create or replace function kroziq_private.refresh_account(uid uuid) returns kroziq_private.accounts
language plpgsql set search_path='' as $$
declare a kroziq_private.accounts; n timestamptz:=clock_timestamp(); restored int; recovery_key text;
begin
 if uid is null then raise exception 'AUTH_REQUIRED'; end if;
 insert into kroziq_private.accounts(user_id) values(uid) on conflict do nothing;
 select * into a from kroziq_private.accounts where user_id=uid for update;
 if a.fields=5 then a.next_field_at:=null;
 elsif a.next_field_at is null then a.next_field_at:=n+interval '30 minutes';
 elsif n>=a.next_field_at then
   restored:=least(5-a.fields,1+floor(extract(epoch from n-a.next_field_at)/1800)::int);
   recovery_key:=a.next_field_at::text;
   a.fields:=a.fields+restored;
   a.next_field_at:=case when a.fields=5 then null else a.next_field_at+restored*interval '30 minutes' end;
 end if;
 update kroziq_private.accounts set fields=a.fields,next_field_at=a.next_field_at where user_id=uid;
 if coalesce(restored,0)>0 then
   perform kroziq_private.notify(uid,'fields','fields:'||recovery_key,jsonb_build_object('count',restored,'fields',a.fields));
 end if;
 return a;
end $$;

-- Recovery is calculated when an authenticated client checks its inbox/account.
-- No cron or push delivery is required for correctness of stored balances.
create function public.kroziq_notifications() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); n bigint; rows jsonb; latest bigint;
begin
 perform kroziq_private.refresh_account(u);
 select count(*) filter(where read_at is null),coalesce(max(id),0) into n,latest from kroziq_private.notifications where user_id=u;
 select coalesce(jsonb_agg(to_jsonb(s) order by s.id desc),'[]') into rows from (
   select id,kind,payload,created_at,read_at from kroziq_private.notifications where user_id=u order by (read_at is null) desc,id desc limit 100
 ) s;
 return jsonb_build_object('rows',rows,'unread',n,'latest',latest);
end $$;
create function public.kroziq_read_notifications(notification_id bigint default null,through_id bigint default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); changed int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if (notification_id is null)=(through_id is null) then raise exception 'INVALID_READ'; end if;
 update kroziq_private.notifications set read_at=clock_timestamp()
 where user_id=u and read_at is null and (id=notification_id or (through_id is not null and id<=through_id));
 get diagnostics changed=row_count;
 return jsonb_build_object('changed',changed);
end $$;
revoke execute on function public.kroziq_notifications(),public.kroziq_read_notifications(bigint,bigint) from public,anon;
grant execute on function public.kroziq_notifications(),public.kroziq_read_notifications(bigint,bigint) to authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
commit;
