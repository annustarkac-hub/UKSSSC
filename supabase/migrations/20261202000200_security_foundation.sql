-- =============================================================================
-- Security foundation: role helpers, audit trail, integrity triggers, grants
-- and Row Level Security for every table in `public`.
--
-- Principles (docs/spec/SECURITY_AND_INTEGRITY.md):
--  * the client is untrusted; RLS + SECURITY DEFINER RPCs are authoritative;
--  * students never get direct access to `questions` or answer keys;
--  * status / verification / approval columns are not client-writable at all
--    (column-level privileges) and only change through audited RPCs.
-- =============================================================================

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Role helpers (role membership is read from user_roles, never from the JWT)
-- ---------------------------------------------------------------------------
create or replace function private.has_any_role(p_roles public.admin_role[])
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select auth.uid() is not null and exists (
    select 1 from public.user_roles r
    where r.user_id = auth.uid() and r.revoked_at is null
      and (r.role = any(p_roles) or r.role = 'SUPER_ADMIN')
  )
$$;

create or replace function private.is_admin() returns boolean
language sql stable as $$ select private.has_any_role(array['SUPER_ADMIN','CONTENT_ADMIN','REVIEWER','SUPPORT_ADMIN']::public.admin_role[]) $$;
create or replace function private.is_super_admin() returns boolean
language sql stable as $$ select private.has_any_role(array['SUPER_ADMIN']::public.admin_role[]) $$;
create or replace function private.can_edit_content() returns boolean
language sql stable as $$ select private.has_any_role(array['CONTENT_ADMIN']::public.admin_role[]) $$;
create or replace function private.can_review() returns boolean
language sql stable as $$ select private.has_any_role(array['REVIEWER']::public.admin_role[]) $$;
create or replace function private.can_read_content() returns boolean
language sql stable as $$ select private.has_any_role(array['CONTENT_ADMIN','REVIEWER']::public.admin_role[]) $$;

create or replace function private.require_role(p_roles public.admin_role[]) returns uuid
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then
    raise exception 'UNAUTHORIZED' using errcode = '42501', detail = '{"reason":"not_authenticated"}';
  end if;
  if not private.has_any_role(p_roles) then
    raise exception 'FORBIDDEN' using errcode = '42501', detail = json_build_object('required_roles', p_roles)::text;
  end if;
  return auth.uid();
end $$;

create or replace function private.require_active_student() returns uuid
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED' using errcode = '42501';
  end if;
  if exists (select 1 from public.profiles p where p.id = v_uid and p.suspended_at is not null) then
    raise exception 'ACCOUNT_SUSPENDED' using errcode = '42501';
  end if;
  return v_uid;
end $$;

create or replace function private.setting_bool(p_key text, p_default boolean) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select (value)::text::boolean from public.app_settings where key = p_key), p_default)
$$;
create or replace function private.setting_int(p_key text, p_default integer) returns integer
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select (value)::text::integer from public.app_settings where key = p_key), p_default)
$$;

-- Structured error helper: message = stable code, detail = JSON details.
create or replace function private.fail(p_code text, p_details jsonb default '{}'::jsonb)
returns void language plpgsql as $$
begin
  raise exception '%', p_code using errcode = 'P0001', detail = p_details::text;
end $$;

-- ---------------------------------------------------------------------------
-- Audit trail
-- ---------------------------------------------------------------------------
create or replace function private.tg_audit() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_before jsonb := case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) end;
  v_after  jsonb := case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) end;
  v_row    jsonb := coalesce(v_after, v_before);
begin
  -- Never copy answer keys into logs.
  if tg_table_name = 'question_answer_keys' then
    v_before := v_before - 'correct_option_id';
    v_after  := v_after  - 'correct_option_id';
  end if;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, before, after, reason, request_id)
  values (
    auth.uid(), tg_op, tg_table_name,
    coalesce(v_row->>'id', v_row->>'question_id', v_row->>'key', v_row->>'user_id'),
    v_before, v_after,
    nullif(current_setting('app.audit_reason', true), ''),
    nullif(current_setting('app.request_id', true), '')
  );
  return coalesce(new, old);
end $$;

create or replace function private.tg_block_mutation() returns trigger
language plpgsql as $$
begin
  raise exception 'IMMUTABLE_RECORD' using errcode = 'P0001',
    detail = json_build_object('table', tg_table_name, 'op', tg_op)::text;
end $$;

create trigger audit_logs_immutable before update or delete on public.audit_logs
  for each row execute function private.tg_block_mutation();
create trigger review_events_immutable before update on public.question_review_events
  for each row execute function private.tg_block_mutation();

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','user_roles','app_settings','sources','exam_streams','stream_sections',
    'stream_pattern_versions','exam_sections','syllabus_topics','questions',
    'question_answer_keys','short_notes','reported_questions','research_drafts','import_batches'
  ] loop
    execute format('create trigger %I after insert or update or delete on public.%I
                    for each row execute function private.tg_audit()', t || '_audit', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- New auth user → profile (no role, no verification fields)
-- ---------------------------------------------------------------------------
create or replace function private.tg_handle_new_user() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.profiles(id, display_name)
  values (
    new.id,
    left(coalesce(nullif(btrim(new.raw_user_meta_data->>'display_name'), ''), 'Student'), 80)
  )
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.tg_handle_new_user();

-- Students may only change whitelisted profile columns (also enforced by
-- column grants); suspension fields only change via admin RPC.
create or replace function private.tg_profiles_guard() returns trigger
language plpgsql as $$
begin
  if current_user in ('authenticated', 'anon')
     and (new.suspended_at is distinct from old.suspended_at
          or new.suspension_reason is distinct from old.suspension_reason
          or new.id is distinct from old.id) then
    raise exception 'FORBIDDEN_COLUMN' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger profiles_guard before update on public.profiles
  for each row execute function private.tg_profiles_guard();

-- ---------------------------------------------------------------------------
-- Content integrity triggers
-- ---------------------------------------------------------------------------

-- Validate options shape and compute fingerprint/versioning server-side.
create or replace function private.validate_options(p_options jsonb) returns void
language plpgsql immutable as $$
declare n int; ids int;
begin
  if jsonb_typeof(p_options) <> 'array' then
    perform private.fail('INVALID_OPTIONS', '{"reason":"not_array"}');
  end if;
  n := jsonb_array_length(p_options);
  if n < 2 or n > 6 then
    perform private.fail('INVALID_OPTIONS', jsonb_build_object('reason','option_count','count',n));
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_options) o
    where jsonb_typeof(o) <> 'object'
       or coalesce(o->>'id','') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or jsonb_typeof(o->'text') <> 'object'
       or o->'text' = '{}'::jsonb
       or exists (select 1 from jsonb_each_text(o->'text') t where btrim(t.value) = '')
  ) then
    perform private.fail('INVALID_OPTIONS', '{"reason":"option_shape"}');
  end if;
  select count(distinct o->>'id') into ids from jsonb_array_elements(p_options) o;
  if ids <> n then
    perform private.fail('INVALID_OPTIONS', '{"reason":"duplicate_option_id"}');
  end if;
end $$;

create or replace function private.question_fingerprint(p_text jsonb, p_options jsonb) returns text
language sql immutable as $$
  select md5(
    lower(regexp_replace(coalesce(p_text->>'hi', '') || '|' || coalesce(p_text->>'en', ''), '\s+', ' ', 'g'))
    || '||' ||
    coalesce((select string_agg(lower(regexp_replace(coalesce(o->'text'->>'hi','') || '|' || coalesce(o->'text'->>'en',''), '\s+', ' ', 'g')), '##' order by 1)
              from jsonb_array_elements(p_options) o), '')
  )
$$;

create or replace function private.tg_questions_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_content_changed boolean;
  v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  perform private.validate_options(new.options);
  new.fingerprint := private.question_fingerprint(new.question_text, new.options);

  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    new.last_edited_by := new.created_by;
    if not v_workflow and (new.status <> 'DRAFT' or new.verification_state <> 'UNVERIFIED') then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"new questions start as DRAFT/UNVERIFIED"}');
    end if;
    if new.is_synthetic is distinct from coalesce((select s.is_synthetic from public.sources s where s.id = new.source_id), false) then
      perform private.fail('SYNTHETIC_FLAG_MISMATCH', '{}');
    end if;
    return new;
  end if;

  v_content_changed := (new.question_text, new.options, new.explanation, new.topic_id, new.stream_section_id,
                        new.content_type, new.source_id, new.source_locator, new.evidence_excerpt,
                        new.paper_year, new.shift, new.question_number, new.difficulty,
                        new.valid_from, new.valid_until, new.review_due_at, new.stream_id)
                       is distinct from
                       (old.question_text, old.options, old.explanation, old.topic_id, old.stream_section_id,
                        old.content_type, old.source_id, old.source_locator, old.evidence_excerpt,
                        old.paper_year, old.shift, old.question_number, old.difficulty,
                        old.valid_from, old.valid_until, old.review_due_at, old.stream_id);

  if v_content_changed then
    if old.status not in ('DRAFT', 'REJECTED') then
      perform private.fail('QUESTION_LOCKED', jsonb_build_object('status', old.status,
        'hint', 'Reopen the question as a draft before editing; existing attempts keep their snapshot.'));
    end if;
    if new.stream_id <> old.stream_id then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"stream cannot change"}');
    end if;
    new.content_version := old.content_version + 1;
    new.last_edited_by := coalesce(auth.uid(), new.last_edited_by);
    -- an edited rejected question goes back to draft
    if old.status = 'REJECTED' and not v_workflow then
      new.status := 'DRAFT';
    end if;
  end if;

  if not v_workflow and (
       new.status is distinct from old.status
    or new.verification_state is distinct from old.verification_state
    or new.approved_by is distinct from old.approved_by
    or new.approved_at is distinct from old.approved_at
    or new.reviewed_by is distinct from old.reviewed_by
    or new.is_synthetic is distinct from old.is_synthetic
    or new.created_by is distinct from old.created_by) then
    -- allowed: implicit REJECTED -> DRAFT on edit (set above)
    if not (old.status = 'REJECTED' and new.status = 'DRAFT' and v_content_changed
            and new.verification_state = old.verification_state
            and new.approved_by is not distinct from old.approved_by
            and new.created_by = old.created_by and new.is_synthetic = old.is_synthetic) then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"status fields change only through review RPCs"}');
    end if;
  end if;
  return new;
end $$;

create trigger questions_guard before insert or update on public.questions
  for each row execute function private.tg_questions_guard();

-- Answer keys are append-only: only `superseded_at` may be set, once.
create or replace function private.tg_answer_keys_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then
    if current_user = 'postgres' then return old; end if; -- maintenance / cascade by owner only
    perform private.fail('IMMUTABLE_RECORD', '{"table":"question_answer_keys"}');
  end if;
  if (new.question_id, new.answer_version, new.correct_option_id, new.key_source_id, new.key_status, new.effective_at, new.created_by)
     is distinct from
     (old.question_id, old.answer_version, old.correct_option_id, old.key_source_id, old.key_status, old.effective_at, old.created_by)
     or (old.superseded_at is not null and new.superseded_at is distinct from old.superseded_at) then
    perform private.fail('IMMUTABLE_RECORD', '{"table":"question_answer_keys"}');
  end if;
  return new;
end $$;
create trigger answer_keys_guard before update or delete on public.question_answer_keys
  for each row execute function private.tg_answer_keys_guard();

-- Pattern versions are immutable once approved (except closing effective_to).
create or replace function private.tg_pattern_guard() returns trigger
language plpgsql as $$
declare v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    if not v_workflow and new.approved_at is not null then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"patterns are approved through admin_approve_pattern"}');
    end if;
    new.created_by := coalesce(auth.uid(), new.created_by);
    return new;
  end if;
  if tg_op = 'DELETE' then
    if old.approved_at is not null then
      perform private.fail('PATTERN_LOCKED', '{}');
    end if;
    return old;
  end if;
  if old.approved_at is not null then
    if (to_jsonb(new) - 'effective_to') is distinct from (to_jsonb(old) - 'effective_to') then
      perform private.fail('PATTERN_LOCKED', '{"hint":"create a new pattern version"}');
    end if;
  elsif not v_workflow and (new.approved_at is distinct from old.approved_at or new.approved_by is distinct from old.approved_by) then
    perform private.fail('WORKFLOW_VIOLATION', '{"reason":"patterns are approved through admin_approve_pattern"}');
  end if;
  return new;
end $$;
create trigger pattern_guard before insert or update or delete on public.stream_pattern_versions
  for each row execute function private.tg_pattern_guard();

create or replace function private.tg_sections_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_pattern uuid := coalesce(new.pattern_version_id, old.pattern_version_id);
begin
  if exists (select 1 from public.stream_pattern_versions p where p.id = v_pattern and p.approved_at is not null) then
    perform private.fail('PATTERN_LOCKED', '{}');
  end if;
  if tg_op in ('INSERT','UPDATE') and not exists (
      select 1 from public.stream_sections s join public.stream_pattern_versions p on p.stream_id = s.stream_id
      where s.id = new.stream_section_id and p.id = new.pattern_version_id) then
    perform private.fail('SECTION_STREAM_MISMATCH', '{}');
  end if;
  return coalesce(new, old);
end $$;
create trigger sections_guard before insert or update or delete on public.exam_sections
  for each row execute function private.tg_sections_guard();

-- Stream status / publication / review release only via RPCs.
create or replace function private.tg_streams_guard() returns trigger
language plpgsql as $$
declare v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    if not v_workflow and (new.status <> 'DRAFT' or new.active_pattern_version_id is not null
                           or new.is_synthetic or new.published_at is not null) then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"streams start as DRAFT"}');
    end if;
    return new;
  end if;
  if not v_workflow and (
       new.status is distinct from old.status
    or new.active_pattern_version_id is distinct from old.active_pattern_version_id
    or new.published_at is distinct from old.published_at
    or new.published_by is distinct from old.published_by
    or new.review_released_at is distinct from old.review_released_at
    or new.is_synthetic is distinct from old.is_synthetic) then
    perform private.fail('WORKFLOW_VIOLATION', '{"reason":"stream status changes only through RPCs"}');
  end if;
  if not v_workflow and old.status = 'PUBLISHED' then
    perform private.fail('STREAM_LOCKED', '{"hint":"move the stream back to REVIEW before editing"}');
  end if;
  return new;
end $$;
create trigger streams_guard before insert or update on public.exam_streams
  for each row execute function private.tg_streams_guard();

create or replace function private.tg_topics_guard() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    if not v_workflow and new.status <> 'DRAFT' then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"topics start as DRAFT"}');
    end if;
  elsif not v_workflow and new.status is distinct from old.status then
    perform private.fail('WORKFLOW_VIOLATION', '{"reason":"topic status changes only through admin_set_topic_status"}');
  end if;
  if new.parent_id is not null and not exists (
      select 1 from public.syllabus_topics t where t.id = new.parent_id and t.stream_id = new.stream_id) then
    perform private.fail('TOPIC_PARENT_MISMATCH', '{}');
  end if;
  if new.stream_section_id is not null and not exists (
      select 1 from public.stream_sections s where s.id = new.stream_section_id and s.stream_id = new.stream_id) then
    perform private.fail('SECTION_STREAM_MISMATCH', '{}');
  end if;
  return new;
end $$;
create trigger topics_guard before insert or update on public.syllabus_topics
  for each row execute function private.tg_topics_guard();

create or replace function private.tg_notes_guard() returns trigger
language plpgsql as $$
declare v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    new.last_edited_by := new.created_by;
    if not v_workflow and (new.status <> 'DRAFT' or new.is_synthetic) then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"notes start as DRAFT"}');
    end if;
    return new;
  end if;
  if not v_workflow then
    if (new.status, new.reviewed_by, new.published_at, new.version, new.is_synthetic, new.retracted_reason, new.last_reviewed_at)
       is distinct from
       (old.status, old.reviewed_by, old.published_at, old.version, old.is_synthetic, old.retracted_reason, old.last_reviewed_at) then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"note status changes only through RPCs"}');
    end if;
    if old.status in ('IN_REVIEW', 'PUBLISHED') then
      perform private.fail('NOTE_LOCKED', '{"hint":"withdraw to draft before editing"}');
    end if;
    new.last_edited_by := coalesce(auth.uid(), new.last_edited_by);
  end if;
  return new;
end $$;
create trigger notes_guard before insert or update on public.short_notes
  for each row execute function private.tg_notes_guard();

-- Sources are immutable evidence; only notes / rights_status may change.
create or replace function private.tg_sources_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    if new.is_synthetic and coalesce(current_setting('app.workflow', true), '') <> 'on'
       and current_user <> 'postgres' then
      perform private.fail('WORKFLOW_VIOLATION', '{"reason":"synthetic fixtures are loaded only by the seed script"}');
    end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    perform private.fail('IMMUTABLE_RECORD', '{"table":"sources"}');
  end if;
  if (to_jsonb(new) - 'notes' - 'rights_status') is distinct from (to_jsonb(old) - 'notes' - 'rights_status') then
    perform private.fail('IMMUTABLE_RECORD', '{"table":"sources","hint":"register a new source instead"}');
  end if;
  return new;
end $$;
create trigger sources_guard before insert or update or delete on public.sources
  for each row execute function private.tg_sources_guard();

create or replace function private.tg_research_guard() returns trigger
language plpgsql as $$
declare v_workflow boolean := coalesce(current_setting('app.workflow', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    new.created_by := coalesce(auth.uid(), new.created_by);
    if not v_workflow and new.status <> 'RESEARCH_DRAFT' then
      perform private.fail('WORKFLOW_VIOLATION', '{}');
    end if;
  elsif not v_workflow and (new.status, new.reviewer_id, new.promoted_question_id)
        is distinct from (old.status, old.reviewer_id, old.promoted_question_id) then
    perform private.fail('WORKFLOW_VIOLATION', '{"reason":"research draft status changes only through admin_review_research_draft"}');
  elsif not v_workflow and old.status in ('PROMOTED', 'REJECTED') then
    perform private.fail('IMMUTABLE_RECORD', '{"table":"research_drafts"}');
  end if;
  return new;
end $$;
create trigger research_guard before insert or update on public.research_drafts
  for each row execute function private.tg_research_guard();

-- ---------------------------------------------------------------------------
-- Privileges: start from zero, then grant precisely.
-- ---------------------------------------------------------------------------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on functions from anon, authenticated, public;
alter default privileges in schema public revoke all on sequences from anon, authenticated;

-- Student-facing reads (rows still filtered by RLS)
grant select on public.profiles, public.exam_streams, public.stream_sections,
  public.stream_pattern_versions, public.exam_sections, public.syllabus_topics,
  public.short_notes, public.note_bookmarks, public.student_streams,
  public.exam_attempts, public.attempt_responses, public.reported_questions,
  public.question_attempt_history, public.user_roles, public.sources
  to authenticated;
grant update (display_name, district, preferred_language) on public.profiles to authenticated;
grant delete on public.student_streams, public.note_bookmarks to authenticated;
grant insert (question_id, attempt_id, category, comment, evidence_url) on public.reported_questions to authenticated;

-- Admin-only tables (RLS restricts to admin roles)
grant select on public.questions, public.question_answer_keys, public.question_review_events,
  public.attempt_questions, public.research_drafts, public.integrity_events,
  public.audit_logs, public.app_settings, public.import_batches
  to authenticated;

-- Content admin draft editing: content columns only (status columns excluded).
grant insert (source_type, title, publisher, url, published_on, accessed_at, file_path, sha256,
              page_or_locator, rights_status, notes) on public.sources to authenticated;
grant update (notes, rights_status) on public.sources to authenticated;
grant insert (slug, name, recruitment_name, post_name, notification_number, notification_date, source_id)
  on public.exam_streams to authenticated;
grant update (name, recruitment_name, post_name, notification_number, notification_date, source_id)
  on public.exam_streams to authenticated;
grant insert (stream_id, key, name) on public.stream_sections to authenticated;
grant update (name) on public.stream_sections to authenticated;
grant insert (stream_id, version, stage_name, duration_seconds, total_questions, total_marks, correct_marks,
              wrong_penalty, unanswered_marks, qualifying_rule, language_config, allow_repeat_questions,
              integrity_auto_submit_after, practice_explanations, review_release, source_id, source_locator,
              effective_from, effective_to)
  on public.stream_pattern_versions to authenticated;
grant update (stage_name, duration_seconds, total_questions, total_marks, correct_marks, wrong_penalty,
              unanswered_marks, qualifying_rule, language_config, allow_repeat_questions,
              integrity_auto_submit_after, practice_explanations, review_release, source_id, source_locator,
              effective_from, effective_to)
  on public.stream_pattern_versions to authenticated;
grant delete on public.stream_pattern_versions to authenticated;
grant insert (pattern_version_id, stream_section_id, question_count, marks_per_correct, wrong_penalty, display_order),
      update (question_count, marks_per_correct, wrong_penalty, display_order), delete
  on public.exam_sections to authenticated;
grant insert (stream_id, parent_id, stream_section_id, name, description, source_id, source_locator, sort_order),
      update (parent_id, stream_section_id, name, description, source_id, source_locator, sort_order)
  on public.syllabus_topics to authenticated;
grant insert (stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation, difficulty,
              source_id, source_locator, evidence_excerpt, paper_year, shift, question_number,
              valid_from, valid_until, review_due_at),
      update (topic_id, stream_section_id, content_type, question_text, options, explanation, difficulty,
              source_id, source_locator, evidence_excerpt, paper_year, shift, question_number,
              valid_from, valid_until, review_due_at)
  on public.questions to authenticated;
grant insert (stream_id, topic_id, language, title, body_markdown, source_id, source_locator),
      update (topic_id, language, title, body_markdown, source_id, source_locator)
  on public.short_notes to authenticated;
grant insert (stream_id, topic_id, draft_payload, source_id, source_locator, evidence_excerpt, extraction_method),
      update (topic_id, draft_payload, source_locator, evidence_excerpt)
  on public.research_drafts to authenticated;

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- profiles
create policy profiles_self_select on public.profiles for select to authenticated
  using (id = auth.uid() or private.is_admin());
create policy profiles_self_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- user_roles: see own grants; super admins see all. Writes only via RPC.
create policy user_roles_select on public.user_roles for select to authenticated
  using (user_id = auth.uid() or private.is_super_admin());

-- app_settings
create policy app_settings_admin_select on public.app_settings for select to authenticated
  using (private.is_admin());

-- sources: admins; students only those backing published streams/notes/patterns
create policy sources_admin_select on public.sources for select to authenticated
  using (
    private.is_admin()
    or exists (select 1 from public.exam_streams s where s.source_id = sources.id and s.status = 'PUBLISHED')
    or exists (select 1 from public.short_notes n where n.source_id = sources.id and n.status = 'PUBLISHED')
    or exists (select 1 from public.stream_pattern_versions p join public.exam_streams s on s.active_pattern_version_id = p.id
               where p.source_id = sources.id and s.status = 'PUBLISHED')
  );
create policy sources_content_insert on public.sources for insert to authenticated
  with check (private.can_edit_content());
create policy sources_content_update on public.sources for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- exam_streams
create policy streams_select on public.exam_streams for select to authenticated
  using (status in ('PUBLISHED', 'ARCHIVED') or private.is_admin());
create policy streams_insert on public.exam_streams for insert to authenticated
  with check (private.can_edit_content());
create policy streams_update on public.exam_streams for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- stream_sections
create policy stream_sections_select on public.stream_sections for select to authenticated
  using (private.is_admin() or exists (select 1 from public.exam_streams s
         where s.id = stream_sections.stream_id and s.status in ('PUBLISHED','ARCHIVED')));
create policy stream_sections_write on public.stream_sections for insert to authenticated
  with check (private.can_edit_content());
create policy stream_sections_update on public.stream_sections for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- patterns & sections: students see approved patterns of published streams
create policy patterns_select on public.stream_pattern_versions for select to authenticated
  using (private.is_admin() or (approved_at is not null and exists (
    select 1 from public.exam_streams s where s.id = stream_pattern_versions.stream_id and s.status in ('PUBLISHED','ARCHIVED'))));
create policy patterns_insert on public.stream_pattern_versions for insert to authenticated
  with check (private.can_edit_content());
create policy patterns_update on public.stream_pattern_versions for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());
create policy patterns_delete on public.stream_pattern_versions for delete to authenticated
  using (private.can_edit_content());

create policy exam_sections_select on public.exam_sections for select to authenticated
  using (private.is_admin() or exists (
    select 1 from public.stream_pattern_versions p join public.exam_streams s on s.id = p.stream_id
    where p.id = exam_sections.pattern_version_id and p.approved_at is not null and s.status in ('PUBLISHED','ARCHIVED')));
create policy exam_sections_insert on public.exam_sections for insert to authenticated
  with check (private.can_edit_content());
create policy exam_sections_update on public.exam_sections for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());
create policy exam_sections_delete on public.exam_sections for delete to authenticated
  using (private.can_edit_content());

-- syllabus_topics
create policy topics_select on public.syllabus_topics for select to authenticated
  using (private.is_admin() or (status = 'ACTIVE' and exists (
    select 1 from public.exam_streams s where s.id = syllabus_topics.stream_id and s.status = 'PUBLISHED')));
create policy topics_insert on public.syllabus_topics for insert to authenticated
  with check (private.can_edit_content());
create policy topics_update on public.syllabus_topics for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- questions: content staff only. Students never read this table.
create policy questions_staff_select on public.questions for select to authenticated
  using (private.can_read_content());
create policy questions_insert on public.questions for insert to authenticated
  with check (private.can_edit_content());
create policy questions_update on public.questions for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- answer keys: content staff read only; writes via RPC
create policy answer_keys_staff_select on public.question_answer_keys for select to authenticated
  using (private.can_read_content());

create policy review_events_staff_select on public.question_review_events for select to authenticated
  using (private.can_read_content());

-- student_streams: own rows; can only select published streams
create policy student_streams_own_select on public.student_streams for select to authenticated
  using (student_id = auth.uid() or private.is_admin());
create policy student_streams_own_insert on public.student_streams for insert to authenticated
  with check (student_id = auth.uid() and exists (
    select 1 from public.exam_streams s where s.id = student_streams.stream_id and s.status = 'PUBLISHED'));
create policy student_streams_own_delete on public.student_streams for delete to authenticated
  using (student_id = auth.uid());

create policy qah_own_select on public.question_attempt_history for select to authenticated
  using (student_id = auth.uid());

-- attempts
create policy attempts_select on public.exam_attempts for select to authenticated
  using (student_id = auth.uid() or private.is_admin());
create policy attempt_questions_staff_select on public.attempt_questions for select to authenticated
  using (private.can_read_content());
create policy attempt_responses_select on public.attempt_responses for select to authenticated
  using (exists (select 1 from public.exam_attempts a where a.id = attempt_responses.attempt_id
                 and (a.student_id = auth.uid() or private.is_admin())));

-- notes
create policy notes_select on public.short_notes for select to authenticated
  using (private.is_admin() or (status = 'PUBLISHED' and exists (
    select 1 from public.exam_streams s where s.id = short_notes.stream_id and s.status = 'PUBLISHED')));
create policy notes_insert on public.short_notes for insert to authenticated
  with check (private.can_edit_content());
create policy notes_update on public.short_notes for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

create policy bookmarks_own_select on public.note_bookmarks for select to authenticated
  using (student_id = auth.uid());
create policy bookmarks_own_insert on public.note_bookmarks for insert to authenticated
  with check (student_id = auth.uid() and exists (
    select 1 from public.short_notes n where n.id = note_bookmarks.note_id and n.status = 'PUBLISHED'));
create policy bookmarks_own_delete on public.note_bookmarks for delete to authenticated
  using (student_id = auth.uid());

-- reports: student creates for a question that appeared in their own attempt
create policy reports_select on public.reported_questions for select to authenticated
  using (student_id = auth.uid() or private.is_admin());
create policy reports_insert on public.reported_questions for insert to authenticated
  with check (
    student_id = auth.uid()
    and exists (select 1 from public.attempt_questions aq join public.exam_attempts a on a.id = aq.attempt_id
                where aq.question_id = reported_questions.question_id and a.student_id = auth.uid()
                  and (reported_questions.attempt_id is null or a.id = reported_questions.attempt_id))
  );

-- research drafts: content staff
create policy research_select on public.research_drafts for select to authenticated
  using (private.can_read_content());
create policy research_insert on public.research_drafts for insert to authenticated
  with check (private.can_edit_content());
create policy research_update on public.research_drafts for update to authenticated
  using (private.can_edit_content()) with check (private.can_edit_content());

-- integrity events: admins read; inserts via RPC
create policy integrity_admin_select on public.integrity_events for select to authenticated
  using (private.is_admin() or student_id = auth.uid());

-- audit logs: super admins only
create policy audit_super_select on public.audit_logs for select to authenticated
  using (private.is_super_admin());

create policy import_batches_select on public.import_batches for select to authenticated
  using (private.can_read_content());

-- `reported_questions.student_id` defaults to the caller.
alter table public.reported_questions alter column student_id set default auth.uid();
alter table public.student_streams alter column student_id set default auth.uid();
alter table public.note_bookmarks alter column student_id set default auth.uid();
grant insert (stream_id) on public.student_streams to authenticated;
grant insert (note_id) on public.note_bookmarks to authenticated;

-- private helpers callable by RLS from the authenticated role
grant execute on all functions in schema private to authenticated, service_role;
