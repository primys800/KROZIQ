begin;
set local role authenticated;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; r jsonb; iid uuid; mid uuid;
begin
 perform set_config('request.jwt.claim.sub',b::text,true); perform public.kroziq_identity('Майстер',1);
 perform set_config('request.jwt.claim.sub',a::text,true); perform public.kroziq_identity('Гравець А',0);
 r:=public.kroziq_player_search('май');
 if jsonb_array_length(r)<>1 or r->0->>'user_id'<>b::text or r->0?'coins' then raise exception 'search'; end if;
 begin
  perform public.kroziq_invite(b,'daily'); raise exception 'invite before friendship';
 exception when raise_exception then if sqlerrm<>'NOT_FRIENDS' then raise; end if; end;
 if public.kroziq_friend_request(b)->>'status'<>'sent' then raise exception 'request'; end if;
 perform public.kroziq_friend_request(b);
 begin
  perform public.kroziq_friend_reply(b,true); raise exception 'sender accepted own request';
 exception when raise_exception then if sqlerrm<>'NO_INCOMING_REQUEST' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if public.kroziq_friends()->0->>'status'<>'incoming' then raise exception 'incoming'; end if;
 perform public.kroziq_friend_reply(a,true);
 perform set_config('request.jwt.claim.sub',a::text,true);
 if public.kroziq_friends()->0->>'status'<>'friend' then raise exception 'accepted'; end if;
 r:=public.kroziq_invite(b,'daily'); iid:=(r->>'id')::uuid;
 if public.kroziq_invite(b,'daily')->>'id'<>iid::text then raise exception 'duplicate invite'; end if;
 perform set_config('request.jwt.claim.sub',c::text,true);
 if public.kroziq_invitations()<>'[]' then raise exception 'invite leak'; end if;
 begin
  perform public.kroziq_invite_reply(iid,true); raise exception 'outsider accepted';
 exception when raise_exception then if sqlerrm<>'ACCESS_DENIED' then raise; end if; end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 if not(public.kroziq_invitations()->0->>'incoming')::bool then raise exception 'missing invite'; end if;
 r:=public.kroziq_invite_reply(iid,true); mid:=(r->>'id')::uuid;
 if public.kroziq_invite_reply(iid,true)->>'id'<>mid::text then raise exception 'duplicate match'; end if;
 r:=public.kroziq_state(mid);
 if r->>'mode'<>'daily' or r->>'turn_player'<>a::text or r->>'status'<>'playing' then raise exception 'invite match'; end if;
 perform set_config('request.jwt.claim.sub',a::text,true);
 if jsonb_array_length(public.kroziq_my_matches())<>1 then raise exception 'sender discovery'; end if;
 perform public.kroziq_friend_remove(b);
 if public.kroziq_friends()<>'[]' then raise exception 'remove'; end if;
 raise notice 'PASS: public nickname search, friend requests, invite privacy, idempotent acceptance, match creation and removal';
end $$;
rollback;
