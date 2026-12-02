# Content provenance report

**Status: production content is NOT populated.**

No official source pack (UKSSSC recruitment notification, syllabus annexure, corrigendum,
question paper or answer key) was supplied with the project brief, and no official document
was downloaded, transcribed or reconstructed by the implementation. Consequently:

| Content | Loaded | Verification |
|---|---|---|
| Exam streams / patterns | none (production) | — |
| Syllabus topics | none (production) | — |
| Questions / PYQs / answer keys | none (production) | — |
| Short notes | none (production) | — |
| Sources | none (production) | — |

## Synthetic development fixtures

`supabase/seed/synthetic_dev_fixtures.sql` (local development only) creates:
one stream "[SYNTHETIC] Demo stream — not a real exam", two sections, two topics, 40 trivial
"choose the Correct option" items, one note. Every row is `is_synthetic = true`, the only
source is of type `SYNTHETIC_TEST_FIXTURE` (`https://example.invalid/...`), every visible string
starts with `[SYNTHETIC]`, and the marking values (+2 / −0.5, 15 minutes) were chosen to be
obviously not a real rule. The student app shows a "SYNTHETIC TEST CONTENT" banner for such
attempts. The database refuses synthetic sources in CSV imports and through the API.

Automated tests create their own synthetic data inside a throwaway test database.

## How real content enters the system

1. Register each official document in the Source Registry (URL and/or uploaded PDF with SHA-256,
   page locator, reproduction-rights status).
2. Create the stream from that notification; enter the pattern exactly as stated (unknown values stay
   NOT SPECIFIED, which blocks approval). A reviewer approves it.
3. Build the syllabus tree from the annexure; a reviewer activates topics.
4. Add questions (editor, CSV staging, or promoted research drafts) with source + locator + answer key.
5. A different reviewer approves each item with the evidence checklist.

Re-generate this report from the database at any time:

```sql
select s.source_type, s.title, s.publisher, s.url, s.sha256, s.rights_status,
       count(distinct q.id) filter (where q.status = 'APPROVED') as approved_questions,
       count(distinct st.id) filter (where st.status = 'PUBLISHED') as published_streams
from sources s
left join questions q on q.source_id = s.id
left join exam_streams st on st.source_id = s.id
where not s.is_synthetic
group by s.id order by s.source_type, s.title;
```
