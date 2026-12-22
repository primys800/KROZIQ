-- Defense in depth. Trusted owner-executed RPCs retain their existing access.
-- Do not FORCE RLS: these tables are intentionally private behind vetted RPCs.
begin;
do $$
declare t record;
begin
 for t in select tablename from pg_tables where schemaname='kroziq_private' loop
   execute format('alter table kroziq_private.%I enable row level security',t.tablename);
 end loop;
end $$;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
revoke all on all sequences in schema kroziq_private from public,anon,authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
-- Scheduler procedures intentionally have no SET clause: they commit internally.
-- Public match reads remain participant-only; all mutations remain RPC-only.
commit;
