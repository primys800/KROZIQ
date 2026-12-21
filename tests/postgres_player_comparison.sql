begin;
do $$
declare a uuid:='00000000-0000-4000-8000-000000000001'; b uuid:='00000000-0000-4000-8000-000000000002'; c uuid:='00000000-0000-4000-8000-000000000003'; pid text; m1 uuid; r jsonb;
begin
 perform kroziq_private.refresh_account(a); perform kroziq_private.refresh_account(b); perform kroziq_private.refresh_account(c);
 select id into pid from kroziq_private.puzzles limit 1;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,score1,score2,detailed_stats,created_at)
 values('TEST013A',a,b,pid,'finished',18,7,true,now()-interval '3 days') returning id into m1;
 insert into public.kroziq_matches(code,p1,p2,puzzle_id,status,score1,score2,detailed_stats,created_at)
 values('TEST013B',b,a,pid,'finished',10,4,false,now()-interval '2 days'),
 ('TEST013C',a,b,pid,'finished',5,5,false,now()-interval '1 day'),
 ('TEST013D',a,c,pid,'finished',100,1,false,now());
 insert into kroziq_private.turn_metrics values(m1,1,a,5,1,18,true),(m1,2,b,2,0,7,false);
 perform set_config('request.jwt.claim.sub',a::text,true);
 r:=public.kroziq_player_comparison(b);
 if (r#>>'{own,versus,games}')::int<>3 or (r#>>'{own,versus,wins}')::int<>1 or (r#>>'{own,versus,losses}')::int<>1 or (r#>>'{own,versus,draws}')::int<>1 then raise exception 'head-to-head mismatch: %',r; end if;
 if (r#>>'{own,stats,games}')::int<>(r#>>'{own,versus,games}')::int+1 or (r#>>'{own,stats,best_game}')::int<>100 or (r#>>'{own,versus,best_game}')::int<>18 then raise exception 'incorrect scope'; end if;
 if (r#>>'{own,versus,average}')::numeric<>5 or (r#>>'{rival,versus,full_percent}')::numeric<>0 then raise exception 'wrong measured metrics'; end if;
 if jsonb_array_length(r->'history')<>3 or r::text like '%TEST013%' or r::text like '%"email"%' then raise exception 'history/privacy'; end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 r:=public.kroziq_player_comparison(a);
 if (r#>>'{own,versus,wins}')::int<>1 or (r#>>'{own,versus,best_game}')::int<>10 then raise exception 'reverse perspective'; end if;
 perform set_config('request.jwt.claim.sub','',true);
 begin perform public.kroziq_player_comparison(a); raise exception 'unexpected access'; exception when raise_exception then if sqlerrm<>'AUTH_REQUIRED' then raise; end if; end;
 raise notice 'PASS: head-to-head, all-time comparison, history, metrics and privacy';
end $$;
rollback;
