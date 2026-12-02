-- =============================================================================
-- Server-authoritative exam engine (docs/spec/EXAM_ENGINE_SPEC.md)
--
-- Student RPCs return an envelope:  { "ok": true, ... }  or
--   { "ok": false, "error": { "code": "...", "message": "...", "details": {...} } }
-- so that state changes made before a business error (e.g. finalizing an
-- expired attempt, logging a failed generation) are committed. Authorization
-- failures raise (UNAUTHORIZED / ACCOUNT_SUSPENDED / NOT_FOUND).
-- =============================================================================

create table public.generation_failures (
  id bigint generated always as identity primary key,
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  pattern_version_id uuid references public.stream_pattern_versions(id) on delete cascade,
  mode public.attempt_mode not null,
  student_id uuid references auth.users(id) on delete set null,
  details jsonb not null,
  created_at timestamptz not null default now()
);
create index generation_failures_stream_idx on public.generation_failures(stream_id, created_at desc);
alter table public.generation_failures enable row level security;
revoke all on public.generation_failures from anon, authenticated;
grant select on public.generation_failures to authenticated;
create policy generation_failures_admin on public.generation_failures for select to authenticated
  using (private.can_read_content());

create or replace function private.err(p_code text, p_message text, p_details jsonb default '{}'::jsonb)
returns jsonb language sql immutable as $$
  select jsonb_build_object('ok', false, 'error',
    jsonb_build_object('code', p_code, 'message', p_message, 'details', coalesce(p_details, '{}'::jsonb)))
$$;

-- Questions eligible for NEW papers. Single definition used by generation and
-- by admin pool-health so both always agree.
create or replace function private.eligible_questions(p_stream_id uuid)
returns table (question_id uuid, stream_section_id uuid, topic_id uuid, content_type public.content_type,
               paper_year int, answer_version int, content_version int)
language sql stable security definer set search_path = public, pg_temp as $$
  select q.id, q.stream_section_id, q.topic_id, q.content_type, q.paper_year, k.answer_version, q.content_version
  from questions q
  join question_answer_keys k on k.question_id = q.id and k.superseded_at is null
  join syllabus_topics t on t.id = q.topic_id and t.status = 'ACTIVE' and t.stream_id = q.stream_id
  join sources s on s.id = q.source_id
  where q.stream_id = p_stream_id
    and q.status = 'APPROVED'
    and q.verification_state = 'VERIFIED'
    and q.stream_section_id = t.stream_section_id
    and btrim(q.source_locator) <> ''
    and (q.review_due_at is null or q.review_due_at > now())
    and (q.valid_until is null or q.valid_until >= current_date)
    and (q.valid_from is null or q.valid_from <= current_date)
    and k.correct_option_id in (select (o->>'id')::uuid from jsonb_array_elements(q.options) o)
$$;

-- ---------------------------------------------------------------------------
-- Finalization (transactional; caller must hold the attempt row lock)
-- ---------------------------------------------------------------------------
create or replace function private.finalize_attempt(p_attempt_id uuid, p_status public.attempt_status, p_reason text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  p stream_pattern_versions%rowtype;
  v_sections jsonb;
  v_topics jsonb;
  v_qual jsonb;
  v_totals record;
begin
  select * into a from exam_attempts where id = p_attempt_id;
  if a.status not in ('CREATED', 'IN_PROGRESS') then
    return; -- already final: never recalculate
  end if;
  select * into p from stream_pattern_versions where id = a.pattern_version_id;

  update attempt_questions aq set
    is_correct = case when r.selected_option_id is null then null
                      else r.selected_option_id = k.correct_option_id end,
    awarded_marks = case when r.selected_option_id is null then aq.unanswered_marks
                         when r.selected_option_id = k.correct_option_id then aq.max_marks
                         else -aq.wrong_penalty end
  from question_answer_keys k
  left join lateral (select ar.selected_option_id from attempt_responses ar
                     where ar.attempt_id = p_attempt_id and ar.question_id = k.question_id) r on true
  where aq.attempt_id = p_attempt_id
    and k.question_id = aq.question_id and k.answer_version = aq.answer_key_version;

  select count(*) filter (where is_correct) as correct,
         count(*) filter (where is_correct = false) as wrong,
         count(*) filter (where is_correct is null) as unanswered,
         coalesce(sum(awarded_marks), 0) as score,
         coalesce(sum(max_marks), 0) as max_score,
         coalesce(sum(wrong_penalty) filter (where is_correct = false), 0) as negative
    into v_totals
  from attempt_questions where attempt_id = p_attempt_id;

  select coalesce(jsonb_agg(x order by x->>'display_order'), '[]'::jsonb) into v_sections from (
    select jsonb_build_object(
      'stream_section_id', aq.stream_section_id,
      'key', ss.key, 'name', ss.name,
      'display_order', lpad(coalesce(es.display_order, 0)::text, 6, '0'),
      'total', count(*),
      'correct', count(*) filter (where aq.is_correct),
      'wrong', count(*) filter (where aq.is_correct = false),
      'unanswered', count(*) filter (where aq.is_correct is null),
      'score', sum(aq.awarded_marks)::text,
      'max_score', sum(aq.max_marks)::text,
      'negative_marks', coalesce(sum(aq.wrong_penalty) filter (where aq.is_correct = false), 0)::text
    ) x
    from attempt_questions aq
    join stream_sections ss on ss.id = aq.stream_section_id
    left join exam_sections es on es.pattern_version_id = a.pattern_version_id and es.stream_section_id = aq.stream_section_id
    where aq.attempt_id = p_attempt_id
    group by aq.stream_section_id, ss.key, ss.name, es.display_order
  ) s;

  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_topics from (
    select jsonb_build_object(
      'topic_id', aq.topic_id, 'name', t.name,
      'total', count(*),
      'correct', count(*) filter (where aq.is_correct),
      'wrong', count(*) filter (where aq.is_correct = false),
      'unanswered', count(*) filter (where aq.is_correct is null)
    ) x
    from attempt_questions aq left join syllabus_topics t on t.id = aq.topic_id
    where aq.attempt_id = p_attempt_id
    group by aq.topic_id, t.name
  ) s;

  -- Qualifying rule is evaluated only when the (source-backed) pattern defines one.
  if p.qualifying_rule is not null and a.mode = 'MOCK' then
    v_qual := jsonb_build_object(
      'rule', p.qualifying_rule,
      'overall_met', case when p.qualifying_rule ? 'overall_min_marks'
                          then v_totals.score >= (p.qualifying_rule->>'overall_min_marks')::numeric end,
      'sections', (
        select coalesce(jsonb_object_agg(sec->>'key', (sec->>'score')::numeric >= (p.qualifying_rule->'section_min_marks'->>(sec->>'key'))::numeric), '{}'::jsonb)
        from jsonb_array_elements(v_sections) sec
        where p.qualifying_rule->'section_min_marks' ? (sec->>'key')
      ),
      'note', 'Practice estimate against the configured rule only; not an official qualification decision.'
    );
  end if;

  update exam_attempts set
    status = p_status,
    finalized_reason = p_reason,
    submitted_at = now(),
    correct_count = v_totals.correct,
    wrong_count = v_totals.wrong,
    unanswered_count = v_totals.unanswered,
    score = v_totals.score,
    max_score = v_totals.max_score,
    negative_marks = v_totals.negative,
    result_snapshot = jsonb_build_object(
      'sections', v_sections, 'topics', v_topics, 'qualifying', v_qual,
      'scoring', jsonb_build_object('formula', 'correct*marks - wrong*penalty + unanswered*unanswered_marks',
                                    'answer_keys', 'frozen at attempt creation'),
      'computed_at', now())
  where id = p_attempt_id;
end $$;

create or replace function private.expire_if_overdue(p_attempt_id uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype;
begin
  select * into a from exam_attempts where id = p_attempt_id for update;
  if a.status = 'IN_PROGRESS' and a.server_expires_at is not null and a.server_expires_at <= now() then
    perform private.finalize_attempt(p_attempt_id, 'EXPIRED', 'TIME_EXPIRED');
    return true;
  end if;
  return false;
end $$;

-- Sweep for a scheduler (pg_cron / scheduled Edge Function). Service role only.
create or replace function public.system_expire_overdue_attempts() returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare r record; n int := 0;
begin
  if coalesce(auth.role(), '') <> 'service_role' and current_user not in ('postgres', 'service_role') then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  for r in select id from exam_attempts where status = 'IN_PROGRESS' and server_expires_at <= now() loop
    if private.expire_if_overdue(r.id) then n := n + 1; end if;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------------------
-- Student-safe attempt payload (never includes answer keys)
-- ---------------------------------------------------------------------------
create or replace function private.attempt_payload(p_attempt_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  p stream_pattern_versions%rowtype;
  s exam_streams%rowtype;
  v_questions jsonb;
  v_sections jsonb;
begin
  select * into a from exam_attempts where id = p_attempt_id;
  select * into p from stream_pattern_versions where id = a.pattern_version_id;
  select * into s from exam_streams where id = a.stream_id;

  select coalesce(jsonb_agg(jsonb_build_object(
      'stream_section_id', x.stream_section_id, 'key', ss.key, 'name', ss.name,
      'question_count', x.n,
      'marks_per_correct', x.max_marks::text, 'wrong_penalty', x.wrong_penalty::text) order by x.first_pos), '[]'::jsonb)
    into v_sections
  from (select stream_section_id, count(*) n, min(position) first_pos, max(max_marks) max_marks, max(wrong_penalty) wrong_penalty
        from attempt_questions where attempt_id = p_attempt_id group by stream_section_id) x
  join stream_sections ss on ss.id = x.stream_section_id;

  select coalesce(jsonb_agg(jsonb_build_object(
      'question_id', aq.question_id,
      'position', aq.position,
      'stream_section_id', aq.stream_section_id,
      'text', aq.question_snapshot->'text',
      'options', (select jsonb_agg(jsonb_build_object('id', oid, 'text',
                    (select o->'text' from jsonb_array_elements(aq.question_snapshot->'options') o where (o->>'id')::uuid = oid))
                    order by ord)
                  from unnest(aq.option_order) with ordinality as u(oid, ord)),
      'content_type', aq.question_snapshot->>'content_type',
      'paper_year', aq.question_snapshot->'paper_year',
      'is_synthetic', coalesce((aq.question_snapshot->>'is_synthetic')::boolean, false),
      'response', case when r.question_id is null then null else jsonb_build_object(
          'selected_option_id', r.selected_option_id,
          'marked_for_review', r.marked_for_review,
          'visited', r.visited_at is not null,
          'saved_at', r.saved_at,
          'client_sequence', r.client_sequence) end,
      'practice_feedback', case when a.mode = 'PRACTICE' and r.practice_revealed_at is not null then jsonb_build_object(
          'correct_option_id', k.correct_option_id,
          'is_correct', r.selected_option_id = k.correct_option_id,
          'explanation', aq.question_snapshot->'explanation') end
    ) order by aq.position), '[]'::jsonb)
    into v_questions
  from attempt_questions aq
  left join attempt_responses r on r.attempt_id = aq.attempt_id and r.question_id = aq.question_id
  left join question_answer_keys k on k.question_id = aq.question_id and k.answer_version = aq.answer_key_version
                                   and a.mode = 'PRACTICE' and r.practice_revealed_at is not null
  where aq.attempt_id = p_attempt_id;

  return jsonb_build_object(
    'ok', true,
    'attempt_id', a.id,
    'stream_id', a.stream_id,
    'stream_name', s.name,
    'mode', a.mode,
    'status', a.status,
    'server_now', now(),
    'started_at', a.server_started_at,
    'expires_at', a.server_expires_at,
    'remaining_seconds', case when a.server_expires_at is null then null
                              else greatest(0, floor(extract(epoch from (a.server_expires_at - now()))))::int end,
    'duration_seconds', case when a.server_expires_at is null then null
                             else extract(epoch from (a.server_expires_at - a.server_started_at))::int end,
    'pattern_version', p.version,
    'language_config', p.language_config,
    'unanswered_marks', p.unanswered_marks::text,
    'integrity_auto_submit_after', case when a.mode = 'MOCK' then p.integrity_auto_submit_after end,
    'practice_explanations', a.mode = 'PRACTICE' and p.practice_explanations,
    'repeats_used', a.repeats_used,
    'contains_synthetic_content', s.is_synthetic or exists (select 1 from attempt_questions x where x.attempt_id = a.id
                                    and coalesce((x.question_snapshot->>'is_synthetic')::boolean, false)),
    'integrity_event_count', a.integrity_event_count,
    'sections', v_sections,
    'questions', v_questions,
    'disclaimer', 'Practice/mock estimate generated by this app. Not an official UKSSSC examination or result.'
  );
end $$;

-- ---------------------------------------------------------------------------
-- create_exam_attempt
-- ---------------------------------------------------------------------------
create or replace function public.create_exam_attempt(
  p_stream_id uuid, p_mode public.attempt_mode, p_idempotency_key text, p_options jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := private.require_active_student();
  v_existing uuid;
  s exam_streams%rowtype;
  p stream_pattern_versions%rowtype;
  v_attempt uuid;
  v_shortfalls jsonb := '[]'::jsonb;
  v_repeats boolean := false;
  v_pos int := 0;
  sec record;
  v_need int;
  v_unseen int;
  v_total int;
  v_count int;
  v_section_filter uuid := nullif(p_options->>'stream_section_id', '')::uuid;
  v_topic_filter uuid := nullif(p_options->>'topic_id', '')::uuid;
  v_ctype_filter content_type := nullif(p_options->>'content_type', '')::content_type;
  v_year_filter int := nullif(p_options->>'paper_year', '')::int;
  v_practice_n int := coalesce(nullif(p_options->>'question_count', '')::int, 10);
  v_practice_duration int := nullif(p_options->>'duration_seconds', '')::int;
  v_old record;
begin
  if p_idempotency_key is null or char_length(p_idempotency_key) not between 8 and 128 then
    return private.err('INVALID_REQUEST', 'idempotency_key must be 8-128 characters');
  end if;

  -- Idempotent replay
  select id into v_existing from exam_attempts where student_id = v_uid and idempotency_key = p_idempotency_key;
  if found then
    perform private.expire_if_overdue(v_existing);
    return private.attempt_payload(v_existing) || '{"replayed": true}'::jsonb;
  end if;

  -- Rate limit
  if (select count(*) from exam_attempts where student_id = v_uid and created_at > now() - interval '1 hour')
       >= private.setting_int('max_attempts_per_hour', 20) then
    return private.err('RATE_LIMITED', 'Too many new attempts in the last hour. Please try later.');
  end if;

  select * into s from exam_streams where id = p_stream_id;
  if not found or s.status <> 'PUBLISHED' then
    return private.err('STREAM_NOT_AVAILABLE', 'This exam stream is not published.');
  end if;
  select * into p from stream_pattern_versions where id = s.active_pattern_version_id;
  if not found or p.approved_at is null then
    return private.err('PATTERN_NOT_VERIFIED', 'The exam pattern for this stream is awaiting verification.');
  end if;

  -- Lazily expire this student's overdue attempts.
  for v_old in select id from exam_attempts where student_id = v_uid and status = 'IN_PROGRESS'
                and server_expires_at <= now() loop
    perform private.expire_if_overdue(v_old.id);
  end loop;

  if p_mode = 'MOCK' then
    select id into v_existing from exam_attempts where student_id = v_uid and mode = 'MOCK' and status = 'IN_PROGRESS';
    if found then
      return private.err('ACTIVE_ATTEMPT_EXISTS', 'Finish or submit your current mock test first.',
                         jsonb_build_object('attempt_id', v_existing));
    end if;
  else
    if v_practice_n not between 1 and 100 then
      return private.err('INVALID_REQUEST', 'question_count must be between 1 and 100');
    end if;
    if v_practice_duration is not null and v_practice_duration not between 60 and 14400 then
      return private.err('INVALID_REQUEST', 'duration_seconds must be between 60 and 14400');
    end if;
  end if;

  create temp table if not exists _pool (
    question_id uuid, stream_section_id uuid, topic_id uuid, answer_version int, content_version int,
    seen boolean, last_seen timestamptz, rnd uuid) on commit drop;
  create temp table if not exists _picked (
    question_id uuid, stream_section_id uuid, topic_id uuid, answer_version int, content_version int,
    section_order int, rnd uuid, max_marks numeric, wrong_penalty numeric) on commit drop;
  truncate _pool; truncate _picked;

  insert into _pool
  select e.question_id, e.stream_section_id, e.topic_id, e.answer_version, e.content_version,
         h.question_id is not null, h.last_seen_at, gen_random_uuid()  -- gen_random_uuid uses a CSPRNG
  from private.eligible_questions(p_stream_id) e
  left join question_attempt_history h on h.student_id = v_uid and h.question_id = e.question_id
  where (p_mode = 'MOCK' or (
          (v_section_filter is null or e.stream_section_id = v_section_filter)
      and (v_topic_filter is null or e.topic_id = v_topic_filter
           or e.topic_id in (select id from syllabus_topics where parent_id = v_topic_filter))
      and (v_ctype_filter is null or e.content_type = v_ctype_filter)
      and (v_year_filter is null or e.paper_year = v_year_filter)));

  if p_mode = 'MOCK' then
    for sec in
      select es.*, ss.key, ss.name as section_name
      from exam_sections es join stream_sections ss on ss.id = es.stream_section_id
      where es.pattern_version_id = p.id order by es.display_order, ss.key
    loop
      v_need := sec.question_count;
      select count(*) filter (where not seen), count(*) into v_unseen, v_total
        from _pool where stream_section_id = sec.stream_section_id;
      if v_unseen >= v_need then
        insert into _picked
        select question_id, stream_section_id, topic_id, answer_version, content_version, sec.display_order, gen_random_uuid(),
               coalesce(sec.marks_per_correct, p.correct_marks), coalesce(sec.wrong_penalty, p.wrong_penalty)
        from _pool where stream_section_id = sec.stream_section_id and not seen order by rnd limit v_need;
      elsif p.allow_repeat_questions and v_total >= v_need then
        v_repeats := true;
        insert into _picked
        select question_id, stream_section_id, topic_id, answer_version, content_version, sec.display_order, gen_random_uuid(),
               coalesce(sec.marks_per_correct, p.correct_marks), coalesce(sec.wrong_penalty, p.wrong_penalty)
        from _pool where stream_section_id = sec.stream_section_id
        order by seen, last_seen nulls first, rnd limit v_need;
      else
        v_shortfalls := v_shortfalls || jsonb_build_object(
          'stream_section_id', sec.stream_section_id, 'section', sec.key,
          'required', v_need, 'available_verified', v_total, 'available_unseen', v_unseen,
          'repeats_allowed', p.allow_repeat_questions);
      end if;
    end loop;
  else
    select count(*) into v_total from _pool;
    if v_total = 0 then
      v_shortfalls := jsonb_build_array(jsonb_build_object('required', v_practice_n, 'available_verified', 0));
    else
      insert into _picked
      select pl.question_id, pl.stream_section_id, pl.topic_id, pl.answer_version, pl.content_version, 0, gen_random_uuid(),
             coalesce(es.marks_per_correct, p.correct_marks), coalesce(es.wrong_penalty, p.wrong_penalty)
      from _pool pl
      left join exam_sections es on es.pattern_version_id = p.id and es.stream_section_id = pl.stream_section_id
      order by pl.seen, pl.last_seen nulls first, pl.rnd limit v_practice_n;
      v_repeats := exists (select 1 from _picked pk join _pool pl using (question_id) where pl.seen);
    end if;
  end if;

  if jsonb_array_length(v_shortfalls) > 0 then
    insert into generation_failures(stream_id, pattern_version_id, mode, student_id, details)
    values (p_stream_id, p.id, p_mode, v_uid, jsonb_build_object('sections', v_shortfalls, 'filters', p_options));
    return private.err('INSUFFICIENT_VERIFIED_POOL',
      'Not enough verified questions are available to build this paper.',
      jsonb_build_object('sections', v_shortfalls));
  end if;

  insert into exam_attempts(student_id, stream_id, pattern_version_id, mode, status, server_started_at,
                            server_expires_at, idempotency_key, repeats_used, request_filters)
  values (v_uid, p_stream_id, p.id, p_mode, 'IN_PROGRESS', now(),
          case when p_mode = 'MOCK' then now() + make_interval(secs => p.duration_seconds)
               when v_practice_duration is not null then now() + make_interval(secs => v_practice_duration) end,
          p_idempotency_key, v_repeats, case when p_mode = 'PRACTICE' then p_options end)
  returning id into v_attempt;

  insert into attempt_questions(attempt_id, question_id, position, stream_section_id, topic_id, option_order,
                                question_snapshot, answer_key_version, question_content_version,
                                max_marks, wrong_penalty, unanswered_marks)
  select v_attempt, q.id,
         row_number() over (order by pk.section_order, pk.rnd),
         pk.stream_section_id, pk.topic_id,
         (select array_agg((o->>'id')::uuid order by gen_random_uuid()) from jsonb_array_elements(q.options) o),
         jsonb_build_object('text', q.question_text, 'options', q.options, 'explanation', q.explanation,
                            'content_type', q.content_type, 'paper_year', q.paper_year, 'shift', q.shift,
                            'question_number', q.question_number, 'is_synthetic', q.is_synthetic,
                            'source', jsonb_build_object('id', src.id, 'title', src.title, 'publisher', src.publisher,
                                                         'url', src.url, 'locator', q.source_locator)),
         pk.answer_version, pk.content_version,
         pk.max_marks, pk.wrong_penalty, p.unanswered_marks
  from _picked pk join questions q on q.id = pk.question_id join sources src on src.id = q.source_id;

  update exam_attempts set total_questions = (select count(*) from attempt_questions where attempt_id = v_attempt)
  where id = v_attempt;

  insert into question_attempt_history(student_id, question_id, last_attempt_id, attempt_count, last_seen_at)
  select v_uid, question_id, v_attempt, 1, now() from _picked
  on conflict (student_id, question_id) do update
    set attempt_count = question_attempt_history.attempt_count + 1,
        last_attempt_id = excluded.last_attempt_id, last_seen_at = excluded.last_seen_at;

  return private.attempt_payload(v_attempt)
    || case when p_mode = 'PRACTICE' and (select count(*) from _picked) < v_practice_n
            then jsonb_build_object('notice', jsonb_build_object('code', 'PRACTICE_POOL_SMALL',
                   'requested', v_practice_n, 'served', (select count(*) from _picked)))
            else '{}'::jsonb end;
end $$;

-- ---------------------------------------------------------------------------
-- get_attempt / save_answer / record_visit / submit_exam
-- ---------------------------------------------------------------------------
create or replace function private.own_attempt(p_attempt_id uuid, p_lock boolean) returns public.exam_attempts
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype; v_uid uuid := private.require_active_student();
begin
  if p_lock then
    select * into a from exam_attempts where id = p_attempt_id and student_id = v_uid for update;
  else
    select * into a from exam_attempts where id = p_attempt_id and student_id = v_uid;
  end if;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0002';
  end if;
  return a;
end $$;

create or replace function public.get_attempt(p_attempt_id uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype;
begin
  a := private.own_attempt(p_attempt_id, true);
  perform private.expire_if_overdue(p_attempt_id);
  return private.attempt_payload(p_attempt_id);
end $$;

create or replace function public.get_active_attempts() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_uid uuid := private.require_active_student(); r record;
begin
  for r in select id from exam_attempts where student_id = v_uid and status = 'IN_PROGRESS' and server_expires_at <= now() loop
    perform private.expire_if_overdue(r.id);
  end loop;
  return jsonb_build_object('ok', true, 'server_now', now(), 'attempts', coalesce((
    select jsonb_agg(jsonb_build_object('attempt_id', a.id, 'stream_id', a.stream_id, 'stream_name', s.name, 'mode', a.mode,
                                        'expires_at', a.server_expires_at, 'started_at', a.server_started_at,
                                        'total_questions', a.total_questions) order by a.created_at desc)
    from exam_attempts a join exam_streams s on s.id = a.stream_id
    where a.student_id = v_uid and a.status = 'IN_PROGRESS'), '[]'::jsonb));
end $$;

create or replace function private.check_writable(a public.exam_attempts) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if a.status = 'IN_PROGRESS' and a.server_expires_at is not null and a.server_expires_at <= now() then
    perform private.finalize_attempt(a.id, 'EXPIRED', 'TIME_EXPIRED');
    return private.err('ATTEMPT_EXPIRED', 'Time is over. Your attempt has been submitted automatically.',
                       jsonb_build_object('status', 'EXPIRED'));
  end if;
  if a.status <> 'IN_PROGRESS' then
    return private.err('ATTEMPT_NOT_ACTIVE', 'This attempt is no longer active.', jsonb_build_object('status', a.status));
  end if;
  return null;
end $$;

create or replace function public.save_answer(
  p_attempt_id uuid, p_question_id uuid, p_selected_option_id uuid,
  p_marked_for_review boolean default false, p_client_sequence bigint default 0)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  aq attempt_questions%rowtype;
  r attempt_responses%rowtype;
  v_err jsonb;
  v_applied boolean;
begin
  a := private.own_attempt(p_attempt_id, true);
  v_err := private.check_writable(a);
  if v_err is not null then return v_err; end if;

  select * into aq from attempt_questions where attempt_id = p_attempt_id and question_id = p_question_id;
  if not found then
    return private.err('QUESTION_NOT_IN_ATTEMPT', 'Question does not belong to this attempt.');
  end if;
  if p_selected_option_id is not null and not (p_selected_option_id = any(aq.option_order)) then
    return private.err('OPTION_NOT_IN_QUESTION', 'Selected option does not belong to this question.');
  end if;
  if p_client_sequence is null or p_client_sequence < 0 then
    return private.err('INVALID_REQUEST', 'client_sequence must be >= 0');
  end if;

  select * into r from attempt_responses where attempt_id = p_attempt_id and question_id = p_question_id;
  if found and r.practice_revealed_at is not null then
    return private.err('ANSWER_LOCKED', 'The answer was already checked in practice mode.');
  end if;

  insert into attempt_responses as ar (attempt_id, question_id, selected_option_id, marked_for_review,
                                       visited_at, saved_at, client_sequence)
  values (p_attempt_id, p_question_id, p_selected_option_id, coalesce(p_marked_for_review, false),
          now(), now(), p_client_sequence)
  on conflict (attempt_id, question_id) do update
    set selected_option_id = excluded.selected_option_id,
        marked_for_review = excluded.marked_for_review,
        visited_at = coalesce(ar.visited_at, excluded.visited_at),
        saved_at = excluded.saved_at,
        client_sequence = excluded.client_sequence
    where ar.client_sequence <= excluded.client_sequence;
  get diagnostics v_applied = row_count;

  select * into r from attempt_responses where attempt_id = p_attempt_id and question_id = p_question_id;
  return jsonb_build_object('ok', true, 'applied', v_applied, 'server_now', now(), 'saved_at', r.saved_at,
    'status', 'IN_PROGRESS', 'expires_at', a.server_expires_at,
    'response', jsonb_build_object('selected_option_id', r.selected_option_id,
                                   'marked_for_review', r.marked_for_review, 'client_sequence', r.client_sequence));
end $$;

create or replace function public.record_visit(p_attempt_id uuid, p_question_id uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype; v_err jsonb;
begin
  a := private.own_attempt(p_attempt_id, true);
  v_err := private.check_writable(a);
  if v_err is not null then return v_err; end if;
  if not exists (select 1 from attempt_questions where attempt_id = p_attempt_id and question_id = p_question_id) then
    return private.err('QUESTION_NOT_IN_ATTEMPT', 'Question does not belong to this attempt.');
  end if;
  insert into attempt_responses(attempt_id, question_id, visited_at)
  values (p_attempt_id, p_question_id, now())
  on conflict (attempt_id, question_id) do update set visited_at = coalesce(attempt_responses.visited_at, now());
  return jsonb_build_object('ok', true, 'server_now', now());
end $$;

create or replace function private.result_payload(p_attempt_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  p stream_pattern_versions%rowtype;
  s exam_streams%rowtype;
  v_review_allowed boolean;
  v_review jsonb;
begin
  select * into a from exam_attempts where id = p_attempt_id;
  select * into p from stream_pattern_versions where id = a.pattern_version_id;
  select * into s from exam_streams where id = a.stream_id;
  v_review_allowed := a.status in ('SUBMITTED', 'EXPIRED') and (
      a.mode = 'PRACTICE'
      or p.review_release = 'AFTER_SUBMIT'
      or (s.review_released_at is not null and s.review_released_at <= now()));
  if v_review_allowed then
    select jsonb_agg(jsonb_build_object(
        'question_id', aq.question_id, 'position', aq.position, 'stream_section_id', aq.stream_section_id,
        'text', aq.question_snapshot->'text',
        'options', (select jsonb_agg(jsonb_build_object('id', oid, 'text',
                      (select o->'text' from jsonb_array_elements(aq.question_snapshot->'options') o where (o->>'id')::uuid = oid))
                      order by ord) from unnest(aq.option_order) with ordinality u(oid, ord)),
        'selected_option_id', r.selected_option_id,
        'correct_option_id', k.correct_option_id,
        'is_correct', aq.is_correct,
        'awarded_marks', aq.awarded_marks::text,
        'explanation', aq.question_snapshot->'explanation',
        'source', aq.question_snapshot->'source',
        'content_type', aq.question_snapshot->>'content_type',
        'is_synthetic', coalesce((aq.question_snapshot->>'is_synthetic')::boolean, false),
        'answer_key_version', aq.answer_key_version) order by aq.position)
      into v_review
    from attempt_questions aq
    join question_answer_keys k on k.question_id = aq.question_id and k.answer_version = aq.answer_key_version
    left join attempt_responses r on r.attempt_id = aq.attempt_id and r.question_id = aq.question_id
    where aq.attempt_id = p_attempt_id;
  end if;
  return jsonb_build_object(
    'ok', true,
    'attempt_id', a.id, 'stream_id', a.stream_id, 'stream_name', s.name, 'mode', a.mode,
    'pattern_version', p.version, 'status', a.status, 'finalized_reason', a.finalized_reason,
    'started_at', a.server_started_at, 'expires_at', a.server_expires_at, 'submitted_at', a.submitted_at,
    'total_questions', a.total_questions,
    'correct_count', a.correct_count, 'wrong_count', a.wrong_count, 'unanswered_count', a.unanswered_count,
    'score', a.score::text, 'max_score', a.max_score::text, 'negative_marks', a.negative_marks::text,
    'sections', a.result_snapshot->'sections', 'topics', a.result_snapshot->'topics',
    'qualifying', a.result_snapshot->'qualifying',
    'review_available', v_review_allowed,
    'review', v_review,
    'disclaimer', 'Practice estimate only. This is not an official UKSSSC result and does not predict selection.'
  );
end $$;

create or replace function public.submit_exam(p_attempt_id uuid, p_idempotency_key text default null) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype;
begin
  a := private.own_attempt(p_attempt_id, true);   -- row lock serializes concurrent submits
  if a.status = 'VOIDED' then
    return private.err('ATTEMPT_VOIDED', 'This attempt was voided.');
  end if;
  if a.status in ('SUBMITTED', 'EXPIRED') then
    return private.result_payload(p_attempt_id) || '{"replayed": true}'::jsonb;
  end if;
  if a.server_expires_at is not null and a.server_expires_at <= now() then
    perform private.finalize_attempt(p_attempt_id, 'EXPIRED', 'TIME_EXPIRED');
  else
    perform private.finalize_attempt(p_attempt_id, 'SUBMITTED', 'STUDENT_SUBMIT');
  end if;
  update exam_attempts set submit_idempotency_key = left(p_idempotency_key, 128) where id = p_attempt_id;
  return private.result_payload(p_attempt_id);
end $$;

create or replace function public.get_attempt_result(p_attempt_id uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare a exam_attempts%rowtype;
begin
  a := private.own_attempt(p_attempt_id, true);
  perform private.expire_if_overdue(p_attempt_id);
  select * into a from exam_attempts where id = p_attempt_id;
  if a.status not in ('SUBMITTED', 'EXPIRED') then
    return private.err('ATTEMPT_NOT_FINALIZED', 'Result is available after submission.', jsonb_build_object('status', a.status));
  end if;
  return private.result_payload(p_attempt_id);
end $$;

-- Practice: reveal correctness + explanation for one answered question, then lock it.
create or replace function public.check_practice_answer(p_attempt_id uuid, p_question_id uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  p stream_pattern_versions%rowtype;
  r attempt_responses%rowtype;
  aq attempt_questions%rowtype;
  k question_answer_keys%rowtype;
  v_err jsonb;
begin
  a := private.own_attempt(p_attempt_id, true);
  if a.mode <> 'PRACTICE' then
    return private.err('NOT_PRACTICE_MODE', 'Answers are revealed only after the mock is finalized.');
  end if;
  v_err := private.check_writable(a);
  if v_err is not null then return v_err; end if;
  select * into p from stream_pattern_versions where id = a.pattern_version_id;
  if not p.practice_explanations then
    return private.err('EXPLANATIONS_DISABLED', 'Instant feedback is disabled for this stream.');
  end if;
  select * into aq from attempt_questions where attempt_id = p_attempt_id and question_id = p_question_id;
  if not found then return private.err('QUESTION_NOT_IN_ATTEMPT', 'Question does not belong to this attempt.'); end if;
  select * into r from attempt_responses where attempt_id = p_attempt_id and question_id = p_question_id;
  if not found or r.selected_option_id is null then
    return private.err('NO_ANSWER_SAVED', 'Save an answer before checking it.');
  end if;
  update attempt_responses set practice_revealed_at = coalesce(practice_revealed_at, now())
  where attempt_id = p_attempt_id and question_id = p_question_id;
  select * into k from question_answer_keys where question_id = p_question_id and answer_version = aq.answer_key_version;
  return jsonb_build_object('ok', true, 'question_id', p_question_id,
    'selected_option_id', r.selected_option_id, 'correct_option_id', k.correct_option_id,
    'is_correct', r.selected_option_id = k.correct_option_id,
    'explanation', aq.question_snapshot->'explanation', 'source', aq.question_snapshot->'source');
end $$;

-- ---------------------------------------------------------------------------
-- Integrity signals (advisory, never proof of misconduct)
-- ---------------------------------------------------------------------------
create or replace function public.log_integrity_event(
  p_attempt_id uuid, p_event_type text, p_client_timestamp timestamptz default null,
  p_app_version text default null, p_metadata jsonb default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a exam_attempts%rowtype;
  p stream_pattern_versions%rowtype;
  v_focus_loss boolean := p_event_type in ('APP_PAUSED', 'APP_INACTIVE', 'MULTI_WINDOW');
  v_count int;
  v_auto boolean := false;
  v_err jsonb;
begin
  a := private.own_attempt(p_attempt_id, true);
  v_err := private.check_writable(a);
  if v_err is not null then return v_err; end if;
  if (select count(*) from integrity_events where attempt_id = p_attempt_id) >= 500 then
    return private.err('RATE_LIMITED', 'Too many integrity events for this attempt.');
  end if;
  insert into integrity_events(attempt_id, student_id, event_type, client_timestamp, app_version, metadata)
  values (p_attempt_id, a.student_id, p_event_type, p_client_timestamp, left(p_app_version, 40), p_metadata);
  v_count := a.integrity_event_count + case when v_focus_loss then 1 else 0 end;
  update exam_attempts set integrity_event_count = v_count where id = p_attempt_id;
  select * into p from stream_pattern_versions where id = a.pattern_version_id;
  if v_focus_loss and a.mode = 'MOCK' and p.integrity_auto_submit_after is not null
     and v_count >= p.integrity_auto_submit_after then
    perform private.finalize_attempt(p_attempt_id, 'SUBMITTED', 'INTEGRITY_POLICY');
    v_auto := true;
  end if;
  return jsonb_build_object('ok', true, 'focus_loss_count', v_count,
    'auto_submit_after', case when a.mode = 'MOCK' then p.integrity_auto_submit_after end,
    'auto_submitted', v_auto, 'server_now', now());
exception when check_violation then
  return private.err('INVALID_REQUEST', 'Invalid integrity event.');
end $$;

-- ---------------------------------------------------------------------------
-- Execute privileges
-- ---------------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.create_exam_attempt(uuid, public.attempt_mode, text, jsonb),
  public.get_attempt(uuid), public.get_active_attempts(),
  public.save_answer(uuid, uuid, uuid, boolean, bigint),
  public.record_visit(uuid, uuid),
  public.submit_exam(uuid, text), public.get_attempt_result(uuid),
  public.check_practice_answer(uuid, uuid),
  public.log_integrity_event(uuid, text, timestamptz, text, jsonb),
  public.my_admin_roles(),
  public.admin_grant_role(uuid, public.admin_role, text), public.admin_revoke_role(uuid, public.admin_role, text),
  public.admin_set_setting(text, jsonb, text),
  public.admin_approve_pattern(uuid, text), public.admin_activate_pattern(uuid, text),
  public.admin_set_topic_status(uuid, public.topic_status, text),
  public.admin_set_stream_status(uuid, public.stream_status, text), public.admin_publish_stream_problems(uuid),
  public.admin_release_review(uuid, text),
  public.admin_set_answer_key(uuid, uuid, public.key_status, uuid, text),
  public.admin_question_problems(uuid), public.admin_submit_question(uuid, text),
  public.admin_review_question(uuid, text, text, jsonb), public.admin_retire_question(uuid, text),
  public.admin_reopen_question(uuid, text), public.admin_note_transition(uuid, text, text),
  public.admin_review_research_draft(uuid, text, text, jsonb),
  public.admin_update_report(uuid, public.report_status, uuid, text),
  public.admin_set_student_suspension(uuid, boolean, text),
  public.admin_annotate_integrity_event(uuid, text, text),
  public.admin_search_students(text, int)
to authenticated;
grant execute on function public.system_expire_overdue_attempts() to service_role;
grant execute on all functions in schema private to authenticated, service_role;
