begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000021'; b uuid:='00000000-0000-4000-8000-000000000022'; bind_a uuid; bind_b uuid; notice bigint; r jsonb;
begin
 insert into auth.users(id) values(a),(b);
 perform set_config('request.jwt.claim.sub',a::text,true);
 bind_a:=(public.kroziq_register_push(gen_random_uuid(),repeat('a',64),repeat('pushopen-a_',6))->>'binding')::uuid;
 perform kroziq_private.notify(a,'turn','push-open-test',jsonb_build_object('match_id',gen_random_uuid(),'code','TEST'));
 select id into notice from kroziq_private.notifications where user_id=a and event_key='push-open-test';
 perform set_config('request.jwt.claim.sub',b::text,true);
 bind_b:=(public.kroziq_register_push(gen_random_uuid(),repeat('b',64),repeat('pushopen-b_',6))->>'binding')::uuid;
 if (public.kroziq_open_push(notice,bind_a)->>'found')::boolean or (public.kroziq_open_push(notice,bind_b)->>'found')::boolean then raise exception 'cross account push leaked'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 if (public.kroziq_open_push(notice,bind_b)->>'found')::boolean then raise exception 'foreign binding'; end if;
 r:=public.kroziq_open_push(notice,bind_a);
 if not (r->>'found')::boolean or r->>'kind'<>'turn' or r->'payload'->>'code'<>'TEST' or (r->>'changed')::int<>1 then raise exception 'push route failed'; end if;
 if (public.kroziq_open_push(notice,bind_a)->>'changed')::int<>0 then raise exception 'repeat read not idempotent'; end if;
 if has_function_privilege('anon','public.kroziq_open_push(bigint,uuid)','execute') then raise exception 'anon push open exposed'; end if;
 raise notice 'PASS: notification tap ownership, binding, read and idempotence';
end $$;
rollback;
