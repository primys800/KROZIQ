-- Disabled-by-default monetization foundation. Only a trusted verifier may grant.
begin;
create table kroziq_private.commerce_settings (
 singleton boolean primary key default true check(singleton),
 play_enabled boolean not null default false, ads_enabled boolean not null default false
);
insert into kroziq_private.commerce_settings default values;
create table kroziq_private.coin_products (
 sku text primary key, coins int not null check(coins>0), proposed_uah int not null check(proposed_uah>0)
);
insert into kroziq_private.coin_products values
 ('kro_100',100,39),('kro_300',300,99),('kro_650',650,199),('kro_1400',1400,399);
-- Store only a verifier-computed SHA-256 digest of the purchase token, not the token itself.
create table kroziq_private.play_grants (
 token_digest text primary key check(token_digest ~ '^[0-9a-f]{64}$'),
 user_id uuid not null references auth.users(id), sku text not null references kroziq_private.coin_products(sku),
 coins int not null, granted_at timestamptz not null default clock_timestamp()
);
create table kroziq_private.ad_sessions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id),
 item text not null check(item in('hint','time','replace','super')),
 created_at timestamptz not null default clock_timestamp(),
 expires_at timestamptz not null default clock_timestamp()+interval '10 minutes',
 completed_at timestamptz
);
create table kroziq_private.ad_grants (
 transaction_id text primary key, session_id uuid not null unique references kroziq_private.ad_sessions(id),
 user_id uuid not null references auth.users(id), item text not null,
 granted_at timestamptz not null default clock_timestamp()
);
create index ad_grants_user_time on kroziq_private.ad_grants(user_id,granted_at);
-- Public read-only catalog. Prices are proposed; actual checkout price must come from Play.
create function public.kroziq_commerce_catalog() returns jsonb
language plpgsql security definer set search_path='' as $$
declare flags kroziq_private.commerce_settings; products jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into flags from kroziq_private.commerce_settings where singleton;
 select jsonb_agg(to_jsonb(p) order by p.coins) into products from kroziq_private.coin_products p;
 return jsonb_build_object('products',products,'play_enabled',flags.play_enabled,'ads_enabled',flags.ads_enabled,'ad_daily_limit',5);
end $$;
-- A session is only a nonce; opening it does not grant any item.
create function public.kroziq_ad_session(item text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; s kroziq_private.ad_sessions; count_today int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if item is null or item not in('hint','time','replace','super') then raise exception 'INVALID_AD_ITEM'; end if;
 if not (select ads_enabled from kroziq_private.commerce_settings where singleton) then raise exception 'ADS_DISABLED'; end if;
 a:=kroziq_private.refresh_account(u);
 select count(*) into count_today from kroziq_private.ad_grants where user_id=u and granted_at>=date_trunc('day',clock_timestamp(),'UTC');
 if count_today>=5 then raise exception 'AD_LIMIT'; end if;
 select * into s from kroziq_private.ad_sessions x where x.user_id=u and x.completed_at is null and x.expires_at>clock_timestamp() order by x.created_at desc limit 1;
 if found then
   if s.item<>item then raise exception 'AD_SESSION_PENDING'; end if;
 else
   insert into kroziq_private.ad_sessions(user_id,item) values(u,item) returning * into s;
 end if;
 return jsonb_build_object('session_id',s.id,'expires_at',s.expires_at,'item',s.item);
end $$;
-- NOT exposed as public RPC. Invoke only after Google Play verification:
-- correct package, product, purchased state, quantity=1, account binding, no cancellation.
-- No client-provided coin amount. Global unique digest prevents cross-account replay.
create function kroziq_private.grant_verified_play(uid uuid,sku text,token_digest text) returns jsonb
language plpgsql set search_path='' as $$
declare p kroziq_private.coin_products; g kroziq_private.play_grants; a kroziq_private.accounts;
begin
 if uid is null or sku is null or token_digest is null or token_digest !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_RECEIPT'; end if;
 perform pg_advisory_xact_lock(hashtextextended('play:'||token_digest,0));
 select * into g from kroziq_private.play_grants x where x.token_digest=grant_verified_play.token_digest;
 if found then
   if g.user_id<>uid or g.sku<>sku then raise exception 'RECEIPT_CONFLICT'; end if;
   return jsonb_build_object('credited',g.coins,'already_granted',true);
 end if;
 if not (select play_enabled from kroziq_private.commerce_settings where singleton) then raise exception 'PLAY_DISABLED'; end if;
 select * into p from kroziq_private.coin_products x where x.sku=grant_verified_play.sku;
 if not found then raise exception 'UNKNOWN_PRODUCT'; end if;
 a:=kroziq_private.refresh_account(uid);
 insert into kroziq_private.play_grants(token_digest,user_id,sku,coins) values(grant_verified_play.token_digest,uid,p.sku,p.coins);
 update kroziq_private.accounts set coins=coins+p.coins where user_id=uid;
 return jsonb_build_object('credited',p.coins,'already_granted',false,'balance',a.coins+p.coins);
end $$;
-- NOT exposed as public RPC. Trusted SSV callback verifies signature, ad unit,
-- reward amount, transaction ID, account and nonce before invoking.
create function kroziq_private.grant_verified_ad(uid uuid,session_id uuid,transaction_id text) returns jsonb
language plpgsql set search_path='' as $$
declare s kroziq_private.ad_sessions; g kroziq_private.ad_grants; a kroziq_private.accounts; count_today int;
begin
 if uid is null or session_id is null or transaction_id is null or length(transaction_id) not between 1 and 256 then raise exception 'INVALID_AD_RECEIPT'; end if;
 perform pg_advisory_xact_lock(hashtextextended('ad:'||transaction_id,0));
 select * into g from kroziq_private.ad_grants x where x.transaction_id=grant_verified_ad.transaction_id;
 if found then
   if g.user_id<>uid or g.session_id<>session_id then raise exception 'AD_RECEIPT_CONFLICT'; end if;
   return jsonb_build_object('item',g.item,'quantity',1,'already_granted',true);
 end if;
 if not (select ads_enabled from kroziq_private.commerce_settings where singleton) then raise exception 'ADS_DISABLED'; end if;
 -- Both session issuance and reward use account -> session lock ordering.
 a:=kroziq_private.refresh_account(uid);
 select * into s from kroziq_private.ad_sessions x where x.id=grant_verified_ad.session_id and x.user_id=uid for update;
 if not found or s.completed_at is not null or s.expires_at<=clock_timestamp() then raise exception 'INVALID_AD_SESSION'; end if;
 select count(*) into count_today from kroziq_private.ad_grants where user_id=uid and granted_at>=date_trunc('day',clock_timestamp(),'UTC');
 if count_today>=5 then raise exception 'AD_LIMIT'; end if;
 insert into kroziq_private.ad_grants(transaction_id,session_id,user_id,item) values(grant_verified_ad.transaction_id,s.id,uid,s.item);
 update kroziq_private.ad_sessions set completed_at=clock_timestamp() where id=s.id;
 update kroziq_private.accounts set stock=jsonb_set(stock,array[s.item],to_jsonb(coalesce((stock->>s.item)::int,0)+1)) where user_id=uid;
 return jsonb_build_object('item',s.item,'quantity',1,'already_granted',false);
end $$;
revoke execute on function public.kroziq_commerce_catalog(),public.kroziq_ad_session(text) from public,anon;
grant execute on function public.kroziq_commerce_catalog(),public.kroziq_ad_session(text) to authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
commit;
