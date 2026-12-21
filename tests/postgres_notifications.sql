begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; r jsonb; mid uuid; iid uuid; nid bigint; latest bigint;
begin
 perform set_config('request.jwt.claim.sub',b::text,true); perform public.kroziq_identity('Бета',1);
 perform set_config('request.jwt.claim.sub',a::text,true); perform public.kroziq_identity('Альфа',0);
 perform public.kroziq_friend_request(b); perform public.kroziq_friend_request(b);
 perform set_config('request.jwt.claim.sub',b::text,true);
 r:=public.kroziq_notifications();
 if (r->>'unread')::int<>1 or r->'rows'->0->>'kind'<>'friend' then raise exception 'friend notification'; end if;
 nid:=(r->'rows'->0->>'id')::bigint;
 perform public.kroziq_friend_reply(a,true);
 perform set_config('request.jwt.claim.sub',a::text,true);
 if public.kroziq_read_notifications(nid,null)->>'changed'<>'0' then raise exception 'foreign read'; end if;
 r:=public.kroziq_invite(b,'daily'); iid:=(r->>'id')::uuid;
 perform public.kroziq_invite(b,'daily');
 perform set_config('request.jwt.claim.sub',b::text,true);
 r:=public.kroziq_notifications(); latest:=(r->>'latest')::bigint;
 if (r->>'unread')::int<>2 or r->'rows'->0->>'kind'<>'invite' then raise exception 'invite notification'; end if;
 r:=public.kroziq_invite_reply(iid,true); mid:=(r->>'id')::uuid;
 perform public.kroziq_invite_reply(iid,true);
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_notifications();
 if (r->>'unread')::int<>1 or r->'rows'->0->>'kind'<>'turn' then raise exception 'initial turn'; end if;
 perform public.kroziq_submit(mid,1,gen_random_uuid(),'[]');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_read_notifications(null,latest);
 r:=public.kroziq_notifications();
 if (r->>'unread')::int<>1 or r->'rows'->0->>'kind'<>'turn' then raise exception 'read snapshot consumed newer event'; end if;
 perform set_config('request.jwt.claim.sub',c::text,true);
 if public.kroziq_notifications()->'rows'<>'[]' then raise exception 'outsider inbox'; end if;
 begin
   perform 1 from kroziq_private.notifications; raise exception 'inbox table exposed';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
do $$
declare m public.kroziq_matches; a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002';
begin
 select * into m from public.kroziq_matches where p1=a and p2=b and status='playing' limit 1;
 update public.kroziq_matches set status='finished',score1=10,score2=20,turn_player=null,deadline=null where id=m.id returning * into m;
 perform kroziq_private.settle_match(m); perform kroziq_private.settle_match(m);
 if (select count(*) from kroziq_private.notifications where kind='result')<>2 then raise exception 'result duplicate'; end if;
 update kroziq_private.accounts set fields=1,next_field_at=clock_timestamp()-interval '31 minutes' where user_id=a;
 perform kroziq_private.refresh_account(a); perform kroziq_private.refresh_account(a);
 if (select count(*) from kroziq_private.notifications where kind='fields' and user_id=a)<>1 then raise exception 'field recovery duplicate'; end if;
 if (select payload->>'count' from kroziq_private.notifications where kind='fields' and user_id=a)<>'2' then raise exception 'field count'; end if;
 raise notice 'PASS: private inbox, turn and invitation events, read boundaries, results, recovered fields and deduplication';
end $$;
rollback;
