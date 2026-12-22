-- 019: isolated test; any simulated ad enablement is rolled back.
begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000019'; b uuid:='00000000-0000-4000-8000-000000000020'; r jsonb; m public.kroziq_matches; req uuid:=gen_random_uuid(); sid uuid;
begin
 insert into auth.users(id) values(a),(b);
 perform set_config('request.jwt.claim.sub',a::text,true);
 if (public.kroziq_account()->>'coins')::int<>50 then raise exception 'new wallet must start at 50'; end if;
 begin perform public.kroziq_purchase(gen_random_uuid(),'hint',1); raise exception 'unexpected purchase'; exception when raise_exception then if sqlerrm<>'NOT_ENOUGH_KRO' then raise; end if; end;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,score1,score2,finish_reason)
 values('ECON19',a,b,'demo_uk_01','finished',98,81,'completed') returning * into m;
 perform kroziq_private.settle_match(m); perform kroziq_private.settle_match(m);
 if (select coins from kroziq_private.accounts where user_id=a)<>118 or (select coins from kroziq_private.accounts where user_id=b)<>106 then raise exception '70 percent floor and idempotence'; end if;
 if (select coins from kroziq_private.match_rewards where match_id=m.id and user_id=a)<>68 then raise exception 'reward receipt'; end if;
 update kroziq_private.accounts set coins=30000 where user_id=a;
 r:=public.kroziq_purchase(req,'hint',5);
 if (r->>'price')::int<>810 or r<>public.kroziq_purchase(req,'hint',5) then raise exception 'hint pricing/idempotence'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'time',2)->>'price')::int<>440 then raise exception 'time price'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'replace',1)->>'price')::int<>260 then raise exception 'replace price'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'super',1)->>'price')::int<>400 then raise exception 'super price'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'field',1)->>'price')::int<>450 then raise exception 'field price'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'unlimited_fields',1)->>'price')::int<>1800 then raise exception 'unlimited price'; end if;
 if (public.kroziq_purchase(gen_random_uuid(),'pack',1)->>'price')::int<>1000 or (public.kroziq_purchase(gen_random_uuid(),'pack',3)->>'price')::int<>2850 or (public.kroziq_purchase(gen_random_uuid(),'pack',5)->>'price')::int<>4500 or (public.kroziq_purchase(gen_random_uuid(),'pack',10)->>'price')::int<>8500 then raise exception 'pack pricing'; end if;
 begin perform public.kroziq_ad_session('field'); raise exception 'unexpected ad session'; exception when raise_exception then if sqlerrm<>'ADS_DISABLED' then raise; end if; end;
 update kroziq_private.commerce_settings set ads_enabled=true where singleton;
 update kroziq_private.accounts set fields=4,next_field_at=clock_timestamp()+interval '30 minutes' where user_id=a;
 r:=public.kroziq_ad_session('field'); sid:=(r->>'session_id')::uuid;
 perform kroziq_private.grant_verified_ad(a,sid,'econ19-field-refill');
 perform kroziq_private.grant_verified_ad(a,sid,'econ19-field-refill');
 if (select fields from kroziq_private.accounts where user_id=a)<>5 or (select next_field_at from kroziq_private.accounts where user_id=a) is not null then raise exception 'ad field refill'; end if;
 r:=public.kroziq_ad_session('field'); sid:=(r->>'session_id')::uuid;
 perform kroziq_private.grant_verified_ad(a,sid,'econ19-field-extra');
 if (select extra_fields from kroziq_private.accounts where user_id=a)<>2 then raise exception 'ad extra field'; end if;
 if has_function_privilege('authenticated','kroziq_private.grant_verified_ad(uuid,uuid,text)','execute') then raise exception 'untrusted ad grant'; end if;
 raise notice 'PASS: new economy, 70 percent rewards, prices, idempotence and future verified field ads';
end $$;
rollback;
