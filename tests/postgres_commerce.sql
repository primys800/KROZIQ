begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; r jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_commerce_catalog();
 if (r->>'play_enabled')::bool or (r->>'ads_enabled')::bool or jsonb_array_length(r->'products')<>4 then raise exception 'commerce flags'; end if;
 begin perform public.kroziq_ad_session('hint'); raise exception 'disabled ad'; exception when raise_exception then if sqlerrm<>'ADS_DISABLED' then raise; end if; end;
 begin perform kroziq_private.grant_verified_play(a,'kro_100',repeat('a',64)); raise exception 'client granted money'; exception when insufficient_privilege then null; end;
 begin perform kroziq_private.grant_verified_ad(a,gen_random_uuid(),'fake'); raise exception 'client granted booster'; exception when insufficient_privilege then null; end;
end $$;
reset role;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; r jsonb; sid uuid;
begin
 begin perform kroziq_private.grant_verified_play(a,'kro_100',repeat('a',64)); raise exception 'disabled play'; exception when raise_exception then if sqlerrm<>'PLAY_DISABLED' then raise; end if; end;
 -- Simulated trusted verifier only; no real Google or AdMob call.
 update kroziq_private.commerce_settings set play_enabled=true,ads_enabled=true;
 r:=kroziq_private.grant_verified_play(a,'kro_300',repeat('a',64));
 if r->>'credited'<>'300' or r->>'balance'<>'500' then raise exception 'credit'; end if;
 if not(kroziq_private.grant_verified_play(a,'kro_300',repeat('a',64))->>'already_granted')::bool then raise exception 'replay'; end if;
 begin perform kroziq_private.grant_verified_play(b,'kro_300',repeat('a',64)); raise exception 'cross account replay'; exception when raise_exception then if sqlerrm<>'RECEIPT_CONFLICT' then raise; end if; end;
 if (select coins from kroziq_private.accounts where user_id=a)<>500 then raise exception 'duplicate credit'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_ad_session('hint'); sid:=(r->>'session_id')::uuid;
 if public.kroziq_ad_session('hint')->>'session_id'<>sid::text then raise exception 'duplicate nonce'; end if;
 if (select stock->>'hint' from kroziq_private.accounts where user_id=a)<>'0' then raise exception 'session grants before verification'; end if;
 perform kroziq_private.grant_verified_ad(a,sid,'test-1');
 if not(kroziq_private.grant_verified_ad(a,sid,'test-1')->>'already_granted')::bool then raise exception 'ad replay'; end if;
 begin perform kroziq_private.grant_verified_ad(a,sid,'test-2'); raise exception 'nonce reused'; exception when raise_exception then if sqlerrm<>'INVALID_AD_SESSION' then raise; end if; end;
 for i in 2..5 loop
   r:=public.kroziq_ad_session('hint'); sid:=(r->>'session_id')::uuid;
   perform kroziq_private.grant_verified_ad(a,sid,'test-next-'||i);
 end loop;
 if (select stock->>'hint' from kroziq_private.accounts where user_id=a)<>'5' then raise exception 'ad stock'; end if;
 begin perform public.kroziq_ad_session('hint'); raise exception 'ad cap'; exception when raise_exception then if sqlerrm<>'AD_LIMIT' then raise; end if; end;
 update kroziq_private.commerce_settings set play_enabled=false,ads_enabled=false;
 raise notice 'PASS: disabled commerce, fixed catalog, trusted-only grants, receipt replay protection, ad nonces and daily cap';
end $$;
rollback;
