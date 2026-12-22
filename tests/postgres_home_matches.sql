begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; r jsonb; id1 uuid; id2 uuid; id3 uuid;
begin
 perform kroziq_private.refresh_account(b);
 update kroziq_private.accounts set nickname='Opponent test',avatar=2 where user_id=b;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,turn_player,score1,score2)
 values('HOME18A',a,b,'demo_uk_01','playing',a,4,7) returning id into id1;
 insert into public.kroziq_matches(code,p1,puzzle_id,status,random_room)
 values('HOME18B',a,'demo_uk_01','waiting',true) returning id into id2;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status)
 values('HOME18C',b,c,'demo_uk_01','finished') returning id into id3;
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_home_matches();
 if not r?'server_time' or jsonb_array_length(r->'rows')<>2 then raise exception 'home feed size'; end if;
 if r->'rows'->0->>'id'<>id1::text or r->'rows'->0->>'opponent'<>'Opponent test' or r->'rows'->0->>'opponent_avatar'<>'2' or r->'rows'->0->>'own_score'<>'4' or r->'rows'->0->>'rival_score'<>'7' then raise exception 'home feed player data'; end if;
 if r->'rows'->1->>'id'<>id2::text or r->'rows'->1->>'random_room'<>'true' then raise exception 'home queue'; end if;
 perform set_config('request.jwt.claim.sub',c::text,true);
 if jsonb_array_length(public.kroziq_home_matches()->'rows')<>0 then raise exception 'home data leak'; end if;
 if has_function_privilege('anon','public.kroziq_home_matches()','execute') then raise exception 'home permissions'; end if;
 raise notice 'PASS: home feed, priority, score, avatar, waiting and private account isolation';
end $$;
rollback;
