# API reference

All calls use the Supabase client SDK with the user's session (JWT). Student and admin
apps hold only the **anon/publishable** key. Authorization is enforced by PostgreSQL
(RLS + role checks inside each function), never by the client.

- **RPC** = `POST /rest/v1/rpc/<name>` (`supabase.rpc(name, params)`).
- **Edge Function** = `POST /functions/v1/<name>`.

## Error model

Student exam RPCs return an envelope; other functions raise.

```json
{ "ok": false, "error": { "code": "INSUFFICIENT_VERIFIED_POOL", "message": "…", "details": { "sections": [ { "section": "gk", "required": 40, "available_verified": 27, "available_unseen": 12 } ] } } }
```

Raised errors arrive as PostgREST errors whose `message` is the stable code and
`details` is JSON (e.g. `QUESTION_INCOMPLETE` + `{"problems":[{"code":"ANSWER_KEY_MISSING"}]}`).
Edge Functions return `{ ok:false, error:{ code, message, details, request_id } }` with an
HTTP status (400/401/403/404/409/413/5xx). No stack traces or secrets are returned.

Common codes: `UNAUTHORIZED`, `FORBIDDEN`, `ACCOUNT_SUSPENDED`, `NOT_FOUND`, `RATE_LIMITED`,
`REASON_REQUIRED`, `INVALID_REQUEST`.

## Student exam engine (RPC)

| Function | Params | Returns / notes |
|---|---|---|
| `create_exam_attempt` | `p_stream_id uuid, p_mode 'MOCK'\|'PRACTICE', p_idempotency_key text(8–128), p_options jsonb` | Attempt payload. Same key ⇒ same attempt (`replayed:true`). Practice options: `stream_section_id`, `topic_id`, `content_type`, `paper_year`, `question_count` (1–100), `duration_seconds` (60–14400, optional). Errors: `STREAM_NOT_AVAILABLE`, `PATTERN_NOT_VERIFIED`, `INSUFFICIENT_VERIFIED_POOL`, `ACTIVE_ATTEMPT_EXISTS` (`details.attempt_id`), `RATE_LIMITED`. Practice may add `notice:{code:'PRACTICE_POOL_SMALL', requested, served}`. |
| `get_attempt` | `p_attempt_id` | Attempt payload; finalizes first if the server expiry passed. |
| `get_active_attempts` | — | `{attempts:[{attempt_id, stream_name, mode, expires_at}]}` |
| `save_answer` | `p_attempt_id, p_question_id, p_selected_option_id uuid\|null, p_marked_for_review bool, p_client_sequence bigint` | `{applied, saved_at, server_now, response}`. Applied only if `client_sequence` ≥ stored (out-of-order retries are ignored). Errors: `ATTEMPT_EXPIRED` (attempt finalized), `ATTEMPT_NOT_ACTIVE`, `QUESTION_NOT_IN_ATTEMPT`, `OPTION_NOT_IN_QUESTION`, `ANSWER_LOCKED`. |
| `record_visit` | `p_attempt_id, p_question_id` | Persists the palette "visited" state. |
| `submit_exam` | `p_attempt_id, p_idempotency_key` | Result payload. Row-locked; duplicates return the stored result (`replayed:true`) and never rescore. |
| `get_attempt_result` | `p_attempt_id` | Result payload; `ATTEMPT_NOT_FINALIZED` before submission. |
| `check_practice_answer` | `p_attempt_id, p_question_id` | Practice only: `{correct_option_id, is_correct, explanation, source}`; locks that answer. `NOT_PRACTICE_MODE` for mocks. |
| `log_integrity_event` | `p_attempt_id, p_event_type, p_client_timestamp, p_app_version, p_metadata` | `{focus_loss_count, auto_submit_after, auto_submitted}`. Types: `APP_PAUSED`, `APP_RESUMED`, `APP_INACTIVE`, `MULTI_WINDOW`, `NETWORK_LOST`, `NETWORK_RESTORED`, `BACK_ATTEMPT`, `OTHER`. Advisory only. |

**Attempt payload** (never contains a correct option, key version or hidden explanation):
`attempt_id, stream_id, stream_name, mode, status, server_now, started_at, expires_at, remaining_seconds,
duration_seconds, pattern_version, language_config, unanswered_marks, integrity_auto_submit_after,
practice_explanations, repeats_used, contains_synthetic_content, sections[{stream_section_id,key,name,question_count,marks_per_correct,wrong_penalty}],
questions[{question_id, position, stream_section_id, text, options[{id,text}] (randomized), content_type, paper_year, is_synthetic, response, practice_feedback}], disclaimer`.

**Result payload**: counts, `score`, `max_score`, `negative_marks` (exact decimal **strings**), `sections[]`,
`topics[]`, `qualifying` (only if the pattern defines an official rule), `review_available`, `review[]`
(correct option + explanation + source, only after release), `disclaimer`.

## Student data (RLS-protected tables + RPC)

| Resource | Access |
|---|---|
| `profiles` | select own; update `display_name`, `district`, `preferred_language` only |
| `exam_streams`, `stream_sections`, `syllabus_topics`, `stream_pattern_versions`, `exam_sections` | published / approved rows only |
| `student_streams`, `note_bookmarks` | own rows; insert only for published streams/notes |
| `short_notes` | `PUBLISHED` notes of published streams |
| `exam_attempts`, `attempt_responses`, `question_attempt_history`, `integrity_events`, `reported_questions` | own rows (read); reports insertable only for questions served to the student |
| `my_performance(p_stream_id)` | mock + practice aggregates from finalized attempts (`accuracy` null when nothing attempted; `low_sample` flag on topics) |
| `notes_sync(p_stream_ids, p_known {id: version})` | `{changed:[{id,version}], removed:[{id, reason:'RETRACTED'\|'UNAVAILABLE', retracted_reason}]}` |
| `export_my_data()` | JSON export of the caller's data (no answer keys) |
| Edge `delete-account` | deletes the caller's account (admins must be offboarded first: `409 ADMIN_ACCOUNT`) |

## Admin RPCs (role checked in SQL; every call needs a reason ≥ 5 chars unless noted)

| Function | Roles | Purpose |
|---|---|---|
| `my_admin_roles()` | any | UI convenience only |
| `admin_grant_role`, `admin_revoke_role` | SUPER_ADMIN | role management (`LAST_SUPER_ADMIN` protected) |
| `admin_set_setting` | SUPER_ADMIN | `require_distinct_reviewer`, `max_attempts_per_hour` |
| `admin_approve_pattern`, `admin_activate_pattern` | REVIEWER | validates section sum, official source + locator, marking values (`PATTERN_INCOMPLETE{problems}`) |
| `admin_set_topic_status` | REVIEWER | ACTIVE requires source + section |
| `admin_publish_stream_problems` | CONTENT_ADMIN, REVIEWER | dry-run list of publication blockers |
| `admin_set_stream_status` | DRAFT/REVIEW: CONTENT_ADMIN/REVIEWER; PUBLISHED: REVIEWER; ARCHIVED: SUPER_ADMIN | `STREAM_NOT_PUBLISHABLE{problems}` |
| `admin_release_review` | REVIEWER | releases answer review for `ADMIN_RELEASE` patterns |
| `admin_set_answer_key` | CONTENT_ADMIN (drafts), REVIEWER (live) | appends a key version; FINAL PYQ keys need an `OFFICIAL_ANSWER_KEY` source |
| `admin_question_problems` | CONTENT_ADMIN, REVIEWER | evidence check list |
| `admin_submit_question` | CONTENT_ADMIN | DRAFT/REJECTED → IN_REVIEW |
| `admin_review_question` | REVIEWER | `APPROVE` (full checklist + evidence + maker-checker) / `REJECT` |
| `admin_retire_question`, `admin_reopen_question` | REVIEWER (reopen of drafts-in-review also CONTENT_ADMIN) | unpublish / correct |
| `admin_note_transition` | SUBMIT: CONTENT_ADMIN; PUBLISH/RETRACT: REVIEWER; WITHDRAW: both | notes workflow |
| `admin_review_research_draft` | REVIEWER, CONTENT_ADMIN | `PROMOTE` creates a DRAFT question; `REJECT` |
| `admin_stage_import` | CONTENT_ADMIN | CSV rows → DRAFT questions + PROVISIONAL/FINAL key v1; `p_dry_run` |
| `admin_update_report` | CONTENT_ADMIN, REVIEWER, SUPPORT_ADMIN | triage; closing requires a resolution note |
| `admin_set_student_suspension` | SUPPORT_ADMIN | voids running attempts |
| `admin_annotate_integrity_event` | SUPPORT_ADMIN, REVIEWER | review note / appeal status (event facts immutable) |
| `admin_search_students` | SUPPORT_ADMIN | name / internal id; never returns email/phone |
| `admin_dashboard_metrics(p_from, p_to)` | CONTENT_ADMIN, REVIEWER, SUPPORT_ADMIN | real aggregates + `refreshed_at` |
| `admin_pool_health(p_stream_id)` | CONTENT_ADMIN, REVIEWER | eligible/required per section, overlap-free paper count, reuse rate, failures |
| `system_expire_overdue_attempts()`, `system_revoke_sessions(uuid)` | service role only | maintenance |

Spec name mapping: `create-exam-attempt` → `create_exam_attempt`, `save-answer` → `save_answer`,
`get-attempt` → `get_attempt`, `submit-exam` → `submit_exam`, `report-question` → insert into
`reported_questions`, `admin-review-question` → `admin_review_question`, `admin-publish-stream` →
`admin_set_stream_status(..,'PUBLISHED',..)`, `admin-revoke-content` → `admin_retire_question` /
`admin_note_transition(..,'RETRACT',..)`.

## Edge Functions

| Name | Auth | Body | Notes |
|---|---|---|---|
| `admin-import-questions` | user JWT (CONTENT_ADMIN checked in SQL) | `{stream_id, file_name, csv, dry_run=true}` | parses CSV (≤5 MB, ≤2000 rows), computes SHA-256, calls `admin_stage_import`; never uses the service role |
| `admin-manage-student` | user JWT (SUPPORT_ADMIN checked in SQL) | `{student_id, action: SUSPEND\|REACTIVATE\|REVOKE_SESSIONS, reason}` | DB change first, then Auth ban / session revocation with the service role |
| `delete-account` | user JWT | `{}` | deletes the caller |
| `expire-attempts` | service-role bearer | — | scheduled sweep; attempts also expire lazily on any read/write |
