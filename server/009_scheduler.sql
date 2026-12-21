-- Server-only maintenance, enabled separately via deploy/enable_cron.sql.
begin;
create index accounts_due_fields on kroziq_private.accounts(next_field_at)
 where fields<5 and next_field_at is not null;
create index waiting_rooms_age on public.kroziq_matches(created_at) where status='waiting';
create function kroziq_private.recover_one() returns boolean
language plpgsql set search_path='' as $$
declare uid uuid;
begin
 select a.user_id into uid from kroziq_private.accounts a
 where a.fields<5 and a.next_field_at<=clock_timestamp()
 order by a.next_field_at limit 1 for update skip locked;
 if not found then return false; end if;
 perform kroziq_private.refresh_account(uid);
 return true;
end $$;
-- Release abandoned empty waiting rooms, never charge a field or settle a match.
create function kroziq_private.clear_waiting_one() returns boolean
language plpgsql set search_path='' as $$
declare mid uuid;
begin
 select m.id into mid from public.kroziq_matches m
 where m.status='waiting' and m.p2 is null
 and m.created_at<=clock_timestamp()-case when m.mode='quick' then interval '15 minutes' else interval '24 hours' end
 order by m.created_at limit 1 for update skip locked;
 if not found then return false; end if;
 delete from public.kroziq_matches where id=mid;
 return true;
end $$;
-- Top-level CALL only, not inside an explicit transaction. One item per transaction
-- avoids retaining locks on multiple matches/accounts, and bounds the work per run.
-- These are invoker-rights procedures, not SECURITY DEFINER. No SET clause:
-- PostgreSQL procedures with SET clauses cannot commit.
create procedure kroziq_private.run_match_clock()
language plpgsql as $$
declare processed boolean;
begin
 for i in 1..50 loop
   processed:=kroziq_private.expire_one();
   commit;
   exit when not processed;
 end loop;
end $$;
create procedure kroziq_private.run_field_clock()
language plpgsql as $$
declare processed boolean;
begin
 for i in 1..50 loop
   processed:=kroziq_private.recover_one();
   commit;
   exit when not processed;
 end loop;
 for i in 1..25 loop
   processed:=kroziq_private.clear_waiting_one();
   commit;
   exit when not processed;
 end loop;
end $$;
revoke execute on function kroziq_private.recover_one(),kroziq_private.clear_waiting_one() from public,anon,authenticated;
revoke execute on procedure kroziq_private.run_match_clock(),kroziq_private.run_field_clock() from public,anon,authenticated;
commit;
