-- Read-only player comparison; no existing player or match data is changed.
begin;
create or replace function kroziq_private.player_comparison_stats(uid uuid,opponent_id uuid default null) returns jsonb
language sql stable set search_path='' as $$
with matches as (
 select m.id,m.created_at,m.detailed_stats,
 case when m.p1=uid then m.score1 else m.score2 end as score,
 case when m.p1=uid then m.score2 else m.score1 end as rival_score,
 case when m.forfeited_by=uid then 'loss' when m.forfeited_by is not null then 'win'
 when m.score1=m.score2 then 'draw'
 when (m.p1=uid and m.score1>m.score2) or (m.p2=uid and m.score2>m.score1) then 'win' else 'loss' end as outcome
 from public.kroziq_matches m
 where uid in(m.p1,m.p2) and m.p2 is not null and m.status='finished'
 and (opponent_id is null or opponent_id in(m.p1,m.p2))
), runs as (
 select outcome,sum((outcome<>'win')::int) over(order by created_at,id) as grp from matches
), streaks as (select count(*) as n from runs where outcome='win' group by grp),
 tally as (
 select count(*) as games,count(*) filter(where outcome='win') as wins,
 count(*) filter(where outcome='loss') as losses,count(*) filter(where outcome='draw') as draws,
 max(score) as best_game,count(*) filter(where detailed_stats) as detailed_games from matches
), turns as (
 select count(*) as measured_turns,round(avg(t.letters),1) as average,
 round(100*avg(t.full_hand::int),1) as full_percent,max(t.points) as best_turn
 from kroziq_private.turn_metrics t join matches m on m.id=t.match_id
 where t.player=uid and m.detailed_stats
)
select jsonb_build_object('games',tally.games,'wins',tally.wins,'losses',tally.losses,'draws',tally.draws,
 'best_game',tally.best_game,'streak',coalesce((select max(n) from streaks),0),
 'average',turns.average,'full_percent',turns.full_percent,'best_turn',turns.best_turn,
 'measured_turns',turns.measured_turns,'detailed_games',tally.detailed_games,
 'peak_rating',case when opponent_id is null then (select greatest(a.rating,coalesce((select max(greatest(r.before_rating,r.after_rating)) from kroziq_private.rating_events r where r.user_id=uid),1000)) from kroziq_private.accounts a where a.user_id=uid) end,
 'registered',case when opponent_id is null then (select left(to_jsonb(u)->>'created_at',10) from auth.users u where u.id=uid) end)
from tally cross join turns
$$;
create or replace function public.kroziq_player_comparison(player_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; b kroziq_private.accounts; history jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 if player_id is null or player_id=u then raise exception 'INVALID_PLAYER'; end if;
 select * into a from kroziq_private.accounts where user_id=u;
 select * into b from kroziq_private.accounts where user_id=player_id;
 if a.user_id is null or b.user_id is null then raise exception 'INVALID_PLAYER'; end if;
 select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at desc),'[]'::jsonb) into history from (
 select m.created_at,b.nickname as opponent,
 case when m.p1=u then m.score1 else m.score2 end as own_score,
 case when m.p1=u then m.score2 else m.score1 end as rival_score,
 case when m.forfeited_by=u then 'loss' when m.forfeited_by is not null then 'win'
 when m.score1=m.score2 then 'draw' when (m.p1=u and m.score1>m.score2) or (m.p2=u and m.score2>m.score1) then 'win' else 'loss' end as outcome,
 m.random_room as rated
 from public.kroziq_matches m where m.status='finished'
 and ((m.p1=u and m.p2=player_id) or (m.p2=u and m.p1=player_id))
 order by m.created_at desc,m.id desc limit 10
 ) s;
 return jsonb_build_object('own',jsonb_build_object('nickname',a.nickname,'avatar',a.avatar,'rating',a.rating,
 'stats',kroziq_private.player_comparison_stats(u,null),'versus',kroziq_private.player_comparison_stats(u,player_id)),
 'rival',jsonb_build_object('nickname',b.nickname,'avatar',b.avatar,'rating',b.rating,
 'stats',kroziq_private.player_comparison_stats(player_id,null),'versus',kroziq_private.player_comparison_stats(player_id,u)),
 'history',history,'friends',exists(select 1 from kroziq_private.friendships f where f.low_id=least(u,player_id) and f.high_id=greatest(u,player_id) and f.accepted));
end $$;

revoke execute on function kroziq_private.player_comparison_stats(uuid,uuid) from public,anon,authenticated;
revoke execute on function public.kroziq_player_comparison(uuid) from public,anon;
grant execute on function public.kroziq_player_comparison(uuid) to authenticated;
commit;
