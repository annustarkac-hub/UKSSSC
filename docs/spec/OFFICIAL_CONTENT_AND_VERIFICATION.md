# Official Syllabus, PYQ and Content Verification Protocol

## 1. Source hierarchy

Use primary sources first:
1. UKSSSC official website and official recruitment notification.
2. Official syllabus annexure/corrigendum/addendum for that recruitment.
3. Official question paper uploaded by the commission, where available.
4. Official provisional and final/revised answer keys.
5. Official Uttarakhand government departments, gazette, directorates and portals for state facts/current affairs.
6. NCERT/SCERT/UK Board original textbooks for foundational educational facts, with exact class, book, chapter and edition.
7. PIB and relevant ministry/department releases for national current affairs.

News sites, coaching websites, YouTube, blogs, social media and search snippets may help locate a primary source but are not sufficient evidence for an item labelled official or verified.

## 2. Recruitment-specific syllabus registry

Do not create a single universal “UKSSSC syllabus”. For each stream, record:
- Commission/recruitment name.
- Post name and advertisement/notification number.
- Notification publication date.
- Official source URL and downloaded file checksum.
- Syllabus page/annexure references.
- Exam stages and paper pattern.
- Section names and weights.
- Total questions/marks and duration.
- Negative marking rule.
- Qualifying marks, if explicitly stated.
- Language and skill-test rules.
- Corrigenda/revisions and effective date.
- Reviewer, review date and verification status.

If a field is absent from the notification, store `NOT_SPECIFIED`; do not infer it from another recruitment.

## 3. Question record minimum evidence

Every question requires:
- Stable question ID.
- Exact question text and language.
- Four or configured number of options.
- Correct option and answer-key version.
- Explanation written or reviewed by a qualified content reviewer.
- Stream, section and syllabus-topic mapping.
- Difficulty only if reviewed.
- Content type: original practice, official PYQ, textbook-derived, current-affairs practice.
- Source type and full source reference.
- Source URL or managed source file.
- Page/question number/shift/year where relevant.
- Evidence excerpt or precise locator.
- Created by, reviewed by, approval timestamp.
- Verification state and content version.
- Rights/reuse status for copied paper content.

A question without sufficient evidence stays draft/rejected. `verified_by_admin=true` alone is not enough; approval must reference the evidence record and reviewer identity.

## 4. PYQ rules

- A PYQ must match a source paper, recruitment, year, shift and question number.
- A final/revised official answer key supersedes a provisional key, but retain the earlier version in audit history.
- If an official key is disputed or corrected, store the correction and its source.
- Do not silently normalize wording in a way that changes meaning.
- If scanned PDF OCR is used, compare extracted text against the original page manually.
- Keep a source file checksum to detect replacement or corruption.
- Respect copyright and website terms. Public availability does not automatically grant unrestricted republication rights. Where unclear, link to the official source instead of copying the full paper.

## 5. Research draft pipeline

1. Admin starts a research job with a specific topic and date range.
2. System retrieves candidate source metadata or admin uploads source documents.
3. Extracted claims/questions are saved as `RESEARCH_DRAFT`.
4. Each draft has source URL, access date, excerpt/locator and extraction method.
5. Reviewer verifies the claim against the primary source.
6. Reviewer edits question and explanation, checks ambiguity and distractors.
7. Second reviewer approval is required for high-impact/current-affairs items if configured.
8. Approved content is versioned and published.
9. Revisions or source corrections can unpublish affected questions and invalidate future paper selection.
10. Existing finalized attempts preserve the exact content snapshot used.

AI may assist with drafting, OCR, tagging and explanation suggestions, but must not self-certify accuracy.

## 6. Current affairs freshness

- Every time-sensitive fact has `valid_from`, `valid_until` or `review_due_at`.
- Expired or stale questions are excluded from new exams until reviewed.
- A current-affairs question must include the date and primary source.
- Admin dashboard shows overdue reviews.
- Do not claim “latest” unless the review date and source support it.

## 7. Suggested official research starting points

The agent must verify current URLs from official search results and save them in a source registry. Do not assume URLs remain unchanged:
- UKSSSC official website: https://sssc.uk.gov.in/
- Uttarakhand government portal: https://uk.gov.in/
- Press Information Bureau: https://pib.gov.in/
- NCERT: https://ncert.nic.in/
- Uttarakhand Board of School Education: https://ubse.uk.gov.in/

These are discovery starting points, not proof that a particular syllabus or paper is available.

## 8. Import validation

Reject import rows with:
- Missing source reference.
- Missing topic mapping.
- Missing correct answer.
- Duplicate fingerprint.
- Invalid option count.
- Empty explanation where explanation is required.
- Unapproved verification state.
- Unsupported source type.
- PYQ label without paper/shift/year/question locator.
- Invalid language encoding.

Import into staging only. Bulk import must never bypass reviewer approval.
