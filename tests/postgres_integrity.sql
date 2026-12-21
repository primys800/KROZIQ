begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; room jsonb; mid uuid; ids uuid[]:='{}'; req uuid:=gen_random_uuid();
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 for i in 1..5 loop room:=public.kroziq_create_mode('daily'); ids:=array_append(ids,(room->>'id')::uuid); end loop;
 if public.kroziq_account()->>'available_fields'<>'0' or public.kroziq_account()->>'fields'<>'5' then raise exception 'capacity'; end if;
 begin perform public.kroziq_create(); raise exception 'sixth room'; exception when raise_exception then if sqlerrm<>'NO_FREE_FIELDS' then raise; end if; end;
 perform public.kroziq_cancel_room(ids[1]);
 if public.kroziq_account()->>'available_fields'<>'1' then raise exception 'release'; end if;
 room:=public.kroziq_find_match('quick'); mid:=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_find_match('quick');
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_submit(mid,1,req,'[]');
 begin perform public.kroziq_submit(mid,2,req,'[]'); raise exception 'request replay changed payload'; exception when raise_exception then if sqlerrm<>'REQUEST_CONFLICT' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',c::text,true);
 begin perform public.kroziq_surrender(mid); raise exception 'outsider surrender'; exception when raise_exception then if sqlerrm<>'ACCESS_DENIED' then raise; end if; end;
end $$;
reset role;
do $$
declare m public.kroziq_matches; a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002';
begin
 select * into m from public.kroziq_matches where random_room and status='playing' limit 1;
 update public.kroziq_matches set score1=50,score2=10 where id=m.id;
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_surrender(m.id); perform public.kroziq_surrender(m.id);
 if (select rating from kroziq_private.accounts where user_id=a)<>984 or (select fields from kroziq_private.accounts where user_id=a)<>4 or (select coins from kroziq_private.accounts where user_id=a)<>200 then raise exception 'surrender loss despite score'; end if;
 if (select wins from kroziq_private.accounts where user_id=b)<>1 then raise exception 'surrender winner'; end if;
 if (select payload->>'outcome' from kroziq_private.notifications where kind='result' and user_id=a)<>'loss' then raise exception 'forfeit notification'; end if;
 select * into m from public.kroziq_matches where p1=a and status='waiting' limit 1;
 perform set_config('request.jwt.claim.sub',b::text,true);
 -- Free host slot by cancelling another waiting room: capacity already full after loss.
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform public.kroziq_cancel_room((select id from public.kroziq_matches where p1=a and status='waiting' and id<>m.id limit 1));
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(m.code);
 update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=m.id;
 if not kroziq_private.expire_one() then raise exception 'scheduler'; end if;
 select * into m from public.kroziq_matches where id=m.id;
 if m.turn_player<>b or m.missed1<>1 then raise exception 'first timeout'; end if;
 perform public.kroziq_submit(m.id,m.turn_no,gen_random_uuid(),'[]');
 update public.kroziq_matches set deadline=clock_timestamp()-interval '1 second' where id=m.id;
 perform kroziq_private.expire_one();
 select * into m from public.kroziq_matches where id=m.id;
 if to_jsonb(m)?'session_deadline' then
   if m.status<>'playing' or m.missed1<>2 then raise exception 'second timeout must pass'; end if;
 else
   if m.status<>'finished' or m.forfeited_by<>a or m.finish_reason<>'timeout' then raise exception 'second timeout'; end if;
 end if;
 raise notice 'PASS: reserved fields, cancellation, request conflict, surrender despite lead, no duplicate settlement, authoritative timeout';
end $$;
rollback;
