-- Run as the database owner AFTER all 9 migrations. Do not run as authenticated.
-- Enable Cron in Supabase Integrations first. Named jobs are replaced on repeat.
-- Each command is a top-level CALL (transaction control is performed inside).
select cron.schedule('kroziq-match-clock','10 seconds','CALL kroziq_private.run_match_clock()');
select cron.schedule('kroziq-field-clock','* * * * *','CALL kroziq_private.run_field_clock()');
select jobid,jobname,schedule,active from cron.job
 where jobname in('kroziq-match-clock','kroziq-field-clock');
-- To disable only KROZIQ jobs, use cron.unschedule('kroziq-match-clock')
-- and cron.unschedule('kroziq-field-clock') individually.
