-- Provisional v2 catalog; legacy receipts keep their original SKU and amount.
-- Live purchases remain disabled. The verifier bridge is service-role only.
begin;
alter table kroziq_private.coin_products add column active boolean not null default true;
update kroziq_private.coin_products set active=false;
insert into kroziq_private.coin_products(sku,coins,proposed_uah,active) values
 ('kro_pack_300',300,39,true),('kro_pack_900',900,99,true),
 ('kro_pack_2000',2000,199,true),('kro_pack_4500',4500,399,true);
create or replace function public.kroziq_commerce_catalog() returns jsonb
language plpgsql security definer set search_path='' as $$
declare flags kroziq_private.commerce_settings; products jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into flags from kroziq_private.commerce_settings where singleton;
 select jsonb_agg(to_jsonb(p) order by p.coins) into products from kroziq_private.coin_products p where p.active;
 return jsonb_build_object('products',products,'play_enabled',flags.play_enabled,'ads_enabled',flags.ads_enabled,'ad_daily_limit',null,'booster_ad_daily_limit',null,'field_ad_daily_limit',2);
end $$;

create function public.kroziq_accept_play(uid uuid,sku text,token_digest text,already_consumed boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare g kroziq_private.play_grants; r jsonb;
begin
 if uid is null or sku is null or token_digest is null or token_digest !~ '^[0-9a-f]{64}$' or already_consumed is null then raise exception 'INVALID_RECEIPT'; end if;
 perform pg_advisory_xact_lock(hashtextextended('play:'||token_digest,0));
 select * into g from kroziq_private.play_grants x where x.token_digest=kroziq_accept_play.token_digest;
 if found then
   if g.user_id<>uid or g.sku<>sku then raise exception 'RECEIPT_CONFLICT'; end if;
   return jsonb_build_object('credited',g.coins,'already_granted',true);
 end if;
 if already_consumed then raise exception 'CONSUMED_WITHOUT_RECEIPT'; end if;
 if not exists(select 1 from kroziq_private.coin_products p where p.sku=kroziq_accept_play.sku and p.active) then raise exception 'UNKNOWN_PRODUCT'; end if;
 r:=kroziq_private.grant_verified_play(uid,sku,token_digest);
 return r;
end $$;
revoke execute on function public.kroziq_accept_play(uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function public.kroziq_accept_play(uuid,text,text,boolean) to service_role;
commit;
