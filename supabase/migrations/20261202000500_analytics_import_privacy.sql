-- =============================================================================
-- Analytics (real finalized attempts only), admin dashboards, CSV staging
-- import and student data-rights helpers.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Student performance (docs/spec/ANALYTICS_AND_NOTES.md definitions)
-- ---------------------------------------------------------------------------
create or replace function public.my_performance(p_stream_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := private.require_active_student();
  v_result jsonb := jsonb_build_object('ok', true, 'generated_at', now(), 'low_sample_threshold', 5);
  m public.attempt_mode;
  v_summary jsonb;
begin
  foreach m in array array['MOCK', 'PRACTICE']::public.attempt_mode[] loop
    with att as (
      select a.* from exam_attempts a
      where a.student_id = v_uid and a.mode = m and a.status in ('SUBMITTED', 'EXPIRED')
        and (p_stream_id is null or a.stream_id = p_stream_id)
    ), totals as (
      select count(*) attempts,
             coalesce(sum(correct_count), 0) correct,
             coalesce(sum(wrong_count), 0) wrong,
             coalesce(sum(unanswered_count), 0) unanswered,
             coalesce(sum(negative_marks), 0) negative_marks,
             coalesce(sum(extract(epoch from (least(submitted_at, coalesce(server_expires_at, submitted_at)) - server_started_at))), 0) active_seconds
      from att
    )
    select jsonb_build_object(
      'attempts', t.attempts,
      'correct', t.correct, 'wrong', t.wrong, 'unanswered', t.unanswered,
      'attempted', t.correct + t.wrong,
      'accuracy', case when t.correct + t.wrong = 0 then null else round(t.correct::numeric / (t.correct + t.wrong), 4)::text end,
      'negative_marks', t.negative_marks::text,
      'avg_seconds_per_answered', case when t.correct + t.wrong = 0 then null
                                        else round(t.active_seconds::numeric / (t.correct + t.wrong), 1)::text end,
      'time_caveat', 'Includes time the app was in the background or interrupted.',
      'trend', coalesce((
        select jsonb_agg(x order by x->>'submitted_at') from (
          select jsonb_build_object('attempt_id', id, 'stream_id', stream_id, 'submitted_at', submitted_at,
                                    'score', score::text, 'max_score', max_score::text,
                                    'accuracy', case when correct_count + wrong_count = 0 then null
                                                     else round(correct_count::numeric / (correct_count + wrong_count), 4)::text end) x
          from att order by submitted_at desc limit 10) z), '[]'::jsonb),
      'sections', coalesce((
        select jsonb_agg(z.x) from (select jsonb_build_object('stream_section_id', aq.stream_section_id, 'key', ss.key, 'name', ss.name,
                 'total', count(*), 'correct', count(*) filter (where aq.is_correct),
                 'wrong', count(*) filter (where aq.is_correct = false),
                 'score', sum(aq.awarded_marks)::text,
                 'accuracy', case when count(aq.is_correct) = 0 then null
                                  else round((count(*) filter (where aq.is_correct))::numeric / count(aq.is_correct), 4)::text end) x
        from att join attempt_questions aq on aq.attempt_id = att.id
        join stream_sections ss on ss.id = aq.stream_section_id
        group by aq.stream_section_id, ss.key, ss.name) z), '[]'::jsonb),
      'topics', coalesce((
        select jsonb_agg(z.x) from (select jsonb_build_object('topic_id', aq.topic_id, 'name', tp.name,
                 'total', count(*), 'attempted', count(aq.is_correct),
                 'correct', count(*) filter (where aq.is_correct),
                 'accuracy', case when count(aq.is_correct) = 0 then null
                                  else round((count(*) filter (where aq.is_correct))::numeric / count(aq.is_correct), 4)::text end,
                 'low_sample', count(aq.is_correct) < 5) x
        from att join attempt_questions aq on aq.attempt_id = att.id
        left join syllabus_topics tp on tp.id = aq.topic_id
        group by aq.topic_id, tp.name) z), '[]'::jsonb)
    ) into v_summary
    from totals t;
    v_result := v_result || jsonb_build_object(lower(m::text), v_summary);
  end loop;
  return v_result;
end $$;

-- ---------------------------------------------------------------------------
-- Admin dashboard: actual aggregates only
-- ---------------------------------------------------------------------------
create or replace function public.admin_dashboard_metrics(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_from timestamptz := coalesce(p_from, now() - interval '30 days'); v_to timestamptz := coalesce(p_to, now());
begin
  perform private.require_role(array['CONTENT_ADMIN','REVIEWER','SUPPORT_ADMIN']::admin_role[]);
  return jsonb_build_object(
    'range', jsonb_build_object('from', v_from, 'to', v_to),
    'refreshed_at', now(),
    'registered_students', (select count(*) from profiles p
        where not exists (select 1 from user_roles r where r.user_id = p.id and r.revoked_at is null)),
    'active_students', (select count(distinct student_id) from exam_attempts where created_at between v_from and v_to),
    'attempts_by_stream', coalesce((select jsonb_agg(jsonb_build_object('stream_id', s.id, 'stream', s.name,
        'total', x.total, 'finalized', x.finalized, 'in_progress', x.in_progress))
      from (select stream_id, count(*) total,
                   count(*) filter (where status in ('SUBMITTED','EXPIRED')) finalized,
                   count(*) filter (where status = 'IN_PROGRESS') in_progress
            from exam_attempts where created_at between v_from and v_to group by stream_id) x
      join exam_streams s on s.id = x.stream_id), '[]'::jsonb),
    'verified_questions', coalesce((select jsonb_agg(jsonb_build_object('stream_id', s.id, 'stream', s.name,
        'section', ss.key, 'count', x.n))
      from (select stream_id, stream_section_id, count(*) n from private.eligible_questions_all() group by 1, 2) x
      join exam_streams s on s.id = x.stream_id join stream_sections ss on ss.id = x.stream_section_id), '[]'::jsonb),
    'needs_review', jsonb_build_object(
      'questions_in_review', (select count(*) from questions where status = 'IN_REVIEW'),
      'questions_draft', (select count(*) from questions where status = 'DRAFT'),
      'questions_review_overdue', (select count(*) from questions where status = 'APPROVED' and review_due_at <= now()),
      'notes_in_review', (select count(*) from short_notes where status = 'IN_REVIEW'),
      'research_drafts_open', (select count(*) from research_drafts where status in ('RESEARCH_DRAFT','IN_REVIEW')),
      'patterns_unapproved', (select count(*) from stream_pattern_versions where approved_at is null)),
    'open_reports', (select count(*) from reported_questions where status in ('OPEN','INVESTIGATING')),
    'generation_failures', (select count(*) from generation_failures where created_at between v_from and v_to)
  );
end $$;

create or replace function private.eligible_questions_all()
returns table (stream_id uuid, stream_section_id uuid, question_id uuid)
language sql stable security definer set search_path = public, pg_temp as $$
  select s.id, e.stream_section_id, e.question_id
  from exam_streams s cross join lateral private.eligible_questions(s.id) e
$$;

create or replace function public.admin_pool_health(p_stream_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare s exam_streams%rowtype;
begin
  perform private.require_role(array['CONTENT_ADMIN','REVIEWER']::admin_role[]);
  select * into s from exam_streams where id = p_stream_id;
  if not found then perform private.fail('NOT_FOUND', '{}'); end if;
  return jsonb_build_object(
    'stream_id', s.id, 'active_pattern_version_id', s.active_pattern_version_id, 'computed_at', now(),
    'sections', coalesce((
      select jsonb_agg(jsonb_build_object(
        'stream_section_id', es.stream_section_id, 'key', ss.key, 'name', ss.name,
        'required_per_paper', es.question_count,
        'eligible_verified', (select count(*) from private.eligible_questions(s.id) e where e.stream_section_id = es.stream_section_id),
        'approved_total', (select count(*) from questions q where q.stream_section_id = es.stream_section_id and q.status = 'APPROVED'),
        'stale_or_overdue', (select count(*) from questions q where q.stream_section_id = es.stream_section_id and q.status = 'APPROVED'
                              and (q.review_due_at <= now() or q.valid_until < current_date)),
        'in_review', (select count(*) from questions q where q.stream_section_id = es.stream_section_id and q.status = 'IN_REVIEW'),
        'non_overlapping_papers_possible', (select count(*) from private.eligible_questions(s.id) e
                                            where e.stream_section_id = es.stream_section_id) / es.question_count,
        'avg_unseen_per_active_student', (
          select round(avg(unseen), 1) from (
            select st.student_id, (select count(*) from private.eligible_questions(s.id) e
                                   where e.stream_section_id = es.stream_section_id
                                     and not exists (select 1 from question_attempt_history h
                                                     where h.student_id = st.student_id and h.question_id = e.question_id)) unseen
            from (select distinct student_id from exam_attempts where stream_id = s.id
                  and created_at > now() - interval '90 days') st) z)
      ) order by es.display_order)
      from exam_sections es join stream_sections ss on ss.id = es.stream_section_id
      where es.pattern_version_id = s.active_pattern_version_id), '[]'::jsonb),
    'reuse_rate_30d', (select case when count(*) = 0 then null
                                   else round(1 - count(distinct aq.question_id)::numeric / count(*), 4) end
                       from attempt_questions aq join exam_attempts a on a.id = aq.attempt_id
                       where a.stream_id = s.id and a.created_at > now() - interval '30 days'),
    'failed_generations_30d', (select count(*) from generation_failures g where g.stream_id = s.id
                                and g.created_at > now() - interval '30 days'),
    'note', 'Unique papers are probabilistic. With a small verified pool, overlap between students is unavoidable.'
  );
end $$;

-- ---------------------------------------------------------------------------
-- CSV import → staging as DRAFT only (docs/spec/OFFICIAL_CONTENT_AND_VERIFICATION.md §8)
-- Rows arrive already parsed from CSV (admin web / Edge Function); every rule is
-- re-validated here because the client is untrusted.
-- ---------------------------------------------------------------------------
create or replace function private.has_bad_text(p text) returns boolean
language sql immutable as $$
  select p is not null and (p ~ '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]' or position(U&'\FFFD' in p) > 0)
$$;

create or replace function public.admin_stage_import(
  p_stream_id uuid, p_file_name text, p_file_sha256 text, p_rows jsonb, p_dry_run boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_actor uuid := private.require_role(array['CONTENT_ADMIN']::admin_role[]);
  r jsonb;
  v_errors jsonb := '[]'::jsonb;
  v_row_errors text[];
  v_accepted int := 0;
  v_total int := 0;
  v_batch uuid;
  v_section stream_sections%rowtype;
  v_topic syllabus_topics%rowtype;
  v_src sources%rowtype;
  v_options jsonb;
  v_letters text[] := array['a','b','c','d','e','f'];
  v_correct_idx int;
  v_qtext jsonb; v_expl jsonb;
  v_ctype content_type;
  v_fp text;
  v_seen_fps text[] := '{}';
  v_qid uuid;
  v_key_status key_status;
  i int;
  v_rownum int;
begin
  if jsonb_typeof(p_rows) <> 'array' then perform private.fail('INVALID_REQUEST', '{"reason":"rows must be an array"}'); end if;
  if jsonb_array_length(p_rows) > 2000 then perform private.fail('IMPORT_TOO_LARGE', '{"max_rows":2000}'); end if;
  if not exists (select 1 from exam_streams where id = p_stream_id) then perform private.fail('NOT_FOUND', '{}'); end if;

  if not p_dry_run then
    perform set_config('app.audit_reason', 'CSV import ' || coalesce(p_file_name, ''), true);
    insert into import_batches(stream_id, file_name, file_sha256, created_by)
    values (p_stream_id, left(p_file_name, 200), p_file_sha256, v_actor) returning id into v_batch;
  end if;

  for r in select * from jsonb_array_elements(p_rows) loop
    v_total := v_total + 1;
    v_rownum := coalesce((r->>'row_number')::int, v_total + 1);
    v_row_errors := '{}';
    v_section := null; v_topic := null; v_src := null;

    -- status / verification must not be pre-set
    if coalesce(r->>'status', '') not in ('', 'DRAFT') then v_row_errors := array_append(v_row_errors, 'STATUS_MUST_BE_DRAFT'); end if;
    if coalesce(r->>'verification_state', '') not in ('', 'UNVERIFIED') then v_row_errors := array_append(v_row_errors, 'UNAPPROVED_VERIFICATION_STATE'); end if;

    -- content type
    begin
      v_ctype := (r->>'content_type')::content_type;
      if v_ctype is null then v_row_errors := array_append(v_row_errors, 'CONTENT_TYPE_MISSING'); end if;
    exception when others then v_row_errors := array_append(v_row_errors, 'UNSUPPORTED_CONTENT_TYPE'); v_ctype := null;
    end;

    -- section / topic mapping
    select * into v_section from stream_sections where stream_id = p_stream_id and key = r->>'section_key';
    if v_section.id is null then v_row_errors := array_append(v_row_errors, 'SECTION_NOT_FOUND'); end if;
    begin
      select * into v_topic from syllabus_topics where id = nullif(r->>'topic_id', '')::uuid and stream_id = p_stream_id;
    exception when others then v_topic := null;
    end;
    if v_topic.id is null then v_row_errors := array_append(v_row_errors, 'TOPIC_MAPPING_MISSING');
    elsif v_section.id is not null and v_topic.stream_section_id is distinct from v_section.id then
      v_row_errors := array_append(v_row_errors, 'TOPIC_SECTION_MISMATCH');
    end if;

    -- source
    begin
      select * into v_src from sources where id = nullif(r->>'source_id', '')::uuid;
    exception when others then v_src := null;
    end;
    if v_src.id is null then v_row_errors := array_append(v_row_errors, 'SOURCE_REFERENCE_MISSING');
    elsif v_src.is_synthetic then v_row_errors := array_append(v_row_errors, 'SYNTHETIC_SOURCE_NOT_IMPORTABLE');
    end if;
    if coalesce(btrim(r->>'source_locator'), '') = '' then v_row_errors := array_append(v_row_errors, 'SOURCE_LOCATOR_MISSING'); end if;

    -- text
    v_qtext := jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(r->>'question_hi'), ''), 'en', nullif(btrim(r->>'question_en'), '')));
    if v_qtext = '{}'::jsonb then v_row_errors := array_append(v_row_errors, 'QUESTION_TEXT_MISSING'); end if;
    v_expl := jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(r->>'explanation_hi'), ''), 'en', nullif(btrim(r->>'explanation_en'), '')));
    if v_expl = '{}'::jsonb then v_row_errors := array_append(v_row_errors, 'EXPLANATION_MISSING'); end if;

    -- options a..f; contiguous from a; 2..6
    v_options := '[]'::jsonb;
    for i in 1..6 loop
      exit when coalesce(btrim(r->>('option_' || v_letters[i] || '_hi')), '') = ''
            and coalesce(btrim(r->>('option_' || v_letters[i] || '_en')), '') = '';
      v_options := v_options || jsonb_build_array(jsonb_build_object('id', gen_random_uuid(),
        'text', jsonb_strip_nulls(jsonb_build_object('hi', nullif(btrim(r->>('option_' || v_letters[i] || '_hi')), ''),
                                                     'en', nullif(btrim(r->>('option_' || v_letters[i] || '_en')), '')))));
    end loop;
    if jsonb_array_length(v_options) < 2 then v_row_errors := array_append(v_row_errors, 'INVALID_OPTION_COUNT'); end if;
    -- languages present in the question must be present in every option
    if exists (select 1 from jsonb_object_keys(v_qtext) lang, jsonb_array_elements(v_options) o where not (o->'text' ? lang)) then
      v_row_errors := array_append(v_row_errors, 'OPTION_LANGUAGE_INCOMPLETE');
    end if;

    v_correct_idx := array_position(v_letters, lower(btrim(coalesce(r->>'correct_option', ''))));
    if v_correct_idx is null then v_row_errors := array_append(v_row_errors, 'CORRECT_ANSWER_MISSING');
    elsif v_correct_idx > jsonb_array_length(v_options) then v_row_errors := array_append(v_row_errors, 'CORRECT_ANSWER_NOT_AN_OPTION');
    end if;

    begin
      v_key_status := coalesce(nullif(r->>'key_status', ''), 'PROVISIONAL')::key_status;
    exception when others then v_row_errors := array_append(v_row_errors, 'INVALID_KEY_STATUS'); v_key_status := 'PROVISIONAL';
    end;

    -- PYQ identity
    if v_ctype = 'OFFICIAL_PYQ' and (nullif(r->>'paper_year', '') is null or nullif(r->>'question_number', '') is null
                                      or coalesce(btrim(r->>'shift'), '') = '') then
      v_row_errors := array_append(v_row_errors, 'PYQ_LOCATOR_INCOMPLETE');
    end if;
    if v_ctype = 'OFFICIAL_PYQ' and v_src.id is not null and v_src.source_type <> 'OFFICIAL_QUESTION_PAPER' then
      v_row_errors := array_append(v_row_errors, 'PYQ_SOURCE_NOT_OFFICIAL_PAPER');
    end if;
    if v_ctype = 'CURRENT_AFFAIRS' and (nullif(r->>'valid_from', '') is null or nullif(r->>'review_due_at', '') is null) then
      v_row_errors := array_append(v_row_errors, 'CURRENT_AFFAIRS_DATES_MISSING');
    end if;
    begin
      perform nullif(r->>'paper_year', '')::int, nullif(r->>'question_number', '')::int, nullif(r->>'difficulty', '')::smallint,
              nullif(r->>'valid_from', '')::date, nullif(r->>'valid_until', '')::date, nullif(r->>'review_due_at', '')::timestamptz;
    exception when others then v_row_errors := array_append(v_row_errors, 'INVALID_NUMBER_OR_DATE');
    end;

    -- encoding
    if exists (select 1 from jsonb_each_text(r) e where private.has_bad_text(e.value)) then
      v_row_errors := array_append(v_row_errors, 'INVALID_TEXT_ENCODING');
    end if;

    -- duplicates (DB + within file)
    if v_qtext <> '{}'::jsonb and jsonb_array_length(v_options) >= 2 then
      v_fp := private.question_fingerprint(v_qtext, v_options);
      if v_fp = any(v_seen_fps) then v_row_errors := array_append(v_row_errors, 'DUPLICATE_IN_FILE');
      elsif exists (select 1 from questions where stream_id = p_stream_id and fingerprint = v_fp and status not in ('REJECTED','RETIRED')) then
        v_row_errors := array_append(v_row_errors, 'DUPLICATE_FINGERPRINT');
      end if;
      v_seen_fps := v_seen_fps || v_fp;
    end if;

    if array_length(v_row_errors, 1) is not null then
      v_errors := v_errors || jsonb_build_object('row', v_rownum, 'errors', to_jsonb(v_row_errors));
      continue;
    end if;

    v_accepted := v_accepted + 1;
    if p_dry_run then continue; end if;

    begin
      insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation,
                            difficulty, source_id, source_locator, evidence_excerpt, paper_year, shift, question_number,
                            valid_from, valid_until, review_due_at)
      values (p_stream_id, v_topic.id, v_section.id, v_ctype, v_qtext, v_options, v_expl,
              nullif(r->>'difficulty', '')::smallint, v_src.id, btrim(r->>'source_locator'), nullif(r->>'evidence_excerpt', ''),
              nullif(r->>'paper_year', '')::int, nullif(btrim(r->>'shift'), ''), nullif(r->>'question_number', '')::int,
              nullif(r->>'valid_from', '')::date, nullif(r->>'valid_until', '')::date, nullif(r->>'review_due_at', '')::timestamptz)
      returning id into v_qid;
      insert into question_answer_keys(question_id, answer_version, correct_option_id, key_source_id, key_status, reason, created_by)
      values (v_qid, 1, (v_options->(v_correct_idx - 1)->>'id')::uuid,
              nullif(r->>'key_source_id', '')::uuid, v_key_status, 'CSV import batch ' || v_batch, v_actor);
      insert into question_review_events(question_id, actor_id, event_type, new_value, reason)
      values (v_qid, v_actor, 'IMPORTED', jsonb_build_object('batch_id', v_batch, 'row', v_rownum), 'CSV import');
    exception when others then
      v_accepted := v_accepted - 1;
      v_errors := v_errors || jsonb_build_object('row', v_rownum, 'errors', jsonb_build_array('DB_REJECTED: ' || sqlerrm));
    end;
  end loop;

  if not p_dry_run then
    update import_batches set total_rows = v_total, accepted_rows = v_accepted, rejected_rows = v_total - v_accepted,
                              row_errors = v_errors where id = v_batch;
  end if;
  return jsonb_build_object('ok', true, 'batch_id', v_batch, 'dry_run', p_dry_run, 'total_rows', v_total,
    'accepted_rows', v_accepted, 'rejected_rows', v_total - v_accepted, 'row_errors', v_errors,
    'note', 'Accepted rows are DRAFT/UNVERIFIED and require reviewer approval before any student can see them.');
end $$;

-- ---------------------------------------------------------------------------
-- Student data export
-- ---------------------------------------------------------------------------
create or replace function public.export_my_data() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'UNAUTHORIZED' using errcode = '42501'; end if;
  return jsonb_build_object(
    'exported_at', now(),
    'profile', (select to_jsonb(p) from profiles p where p.id = v_uid),
    'streams', coalesce((select jsonb_agg(to_jsonb(s)) from student_streams s where s.student_id = v_uid), '[]'),
    'attempts', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'stream_id', a.stream_id, 'mode', a.mode,
        'status', a.status, 'started_at', a.server_started_at, 'submitted_at', a.submitted_at,
        'score', a.score, 'max_score', a.max_score, 'correct', a.correct_count, 'wrong', a.wrong_count,
        'unanswered', a.unanswered_count,
        'responses', (select jsonb_agg(jsonb_build_object('question_id', r.question_id,
                         'selected_option_id', r.selected_option_id, 'marked_for_review', r.marked_for_review,
                         'saved_at', r.saved_at)) from attempt_responses r where r.attempt_id = a.id)))
      from exam_attempts a where a.student_id = v_uid), '[]'),
    'bookmarks', coalesce((select jsonb_agg(to_jsonb(b)) from note_bookmarks b where b.student_id = v_uid), '[]'),
    'reports', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'question_id', x.question_id, 'category', x.category,
        'comment', x.comment, 'status', x.status, 'created_at', x.created_at)) from reported_questions x where x.student_id = v_uid), '[]'),
    'integrity_events', coalesce((select jsonb_agg(jsonb_build_object('attempt_id', e.attempt_id, 'event_type', e.event_type,
        'server_received_at', e.server_received_at)) from integrity_events e where e.student_id = v_uid), '[]')
  );
end $$;

-- Published notes changed since a timestamp (+ ids no longer published) for offline sync.
create or replace function public.notes_sync(p_stream_ids uuid[], p_known jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_uid uuid := private.require_active_student();
begin
  return jsonb_build_object('ok', true, 'server_now', now(),
    'changed', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'version', n.version))
      from short_notes n join exam_streams s on s.id = n.stream_id
      where n.status = 'PUBLISHED' and s.status = 'PUBLISHED' and n.stream_id = any(p_stream_ids)
        and coalesce((p_known->>(n.id::text))::int, 0) <> n.version), '[]'),
    'removed', coalesce((select jsonb_agg(jsonb_build_object('id', k.key,
        'reason', case when n.status = 'RETRACTED' then 'RETRACTED' else 'UNAVAILABLE' end,
        'retracted_reason', case when n.status = 'RETRACTED' then n.retracted_reason end))
      from jsonb_each(coalesce(p_known, '{}'::jsonb)) k
      left join short_notes n on n.id::text = k.key
      left join exam_streams s on s.id = n.stream_id
      where n.id is null or n.status <> 'PUBLISHED' or s.status <> 'PUBLISHED'), '[]'));
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.my_performance(uuid), public.admin_dashboard_metrics(timestamptz, timestamptz),
  public.admin_pool_health(uuid), public.admin_stage_import(uuid, text, text, jsonb, boolean),
  public.export_my_data(), public.notes_sync(uuid[], jsonb)
to authenticated;
grant execute on all functions in schema private to authenticated, service_role;
