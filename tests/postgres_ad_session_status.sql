begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000024'; b uuid:='00000000-0000-4000-8000-000000000025'; sid uuid; sid2 uuid; r jsonb;
begin
 insert into auth.users(id) values(a),(b);
 perform set_config('request.jwt.claim.sub',a::text,true);
 update kroziq_private.commerce_settings set ads_enabled=true where singleton;
 sid:=(public.kroziq_ad_session('hint')->>'session_id')::uuid;
 if public.kroziq_ad_status(null)->>'state'<>'pending' then raise exception 'pending session missing'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_ad_status(sid)->>'state'<>'none' or public.kroziq_cancel_ad(sid)->>'state'<>'none' then raise exception 'foreign session access'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 if public.kroziq_cancel_ad(sid)->>'state'<>'cancelled' then raise exception 'cancel failed'; end if;
 begin perform public.kroziq_accept_admob(sid,'ad24-cancelled'); raise exception 'cancelled session credited';
 exception when others then if sqlerrm<>'INVALID_AD_SESSION' then raise; end if; end;
 sid2:=(public.kroziq_ad_session('super')->>'session_id')::uuid;
 if sid=sid2 then raise exception 'reused cancelled session'; end if;
 r:=public.kroziq_accept_admob(sid2,'ad24-complete');
 if r->>'item'<>'super' or public.kroziq_ad_status(sid2)->>'state'<>'credited' or public.kroziq_cancel_ad(sid2)->>'state'<>'credited' then raise exception 'confirmed reward state'; end if;
 if not (public.kroziq_accept_admob(sid2,'ad24-complete')->>'already_granted')::boolean then raise exception 'replayed callback'; end if;
 if public.kroziq_ad_status(null)->>'state'<>'none' or has_function_privilege('anon','public.kroziq_ad_status(uuid)','execute') then raise exception 'bad access'; end if;
 raise notice 'PASS: ad status, account isolation, cancellation and confirmed reward';
end $$;
rollback;
