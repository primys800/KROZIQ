-- Approved 0.1.72 economy. Existing balances, historical rewards and purchase receipts remain unchanged.
-- Ads stay disabled by existing commerce flags and the unavailable SDK. Only +1 field (not unlimited) is eligible.
begin;
alter table kroziq_private.accounts alter column coins set default 50;

create or replace function public.kroziq_purchase(request_id uuid,item text,quantity int) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; prev kroziq_private.economy_requests; price int; res jsonb; bid text;
begin
 if request_id is null or item is null or quantity is null then raise exception 'INVALID_PURCHASE'; end if;
 a:=kroziq_private.refresh_account(u);
 select * into prev from kroziq_private.economy_requests r where r.user_id=u and r.request_id=kroziq_purchase.request_id;
 if found then
   if prev.item<>item or prev.quantity<>quantity then raise exception 'REQUEST_CONFLICT'; end if;
   return prev.result;
 end if;
 if item='field' and quantity=1 then price:=450;
 elsif item='unlimited_fields' and quantity=1 then price:=1800;
 elsif item='pack' and quantity in (1,3,5,10) then price:=case quantity when 1 then 1000 when 3 then 2850 when 5 then 4500 else 8500 end;
 elsif item in ('hint','time','replace','super') and quantity in (1,2,5) then
   price:=(case item when 'hint' then 180 when 'time' then 220 when 'replace' then 260 else 400 end)*quantity*(case when quantity=5 then 9 else 10 end)/10;
 else raise exception 'INVALID_PURCHASE'; end if;
 if a.coins<price then raise exception 'NOT_ENOUGH_KRO'; end if;
 a.coins:=a.coins-price;
 if item='field' then
   if a.fields<5 then a.fields:=a.fields+1; if a.fields=5 then a.next_field_at:=null; end if;
   else a.extra_fields:=a.extra_fields+1; end if;
 elsif item='unlimited_fields' then
   a.unlimited_until:=greatest(clock_timestamp(),coalesce(a.unlimited_until,clock_timestamp()))+interval '6 hours';
 elsif item='pack' then
   foreach bid in array array['hint','time','replace','super'] loop
     a.stock:=jsonb_set(a.stock,array[bid],to_jsonb((a.stock->>bid)::int+quantity));
   end loop;
 else a.stock:=jsonb_set(a.stock,array[item],to_jsonb((a.stock->>item)::int+quantity));
 end if;
 update kroziq_private.accounts set coins=a.coins,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,unlimited_until=a.unlimited_until,stock=a.stock where user_id=u;
 res:=to_jsonb(a)||jsonb_build_object('server_time',clock_timestamp(),'price',price);
 insert into kroziq_private.economy_requests values(u,request_id,item,quantity,res);
 return res;
end $$;

create or replace function kroziq_private.settle_match(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare uid uuid; a kroziq_private.accounts; own_score int; rival_score int; spent int; lost bool; won bool; tied bool; reward int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null then raise exception 'MATCH_NOT_FINISHED'; end if;
 for uid in select unnest(array[m.p1,m.p2]) order by 1 loop
   a:=kroziq_private.refresh_account(uid);
   if exists(select 1 from kroziq_private.match_rewards r where r.match_id=m.id and r.user_id=uid) then continue; end if;
   own_score:=case when uid=m.p1 then m.score1 else m.score2 end;
   rival_score:=case when uid=m.p1 then m.score2 else m.score1 end;
   lost:=case when m.forfeited_by is not null then uid=m.forfeited_by else own_score<rival_score end;
   won:=case when m.forfeited_by is not null then uid<>m.forfeited_by else own_score>rival_score end;
   tied:=not lost and not won;
   reward:=case when m.forfeited_by=uid then 0 else (greatest(own_score,0)::bigint*70/100)::int end;
   spent:=0;
   if lost and coalesce(a.unlimited_until<=n,true) then
     if a.fields>0 then
       if a.fields=5 or a.next_field_at is null then a.next_field_at:=n+interval '30 minutes'; end if;
       a.fields:=a.fields-1; spent:=1;
     elsif a.extra_fields>0 then a.extra_fields:=a.extra_fields-1; spent:=1;
     end if;
   end if;
   update kroziq_private.accounts set coins=coins+reward,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,
     games=games+1,wins=wins+won::int,draws=draws+tied::int,
     xp=xp+20+case when won then 30 else 0 end
   where user_id=uid;
   insert into kroziq_private.match_rewards values(m.id,uid,reward,spent);
 end loop;
 if m.random_room then perform kroziq_private.settle_rating(m); end if;
end $$;

alter table kroziq_private.ad_sessions drop constraint ad_sessions_item_check;
alter table kroziq_private.ad_sessions add constraint ad_sessions_item_check check(item in('hint','time','replace','super','field'));

create or replace function public.kroziq_ad_session(item text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; s kroziq_private.ad_sessions; count_today int;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if item is null or item not in('hint','time','replace','super','field') then raise exception 'INVALID_AD_ITEM'; end if;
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
 select count(*) into count_today from kroziq_private.ad_grants where user_id=uid and granted_at>=date_trunc('day',clock_timestamp(),'UTC');
 if count_today>=5 then raise exception 'AD_LIMIT'; end if;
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

revoke execute on function kroziq_private.settle_match(public.kroziq_matches),kroziq_private.grant_verified_ad(uuid,uuid,text) from public,anon,authenticated;
revoke execute on function public.kroziq_purchase(uuid,text,int),public.kroziq_ad_session(text) from public,anon;
grant execute on function public.kroziq_purchase(uuid,text,int),public.kroziq_ad_session(text) to authenticated;
commit;
