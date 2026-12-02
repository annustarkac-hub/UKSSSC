-- =============================================================================
-- Admin workflow RPCs. Every function:
--   * verifies the caller's role server-side (private.require_role);
--   * records a reason in the audit trail (app.audit_reason);
--   * enforces provenance invariants before any status transition.
-- Students cannot execute any of these (EXECUTE granted to authenticated, but
-- each function checks role membership from user_roles).
-- =============================================================================

create or replace function private.begin_workflow(p_reason text) returns void
language plpgsql as $$
begin
  perform set_config('app.workflow', 'on', true);
  perform set_config('app.audit_reason', coalesce(p_reason, ''), true);
end $$;

create or replace function private.end_workflow() returns void
language plpgsql as $$
begin
  perform set_config('app.workflow', '', true);
end $$;

create or replace function private.require_reason(p_reason text) returns void
language plpgsql as $$
begin
  if coalesce(btrim(p_reason), '') = '' or char_length(p_reason) < 5 then
    perform private.fail('REASON_REQUIRED', '{"min_length":5}');
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Roles
-- ---------------------------------------------------------------------------
create or replace function public.admin_grant_role(p_user_id uuid, p_role public.admin_role, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['SUPER_ADMIN']::admin_role[]);
begin
  perform private.require_reason(p_reason);
  if not exists (select 1 from auth.users where id = p_user_id) then
    perform private.fail('USER_NOT_FOUND', '{}');
  end if;
  perform private.begin_workflow(p_reason);
  insert into user_roles(user_id, role, granted_by, reason)
  values (p_user_id, p_role, v_actor, p_reason)
  on conflict (user_id, role) where revoked_at is null do nothing;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_revoke_role(p_user_id uuid, p_role public.admin_role, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['SUPER_ADMIN']::admin_role[]);
begin
  perform private.require_reason(p_reason);
  if p_role = 'SUPER_ADMIN' and (select count(*) from user_roles where role = 'SUPER_ADMIN' and revoked_at is null) <= 1
     and exists (select 1 from user_roles where user_id = p_user_id and role = 'SUPER_ADMIN' and revoked_at is null) then
    perform private.fail('LAST_SUPER_ADMIN', '{}');
  end if;
  perform private.begin_workflow(p_reason);
  update user_roles set revoked_at = now(), revoked_by = v_actor, reason = p_reason
  where user_id = p_user_id and role = p_role and revoked_at is null;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_set_setting(p_key text, p_value jsonb, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['SUPER_ADMIN']::admin_role[]);
begin
  perform private.require_reason(p_reason);
  if not exists (select 1 from app_settings where key = p_key) then
    perform private.fail('UNKNOWN_SETTING', jsonb_build_object('key', p_key));
  end if;
  perform private.begin_workflow(p_reason);
  update app_settings set value = p_value, updated_by = v_actor, updated_at = now() where key = p_key;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- Caller's own role list (for UI convenience only; never used as authorization).
create or replace function public.my_admin_roles() returns text[]
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(array_agg(role::text order by role), '{}') from user_roles
  where user_id = auth.uid() and revoked_at is null
$$;

-- ---------------------------------------------------------------------------
-- Maker-checker helper
-- ---------------------------------------------------------------------------
create or replace function private.assert_distinct_reviewer(p_maker uuid, p_editor uuid) returns void
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if private.setting_bool('require_distinct_reviewer', true)
     and (auth.uid() = p_maker or auth.uid() = p_editor) then
    perform private.fail('SELF_APPROVAL_NOT_ALLOWED', '{"setting":"require_distinct_reviewer"}');
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Pattern approval
-- ---------------------------------------------------------------------------
create or replace function private.pattern_problems(p_pattern_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  p stream_pattern_versions%rowtype;
  v_problems jsonb := '[]'::jsonb;
  v_sum int;
begin
  select * into p from stream_pattern_versions where id = p_pattern_id;
  if not found then return '["PATTERN_NOT_FOUND"]'::jsonb; end if;
  select coalesce(sum(question_count), 0) into v_sum from exam_sections where pattern_version_id = p_pattern_id;
  if v_sum <> p.total_questions then
    v_problems := v_problems || jsonb_build_object('code', 'SECTION_COUNT_MISMATCH', 'sections_total', v_sum, 'pattern_total', p.total_questions);
  end if;
  if p.source_id is null or coalesce(btrim(p.source_locator), '') = '' then
    v_problems := v_problems || '{"code":"PATTERN_SOURCE_MISSING"}'::jsonb;
  elsif exists (select 1 from sources s where s.id = p.source_id and s.source_type not in
                ('OFFICIAL_NOTIFICATION','OFFICIAL_SYLLABUS','OFFICIAL_CORRIGENDUM','SYNTHETIC_TEST_FIXTURE')) then
    v_problems := v_problems || '{"code":"PATTERN_SOURCE_NOT_OFFICIAL"}'::jsonb;
  end if;
  if p.correct_marks is null then
    v_problems := v_problems || '{"code":"CORRECT_MARKS_NOT_SPECIFIED"}'::jsonb;
  end if;
  if p.wrong_penalty is null then
    v_problems := v_problems || '{"code":"WRONG_PENALTY_NOT_SPECIFIED","hint":"enter 0 only if the notification states no negative marking"}'::jsonb;
  end if;
  return v_problems;
end $$;

create or replace function public.admin_approve_pattern(p_pattern_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['REVIEWER']::admin_role[]);
  p stream_pattern_versions%rowtype;
  v_problems jsonb;
begin
  perform private.require_reason(p_reason);
  select * into p from stream_pattern_versions where id = p_pattern_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if p.approved_at is not null then return jsonb_build_object('ok', true, 'already_approved', true); end if;
  perform private.assert_distinct_reviewer(p.created_by, p.created_by);
  v_problems := private.pattern_problems(p_pattern_id);
  if jsonb_array_length(v_problems) > 0 then
    perform private.fail('PATTERN_INCOMPLETE', jsonb_build_object('problems', v_problems));
  end if;
  perform private.begin_workflow(p_reason);
  update stream_pattern_versions set approved_at = now(), approved_by = v_actor where id = p_pattern_id;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- Make an approved pattern the active one for its stream (stream must not be PUBLISHED
-- or the switch is itself the audited "pattern revision" action).
create or replace function public.admin_activate_pattern(p_pattern_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['REVIEWER']::admin_role[]);
  p stream_pattern_versions%rowtype;
begin
  perform private.require_reason(p_reason);
  select * into p from stream_pattern_versions where id = p_pattern_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if p.approved_at is null then perform private.fail('PATTERN_NOT_VERIFIED', '{}'); end if;
  perform private.begin_workflow(p_reason);
  update exam_streams set active_pattern_version_id = p_pattern_id where id = p.stream_id;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------------
-- Topics
-- ---------------------------------------------------------------------------
create or replace function public.admin_set_topic_status(p_topic_id uuid, p_status public.topic_status, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['REVIEWER']::admin_role[]);
begin
  perform private.require_reason(p_reason);
  perform private.begin_workflow(p_reason);
  update syllabus_topics set status = p_status where id = p_topic_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
exception when check_violation then
  perform private.fail('TOPIC_INCOMPLETE', '{"hint":"an ACTIVE topic needs a source and a section"}');
end $$;

-- ---------------------------------------------------------------------------
-- Streams
-- ---------------------------------------------------------------------------
create or replace function private.stream_publish_problems(p_stream_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  s exam_streams%rowtype;
  v_problems jsonb := '[]'::jsonb;
begin
  select * into s from exam_streams where id = p_stream_id;
  if not found then return '[{"code":"NOT_FOUND"}]'::jsonb; end if;
  if s.source_id is null then
    v_problems := v_problems || '{"code":"STREAM_SOURCE_MISSING"}'::jsonb;
  elsif exists (select 1 from sources x where x.id = s.source_id and x.source_type not in
               ('OFFICIAL_NOTIFICATION','OFFICIAL_CORRIGENDUM','SYNTHETIC_TEST_FIXTURE')) then
    v_problems := v_problems || '{"code":"STREAM_SOURCE_NOT_NOTIFICATION"}'::jsonb;
  end if;
  if s.active_pattern_version_id is null then
    v_problems := v_problems || '{"code":"NO_ACTIVE_PATTERN"}'::jsonb;
  elsif not exists (select 1 from stream_pattern_versions p where p.id = s.active_pattern_version_id and p.approved_at is not null) then
    v_problems := v_problems || '{"code":"PATTERN_NOT_VERIFIED"}'::jsonb;
  else
    -- each configured section must have at least one ACTIVE topic
    v_problems := v_problems || coalesce((
      select jsonb_agg(jsonb_build_object('code', 'SECTION_WITHOUT_ACTIVE_TOPIC', 'stream_section_id', es.stream_section_id))
      from exam_sections es
      where es.pattern_version_id = s.active_pattern_version_id
        and not exists (select 1 from syllabus_topics t where t.stream_section_id = es.stream_section_id and t.status = 'ACTIVE')
    ), '[]'::jsonb);
  end if;
  return v_problems;
end $$;

create or replace function public.admin_set_stream_status(p_stream_id uuid, p_status public.stream_status, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := auth.uid();
  s exam_streams%rowtype;
  v_problems jsonb;
begin
  perform private.require_reason(p_reason);
  select * into s from exam_streams where id = p_stream_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;

  if p_status = 'PUBLISHED' then
    perform private.require_role(array['REVIEWER']::admin_role[]);
    v_problems := private.stream_publish_problems(p_stream_id);
    if jsonb_array_length(v_problems) > 0 then
      perform private.fail('STREAM_NOT_PUBLISHABLE', jsonb_build_object('problems', v_problems));
    end if;
  elsif p_status = 'ARCHIVED' then
    perform private.require_role(array['SUPER_ADMIN']::admin_role[]);
  else -- DRAFT / REVIEW
    perform private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  end if;

  perform private.begin_workflow(p_reason);
  update exam_streams set status = p_status,
    published_at = case when p_status = 'PUBLISHED' then now() else published_at end,
    published_by = case when p_status = 'PUBLISHED' then v_actor else published_by end
  where id = p_stream_id;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_publish_stream_problems(p_stream_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  return private.stream_publish_problems(p_stream_id);
end $$;

create or replace function public.admin_release_review(p_stream_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['REVIEWER']::admin_role[]);
  perform private.require_reason(p_reason);
  perform private.begin_workflow(p_reason);
  update exam_streams set review_released_at = now() where id = p_stream_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------------
-- Answer keys (versioned, append-only)
-- ---------------------------------------------------------------------------
create or replace function public.admin_set_answer_key(
  p_question_id uuid, p_correct_option_id uuid, p_key_status public.key_status,
  p_key_source_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  q questions%rowtype;
  v_next int;
begin
  perform private.require_reason(p_reason);
  select * into q from questions where id = p_question_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if not exists (select 1 from jsonb_array_elements(q.options) o where (o->>'id')::uuid = p_correct_option_id) then
    perform private.fail('OPTION_NOT_IN_QUESTION', '{}');
  end if;
  if q.content_type = 'OFFICIAL_PYQ' and p_key_status in ('FINAL','REVISED_FINAL') and (
       p_key_source_id is null or not exists (select 1 from sources s where s.id = p_key_source_id
         and s.source_type in ('OFFICIAL_ANSWER_KEY','SYNTHETIC_TEST_FIXTURE'))) then
    perform private.fail('PYQ_KEY_SOURCE_REQUIRED', '{"hint":"FINAL PYQ keys must cite an official answer-key source"}');
  end if;
  -- APPROVED questions can only receive a revised key (FINAL/REVISED_FINAL) from a reviewer
  if q.status = 'APPROVED' and not private.can_review() then
    perform private.fail('FORBIDDEN', '{"reason":"revising a live answer key requires REVIEWER"}');
  end if;
  perform private.begin_workflow(p_reason);
  select coalesce(max(answer_version), 0) + 1 into v_next from question_answer_keys where question_id = p_question_id;
  update question_answer_keys set superseded_at = now() where question_id = p_question_id and superseded_at is null;
  insert into question_answer_keys(question_id, answer_version, correct_option_id, key_source_id, key_status, reason, created_by,
                                   approved_by)
  values (p_question_id, v_next, p_correct_option_id, p_key_source_id, p_key_status, p_reason, v_actor,
          case when q.status = 'APPROVED' then v_actor end);
  insert into question_review_events(question_id, actor_id, event_type, old_value, new_value, reason)
  values (p_question_id, v_actor, 'ANSWER_KEY_VERSION', jsonb_build_object('answer_version', v_next - 1),
          jsonb_build_object('answer_version', v_next, 'key_status', p_key_status), p_reason);
  perform private.end_workflow();
  return jsonb_build_object('ok', true, 'answer_version', v_next);
end $$;

-- ---------------------------------------------------------------------------
-- Question review workflow
-- ---------------------------------------------------------------------------
create or replace function private.question_problems(p_question_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  q questions%rowtype;
  v jsonb := '[]'::jsonb;
  k question_answer_keys%rowtype;
  t syllabus_topics%rowtype;
  src sources%rowtype;
begin
  select * into q from questions where id = p_question_id;
  if not found then return '[{"code":"NOT_FOUND"}]'::jsonb; end if;
  select * into src from sources where id = q.source_id;
  if coalesce(btrim(q.source_locator), '') = '' then v := v || '{"code":"SOURCE_LOCATOR_MISSING"}'::jsonb; end if;
  if q.topic_id is null then
    v := v || '{"code":"TOPIC_MISSING"}'::jsonb;
  else
    select * into t from syllabus_topics where id = q.topic_id;
    if t.stream_id <> q.stream_id then v := v || '{"code":"TOPIC_STREAM_MISMATCH"}'::jsonb; end if;
    if t.status <> 'ACTIVE' then v := v || '{"code":"TOPIC_NOT_ACTIVE"}'::jsonb; end if;
    if q.stream_section_id is distinct from t.stream_section_id then v := v || '{"code":"SECTION_TOPIC_MISMATCH"}'::jsonb; end if;
  end if;
  select * into k from question_answer_keys where question_id = q.id and superseded_at is null;
  if not found then
    v := v || '{"code":"ANSWER_KEY_MISSING"}'::jsonb;
  elsif not exists (select 1 from jsonb_array_elements(q.options) o where (o->>'id')::uuid = k.correct_option_id) then
    v := v || '{"code":"ANSWER_KEY_OPTION_INVALID"}'::jsonb;
  end if;
  if q.explanation is null or q.explanation = '{}'::jsonb
     or not exists (select 1 from jsonb_each_text(q.explanation) e where btrim(e.value) <> '') then
    v := v || '{"code":"EXPLANATION_MISSING"}'::jsonb;
  end if;
  if q.content_type = 'OFFICIAL_PYQ' then
    if src.source_type not in ('OFFICIAL_QUESTION_PAPER', 'SYNTHETIC_TEST_FIXTURE') then
      v := v || '{"code":"PYQ_SOURCE_NOT_OFFICIAL_PAPER"}'::jsonb;
    end if;
    if q.paper_year is null or q.question_number is null then
      v := v || '{"code":"PYQ_LOCATOR_INCOMPLETE"}'::jsonb;
    end if;
    if src.rights_status = 'UNKNOWN' or src.rights_status = 'LINK_ONLY' then
      v := v || '{"code":"PYQ_REPRODUCTION_RIGHTS_UNCLEAR","hint":"link to the official paper instead of reproducing it"}'::jsonb;
    end if;
  end if;
  if q.content_type = 'CURRENT_AFFAIRS' and (q.valid_from is null or q.review_due_at is null) then
    v := v || '{"code":"CURRENT_AFFAIRS_DATES_MISSING"}'::jsonb;
  end if;
  if q.is_synthetic is distinct from src.is_synthetic then
    v := v || '{"code":"SYNTHETIC_FLAG_MISMATCH"}'::jsonb;
  end if;
  return v;
end $$;

create or replace function public.admin_question_problems(p_question_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  return private.question_problems(p_question_id);
end $$;

create or replace function public.admin_submit_question(p_question_id uuid, p_reason text default 'Submitted for review')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['CONTENT_ADMIN']::admin_role[]);
  q questions%rowtype;
  v_problems jsonb;
begin
  select * into q from questions where id = p_question_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if q.status not in ('DRAFT', 'REJECTED') then
    perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', q.status, 'to', 'IN_REVIEW'));
  end if;
  v_problems := private.question_problems(p_question_id);
  if jsonb_array_length(v_problems) > 0 then
    perform private.fail('QUESTION_INCOMPLETE', jsonb_build_object('problems', v_problems));
  end if;
  perform private.begin_workflow(p_reason);
  update questions set status = 'IN_REVIEW' where id = p_question_id;
  insert into question_review_events(question_id, actor_id, event_type, old_value, new_value, reason)
  values (p_question_id, v_actor, 'SUBMITTED', jsonb_build_object('status', q.status), '{"status":"IN_REVIEW"}', p_reason);
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- Reviewer decision. `p_checklist` must confirm every evidence item.
create or replace function public.admin_review_question(
  p_question_id uuid, p_decision text, p_reason text, p_checklist jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['REVIEWER']::admin_role[]);
  q questions%rowtype;
  v_problems jsonb;
  v_required text[] := array['source_matches', 'answer_verified', 'explanation_reviewed', 'topic_mapping_correct', 'language_checked'];
  v_missing text[];
begin
  perform private.require_reason(p_reason);
  if p_decision not in ('APPROVE', 'REJECT') then
    perform private.fail('INVALID_DECISION', '{}');
  end if;
  select * into q from questions where id = p_question_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if q.status <> 'IN_REVIEW' then
    perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', q.status, 'expected', 'IN_REVIEW'));
  end if;

  perform private.begin_workflow(p_reason);
  if p_decision = 'APPROVE' then
    perform private.assert_distinct_reviewer(q.created_by, q.last_edited_by);
    select array_agg(x) into v_missing from unnest(v_required) x
      where coalesce((p_checklist->>x)::boolean, false) = false;
    if v_missing is not null then
      perform private.fail('CHECKLIST_INCOMPLETE', jsonb_build_object('missing', v_missing));
    end if;
    v_problems := private.question_problems(p_question_id);
    if jsonb_array_length(v_problems) > 0 then
      perform private.fail('QUESTION_INCOMPLETE', jsonb_build_object('problems', v_problems));
    end if;
    update question_answer_keys set approved_by = v_actor
      where question_id = p_question_id and superseded_at is null and approved_by is null;
    update questions set status = 'APPROVED', verification_state = 'VERIFIED',
      reviewed_by = v_actor, approved_by = v_actor, approved_at = now()
    where id = p_question_id;
  else
    update questions set status = 'REJECTED', verification_state = 'UNVERIFIED', reviewed_by = v_actor
    where id = p_question_id;
  end if;
  insert into question_review_events(question_id, actor_id, event_type, old_value, new_value, reason)
  values (p_question_id, v_actor, p_decision, jsonb_build_object('status', q.status),
          jsonb_build_object('status', case when p_decision = 'APPROVE' then 'APPROVED' else 'REJECTED' end,
                             'checklist', p_checklist, 'content_version', q.content_version), p_reason);
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- Retire (revoke) a question: it is excluded from all future papers immediately.
-- Finalized attempts keep their frozen snapshot.
create or replace function public.admin_retire_question(p_question_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['REVIEWER']::admin_role[]);
  q questions%rowtype;
begin
  perform private.require_reason(p_reason);
  select * into q from questions where id = p_question_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  perform private.begin_workflow(p_reason);
  update questions set status = 'RETIRED',
    verification_state = case when q.verification_state = 'VERIFIED' then 'REVOKED'::verification_state else q.verification_state end
  where id = p_question_id;
  insert into question_review_events(question_id, actor_id, event_type, old_value, new_value, reason)
  values (p_question_id, v_actor, 'RETIRED', jsonb_build_object('status', q.status), '{"status":"RETIRED"}', p_reason);
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- Send an APPROVED/IN_REVIEW question back to DRAFT for correction.
create or replace function public.admin_reopen_question(p_question_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  q questions%rowtype;
begin
  perform private.require_reason(p_reason);
  select * into q from questions where id = p_question_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if q.status not in ('APPROVED', 'IN_REVIEW') then
    perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', q.status, 'to', 'DRAFT'));
  end if;
  if q.status = 'APPROVED' and not private.can_review() then
    perform private.fail('FORBIDDEN', '{"reason":"unpublishing requires REVIEWER"}');
  end if;
  perform private.begin_workflow(p_reason);
  update questions set status = 'DRAFT', verification_state = 'UNVERIFIED', approved_by = null, approved_at = null
  where id = p_question_id;
  insert into question_review_events(question_id, actor_id, event_type, old_value, new_value, reason)
  values (p_question_id, v_actor, 'REOPENED', jsonb_build_object('status', q.status), '{"status":"DRAFT"}', p_reason);
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------------
-- Notes
-- ---------------------------------------------------------------------------
create or replace function public.admin_note_transition(p_note_id uuid, p_action text, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := auth.uid();
  n short_notes%rowtype;
begin
  perform private.require_reason(p_reason);
  select * into n from short_notes where id = p_note_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  perform private.begin_workflow(p_reason);
  case p_action
    when 'SUBMIT' then
      perform private.require_role(array['CONTENT_ADMIN']::admin_role[]);
      if n.status <> 'DRAFT' then perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', n.status)); end if;
      if n.source_id is null then perform private.fail('NOTE_SOURCE_MISSING', '{}'); end if;
      update short_notes set status = 'IN_REVIEW' where id = p_note_id;
    when 'PUBLISH' then
      perform private.require_role(array['REVIEWER']::admin_role[]);
      if n.status <> 'IN_REVIEW' then perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', n.status)); end if;
      perform private.assert_distinct_reviewer(n.created_by, n.last_edited_by);
      update short_notes set status = 'PUBLISHED', reviewed_by = v_actor,
        published_at = now(), last_reviewed_at = now(),
        version = case when n.published_at is null then n.version else n.version + 1 end,
        retracted_reason = null
      where id = p_note_id;
    when 'WITHDRAW' then
      perform private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
      if n.status not in ('IN_REVIEW', 'RETRACTED') then perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', n.status)); end if;
      update short_notes set status = 'DRAFT' where id = p_note_id;
    when 'RETRACT' then
      perform private.require_role(array['REVIEWER']::admin_role[]);
      if n.status <> 'PUBLISHED' then perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', n.status)); end if;
      update short_notes set status = 'RETRACTED', retracted_reason = p_reason where id = p_note_id;
    else
      perform private.fail('INVALID_ACTION', '{}');
  end case;
  perform private.end_workflow();
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------------
-- Research drafts → question drafts (never auto-published)
-- ---------------------------------------------------------------------------
create or replace function public.admin_review_research_draft(
  p_draft_id uuid, p_decision text, p_reason text, p_checklist jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['REVIEWER','CONTENT_ADMIN']::admin_role[]);
  d research_drafts%rowtype;
  v_qid uuid;
  p jsonb;
begin
  perform private.require_reason(p_reason);
  select * into d from research_drafts where id = p_draft_id for update;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  if d.status not in ('RESEARCH_DRAFT', 'IN_REVIEW') then
    perform private.fail('INVALID_TRANSITION', jsonb_build_object('from', d.status));
  end if;
  perform private.begin_workflow(p_reason);
  if p_decision = 'REJECT' then
    update research_drafts set status = 'REJECTED', reviewer_id = v_actor, reviewer_notes = p_reason, checklist = p_checklist
    where id = p_draft_id;
  elsif p_decision = 'PROMOTE' then
    if coalesce((p_checklist->>'claim_matches_primary_source')::boolean, false) = false then
      perform private.fail('CHECKLIST_INCOMPLETE', '{"missing":["claim_matches_primary_source"]}');
    end if;
    p := d.draft_payload;
    if p ? 'question_text' and p ? 'options' then
      insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation,
                            source_id, source_locator, evidence_excerpt, is_synthetic)
      values (d.stream_id, d.topic_id,
              (select stream_section_id from syllabus_topics where id = d.topic_id),
              coalesce((p->>'content_type')::content_type, 'ORIGINAL_PRACTICE'),
              p->'question_text', p->'options', p->'explanation',
              d.source_id, d.source_locator, d.evidence_excerpt,
              (select is_synthetic from sources where id = d.source_id))
      returning id into v_qid;
      insert into question_review_events(question_id, actor_id, event_type, new_value, reason)
      values (v_qid, v_actor, 'CREATED_FROM_RESEARCH', jsonb_build_object('research_draft_id', d.id), p_reason);
    end if;
    update research_drafts set status = 'PROMOTED', reviewer_id = v_actor, reviewer_notes = p_reason,
      checklist = p_checklist, promoted_question_id = v_qid
    where id = p_draft_id;
  else
    perform private.fail('INVALID_DECISION', '{}');
  end if;
  perform private.end_workflow();
  return jsonb_build_object('ok', true, 'question_id', v_qid);
end $$;

-- ---------------------------------------------------------------------------
-- Reports & student management
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_report(
  p_report_id uuid, p_status public.report_status, p_assigned_to uuid, p_resolution_note text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['CONTENT_ADMIN','REVIEWER','SUPPORT_ADMIN']::admin_role[]);
begin
  if p_status in ('ACCEPTED', 'REJECTED', 'RESOLVED') and coalesce(btrim(p_resolution_note), '') = '' then
    perform private.fail('REASON_REQUIRED', '{"field":"resolution_note"}');
  end if;
  if p_assigned_to is not null and not exists (select 1 from user_roles where user_id = p_assigned_to and revoked_at is null) then
    perform private.fail('ASSIGNEE_NOT_ADMIN', '{}');
  end if;
  perform set_config('app.audit_reason', coalesce(p_resolution_note, 'report triage'), true);
  update reported_questions set status = p_status, assigned_to = p_assigned_to,
    resolution_note = coalesce(p_resolution_note, resolution_note)
  where id = p_report_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_set_student_suspension(p_student_id uuid, p_suspend boolean, p_reason text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['SUPPORT_ADMIN']::admin_role[]);
begin
  perform private.require_reason(p_reason);
  if p_student_id = v_actor then perform private.fail('CANNOT_SUSPEND_SELF', '{}'); end if;
  perform set_config('app.audit_reason', p_reason, true);
  update profiles set suspended_at = case when p_suspend then now() end,
                      suspension_reason = case when p_suspend then p_reason end
  where id = p_student_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  -- Void any running attempt so it cannot be continued while suspended.
  if p_suspend then
    update exam_attempts set status = 'VOIDED', finalized_reason = 'ADMIN_VOID'
    where student_id = p_student_id and status in ('CREATED', 'IN_PROGRESS');
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_annotate_integrity_event(p_event_id uuid, p_note text, p_appeal_status text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_actor uuid := private.require_role(array['SUPPORT_ADMIN','REVIEWER']::admin_role[]);
begin
  perform private.require_reason(p_note);
  -- Event facts are immutable; only the review note/appeal state change, and that is logged.
  insert into audit_logs(actor_id, action, entity_type, entity_id, before, after, reason)
  select v_actor, 'ANNOTATE', 'integrity_events', id::text,
         jsonb_build_object('review_note', review_note, 'appeal_status', appeal_status),
         jsonb_build_object('review_note', p_note, 'appeal_status', p_appeal_status), p_note
  from integrity_events where id = p_event_id;
  update integrity_events set review_note = p_note, appeal_status = p_appeal_status where id = p_event_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- Privacy-conscious student search: no email/phone in results.
create or replace function public.admin_search_students(p_query text, p_limit int default 50)
returns table (id uuid, display_name text, district text, suspended_at timestamptz, created_at timestamptz,
               stream_count bigint, attempt_count bigint, last_attempt_at timestamptz)
language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform private.require_role(array['SUPPORT_ADMIN']::admin_role[]);
  return query
    select p.id, p.display_name, p.district, p.suspended_at, p.created_at,
           (select count(*) from student_streams ss where ss.student_id = p.id),
           (select count(*) from exam_attempts a where a.student_id = p.id),
           (select max(a.created_at) from exam_attempts a where a.student_id = p.id)
    from profiles p
    where not exists (select 1 from user_roles r where r.user_id = p.id and r.revoked_at is null)
      and (coalesce(p_query, '') = '' or p.display_name ilike '%' || p_query || '%' or p.id::text = p_query)
    order by p.created_at desc
    limit least(greatest(coalesce(p_limit, 50), 1), 200);
end $$;

grant execute on all functions in schema private to authenticated, service_role;
