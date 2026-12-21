begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; room jsonb; m public.kroziq_matches; r jsonb; invite jsonb;
begin
 perform set_config('request.jwt.claim.sub',a::text,true);
 room:=public.kroziq_create_mode('quick');
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform public.kroziq_join(room->>'code');
 select * into m from public.kroziq_matches where id=(room->>'id')::uuid;
 perform set_config('request.jwt.claim.sub',m.turn_player::text,true);
 perform public.kroziq_submit(m.id,m.turn_no,gen_random_uuid(),'[]'::jsonb);
 if not exists(select 1 from kroziq_private.turn_metrics where match_id=m.id and turn_no=m.turn_no) then raise exception 'missing turn metrics'; end if;
 select * into m from public.kroziq_matches where id=m.id;
 update public.kroziq_matches set session_deadline=clock_timestamp()-interval '1 second' where id=m.id returning * into m;
 perform kroziq_private.expire_locked(m);
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_match_result(m.id);
 if r->>'outcome'<>'draw' or r->'own'->>'letters'<>'0' then raise exception 'bad result'; end if;
 r:=public.kroziq_player_profile(b);
 if r?'email' or jsonb_array_length(r->'history')<1 then raise exception 'profile history or privacy'; end if;
 invite:=public.kroziq_rematch(m.id);
 if invite->>'status'<>'pending' then raise exception 'rematch invite'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 r:=public.kroziq_invite_reply((invite->>'id')::uuid,true);
 if r->>'status'<>'accepted' or r->>'id'=m.id::text then raise exception 'rematch acceptance'; end if;
 raise notice 'PASS: profile, match metrics and rematch';
end $$;
rollback;
