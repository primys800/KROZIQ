begin;
do $$
declare u uuid:='00000000-0000-4000-8000-000000000026'; v uuid:='00000000-0000-4000-8000-000000000027'; r jsonb; token text:=repeat('a',64);
begin
 insert into auth.users(id) values(u),(v);
 perform set_config('request.jwt.claim.sub',u::text,true);
 r:=public.kroziq_commerce_catalog();
 if jsonb_array_length(r->'products')<>4 or (r->'products'->0->>'coins')::int<>300 or (r->'products'->3->>'coins')::int<>4500 or (r->>'play_enabled')::boolean then raise exception 'bad proposed catalog'; end if;
 begin perform public.kroziq_accept_play(u,'kro_pack_300',token,false); raise exception 'checkout enabled'; exception when others then if sqlerrm<>'PLAY_DISABLED' then raise; end if; end;
 update kroziq_private.commerce_settings set play_enabled=true where singleton;
 begin perform public.kroziq_accept_play(u,'kro_pack_300',token,true); raise exception 'consumed token accepted'; exception when others then if sqlerrm<>'CONSUMED_WITHOUT_RECEIPT' then raise; end if; end;
 begin perform public.kroziq_accept_play(u,'kro_100',token,false); raise exception 'retired SKU accepted'; exception when others then if sqlerrm<>'UNKNOWN_PRODUCT' then raise; end if; end;
 r:=public.kroziq_accept_play(u,'kro_pack_300',token,false);
 if (r->>'credited')::int<>300 or (r->>'balance')::int<>350 then raise exception 'bad credit'; end if;
 if not (public.kroziq_accept_play(u,'kro_pack_300',token,true)->>'already_granted')::boolean then raise exception 'replay failed'; end if;
 begin perform public.kroziq_accept_play(v,'kro_pack_300',token,false); raise exception 'foreign token accepted'; exception when others then if sqlerrm<>'RECEIPT_CONFLICT' then raise; end if; end;
 if (select coins from kroziq_private.accounts where user_id=u)<>350 then raise exception 'duplicate credit'; end if;
 if has_function_privilege('authenticated','public.kroziq_accept_play(uuid,text,text,boolean)','execute') or has_function_privilege('anon','public.kroziq_accept_play(uuid,text,text,boolean)','execute') then raise exception 'grant exposed'; end if;
 if not has_function_privilege('service_role','public.kroziq_accept_play(uuid,text,text,boolean)','execute') then raise exception 'verifier blocked'; end if;
 raise notice 'PASS: proposed catalog, disabled checkout, test verifier, consumed token and replay protection';
end $$;
rollback;
