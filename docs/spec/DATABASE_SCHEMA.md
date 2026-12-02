# Database Schema Specification

Implement schema through version-controlled SQL migrations. Exact SQL may be refined by the agent, but preserve these entities and invariants.

## 1. Core entities

### `profiles`
- `id uuid primary key references auth.users(id)`
- `display_name text not null`
- `district text null`
- `created_at`, `updated_at`
- No self-service role or verification columns.

### `user_roles`
- `user_id uuid`
- `role enum`: `SUPER_ADMIN`, `CONTENT_ADMIN`, `REVIEWER`, `SUPPORT_ADMIN`
- `granted_by`, `granted_at`, `revoked_at`
- Changes restricted to super admins and audited.

### `exam_streams`
- `id uuid`
- `slug text unique`
- `name text`
- `recruitment_name text`
- `post_name text`
- `notification_number text`
- `notification_date date`
- `pattern_version integer`
- `status`: `DRAFT`, `REVIEW`, `PUBLISHED`, `ARCHIVED`
- `source_id uuid`
- `created_at`, `updated_at`

### `stream_pattern_versions`
- `id uuid`
- `stream_id uuid`
- `version integer`
- `duration_seconds integer check > 0`
- `total_questions integer check > 0`
- `total_marks numeric`
- `correct_marks numeric`
- `wrong_penalty numeric`
- `unanswered_marks numeric default 0`
- `qualifying_rule jsonb` nullable
- `language_config jsonb`
- `effective_from`, `effective_to`
- `approved_by`, `approved_at`
- immutable after used by a finalized/active attempt.

### `exam_sections`
- `id uuid`
- `pattern_version_id uuid`
- `name text`
- `question_count integer`
- `marks_per_correct numeric`
- `wrong_penalty numeric`
- `display_order integer`
- Constraints ensure section counts sum to pattern total.

### `syllabus_topics`
- `id uuid`
- `stream_id uuid`
- `parent_id uuid null`
- `section_id uuid`
- `name text`
- `description text`
- `source_id uuid`
- `sort_order integer`
- `status`

### `sources`
- `id uuid`
- `source_type`
- `title`
- `publisher`
- `url`
- `published_on`
- `accessed_at`
- `file_path`
- `sha256`
- `page_or_locator`
- `rights_status`
- `notes`
- `created_by`

### `questions`
- `id uuid`
- `stream_id uuid`
- `topic_id uuid`
- `section_id uuid`
- `content_type`: `ORIGINAL_PRACTICE`, `OFFICIAL_PYQ`, `TEXTBOOK_DERIVED`, `CURRENT_AFFAIRS`
- `question_text jsonb` (language keyed)
- `options jsonb` (stable option IDs and localized text)
- `correct_option_id uuid` (server-only table/column; never exposed through student select)
- `explanation jsonb`
- `difficulty` nullable
- `status`: `DRAFT`, `IN_REVIEW`, `APPROVED`, `REJECTED`, `RETIRED`
- `verification_state`: `UNVERIFIED`, `VERIFIED`, `REVOKED`
- `source_id uuid not null`
- `source_locator text not null`
- `paper_year`, `shift`, `question_number` nullable
- `content_version integer`
- `created_by`, `reviewed_by`, `approved_by`
- `approved_at`, `review_due_at`
- `created_at`, `updated_at`

Important: split student-safe question data from answer-key data using separate tables/views and strict RLS. Do not rely only on omitting a field in Flutter.

### `question_answer_keys`
- `question_id uuid`
- `answer_version integer`
- `correct_option_id uuid`
- `key_source_id uuid`
- `key_status`: `PROVISIONAL`, `FINAL`, `REVISED_FINAL`
- `effective_at`
- `approved_by`
- restricted to trusted server/admin roles.

### `question_review_events`
- `id`, `question_id`, `actor_id`, `event_type`, `old_value jsonb`, `new_value jsonb`, `reason`, `created_at`.

### `student_streams`
- `student_id`, `stream_id`, `selected_at`
- unique `(student_id, stream_id)`.

### `question_attempt_history`
- `student_id`, `question_id`, `last_attempt_id`, `attempt_count`, `last_seen_at`
- indexes on student and question.

### `exam_attempts`
- `id uuid`
- `student_id uuid`
- `stream_id uuid`
- `pattern_version_id uuid`
- `mode`: `PRACTICE`, `MOCK`
- `status`: `CREATED`, `IN_PROGRESS`, `SUBMITTED`, `EXPIRED`, `VOIDED`
- `server_started_at`, `server_expires_at`, `submitted_at`
- `question_snapshot jsonb` or normalized attempt-question table
- `score numeric`
- `correct_count`, `wrong_count`, `unanswered_count`
- `negative_marks numeric`
- `integrity_event_count integer`
- `idempotency_key text`
- `created_at`

### `attempt_questions`
- `attempt_id`, `question_id`, `position`
- `option_order uuid[]`
- `answer_key_version`
- `question_content_version`
- `max_marks`, `wrong_penalty`
- `unique(attempt_id, position)`, `unique(attempt_id, question_id)`.

### `attempt_responses`
- `attempt_id`, `question_id`, `selected_option_id uuid null`
- `marked_for_review boolean`
- `visited_at`, `saved_at`
- unique `(attempt_id, question_id)`.

### `short_notes`
- `id`, `stream_id`, `topic_id`, `title`, `body_markdown`
- `status`, `version`, `source_id`, `reviewed_by`, `published_at`
- `updated_at`.

### `note_bookmarks`
- `student_id`, `note_id`, `created_at`
- unique `(student_id, note_id)`.

### `reported_questions`
- `id`, `student_id`, `question_id`, `category`, `comment`, `evidence_url`
- `status`, `assigned_to`, `resolution_note`, timestamps.

### `research_drafts`
- `id`, `topic_id`, `draft_payload jsonb`, `source_id`
- `extraction_method`, `status`, `reviewer_id`, timestamps.

### `integrity_events`
- `id`, `attempt_id`, `student_id`, `event_type`, `client_timestamp`
- `server_received_at`, `metadata jsonb`
- Treat client reports as signals, not proof of misconduct.

### `audit_logs`
- `id`, `actor_id`, `action`, `entity_type`, `entity_id`
- `before jsonb`, `after jsonb`, `created_at`, `request_id`.

## 2. Critical constraints

- A published stream must have an approved source and active pattern version.
- Published questions must have a source, locator, topic mapping and approved answer key.
- A PYQ requires year, recruitment/paper identity and question locator.
- A finalized attempt references immutable question and answer-key versions.
- Section question counts must equal total exam question count.
- All marks/penalties must be non-negative numeric configuration values; the scoring function applies penalty as subtraction.
- Prevent duplicate active attempts where policy permits only one.
- Prevent student writes to score, role, approval, answer-key and audit tables.

## 3. RLS policy principles

Enable RLS on every exposed table.

- Students can read their own profile and update only allowed profile fields.
- Students can read published streams, syllabus topics and published notes.
- Students can read only student-safe question fields in practice contexts.
- Students can read their own attempts/responses/results only.
- Students cannot read answer-key tables.
- Students can insert reports for themselves and read their own reports.
- Admin policies use role membership checks from a protected function/table.
- Never trust a role value sent by the client.
- Edge Functions using service role must validate the authenticated user and authorization before each operation.

## 4. Required indexes

At minimum:
- `questions(stream_id, section_id, topic_id, status, verification_state)`
- `questions(content_type, paper_year, shift)`
- `exam_attempts(student_id, created_at desc)`
- `attempt_questions(attempt_id, position)`
- `attempt_responses(attempt_id, question_id)`
- `question_attempt_history(student_id, last_seen_at)`
- `reported_questions(status, created_at desc)`
- `integrity_events(attempt_id, server_received_at)`
- `audit_logs(entity_type, entity_id, created_at desc)`

Provide an ERD in the repository.
