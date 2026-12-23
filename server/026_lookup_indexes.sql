-- Index foreign-key lookups before public growth; preserve all existing data and RPCs.
begin;
create index if not exists ad_sessions_user_lookup on kroziq_private.ad_sessions(user_id,created_at desc);
create index if not exists friendships_high_lookup on kroziq_private.friendships(high_id);
create index if not exists friendships_requester_lookup on kroziq_private.friendships(requester);
create index if not exists invitations_match_lookup on kroziq_private.invitations(match_id);
create index if not exists play_grants_sku_lookup on kroziq_private.play_grants(sku);
create index if not exists play_grants_user_lookup on kroziq_private.play_grants(user_id);
create index if not exists push_queue_device_lookup on kroziq_private.push_queue(device_id);
create index if not exists reveals_user_lookup on kroziq_private.reveals(user_id);
create index if not exists turn_drafts_player_lookup on kroziq_private.turn_drafts(player);
create index if not exists matches_forfeited_lookup on public.kroziq_matches(forfeited_by);
create index if not exists matches_puzzle_lookup on public.kroziq_matches(puzzle_id);
create index if not exists matches_turn_player_lookup on public.kroziq_matches(turn_player);
create index if not exists matches_random_waiting_lookup on public.kroziq_matches(mode,created_at) where status='waiting' and random_room;
-- Evaluate auth.uid once per statement while retaining the exact membership rule.
alter policy match_read on public.kroziq_matches to authenticated using ((select auth.uid())=p1 or (select auth.uid())=p2);
commit;
