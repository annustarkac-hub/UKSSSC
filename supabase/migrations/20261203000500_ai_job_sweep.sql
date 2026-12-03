-- Background runs can be cut off by the platform's wall-clock limit before they
-- record their result; mark such jobs as failed so the log stays truthful.
create or replace function public.system_ai_sweep_stale_jobs() returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare n integer;
begin
  perform private.require_service_role();
  update ai_jobs set status = 'FAILED', error = coalesce(error, 'TIMED_OUT: stopped by the platform time limit'), finished_at = now()
  where status = 'RUNNING' and started_at < now() - interval '10 minutes';
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.system_ai_sweep_stale_jobs() from public, anon, authenticated;
grant execute on function public.system_ai_sweep_stale_jobs() to service_role;

-- one batch per run, every 10 minutes (fits the free Edge Function time limit)
update public.app_settings set value = value || '{"max_batches_per_run": 1, "batch_size": 8}'::jsonb where key = 'ai_mode';
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.alter_job((select jobid from cron.job where jobname = 'ai-generate-questions'), schedule := '*/10 * * * *');
  end if;
end $$;
