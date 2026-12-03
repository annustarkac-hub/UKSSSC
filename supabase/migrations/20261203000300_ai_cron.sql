-- Schedules the AI pipeline (Supabase Cron = pg_cron + pg_net). The function URL
-- and a dedicated cron secret are read from Supabase Vault at run time
-- (names: ai_pipeline_url, ai_cron_secret), so no key is stored in SQL.
-- Skipped on databases without these extensions (e.g. the local test database).
do $outer$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
     or not exists (select 1 from pg_available_extensions where name = 'pg_net')
     or not exists (select 1 from pg_namespace where nspname = 'vault') then
    raise notice 'pg_cron/pg_net/vault not available: AI schedule not created';
    return;
  end if;
  create extension if not exists pg_cron;
  create extension if not exists pg_net;
  perform cron.unschedule(jobid) from cron.job where jobname in ('ai-generate-questions', 'expire-attempts');
  -- every 30 minutes: generate a few batches (small runs fit the free rate limits)
  perform cron.schedule('ai-generate-questions', '*/30 * * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'ai_pipeline_url'),
      headers := jsonb_build_object('Content-Type', 'application/json',
                 'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'ai_cron_secret')),
      body := '{"action":"generate","trigger":"cron"}'::jsonb,
      timeout_milliseconds := 5000)
  $job$);
  -- every 5 minutes: finalize attempts whose server time ran out
  perform cron.schedule('expire-attempts', '*/5 * * * *', $job$ select public.system_expire_overdue_attempts() $job$);
end
$outer$;
