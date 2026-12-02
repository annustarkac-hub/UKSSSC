# Database ERD

Generated from `supabase/migrations/*.sql`. `auth.users` is Supabase Auth.
Grey notes: students have **no** direct access to `questions`, `question_answer_keys`,
`attempt_questions`, `question_review_events`, `research_drafts`, `audit_logs`.

```mermaid
erDiagram
  AUTH_USERS ||--|| PROFILES : "has"
  AUTH_USERS ||--o{ USER_ROLES : "granted"
  SOURCES ||--o{ EXAM_STREAMS : "notification"
  EXAM_STREAMS ||--o{ STREAM_SECTIONS : "has stable"
  EXAM_STREAMS ||--o{ STREAM_PATTERN_VERSIONS : "versions"
  EXAM_STREAMS }o--|| STREAM_PATTERN_VERSIONS : "active pattern"
  STREAM_PATTERN_VERSIONS ||--o{ EXAM_SECTIONS : "allocates"
  STREAM_SECTIONS ||--o{ EXAM_SECTIONS : "counted in"
  EXAM_STREAMS ||--o{ SYLLABUS_TOPICS : "syllabus"
  SYLLABUS_TOPICS ||--o{ SYLLABUS_TOPICS : "parent"
  STREAM_SECTIONS ||--o{ SYLLABUS_TOPICS : "maps to"
  SOURCES ||--o{ SYLLABUS_TOPICS : "cited by"
  EXAM_STREAMS ||--o{ QUESTIONS : "bank"
  SYLLABUS_TOPICS ||--o{ QUESTIONS : "topic"
  SOURCES ||--o{ QUESTIONS : "evidence"
  QUESTIONS ||--o{ QUESTION_ANSWER_KEYS : "key versions (append-only)"
  QUESTIONS ||--o{ QUESTION_REVIEW_EVENTS : "history"
  AUTH_USERS ||--o{ STUDENT_STREAMS : "selects"
  EXAM_STREAMS ||--o{ STUDENT_STREAMS : ""
  AUTH_USERS ||--o{ EXAM_ATTEMPTS : "takes"
  EXAM_STREAMS ||--o{ EXAM_ATTEMPTS : ""
  STREAM_PATTERN_VERSIONS ||--o{ EXAM_ATTEMPTS : "frozen pattern"
  EXAM_ATTEMPTS ||--o{ ATTEMPT_QUESTIONS : "snapshot"
  QUESTION_ANSWER_KEYS ||--o{ ATTEMPT_QUESTIONS : "frozen key version"
  ATTEMPT_QUESTIONS ||--o| ATTEMPT_RESPONSES : "response"
  AUTH_USERS ||--o{ QUESTION_ATTEMPT_HISTORY : "seen"
  QUESTIONS ||--o{ QUESTION_ATTEMPT_HISTORY : ""
  EXAM_ATTEMPTS ||--o{ INTEGRITY_EVENTS : "signals"
  EXAM_STREAMS ||--o{ SHORT_NOTES : "notes"
  SHORT_NOTES ||--o{ NOTE_BOOKMARKS : ""
  AUTH_USERS ||--o{ NOTE_BOOKMARKS : ""
  QUESTIONS ||--o{ REPORTED_QUESTIONS : "reports"
  AUTH_USERS ||--o{ REPORTED_QUESTIONS : "reports"
  EXAM_STREAMS ||--o{ RESEARCH_DRAFTS : ""
  RESEARCH_DRAFTS |o--o| QUESTIONS : "promoted to DRAFT"
  EXAM_STREAMS ||--o{ IMPORT_BATCHES : "csv staging"
  EXAM_STREAMS ||--o{ GENERATION_FAILURES : "pool shortfalls"

  QUESTIONS {
    uuid id PK
    content_type content_type
    jsonb question_text "lang-keyed"
    jsonb options "[{id,text}]"
    question_status status
    verification_state verification_state
    uuid source_id FK "NOT NULL"
    text source_locator "NOT NULL"
    int paper_year "PYQ required"
    text fingerprint "duplicate detection"
    int content_version
  }
  QUESTION_ANSWER_KEYS {
    uuid question_id PK
    int answer_version PK
    uuid correct_option_id
    key_status key_status
    timestamptz superseded_at
  }
  EXAM_ATTEMPTS {
    uuid id PK
    attempt_mode mode
    attempt_status status
    timestamptz server_started_at
    timestamptz server_expires_at
    numeric score
    text idempotency_key "unique per student"
  }
  ATTEMPT_QUESTIONS {
    uuid attempt_id PK
    uuid question_id PK
    int position
    uuid_array option_order
    jsonb question_snapshot
    int answer_key_version
    numeric max_marks
    numeric wrong_penalty
  }
  AUDIT_LOGS {
    bigint id PK
    uuid actor_id
    text action
    text entity_type
    jsonb before
    jsonb after
    text reason
  }
```
