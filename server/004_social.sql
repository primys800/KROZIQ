-- Authenticated social graph and private game invitations.
begin;
create table kroziq_private.friendships (
 low_id uuid not null references auth.users(id) on delete cascade,
 high_id uuid not null references auth.users(id) on delete cascade,
 requester uuid not null references auth.users(id) on delete cascade,
 accepted boolean not null default false, created_at timestamptz not null default now(),
 primary key(low_id,high_id), check(low_id<high_id), check(requester in(low_id,high_id))
);
create table kroziq_private.invitations (
 id uuid primary key default gen_random_uuid(),
 sender uuid not null references auth.users(id) on delete cascade,
 recipient uuid not null references auth.users(id) on delete cascade,
 mode text not null check(mode in('quick','daily')),
 status text not null default 'pending' check(status in('pending','accepted','declined','cancelled')),
 match_id uuid references public.kroziq_matches(id), created_at timestamptz not null default now(),
 check(sender<>recipient)
);
create unique index kroziq_pending_invites on kroziq_private.invitations(sender,recipient,mode) where status='pending';
create index kroziq_invitations_recipient on kroziq_private.invitations(recipient,status);
create function public.kroziq_player_search(query text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if query is null or char_length(trim(query)) not between 2 and 24 then raise exception 'INVALID_SEARCH'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s)) from (
 select user_id,nickname,avatar,1+xp/200 as level from kroziq_private.accounts
 where user_id<>u and strpos(lower(nickname),lower(trim(query)))>0 order by nickname,user_id limit 30
 ) s),'[]'::jsonb);
end $$;
create function public.kroziq_friend_request(player_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); f kroziq_private.friendships;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if player_id is null or player_id=u or not exists(select 1 from kroziq_private.accounts where user_id=player_id) then raise exception 'INVALID_PLAYER'; end if;
 insert into kroziq_private.friendships(low_id,high_id,requester) values(least(u,player_id),greatest(u,player_id),u) on conflict do nothing;
 select * into f from kroziq_private.friendships where low_id=least(u,player_id) and high_id=greatest(u,player_id) for update;
 return jsonb_build_object('status',case when f.accepted then 'friend' when f.requester=u then 'sent' else 'incoming' end);
end $$;
create function public.kroziq_friend_reply(player_id uuid,accept boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); f kroziq_private.friendships;
begin
 if u is null or player_id is null or accept is null then raise exception 'INVALID_REQUEST'; end if;
 select * into f from kroziq_private.friendships where low_id=least(u,player_id) and high_id=greatest(u,player_id) for update;
 if not found or f.requester<>player_id then raise exception 'NO_INCOMING_REQUEST'; end if;
 if f.accepted then return jsonb_build_object('status','friend'); end if;
 if accept then update kroziq_private.friendships set accepted=true where low_id=f.low_id and high_id=f.high_id;
 else delete from kroziq_private.friendships where low_id=f.low_id and high_id=f.high_id; end if;
 return jsonb_build_object('status',case when accept then 'friend' else 'declined' end);
end $$;
create function public.kroziq_friend_remove(player_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or player_id is null then raise exception 'INVALID_REQUEST'; end if;
 delete from kroziq_private.friendships where low_id=least(u,player_id) and high_id=greatest(u,player_id);
 update kroziq_private.invitations set status='cancelled' where status='pending' and ((sender=u and recipient=player_id) or (sender=player_id and recipient=u));
 return jsonb_build_object('removed',true);
end $$;
create function public.kroziq_friends() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by s.nickname) from (
 select a.user_id,a.nickname,a.avatar,1+a.xp/200 as level,
 case when f.accepted then 'friend' when f.requester=u then 'sent' else 'incoming' end as status
 from kroziq_private.friendships f join kroziq_private.accounts a on a.user_id=case when f.low_id=u then f.high_id else f.low_id end
 where u in(f.low_id,f.high_id)
 ) s),'[]'::jsonb);
end $$;
create function public.kroziq_invite(player_id uuid,mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); i kroziq_private.invitations;
begin
 if u is null or player_id is null or mode is null or mode not in('quick','daily') then raise exception 'INVALID_INVITE'; end if;
 if not exists(select 1 from kroziq_private.friendships where low_id=least(u,player_id) and high_id=greatest(u,player_id) and accepted) then raise exception 'NOT_FRIENDS'; end if;
 perform kroziq_private.require_fields(u);
 insert into kroziq_private.invitations(sender,recipient,mode) values(u,player_id,mode) on conflict(sender,recipient,mode) where status='pending' do nothing;
 select * into i from kroziq_private.invitations x where x.sender=u and x.recipient=player_id and x.mode=kroziq_invite.mode and x.status='pending';
 return jsonb_build_object('id',i.id,'status',i.status);
end $$;
create function public.kroziq_invitations() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (
 select i.id,i.mode,i.status,i.match_id,i.created_at,(i.recipient=u) as incoming,a.nickname,a.avatar
 from kroziq_private.invitations i join kroziq_private.accounts a on a.user_id=case when i.sender=u then i.recipient else i.sender end
 where u in(i.sender,i.recipient) and i.status='pending'
 ) s),'[]'::jsonb);
end $$;
create function public.kroziq_invite_reply(invite_id uuid,accept boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); i kroziq_private.invitations; p kroziq_private.puzzles; m public.kroziq_matches; b jsonb;
begin
 if u is null or accept is null then raise exception 'INVALID_REQUEST'; end if;
 select * into i from kroziq_private.invitations where id=invite_id and recipient=u for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 if i.status='accepted' then
   select * into m from public.kroziq_matches where id=i.match_id;
   return jsonb_build_object('status','accepted','id',m.id,'code',m.code);
 end if;
 if i.status<>'pending' then raise exception 'INVITE_CLOSED'; end if;
 if not accept then update kroziq_private.invitations set status='declined' where id=i.id; return jsonb_build_object('status','declined'); end if;
 if not exists(select 1 from kroziq_private.friendships where low_id=least(u,i.sender) and high_id=greatest(u,i.sender) and accepted) then raise exception 'NOT_FRIENDS'; end if;
 perform kroziq_private.require_fields(least(u,i.sender)); perform kroziq_private.require_fields(greatest(u,i.sender));
 select * into p from kroziq_private.puzzles where id like 'uk14_%' order by random() limit 1;
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,bonus_cells,mode,status,turn_player,turn_no,deadline)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),i.sender,u,p.id,b,i.mode,'playing',i.sender,1,clock_timestamp()+kroziq_private.turn_duration(i.mode)) returning * into m;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 update kroziq_private.invitations set status='accepted',match_id=m.id where id=i.id;
 return jsonb_build_object('status','accepted','id',m.id,'code',m.code);
end $$;
create function public.kroziq_invite_cancel(invite_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 update kroziq_private.invitations set status='cancelled' where id=invite_id and sender=u and status='pending';
 if not found then raise exception 'INVITE_CLOSED'; end if;
 return jsonb_build_object('cancelled',true);
end $$;
revoke execute on function public.kroziq_player_search(text),public.kroziq_friend_request(uuid),public.kroziq_friend_reply(uuid,bool),public.kroziq_friend_remove(uuid),public.kroziq_friends(),public.kroziq_invite(uuid,text),public.kroziq_invitations(),public.kroziq_invite_reply(uuid,bool),public.kroziq_invite_cancel(uuid) from public,anon;
grant execute on function public.kroziq_player_search(text),public.kroziq_friend_request(uuid),public.kroziq_friend_reply(uuid,bool),public.kroziq_friend_remove(uuid),public.kroziq_friends(),public.kroziq_invite(uuid,text),public.kroziq_invitations(),public.kroziq_invite_reply(uuid,bool),public.kroziq_invite_cancel(uuid) to authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
commit;
