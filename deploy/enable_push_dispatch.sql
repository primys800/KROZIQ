-- Run only AFTER deploying kroziq-push and setting its two Edge secrets.
-- First create a random secret in Vault using the separate setup query in the guide.
begin;
create extension if not exists pg_net;
do $$
begin
 if not exists(select 1 from vault.decrypted_secrets where name='kroziq_push_dispatch_secret' and length(decrypted_secret)>=32) then
  raise exception 'PUSH_DISPATCH_SECRET_MISSING';
 end if;
end $$;
select cron.schedule(
 'kroziq-push-dispatch',
 '30 seconds',
 $job$
 select net.http_post(
   url:='https://qxrwtbrtfrbytgznfxgk.supabase.co/functions/v1/kroziq-push',
   headers:=jsonb_build_object('Content-Type','application/json','x-kroziq-dispatch-secret',(select decrypted_secret from vault.decrypted_secrets where name='kroziq_push_dispatch_secret' limit 1)),
   body:='{}'::jsonb,
   timeout_milliseconds:=30000
 );
 $job$
);
commit;
