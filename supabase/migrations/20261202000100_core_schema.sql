-- =============================================================================
-- UKSSSC Prep Platform — core schema
-- Entities follow docs/spec/DATABASE_SCHEMA.md. Deviations are recorded in
-- docs/DECISIONS.md (notably: stable `stream_sections`, answer keys never stored
-- on `questions`, NULL marking values meaning NOT_SPECIFIED).
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Enumerations
-- ---------------------------------------------------------------------------
create type public.admin_role as enum ('SUPER_ADMIN', 'CONTENT_ADMIN', 'REVIEWER', 'SUPPORT_ADMIN');
create type public.stream_status as enum ('DRAFT', 'REVIEW', 'PUBLISHED', 'ARCHIVED');
create type public.topic_status as enum ('DRAFT', 'ACTIVE', 'RETIRED');
create type public.source_type as enum (
  'OFFICIAL_NOTIFICATION', 'OFFICIAL_SYLLABUS', 'OFFICIAL_CORRIGENDUM',
  'OFFICIAL_QUESTION_PAPER', 'OFFICIAL_ANSWER_KEY', 'GOVERNMENT_PORTAL',
  'GAZETTE', 'TEXTBOOK', 'PIB_RELEASE', 'ORIGINAL_AUTHORED', 'OTHER_PRIMARY',
  'SYNTHETIC_TEST_FIXTURE'
);
create type public.rights_status as enum ('UNKNOWN', 'LINK_ONLY', 'REPRODUCTION_PERMITTED', 'OWN_WORK', 'PUBLIC_DOMAIN');
create type public.content_type as enum ('ORIGINAL_PRACTICE', 'OFFICIAL_PYQ', 'TEXTBOOK_DERIVED', 'CURRENT_AFFAIRS');
create type public.question_status as enum ('DRAFT', 'IN_REVIEW', 'APPROVED', 'REJECTED', 'RETIRED');
create type public.verification_state as enum ('UNVERIFIED', 'VERIFIED', 'REVOKED');
create type public.key_status as enum ('PROVISIONAL', 'FINAL', 'REVISED_FINAL');
create type public.attempt_mode as enum ('PRACTICE', 'MOCK');
create type public.attempt_status as enum ('CREATED', 'IN_PROGRESS', 'SUBMITTED', 'EXPIRED', 'VOIDED');
create type public.note_status as enum ('DRAFT', 'IN_REVIEW', 'PUBLISHED', 'RETRACTED');
create type public.report_category as enum ('WRONG_ANSWER', 'AMBIGUOUS_WORDING', 'SOURCE_MISMATCH', 'OUTDATED_FACT', 'TYPO', 'OTHER');
create type public.report_status as enum ('OPEN', 'INVESTIGATING', 'ACCEPTED', 'REJECTED', 'RESOLVED');
create type public.research_status as enum ('RESEARCH_DRAFT', 'IN_REVIEW', 'PROMOTED', 'REJECTED');
create type public.extraction_method as enum ('MANUAL', 'OCR', 'ASSISTED_DRAFT');
create type public.review_release_mode as enum ('AFTER_SUBMIT', 'ADMIN_RELEASE');

-- ---------------------------------------------------------------------------
-- Utility: updated_at maintenance
-- ---------------------------------------------------------------------------
create or replace function public.tg_set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Profiles & roles
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 80),
  district text check (district is null or char_length(district) <= 80),
  preferred_language text not null default 'hi' check (preferred_language in ('hi', 'en')),
  suspended_at timestamptz,
  suspension_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.tg_set_updated_at();

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.admin_role not null,
  granted_by uuid references auth.users(id),
  granted_at timestamptz not null default now(),
  revoked_by uuid references auth.users(id),
  revoked_at timestamptz,
  reason text
);
-- one active grant per (user, role)
create unique index user_roles_active_uq on public.user_roles(user_id, role) where revoked_at is null;

-- Global, auditable settings (super admin only).
create table public.app_settings (
  key text primary key,
  value jsonb not null,
  description text,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);
insert into public.app_settings(key, value, description) values
  ('require_distinct_reviewer', 'true'::jsonb,
   'If true, the admin who created/last edited a question, pattern or note cannot approve it (maker-checker).'),
  ('max_attempts_per_hour', '20'::jsonb,
   'Per-student cap on newly created exam attempts per rolling hour (abuse/rate limit).');

-- ---------------------------------------------------------------------------
-- Source registry (immutable evidence records)
-- ---------------------------------------------------------------------------
create table public.sources (
  id uuid primary key default gen_random_uuid(),
  source_type public.source_type not null,
  title text not null check (char_length(title) between 3 and 500),
  publisher text not null check (char_length(publisher) between 2 and 300),
  url text check (url is null or url ~* '^https?://'),
  published_on date,
  accessed_at timestamptz,
  file_path text,
  sha256 text check (sha256 is null or sha256 ~ '^[0-9a-f]{64}$'),
  page_or_locator text,
  rights_status public.rights_status not null default 'UNKNOWN',
  notes text,
  is_synthetic boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  -- A source must be locatable: URL or managed file
  constraint sources_locatable check (url is not null or file_path is not null),
  -- Synthetic fixtures are always marked as such (and vice versa)
  constraint sources_synthetic_flag check ((source_type = 'SYNTHETIC_TEST_FIXTURE') = is_synthetic)
);

-- ---------------------------------------------------------------------------
-- Exam streams, stable sections, pattern versions
-- ---------------------------------------------------------------------------
create table public.exam_streams (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,80}$'),
  name text not null,
  recruitment_name text not null,
  post_name text not null,
  notification_number text,
  notification_date date,
  source_id uuid references public.sources(id),
  active_pattern_version_id uuid, -- FK added after pattern table
  status public.stream_status not null default 'DRAFT',
  review_released_at timestamptz,  -- for ADMIN_RELEASE review mode
  is_synthetic boolean not null default false,
  created_by uuid references auth.users(id),
  published_at timestamptz,
  published_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger exam_streams_updated_at before update on public.exam_streams
  for each row execute function public.tg_set_updated_at();

-- Stable section identity within a stream (survives pattern revisions).
create table public.stream_sections (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  key text not null check (key ~ '^[a-z0-9][a-z0-9-]{0,60}$'),
  name jsonb not null check (jsonb_typeof(name) = 'object' and name <> '{}'::jsonb),
  created_at timestamptz not null default now(),
  unique (stream_id, key)
);

create table public.stream_pattern_versions (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  version integer not null check (version > 0),
  stage_name text not null default 'Written examination (MCQ)',
  duration_seconds integer not null check (duration_seconds > 0),
  total_questions integer not null check (total_questions > 0),
  total_marks numeric(10,4),
  -- NULL = NOT_SPECIFIED by the notification. Approval requires values.
  correct_marks numeric(10,4) check (correct_marks is null or correct_marks >= 0),
  wrong_penalty numeric(10,4) check (wrong_penalty is null or wrong_penalty >= 0),
  unanswered_marks numeric(10,4) not null default 0 check (unanswered_marks >= 0),
  qualifying_rule jsonb,        -- only when explicitly stated in the notification
  language_config jsonb not null default '{"languages":["hi"]}'::jsonb,
  allow_repeat_questions boolean not null default false,
  integrity_auto_submit_after integer check (integrity_auto_submit_after is null or integrity_auto_submit_after >= 1),
  practice_explanations boolean not null default true,
  review_release public.review_release_mode not null default 'AFTER_SUBMIT',
  source_id uuid references public.sources(id),
  source_locator text,
  effective_from date,
  effective_to date,
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  unique (stream_id, version),
  constraint spv_effective_range check (effective_to is null or effective_from is null or effective_to >= effective_from),
  constraint spv_approval_complete check (
    approved_at is null or (
      approved_by is not null and source_id is not null
      and coalesce(btrim(source_locator), '') <> ''
      and correct_marks is not null and wrong_penalty is not null
    )
  )
);

alter table public.exam_streams
  add constraint exam_streams_active_pattern_fk
  foreign key (active_pattern_version_id) references public.stream_pattern_versions(id);

create table public.exam_sections (
  id uuid primary key default gen_random_uuid(),
  pattern_version_id uuid not null references public.stream_pattern_versions(id) on delete cascade,
  stream_section_id uuid not null references public.stream_sections(id),
  question_count integer not null check (question_count > 0),
  -- NULL means "inherit the pattern-level value".
  marks_per_correct numeric(10,4) check (marks_per_correct is null or marks_per_correct >= 0),
  wrong_penalty numeric(10,4) check (wrong_penalty is null or wrong_penalty >= 0),
  display_order integer not null default 0,
  unique (pattern_version_id, stream_section_id)
);

-- ---------------------------------------------------------------------------
-- Syllabus
-- ---------------------------------------------------------------------------
create table public.syllabus_topics (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  parent_id uuid references public.syllabus_topics(id),
  stream_section_id uuid references public.stream_sections(id),
  name jsonb not null check (jsonb_typeof(name) = 'object' and name <> '{}'::jsonb),
  description text,
  source_id uuid references public.sources(id),
  source_locator text,
  sort_order integer not null default 0,
  status public.topic_status not null default 'DRAFT',
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint topics_active_needs_source check (
    status <> 'ACTIVE' or (source_id is not null and stream_section_id is not null)
  )
);
create trigger syllabus_topics_updated_at before update on public.syllabus_topics
  for each row execute function public.tg_set_updated_at();

-- ---------------------------------------------------------------------------
-- Questions (student-unsafe table: no direct student access at all)
-- ---------------------------------------------------------------------------
create table public.questions (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id),
  topic_id uuid references public.syllabus_topics(id),
  stream_section_id uuid references public.stream_sections(id),
  content_type public.content_type not null,
  question_text jsonb not null check (jsonb_typeof(question_text) = 'object' and question_text <> '{}'::jsonb),
  -- [{ "id": uuid, "text": { "hi": "...", "en": "..." } }, ...]
  options jsonb not null check (jsonb_typeof(options) = 'array'),
  explanation jsonb,
  difficulty smallint check (difficulty between 1 and 5),
  status public.question_status not null default 'DRAFT',
  verification_state public.verification_state not null default 'UNVERIFIED',
  source_id uuid not null references public.sources(id),
  source_locator text not null,
  evidence_excerpt text,
  paper_year integer check (paper_year between 1990 and 2100),
  shift text,
  question_number integer check (question_number > 0),
  valid_from date,
  valid_until date,
  review_due_at timestamptz,
  fingerprint text not null,
  content_version integer not null default 1,
  is_synthetic boolean not null default false,
  created_by uuid references auth.users(id),
  last_edited_by uuid references auth.users(id),
  reviewed_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint questions_pyq_identity check (
    content_type <> 'OFFICIAL_PYQ' or (paper_year is not null and question_number is not null)
  ),
  constraint questions_current_affairs_dated check (
    content_type <> 'CURRENT_AFFAIRS' or status <> 'APPROVED' or (valid_from is not null and review_due_at is not null)
  ),
  constraint questions_approved_complete check (
    status <> 'APPROVED' or (
      verification_state = 'VERIFIED'
      and topic_id is not null and stream_section_id is not null
      and btrim(source_locator) <> ''
      and approved_by is not null and approved_at is not null
    )
  ),
  constraint questions_verified_only_when_approved check (
    verification_state <> 'VERIFIED' or status = 'APPROVED'
  )
);
create trigger questions_updated_at before update on public.questions
  for each row execute function public.tg_set_updated_at();

create unique index questions_fingerprint_live_uq on public.questions(stream_id, fingerprint)
  where status not in ('REJECTED', 'RETIRED');
create index questions_selection_idx on public.questions(stream_id, stream_section_id, topic_id, status, verification_state);
create index questions_pyq_idx on public.questions(content_type, paper_year, shift);

-- Answer keys: append-only versions. Never readable by students.
create table public.question_answer_keys (
  question_id uuid not null references public.questions(id) on delete cascade,
  answer_version integer not null check (answer_version > 0),
  correct_option_id uuid not null,
  key_source_id uuid references public.sources(id),
  key_status public.key_status not null,
  effective_at timestamptz not null default now(),
  superseded_at timestamptz,
  reason text,
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  primary key (question_id, answer_version)
);
create unique index answer_keys_current_uq on public.question_answer_keys(question_id) where superseded_at is null;

create table public.question_review_events (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  actor_id uuid references auth.users(id),
  event_type text not null,
  old_value jsonb,
  new_value jsonb,
  reason text,
  created_at timestamptz not null default now()
);
create index question_review_events_q_idx on public.question_review_events(question_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Student selections & history
-- ---------------------------------------------------------------------------
create table public.student_streams (
  student_id uuid not null references auth.users(id) on delete cascade,
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  selected_at timestamptz not null default now(),
  primary key (student_id, stream_id)
);

create table public.question_attempt_history (
  student_id uuid not null references auth.users(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete cascade,
  last_attempt_id uuid,
  attempt_count integer not null default 1,
  last_seen_at timestamptz not null default now(),
  primary key (student_id, question_id)
);
create index qah_student_seen_idx on public.question_attempt_history(student_id, last_seen_at);
create index qah_question_idx on public.question_attempt_history(question_id);

-- ---------------------------------------------------------------------------
-- Attempts
-- ---------------------------------------------------------------------------
create table public.exam_attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references auth.users(id) on delete cascade,
  stream_id uuid not null references public.exam_streams(id),
  pattern_version_id uuid not null references public.stream_pattern_versions(id),
  mode public.attempt_mode not null,
  status public.attempt_status not null default 'CREATED',
  server_started_at timestamptz,
  server_expires_at timestamptz,
  submitted_at timestamptz,
  finalized_reason text check (finalized_reason in ('STUDENT_SUBMIT', 'TIME_EXPIRED', 'INTEGRITY_POLICY', 'ADMIN_VOID')),
  total_questions integer not null default 0,
  score numeric(12,4),
  max_score numeric(12,4),
  correct_count integer,
  wrong_count integer,
  unanswered_count integer,
  negative_marks numeric(12,4),
  result_snapshot jsonb,
  integrity_event_count integer not null default 0,
  repeats_used boolean not null default false,
  idempotency_key text not null check (char_length(idempotency_key) between 8 and 128),
  submit_idempotency_key text,
  request_filters jsonb,
  created_at timestamptz not null default now(),
  unique (student_id, idempotency_key),
  constraint attempts_finalized_has_score check (
    status not in ('SUBMITTED', 'EXPIRED') or (score is not null and submitted_at is not null)
  )
);
create index exam_attempts_student_idx on public.exam_attempts(student_id, created_at desc);
create index exam_attempts_stream_idx on public.exam_attempts(stream_id, status);
-- one active timed mock per student (account-level concurrency policy)
create unique index exam_attempts_one_active_mock_uq on public.exam_attempts(student_id)
  where status = 'IN_PROGRESS' and mode = 'MOCK';

create table public.attempt_questions (
  attempt_id uuid not null references public.exam_attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  position integer not null check (position > 0),
  stream_section_id uuid not null references public.stream_sections(id),
  topic_id uuid references public.syllabus_topics(id),
  option_order uuid[] not null,
  question_snapshot jsonb not null,   -- frozen text/options/explanation for this attempt
  answer_key_version integer not null,
  question_content_version integer not null,
  max_marks numeric(10,4) not null,
  wrong_penalty numeric(10,4) not null,
  unanswered_marks numeric(10,4) not null,
  is_correct boolean,                 -- set at finalization only
  awarded_marks numeric(10,4),        -- set at finalization only
  primary key (attempt_id, question_id),
  unique (attempt_id, position),
  foreign key (question_id, answer_key_version) references public.question_answer_keys(question_id, answer_version)
);
create index attempt_questions_pos_idx on public.attempt_questions(attempt_id, position);

create table public.attempt_responses (
  attempt_id uuid not null references public.exam_attempts(id) on delete cascade,
  question_id uuid not null,
  selected_option_id uuid,
  marked_for_review boolean not null default false,
  visited_at timestamptz,
  saved_at timestamptz,
  client_sequence bigint not null default 0,
  practice_revealed_at timestamptz,
  primary key (attempt_id, question_id),
  foreign key (attempt_id, question_id) references public.attempt_questions(attempt_id, question_id) on delete cascade
);

-- ---------------------------------------------------------------------------
-- Notes & bookmarks
-- ---------------------------------------------------------------------------
create table public.short_notes (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  topic_id uuid references public.syllabus_topics(id),
  language text not null default 'hi' check (language in ('hi', 'en')),
  title text not null check (char_length(title) between 2 and 200),
  body_markdown text not null check (char_length(body_markdown) between 1 and 100000),
  status public.note_status not null default 'DRAFT',
  version integer not null default 1,
  source_id uuid references public.sources(id),
  source_locator text,
  is_synthetic boolean not null default false,
  created_by uuid references auth.users(id),
  last_edited_by uuid references auth.users(id),
  reviewed_by uuid references auth.users(id),
  published_at timestamptz,
  last_reviewed_at timestamptz,
  retracted_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint notes_published_sourced check (
    status <> 'PUBLISHED' or (source_id is not null and reviewed_by is not null and published_at is not null)
  )
);
create trigger short_notes_updated_at before update on public.short_notes
  for each row execute function public.tg_set_updated_at();
create index short_notes_stream_idx on public.short_notes(stream_id, status);

create table public.note_bookmarks (
  student_id uuid not null references auth.users(id) on delete cascade,
  note_id uuid not null references public.short_notes(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (student_id, note_id)
);

-- ---------------------------------------------------------------------------
-- Reports, research drafts, integrity, audit
-- ---------------------------------------------------------------------------
create table public.reported_questions (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references auth.users(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  attempt_id uuid references public.exam_attempts(id) on delete set null,
  category public.report_category not null,
  comment text check (comment is null or char_length(comment) <= 2000),
  evidence_url text check (evidence_url is null or (evidence_url ~* '^https?://' and char_length(evidence_url) <= 1000)),
  status public.report_status not null default 'OPEN',
  assigned_to uuid references auth.users(id),
  resolution_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger reported_questions_updated_at before update on public.reported_questions
  for each row execute function public.tg_set_updated_at();
create index reported_questions_status_idx on public.reported_questions(status, created_at desc);

create table public.research_drafts (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id) on delete cascade,
  topic_id uuid references public.syllabus_topics(id),
  draft_payload jsonb not null,
  source_id uuid not null references public.sources(id),
  source_locator text not null,
  evidence_excerpt text,
  extraction_method public.extraction_method not null,
  status public.research_status not null default 'RESEARCH_DRAFT',
  reviewer_id uuid references auth.users(id),
  reviewer_notes text,
  checklist jsonb,
  promoted_question_id uuid references public.questions(id),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger research_drafts_updated_at before update on public.research_drafts
  for each row execute function public.tg_set_updated_at();

create table public.integrity_events (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.exam_attempts(id) on delete cascade,
  student_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null check (event_type in (
    'APP_PAUSED', 'APP_RESUMED', 'APP_INACTIVE', 'MULTI_WINDOW', 'NETWORK_LOST',
    'NETWORK_RESTORED', 'BACK_ATTEMPT', 'OTHER')),
  client_timestamp timestamptz,
  server_received_at timestamptz not null default now(),
  app_version text check (app_version is null or char_length(app_version) <= 40),
  metadata jsonb check (metadata is null or pg_column_size(metadata) <= 2048),
  review_note text,
  appeal_status text check (appeal_status in ('NONE', 'APPEALED', 'UPHELD', 'DISMISSED')) default 'NONE'
);
create index integrity_events_attempt_idx on public.integrity_events(attempt_id, server_received_at);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  entity_type text not null,
  entity_id text,
  before jsonb,
  after jsonb,
  reason text,
  request_id text,
  created_at timestamptz not null default now()
);
create index audit_logs_entity_idx on public.audit_logs(entity_type, entity_id, created_at desc);
create index audit_logs_actor_idx on public.audit_logs(actor_id, created_at desc);

-- CSV import staging
create table public.import_batches (
  id uuid primary key default gen_random_uuid(),
  stream_id uuid not null references public.exam_streams(id),
  file_name text,
  file_sha256 text,
  total_rows integer not null default 0,
  accepted_rows integer not null default 0,
  rejected_rows integer not null default 0,
  row_errors jsonb not null default '[]'::jsonb,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
