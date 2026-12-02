# Admin Panel Specification

## 1. Navigation

- Overview
- Exam Streams
- Syllabus Builder
- Question Bank
- PYQ Library
- Research Drafts
- Short Notes
- Student Management
- Question Reports
- Exam Attempts / Integrity Events
- Audit Log
- Settings / Admin Roles

## 2. Dashboard

Display actual database aggregates:
- registered students;
- active users in selected time window;
- attempts by stream;
- completed vs in-progress attempts;
- verified question counts by stream/section;
- content needing review;
- open question reports;
- question-pool sufficiency warnings.

All metrics show date range and refresh time. Empty state must say no data, not show fake numbers.

## 3. Stream builder

Create stream from notification metadata. Add:
- post/recruitment details;
- official notification source;
- syllabus topics;
- paper stages;
- section question counts;
- marks and negative marking;
- duration;
- qualifying rule;
- languages;
- effective date and version.

Validate total section questions against total paper count. Require reviewer approval before publish.

## 4. Question CMS

- Create/edit draft.
- Language-specific question text and options.
- Topic and section mapping.
- Correct answer and explanation.
- Source picker and exact locator.
- Content type and PYQ metadata.
- Duplicate detection.
- Preview student rendering.
- Reviewer checklist.
- Approve/reject/retire with reason.
- Version history and audit log.

Do not permit a one-click “verify all imported questions” action.

## 5. Bulk import

Provide downloadable CSV template and sample schema. Upload flow:
1. Parse file safely.
2. Validate required columns and types.
3. Show row-level errors.
4. Detect duplicates.
5. Import valid rows as drafts only.
6. Attach source evidence.
7. Reviewer approval required.

## 6. Research drafts

- Candidate source list and access date.
- Extracted statement/question.
- Source locator.
- Research method (manual, OCR, assisted draft).
- Verification checklist.
- Reviewer notes.
- Approve/reject.
- Never auto-publish.

## 7. Student management

- Search by internal ID/name with privacy controls.
- View stream selections and attempt summaries.
- Suspend/reactivate with reason and audit.
- Reset sessions only through secure backend operation.
- Do not expose passwords or OTPs.
- Avoid displaying full phone/email unless operationally necessary.

## 8. Reports and integrity

- Filter by report status, stream, question and date.
- Assign reviewer and record resolution.
- Integrity timeline is advisory, not conclusive.
- Provide appeal notes and resolution state.

## 9. Roles and audit

- Super Admin: all permissions.
- Content Admin: create/edit drafts and manage assigned content.
- Reviewer: approve/reject assigned content.
- Support Admin: limited user support and attempt metadata.
- Every privileged action records actor, timestamp, entity, before/after and reason.
