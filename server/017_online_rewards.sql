-- Server-authoritative daily and lifetime rewards. Existing historical metrics
-- remain lifetime progress, but cannot be assigned to an invented calendar day.
begin;
alter table kroziq_private.turn_metrics add column recorded_at timestamptz;
alter table kroziq_private.turn_metrics alter column recorded_at set default clock_timestamp();
alter table kroziq_private.match_rewards add column settled_at timestamptz;
alter table kroziq_private.match_rewards alter column settled_at set default clock_timestamp();
create index kroziq_reward_turn_day on kroziq_private.turn_metrics(player,recorded_at);
create index kroziq_reward_match_day on kroziq_private.match_rewards(user_id,settled_at);
create table kroziq_private.reward_claims(
 user_id uuid not null references auth.users(id) on delete cascade,
 task text not null, period date not null, amount int not null check(amount>0),
 streak int not null default 0, claimed_at timestamptz not null default clock_timestamp(),
 primary key(user_id,task,period)
);
revoke all on kroziq_private.reward_claims from public,anon,authenticated;

create function kroziq_private.reward_snapshot(uid uuid,day date) returns jsonb
language plpgsql stable set search_path='' as $$
declare a kroziq_private.accounts; start_at timestamptz; end_at timestamptz;
 dg int; dw int; dl bigint; dwords bigint; al bigint; aw bigint; best int;
 last_day date; last_streak int; streak int; login_amount int; rows jsonb;
begin
 select * into a from kroziq_private.accounts where user_id=uid;
 start_at:=day::timestamp at time zone 'Europe/Kyiv';
 end_at:=(day+1)::timestamp at time zone 'Europe/Kyiv';
 -- Count played, settled games only; own forfeits and empty farming matches
 -- do not qualify for the daily match/win missions.
 select count(*),count(*) filter(where m.forfeited_by is not null or
   (case when m.p1=uid then m.score1>m.score2 else m.score2>m.score1 end))
 into dg,dw from kroziq_private.match_rewards r join public.kroziq_matches m on m.id=r.match_id
 where r.user_id=uid and r.settled_at>=start_at and r.settled_at<end_at
 and m.status='finished' and m.forfeited_by is distinct from uid
 and exists(select 1 from kroziq_private.turn_metrics t where t.match_id=m.id and t.player=uid and t.letters>0);
 select coalesce(sum(letters),0),coalesce(sum(words),0),
 coalesce(sum(letters) filter(where recorded_at>=start_at and recorded_at<end_at),0),
 coalesce(sum(words) filter(where recorded_at>=start_at and recorded_at<end_at),0)
 into al,aw,dl,dwords from kroziq_private.turn_metrics where player=uid;
 best:=coalesce((kroziq_private.player_comparison_stats(uid,null)->>'streak')::int,0);
 select period,c.streak into last_day,last_streak from kroziq_private.reward_claims c
 where c.user_id=uid and c.task='login' order by period desc limit 1;
 streak:=case when last_day=day then last_streak when last_day=day-1 then last_streak+1 else 1 end;
 login_amount:=20+5*(least(streak,7)-1);
 select jsonb_agg(jsonb_build_object('id',v.id,'period',v.period,'value',v.progress,'target',v.target,
 'reward',v.reward,'claimed',exists(select 1 from kroziq_private.reward_claims c where c.user_id=uid and c.task=v.id and c.period=v.period)) order by v.ord)
 into rows from (values
 (0,'login',day,1::bigint,1,login_amount),
 (1,'games',day,dg::bigint,3,30),
 (2,'win',day,dw::bigint,1,25),
 (3,'words',day,dwords,10,40),
 (4,'letters',day,dl,30,25),
 (5,'first_win',date '1970-01-01',a.wins::bigint,1,30),
 (6,'games10',date '1970-01-01',a.games::bigint,10,50),
 (7,'words100',date '1970-01-01',aw,100,80),
 (8,'streak3',date '1970-01-01',best::bigint,3,60),
 (9,'streak5',date '1970-01-01',best::bigint,5,100),
 (10,'streak10',date '1970-01-01',best::bigint,10,200),
 (11,'level10',date '1970-01-01',1+a.xp/200,10,120),
 (12,'letters500',date '1970-01-01',al,500,100),
 (13,'wins50',date '1970-01-01',a.wins::bigint,50,250)
 ) v(ord,id,period,progress,target,reward);
 return jsonb_build_object('day',day,'coins',a.coins,'xp',a.xp,'level',1+a.xp/200,
 'login_streak',case when last_day in(day,day-1) then last_streak else 0 end,
 'next_streak',streak,'tasks',rows);
end $$;

create function public.kroziq_rewards() returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); day date:=(statement_timestamp() at time zone 'Europe/Kyiv')::date;
begin
 perform kroziq_private.refresh_account(uid);
 return kroziq_private.reward_snapshot(uid,day);
end $$;

create function public.kroziq_claim_reward(task_id text,claim_period date) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); day date:=(statement_timestamp() at time zone 'Europe/Kyiv')::date;
 snap jsonb; item jsonb; amount int; series int;
begin
 -- Same per-account row lock as the existing economy and settlement RPCs.
 perform kroziq_private.refresh_account(uid);
 snap:=kroziq_private.reward_snapshot(uid,day);
 select value into item from jsonb_array_elements(snap->'tasks')
 where value->>'id'=task_id and (value->>'period')::date=claim_period;
 if item is null then raise exception 'REWARD_PERIOD_CHANGED'; end if;
 if (item->>'claimed')::boolean then return snap||jsonb_build_object('awarded',0,'already_claimed',true); end if;
 if (item->>'value')::bigint<(item->>'target')::bigint then raise exception 'REWARD_NOT_READY'; end if;
 amount:=(item->>'reward')::int;
 series:=case when task_id='login' then (snap->>'next_streak')::int else 0 end;
 insert into kroziq_private.reward_claims(user_id,task,period,amount,streak) values(uid,task_id,claim_period,amount,series);
 update kroziq_private.accounts set coins=coins+amount where user_id=uid;
 return kroziq_private.reward_snapshot(uid,day)||jsonb_build_object('awarded',amount,'already_claimed',false);
end $$;
revoke execute on function kroziq_private.reward_snapshot(uuid,date) from public,anon,authenticated;
revoke execute on function public.kroziq_rewards(),public.kroziq_claim_reward(text,date) from public,anon;
grant execute on function public.kroziq_rewards(),public.kroziq_claim_reward(text,date) to authenticated;
commit;
