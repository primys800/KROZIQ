-- Compact authenticated home feed. No mutation of matches or economy.
begin;
create function public.kroziq_home_matches() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); rows jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select coalesce(jsonb_agg(to_jsonb(s) order by
   case when s.status='playing' and s.turn_player=u then 0 when s.status='waiting' and s.random_room then 1 else 2 end,
   s.session_deadline nulls last,s.created_at desc),'[]'::jsonb)
 into rows from (
   select m.id,m.code,m.mode,m.status,m.random_room,m.turn_no,m.turn_player,m.deadline,m.session_deadline,m.created_at,u as you,
     case when m.p1=u then m.score1 else m.score2 end as own_score,
     case when m.p1=u then m.score2 else m.score1 end as rival_score,
     coalesce(a.nickname,'Очікуємо суперника') as opponent,
     coalesce(a.avatar,0) as opponent_avatar,
     kroziq_private.match_avatar(case when m.p1=u then m.p2 else m.p1 end) as opponent_photo
   from public.kroziq_matches m left join kroziq_private.accounts a on a.user_id=case when m.p1=u then m.p2 else m.p1 end
   where u in(m.p1,m.p2) and m.status in ('waiting','playing')
   order by (m.status='playing' and m.turn_player=u) desc,m.created_at desc limit 200
 ) s;
 return jsonb_build_object('rows',rows,'server_time',statement_timestamp());
end $$;
revoke execute on function public.kroziq_home_matches() from public,anon;
grant execute on function public.kroziq_home_matches() to authenticated;
commit;
