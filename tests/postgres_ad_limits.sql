begin;
do $$
declare u uuid:='00000000-0000-4000-8000-000000000023'; sid uuid; r jsonb; k int; before_hint int; old_fields int;
begin
 insert into auth.users(id) values(u);
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform kroziq_private.refresh_account(u);
 select (stock->>'hint')::int,extra_fields into before_hint,old_fields from kroziq_private.accounts where user_id=u;
 if (select ads_enabled from kroziq_private.commerce_settings where singleton) then raise exception 'ads unexpectedly enabled'; end if;
 update kroziq_private.commerce_settings set ads_enabled=true where singleton;
 for k in 1..8 loop
   sid:=(public.kroziq_ad_session('hint')->>'session_id')::uuid;
   r:=public.kroziq_accept_admob(sid,'ad23-hint-'||k);
   if r->>'item'<>'hint' or (r->>'already_granted')::boolean then raise exception 'booster grant failed'; end if;
   if not (public.kroziq_accept_admob(sid,'ad23-hint-'||k)->>'already_granted')::boolean then raise exception 'duplicate grant'; end if;
 end loop;
 if (select (stock->>'hint')::int from kroziq_private.accounts where user_id=u)<>before_hint+8 then raise exception 'booster cap or repeat credit'; end if;
 for k in 1..2 loop
   sid:=(public.kroziq_ad_session('field')->>'session_id')::uuid;
   perform public.kroziq_accept_admob(sid,'ad23-field-'||k);
 end loop;
 if (select extra_fields from kroziq_private.accounts where user_id=u)<>old_fields+2 then raise exception 'field grant failed'; end if;
 begin
   perform public.kroziq_ad_session('field'); raise exception 'field cap bypassed';
 exception when others then if sqlerrm<>'AD_FIELD_LIMIT' then raise; end if; end;
 sid:=(public.kroziq_ad_session('super')->>'session_id')::uuid;
 perform public.kroziq_accept_admob(sid,'ad23-super');
 if has_function_privilege('authenticated','public.kroziq_accept_admob(uuid,text)','execute') or has_function_privilege('anon','public.kroziq_accept_admob(uuid,text)','execute') then raise exception 'grant exposed'; end if;
 if not has_function_privilege('service_role','public.kroziq_accept_admob(uuid,text)','execute') then raise exception 'verifier permission missing'; end if;
 r:=public.kroziq_commerce_catalog();
 if r->'ad_daily_limit'<>'null'::jsonb or (r->>'field_ad_daily_limit')::int<>2 then raise exception 'wrong limits'; end if;
 raise notice 'PASS: unlimited booster ads, separate field cap, idempotence and restricted grants';
end $$;
rollback;
