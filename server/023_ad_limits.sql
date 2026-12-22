-- Voluntary ads: unlimited booster grants; provisional 2 extra fields per UTC day.
-- Live ads remain disabled until the verified callback and owner settings are ready.
begin;
create or replace function public.kroziq_commerce_catalog() returns jsonb
language plpgsql security definer set search_path='' as $$
declare flags kroziq_private.commerce_settings; products jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into flags from kroziq_private.commerce_settings where singleton;
 select jsonb_agg(to_jsonb(p) order by p.coins) into products from kroziq_private.coin_products p;
 return jsonb_build_object('products',products,'play_enabled',flags.play_enabled,'ads_enabled',flags.ads_enabled,'ad_daily_limit',null,'booster_ad_daily_limit',null,'field_ad_daily_limit',2);
end $$;

create or replace function public.kroziq_ad_session(item text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; s kroziq_private.ad_sessions; count_today int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if item is null or item not in('hint','time','replace','super','field') then raise exception 'INVALID_AD_ITEM'; end if;
 if not (select ads_enabled from kroziq_private.commerce_settings where singleton) then raise exception 'ADS_DISABLED'; end if;
 a:=kroziq_private.refresh_account(u);
 select count(*) into count_today from kroziq_private.ad_grants where user_id=u and ad_grants.item='field' and granted_at>=date_trunc('day',clock_timestamp(),'UTC');
 if item='field' and count_today>=2 then raise exception 'AD_FIELD_LIMIT'; end if;
 select * into s from kroziq_private.ad_sessions x where x.user_id=u and x.completed_at is null and x.expires_at>clock_timestamp() order by x.created_at desc limit 1;
 if found then
   if s.item<>item then raise exception 'AD_SESSION_PENDING'; end if;
 else
   insert into kroziq_private.ad_sessions(user_id,item) values(u,item) returning * into s;
 end if;
 return jsonb_build_object('session_id',s.id,'expires_at',s.expires_at,'item',s.item);
end $$;

create or replace function kroziq_private.grant_verified_ad(uid uuid,session_id uuid,transaction_id text) returns jsonb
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
 select count(*) into count_today from kroziq_private.ad_grants where user_id=uid and ad_grants.item='field' and granted_at>=date_trunc('day',clock_timestamp(),'UTC');
 if s.item='field' and count_today>=2 then raise exception 'AD_FIELD_LIMIT'; end if;
 insert into kroziq_private.ad_grants(transaction_id,session_id,user_id,item) values(grant_verified_ad.transaction_id,s.id,uid,s.item);
 update kroziq_private.ad_sessions set completed_at=clock_timestamp() where id=s.id;
 if s.item='field' then
   if a.fields<5 then
     a.fields:=a.fields+1;
     if a.fields=5 then a.next_field_at:=null; end if;
   else a.extra_fields:=a.extra_fields+1;
   end if;
   update kroziq_private.accounts set fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at where user_id=uid;
 else
   update kroziq_private.accounts set stock=jsonb_set(stock,array[s.item],to_jsonb(coalesce((stock->>s.item)::int,0)+1)) where user_id=uid;
 end if;
 return jsonb_build_object('item',s.item,'quantity',1,'already_granted',false);
end $$;

-- Only the trusted provider verifier may call this bridge. The session determines
-- both the owner and item; no player-supplied account, amount or item is accepted.
create function public.kroziq_accept_admob(session_id uuid,transaction_id text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare owner_id uuid;
begin
 select s.user_id into owner_id from kroziq_private.ad_sessions s where s.id=session_id;
 if not found then raise exception 'INVALID_AD_SESSION'; end if;
 return kroziq_private.grant_verified_ad(owner_id,session_id,transaction_id);
end $$;
revoke execute on function public.kroziq_accept_admob(uuid,text) from public,anon,authenticated;
grant execute on function public.kroziq_accept_admob(uuid,text) to service_role;
revoke execute on function kroziq_private.grant_verified_ad(uuid,uuid,text) from public,anon,authenticated;
commit;
