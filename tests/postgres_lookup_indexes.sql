begin;
do $$
declare idx text;
begin
 foreach idx in array array['kroziq_private.ad_sessions_user_lookup','kroziq_private.friendships_high_lookup','kroziq_private.friendships_requester_lookup','kroziq_private.invitations_match_lookup','kroziq_private.play_grants_sku_lookup','kroziq_private.play_grants_user_lookup','kroziq_private.push_queue_device_lookup','kroziq_private.reveals_user_lookup','kroziq_private.turn_drafts_player_lookup','public.matches_forfeited_lookup','public.matches_puzzle_lookup','public.matches_turn_player_lookup','public.matches_random_waiting_lookup'] loop
   if to_regclass(idx) is null then raise exception 'missing index %',idx; end if;
 end loop;
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='kroziq_private' and c.relkind='r' and (not c.relrowsecurity or has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE'))) then raise exception 'private table exposed'; end if;
 if has_function_privilege('authenticated','public.kroziq_accept_admob(uuid,text)','execute') or has_function_privilege('authenticated','public.kroziq_accept_play(uuid,text,text,boolean)','execute') then raise exception 'grant RPC exposed'; end if;
 raise notice 'PASS: lookup indexes and private table/receipt ACLs';
end $$;
rollback;
