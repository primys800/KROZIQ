-- Apply after 004_social.sql. Lifetime Elo plus UTC calendar leaderboards.
begin;
alter table kroziq_private.accounts add column rating int not null default 1000 check(rating>=0);
alter table kroziq_private.accounts add column rated_games int not null default 0 check(rated_games>=0);
create table kroziq_private.rating_events (
 match_id uuid not null references public.kroziq_matches(id) on delete restrict,
 user_id uuid not null references auth.users(id) on delete cascade,
 before_rating int not null, delta int not null, after_rating int not null,
 outcome text not null check(outcome in('win','draw','loss')),
 settled_at timestamptz not null default clock_timestamp(),
 primary key(match_id,user_id),
 check(after_rating=before_rating+delta and after_rating>=0)
);
create index rating_events_user_time on kroziq_private.rating_events(user_id,settled_at);
create index rating_events_period on kroziq_private.rating_events(settled_at,user_id);
create index accounts_rank on kroziq_private.accounts(rating desc,user_id) where rated_games>0;
create function kroziq_private.league(r int) returns text
language sql immutable strict set search_path='' as $$
 select case when r>=1800 then 'diamond' when r>=1500 then 'platinum' when r>=1300 then 'gold' when r>=1100 then 'silver' else 'bronze' end
$$;
-- Called inside the transaction settling a finished match, with both accounts locked.
-- One rating event per player per match. Friend/private rooms never enter this ledger.
create function kroziq_private.settle_rating(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare a int; b int; expected numeric; actual numeric; d int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null or not m.random_room then return; end if;
 if exists(select 1 from kroziq_private.rating_events r where r.match_id=m.id) then return; end if;
 select rating into a from kroziq_private.accounts where user_id=m.p1;
 select rating into b from kroziq_private.accounts where user_id=m.p2;
 if a is null or b is null then raise exception 'MISSING_RATING_ACCOUNT'; end if;
 expected:=1/(1+power(10::numeric,greatest(-20::numeric,least(20::numeric,(b::numeric-a)/400))));
 actual:=case when m.score1>m.score2 then 1 when m.score1=m.score2 then 0.5 else 0 end;
 d:=greatest(-a,least(b,round(32*(actual-expected))::int));
 update kroziq_private.accounts set rating=rating+d,rated_games=rated_games+1 where user_id=m.p1;
 update kroziq_private.accounts set rating=rating-d,rated_games=rated_games+1 where user_id=m.p2;
 insert into kroziq_private.rating_events values
 (m.id,m.p1,a,d,a+d,case when actual=1 then 'win' when actual=0 then 'loss' else 'draw' end,n),
 (m.id,m.p2,b,-d,b-d,case when actual=0 then 'win' when actual=1 then 'loss' else 'draw' end,n);
end $$;
create or replace function kroziq_private.settle_match(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare uid uuid; a kroziq_private.accounts; own_score int; rival_score int; spent int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null then raise exception 'MATCH_NOT_FINISHED'; end if;
 for uid in select unnest(array[m.p1,m.p2]) order by 1 loop
   a:=kroziq_private.refresh_account(uid);
   if exists(select 1 from kroziq_private.match_rewards r where r.match_id=m.id and r.user_id=uid) then continue; end if;
   own_score:=case when uid=m.p1 then m.score1 else m.score2 end;
   rival_score:=case when uid=m.p1 then m.score2 else m.score1 end;
   spent:=0;
   if own_score<rival_score and coalesce(a.unlimited_until<=n,true) then
     if a.fields>0 then
       if a.fields=5 or a.next_field_at is null then a.next_field_at:=n+interval '30 minutes'; end if;
       a.fields:=a.fields-1; spent:=1;
     elsif a.extra_fields>0 then a.extra_fields:=a.extra_fields-1; spent:=1;
     end if;
   end if;
   update kroziq_private.accounts set coins=coins+own_score,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,
     games=games+1,wins=wins+(own_score>rival_score)::int,draws=draws+(own_score=rival_score)::int,
     xp=xp+20+case when own_score>rival_score then 30 else 0 end
   where user_id=uid;
   insert into kroziq_private.match_rewards values(m.id,uid,own_score,spent);
 end loop;
 if m.random_room then perform kroziq_private.settle_rating(m); end if;
end $$;

create or replace function public.kroziq_account() returns jsonb
language plpgsql security definer set search_path='' as $$
declare a kroziq_private.accounts;
begin
 a:=kroziq_private.refresh_account(auth.uid());
 return to_jsonb(a)||jsonb_build_object('server_time',clock_timestamp(),'level',1+a.xp/200,'league',kroziq_private.league(a.rating));
end $$;
-- All-time/friends ranks use current Elo. Calendar week/month rank net Elo gained.
-- Only users who played a rated match in the relevant period appear in that table.
create function public.kroziq_leaderboard(period text default 'all') returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); cutoff timestamptz; out jsonb; own jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if period is null or period not in('all','week','month','friends') then raise exception 'INVALID_PERIOD'; end if;
 cutoff:=case period when 'week' then date_trunc('week',clock_timestamp(),'UTC') when 'month' then date_trunc('month',clock_timestamp(),'UTC') else null end;
 with totals as (
   select r.user_id,sum(r.delta) as change,count(*) as played from kroziq_private.rating_events r
   where cutoff is not null and r.settled_at>=cutoff group by r.user_id
 ), eligible as (
   select a.user_id,a.nickname,a.avatar,a.rating,a.rated_games,kroziq_private.league(a.rating) as league,
   case when cutoff is null then a.rating::bigint else t.change end as points,
   case when cutoff is null then a.rated_games::bigint else t.played end as games
   from kroziq_private.accounts a left join totals t on t.user_id=a.user_id
   where a.rated_games>0 and (cutoff is null or t.played>0)
   and (period<>'friends' or a.user_id=u or exists(select 1 from kroziq_private.friendships f where f.low_id=least(u,a.user_id) and f.high_id=greatest(u,a.user_id) and f.accepted))
 ), ranked as (
   select e.*,row_number() over(order by e.points desc,e.rating desc,e.user_id) as position from eligible e
 )
 select coalesce((select jsonb_agg(to_jsonb(r) order by r.position) from ranked r where r.position<=100),'[]'::jsonb),
 (select to_jsonb(r) from ranked r where r.user_id=u) into out,own;
 return jsonb_build_object('period',period,'rows',out,'you',own,'server_time',clock_timestamp(),'period_start',cutoff);
end $$;
create or replace function public.kroziq_find_match(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; r jsonb; own_rating int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if mode is null or mode not in('quick','daily') then raise exception 'INVALID_MODE'; end if;
 perform pg_advisory_xact_lock(74128,case when mode='daily' then 2 else 1 end);
 select * into m from public.kroziq_matches x where x.p1=u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting' order by x.created_at limit 1;
 if found then return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','waiting'); end if;
 -- Do not acquire the account lock before the selected match row.
 select coalesce((select rating from kroziq_private.accounts where user_id=u),1000) into own_rating;
 select x.* into m from public.kroziq_matches x join kroziq_private.accounts a on a.user_id=x.p1
 where x.p1<>u and x.random_room and x.mode=kroziq_find_match.mode and x.status='waiting'
 and (a.fields+a.extra_fields>0 or a.unlimited_until>clock_timestamp() or a.next_field_at<=clock_timestamp())
 and abs(a.rating-own_rating)<=200
 order by abs(a.rating-own_rating),x.created_at limit 1 for update of x skip locked;
 if found then
   perform public.kroziq_join(m.code);
   return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode,'status','playing');
 end if;
 r:=public.kroziq_create_mode(mode);
 update public.kroziq_matches set random_room=true where id=(r->>'id')::uuid;
 return r||jsonb_build_object('status','waiting');
end $$;

-- Private room code must not be used to bypass a rated match's Elo filter.
create or replace function public.kroziq_join(room_code text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; a kroziq_private.accounts; b kroziq_private.accounts;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where code=upper(trim(room_code)) for update;
 if not found then raise exception 'ROOM_NOT_FOUND'; end if;
 if u=m.p1 or u=m.p2 then return jsonb_build_object('id',m.id,'mode',m.mode); end if;
 if m.status<>'waiting' then raise exception 'ROOM_FULL'; end if;
 if u<m.p1 then
   perform kroziq_private.require_fields(u); perform kroziq_private.require_fields(m.p1);
 else
   perform kroziq_private.require_fields(m.p1); perform kroziq_private.require_fields(u);
 end if;
 if m.random_room then
   select * into a from kroziq_private.accounts where user_id=u;
   select * into b from kroziq_private.accounts where user_id=m.p1;
   if abs(a.rating-b.rating)>200 then raise exception 'RATING_RANGE'; end if;
 end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 update public.kroziq_matches set p2=u,status='playing',turn_player=m.p1,turn_no=1,deadline=clock_timestamp()+kroziq_private.turn_duration(m.mode) where id=m.id;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 return jsonb_build_object('id',m.id,'mode',m.mode);
end $$;
revoke execute on function public.kroziq_leaderboard(text) from public,anon;
grant execute on function public.kroziq_leaderboard(text) to authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
commit;
