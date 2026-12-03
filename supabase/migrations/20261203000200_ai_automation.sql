-- =============================================================================
-- AI automation ("human-less" mode), requested by the owner on 2026-12-03.
-- Policy (docs/AI_CONTENT_POLICY.md):
--  * AI questions are content_type AI_PRACTICE and always labelled in the app.
--  * A question is published only when a second, independent model solves it
--    blind and agrees with the generator; otherwise it is discarded.
--  * Exam patterns are taken from the official notification PDF; every value
--    must be backed by a quote that is found verbatim in the PDF text.
--  * AI questions reported by N distinct students are retired automatically.
--  * PYQs are never generated.
-- Only the service role (Edge Functions) can call the system_* functions.
-- =============================================================================

insert into public.app_settings(key, value, description) values
  ('ai_mode', '{"enabled": true, "auto_publish": true, "target_per_topic": 40, "batch_size": 6, "max_batches_per_run": 4, "auto_retire_reports": 3}'::jsonb,
   'AI automation: question generation targets and auto-retire threshold.'),
  ('ai_system_user_id', 'null'::jsonb, 'auth.users id of the non-login AI system account used as approver of AI content.')
on conflict (key) do nothing;

create table if not exists public.ai_jobs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('GENERATE', 'IMPORT_NOTIFICATION', 'PING', 'DISCOVER')),
  status text not null default 'RUNNING' check (status in ('RUNNING', 'SUCCEEDED', 'PARTIAL', 'FAILED')),
  stream_id uuid references public.exam_streams(id) on delete set null,
  input jsonb,
  stats jsonb not null default '{}'::jsonb,
  log jsonb not null default '[]'::jsonb,
  error text,
  triggered_by text not null default 'cron',
  started_at timestamptz not null default now(),
  finished_at timestamptz
);
create index if not exists ai_jobs_started_idx on public.ai_jobs(started_at desc);
alter table public.ai_jobs enable row level security;
revoke all on public.ai_jobs from anon, authenticated;
grant select on public.ai_jobs to authenticated;
create policy ai_jobs_admin_select on public.ai_jobs for select to authenticated using (private.is_admin());

create or replace function private.require_service_role() returns void
language plpgsql stable as $$
begin
  if coalesce(auth.role(), '') <> 'service_role' and current_user not in ('postgres', 'service_role') then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
end $$;

create or replace function private.ai_user() returns uuid
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v uuid;
begin
  select nullif(value #>> '{}', '')::uuid into v from app_settings where key = 'ai_system_user_id';
  if v is null or not exists (select 1 from auth.users where id = v) then
    perform private.fail('AI_SYSTEM_USER_MISSING', '{}');
  end if;
  return v;
end $$;

create or replace function public.system_get_ai_mode() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_service_role();
  return coalesce((select value from app_settings where key = 'ai_mode'), '{}'::jsonb);
end $$;

-- Topics that need questions, fewest eligible first.
create or replace function public.system_ai_topic_needs(p_stream_id uuid, p_limit int default 20)
returns table (stream_id uuid, stream_name text, topic_id uuid, topic_name jsonb, section_name jsonb,
               eligible bigint, target int, recent_stems text[])
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_target int := coalesce((select (value->>'target_per_topic')::int from app_settings where key = 'ai_mode'), 40);
begin
  perform private.require_service_role();
  return query
    select s.id, s.name, t.id, t.name, ss.name,
           (select count(*) from private.eligible_questions(s.id) e where e.topic_id = t.id),
           v_target,
           array(select coalesce(q.question_text->>'en', q.question_text->>'hi') from questions q
                 where q.topic_id = t.id and q.status not in ('REJECTED') order by q.created_at desc limit 40)
    from exam_streams s
    join syllabus_topics t on t.stream_id = s.id and t.status = 'ACTIVE'
    join stream_sections ss on ss.id = t.stream_section_id
    where s.status = 'PUBLISHED' and (p_stream_id is null or s.id = p_stream_id)
      and not exists (select 1 from syllabus_topics c where c.parent_id = t.id and c.status = 'ACTIVE') -- leaf topics only
    order by 6 asc, random()
    limit greatest(1, least(coalesce(p_limit, 20), 200));
end $$;

-- Insert AI questions that passed generator + independent verifier checks.
create or replace function public.system_ingest_ai_questions(p_stream_id uuid, p_items jsonb, p_job_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ai uuid := private.ai_user();
  v_src uuid;
  v_official_url text;
  it jsonb;
  v_topic syllabus_topics%rowtype;
  v_opts jsonb;
  v_qid uuid;
  v_inserted int := 0; v_dupes int := 0; v_invalid int := 0;
  i int;
begin
  perform private.require_service_role();
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 200 then
    perform private.fail('INVALID_REQUEST', '{"reason":"items must be an array of at most 200"}');
  end if;
  perform set_config('app.workflow', 'on', true);
  perform set_config('app.audit_reason', 'AI pipeline job ' || coalesce(p_job_id::text, '-'), true);

  select s.id into v_src from sources s
    where s.source_type = 'AI_GENERATED' and s.notes = 'stream:' || p_stream_id::text limit 1;
  if v_src is null then
    select x.url into v_official_url from exam_streams st join sources x on x.id = st.source_id where st.id = p_stream_id;
    insert into sources(source_type, title, publisher, url, accessed_at, page_or_locator, rights_status, notes, created_by)
    values ('AI_GENERATED', 'AI-generated practice questions (verified by a second independent AI model)',
            'UK Exam Prep AI pipeline',
            coalesce(v_official_url, 'https://github.com/annustarkac-hub/UKSSSC/blob/main/docs/AI_CONTENT_POLICY.md'),
            now(), 'Generated per syllabus topic; not official UKSSSC material', 'OWN_WORK', 'stream:' || p_stream_id::text, v_ai)
    returning id into v_src;
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    begin
      select * into v_topic from syllabus_topics
        where id = (it->>'topic_id')::uuid and stream_id = p_stream_id and status = 'ACTIVE';
      if v_topic.id is null or jsonb_array_length(it->'options') <> 4
         or (it->>'correct_index')::int not between 0 and 3 then
        v_invalid := v_invalid + 1; continue;
      end if;
      v_opts := '[]'::jsonb;
      for i in 0..3 loop
        v_opts := v_opts || jsonb_build_array(jsonb_build_object('id', gen_random_uuid(),
          'text', jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(it->'options'->i->>'hi'), ''), 'en', nullif(btrim(it->'options'->i->>'en'), '')))));
      end loop;
      insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation,
                            difficulty, status, verification_state, source_id, source_locator, evidence_excerpt,
                            created_by, reviewed_by, approved_by, approved_at)
      values (p_stream_id, v_topic.id, v_topic.stream_section_id, 'AI_PRACTICE',
              jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(it->>'question_hi'), ''), 'en', nullif(btrim(it->>'question_en'), ''))),
              v_opts,
              jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(it->>'explanation_hi'), ''), 'en', nullif(btrim(it->>'explanation_en'), ''))),
              least(greatest(coalesce((it->>'difficulty')::int, 3), 1), 5),
              'APPROVED', 'VERIFIED', v_src,
              left('AI job ' || coalesce(p_job_id::text, '-') || ' · ' || coalesce(it->>'generator', '?') || ' → verified by ' || coalesce(it->>'verifier', '?'), 300),
              left(it->>'verifier_reason', 1000),
              v_ai, v_ai, v_ai, now())
      returning id into v_qid;
      insert into question_answer_keys(question_id, answer_version, correct_option_id, key_status, reason, created_by, approved_by)
      values (v_qid, 1, (v_opts->((it->>'correct_index')::int)->>'id')::uuid, 'FINAL', 'AI generator + independent AI verifier agreed', v_ai, v_ai);
      insert into question_review_events(question_id, actor_id, event_type, new_value, reason)
      values (v_qid, v_ai, 'AI_APPROVED', jsonb_build_object('job_id', p_job_id, 'generator', it->>'generator',
              'verifier', it->>'verifier', 'verifier_confidence', it->'verifier_confidence'), 'Automatic AI verification');
      v_inserted := v_inserted + 1;
    exception
      when unique_violation then v_dupes := v_dupes + 1;
      when others then v_invalid := v_invalid + 1;
    end;
  end loop;
  return jsonb_build_object('ok', true, 'inserted', v_inserted, 'duplicates', v_dupes, 'invalid', v_invalid);
end $$;

-- Create a stream from an official notification whose values were verified
-- against the PDF text by the pipeline. Idempotent on slug.
create or replace function public.system_create_ai_stream(p jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ai uuid := private.ai_user();
  v_stream uuid; v_src uuid; v_pat uuid; v_sec uuid; v_topic uuid;
  sec jsonb; tp jsonb; n int := 0; v_total int := 0; v_problems jsonb;
begin
  perform private.require_service_role();
  select id into v_stream from exam_streams where slug = p->>'slug';
  if v_stream is not null then
    return jsonb_build_object('ok', true, 'stream_id', v_stream, 'existing', true);
  end if;
  perform set_config('app.workflow', 'on', true);
  perform set_config('app.audit_reason', 'AI import of official notification', true);

  insert into sources(source_type, title, publisher, url, published_on, accessed_at, sha256, page_or_locator, rights_status, notes, created_by)
  values ('OFFICIAL_NOTIFICATION', left(p->'source'->>'title', 500), 'Uttarakhand Subordinate Service Selection Commission',
          p->'source'->>'url', nullif(p->'source'->>'published_on', '')::date, now(), p->'source'->>'sha256',
          'full document (auto-extracted)', 'LINK_ONLY', 'Imported automatically by the AI pipeline', v_ai)
  returning id into v_src;

  insert into exam_streams(slug, name, recruitment_name, post_name, notification_number, notification_date, source_id, created_by)
  values (p->>'slug', left(p->>'name', 200), left(p->>'recruitment_name', 300), left(p->>'post_name', 300),
          nullif(p->>'notification_number', ''), nullif(p->>'notification_date', '')::date, v_src, v_ai)
  returning id into v_stream;

  insert into stream_pattern_versions(stream_id, version, stage_name, duration_seconds, total_questions, total_marks,
      correct_marks, wrong_penalty, unanswered_marks, language_config, source_id, source_locator, created_by)
  values (v_stream, 1, coalesce(nullif(p->'pattern'->>'stage_name', ''), 'Written examination (MCQ)'),
          ((p->'pattern'->>'duration_minutes')::numeric * 60)::int, (p->'pattern'->>'total_questions')::int,
          nullif(p->'pattern'->>'total_marks', '')::numeric,
          nullif(p->'pattern'->>'correct_marks', '')::numeric, nullif(p->'pattern'->>'wrong_penalty', '')::numeric, 0,
          '{"languages":["hi","en"]}', v_src, left(coalesce(p->'pattern'->>'evidence', 'auto-extracted'), 500), v_ai)
  returning id into v_pat;

  for sec in select * from jsonb_array_elements(p->'pattern'->'sections') loop
    n := n + 1;
    insert into stream_sections(stream_id, key, name)
    values (v_stream, 's' || n, jsonb_strip_nulls(jsonb_build_object('hi', nullif(sec->>'name_hi', ''), 'en', nullif(sec->>'name_en', ''))))
    returning id into v_sec;
    insert into exam_sections(pattern_version_id, stream_section_id, question_count, marks_per_correct, wrong_penalty, display_order)
    values (v_pat, v_sec, (sec->>'question_count')::int, nullif(sec->>'marks_per_correct', '')::numeric,
            nullif(sec->>'wrong_penalty', '')::numeric, n);
    v_total := v_total + (sec->>'question_count')::int;
    for tp in select * from jsonb_array_elements(coalesce(sec->'topics', '[]'::jsonb)) loop
      insert into syllabus_topics(stream_id, stream_section_id, name, source_id, source_locator, status, created_by)
      values (v_stream, v_sec, jsonb_strip_nulls(jsonb_build_object('hi', nullif(tp->>'name_hi', ''), 'en', nullif(tp->>'name_en', ''))),
              v_src, 'syllabus (auto-extracted)', 'ACTIVE', v_ai);
    end loop;
  end loop;

  v_problems := private.pattern_problems(v_pat);
  if jsonb_array_length(v_problems) = 0 then
    update stream_pattern_versions set approved_at = now(), approved_by = v_ai where id = v_pat;
    update exam_streams set active_pattern_version_id = v_pat where id = v_stream;
    if coalesce((p->>'publish')::boolean, true) and jsonb_array_length(private.stream_publish_problems(v_stream)) = 0 then
      update exam_streams set status = 'PUBLISHED', published_at = now(), published_by = v_ai where id = v_stream;
    end if;
  end if;
  return jsonb_build_object('ok', true, 'stream_id', v_stream, 'pattern_problems', v_problems,
    'status', (select status from exam_streams where id = v_stream));
end $$;

-- Auto-retire an AI question once N distinct students report it.
create or replace function private.tg_ai_auto_retire() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_threshold int; v_reports int; q questions%rowtype;
begin
  select * into q from questions where id = new.question_id;
  if q.content_type <> 'AI_PRACTICE' or q.status <> 'APPROVED' then return new; end if;
  v_threshold := coalesce((select (value->>'auto_retire_reports')::int from app_settings where key = 'ai_mode'), 3);
  select count(distinct student_id) into v_reports from reported_questions
    where question_id = new.question_id and category <> 'TYPO';
  if v_reports >= v_threshold then
    perform set_config('app.workflow', 'on', true);
    perform set_config('app.audit_reason', 'auto-retired: reported by ' || v_reports || ' students', true);
    update questions set status = 'RETIRED', verification_state = 'REVOKED' where id = q.id;
    insert into question_review_events(question_id, actor_id, event_type, new_value, reason)
    values (q.id, null, 'AUTO_RETIRED', jsonb_build_object('reports', v_reports), 'Reported by multiple students');
    update reported_questions set status = 'ACCEPTED', resolution_note = 'Auto-retired after ' || v_reports || ' reports'
      where question_id = q.id and status in ('OPEN', 'INVESTIGATING');
    perform set_config('app.workflow', '', true);
  end if;
  return new;
end $$;
drop trigger if exists reported_questions_ai_auto_retire on public.reported_questions;
create trigger reported_questions_ai_auto_retire after insert on public.reported_questions
  for each row execute function private.tg_ai_auto_retire();

-- PYQ approval must still come from a human reviewer (never AI).
revoke execute on function public.system_get_ai_mode(), public.system_ai_topic_needs(uuid, int), public.system_ingest_ai_questions(uuid, jsonb, uuid),
  public.system_create_ai_stream(jsonb) from public, anon, authenticated;
grant execute on function public.system_get_ai_mode(), public.system_ai_topic_needs(uuid, int), public.system_ingest_ai_questions(uuid, jsonb, uuid),
  public.system_create_ai_stream(jsonb) to service_role;
grant execute on all functions in schema private to authenticated, service_role;
