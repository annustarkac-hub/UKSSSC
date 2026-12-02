# CSV question import — template and validation guide

Template: `supabase/seed/question_import_template.csv` (header only, also downloadable
from **Admin → Bulk Import**). Import creates **DRAFT / UNVERIFIED** questions only.
Every row must still be submitted and approved by a reviewer before any student sees it.
There is no "verify all" action.

## Format

- UTF-8 (BOM allowed), comma-separated, RFC 4180 quoting (`"a, b"`, `""` for a quote,
  quoted multi-line fields allowed). Max 5 MB and 2000 data rows per file.
- Header names are case-insensitive; unknown or duplicate columns reject the file.

| Column | Required | Notes |
|---|---|---|
| `section_key` | yes | key of a section in the selected stream (e.g. `general-hindi`) |
| `topic_id` | yes | UUID of a topic of that stream; its section must match `section_key` |
| `content_type` | yes | `ORIGINAL_PRACTICE`, `OFFICIAL_PYQ`, `TEXTBOOK_DERIVED`, `CURRENT_AFFAIRS` |
| `question_hi`, `question_en` | at least one | every language used in the question must be present in every option |
| `option_a_hi` … `option_f_en` | 2–6 options, contiguous from A | |
| `correct_option` | yes | letter `A`–`F` of an existing option |
| `explanation_hi`, `explanation_en` | at least one | |
| `source_id` | yes | UUID of a registered source (Source Registry); synthetic fixture sources are rejected |
| `source_locator` | yes | page / question number / paragraph |
| `evidence_excerpt` | recommended | short excerpt supporting the answer |
| `key_source_id`, `key_status` | optional | `PROVISIONAL` (default), `FINAL`, `REVISED_FINAL` |
| `paper_year`, `shift`, `question_number` | **required for `OFFICIAL_PYQ`** | PYQ source must be `OFFICIAL_QUESTION_PAPER` |
| `difficulty` | optional | 1–5, only if reviewed |
| `valid_from`, `review_due_at` | **required for `CURRENT_AFFAIRS`** | ISO dates |
| `valid_until` | optional | |
| `status`, `verification_state` | must be blank (or `DRAFT` / `UNVERIFIED`) | anything else is rejected |

## Row error codes

`SECTION_NOT_FOUND`, `TOPIC_MAPPING_MISSING`, `TOPIC_SECTION_MISMATCH`, `SOURCE_REFERENCE_MISSING`,
`SYNTHETIC_SOURCE_NOT_IMPORTABLE`, `SOURCE_LOCATOR_MISSING`, `QUESTION_TEXT_MISSING`, `EXPLANATION_MISSING`,
`INVALID_OPTION_COUNT`, `OPTION_LANGUAGE_INCOMPLETE`, `CORRECT_ANSWER_MISSING`, `CORRECT_ANSWER_NOT_AN_OPTION`,
`INVALID_KEY_STATUS`, `UNSUPPORTED_CONTENT_TYPE`, `CONTENT_TYPE_MISSING`, `PYQ_LOCATOR_INCOMPLETE`,
`PYQ_SOURCE_NOT_OFFICIAL_PAPER`, `CURRENT_AFFAIRS_DATES_MISSING`, `INVALID_NUMBER_OR_DATE`,
`INVALID_TEXT_ENCODING` (control characters or U+FFFD), `DUPLICATE_IN_FILE`, `DUPLICATE_FINGERPRINT`,
`STATUS_MUST_BE_DRAFT`, `UNAPPROVED_VERIFICATION_STATE`, `COLUMN_COUNT_MISMATCH`, `DB_REJECTED: …`.

Duplicate detection uses a normalized fingerprint of question + option text (case/whitespace-insensitive).

## Workflow

1. Register the source documents first (Source Registry) and note their IDs.
2. Admin → Bulk Import → choose stream → choose file → **Validate (dry run)**.
3. Fix rejected rows and re-validate. When satisfied, **Stage valid rows as drafts**.
   The batch (file name, SHA-256, row errors) is recorded in `import_batches` and the audit log.
4. Open each staged question, check evidence, set/confirm the answer key, **Submit for review**.
5. A *different* reviewer approves with the checklist.
