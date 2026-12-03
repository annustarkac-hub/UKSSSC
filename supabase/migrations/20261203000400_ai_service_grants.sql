-- The pipeline's service-role client writes its job log and reads sources directly.
grant select, insert, update on public.ai_jobs to service_role;
grant select on public.sources to service_role;
