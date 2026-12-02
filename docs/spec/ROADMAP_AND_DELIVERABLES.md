# Roadmap, Tasks and Final Deliverables

## Phase 0 — Discovery and repository setup
Tasks:
- Inspect repository and existing conventions.
- Create monorepo folders.
- Select Flutter state management and web component strategy.
- Record architecture decisions.
- Create local development instructions and `.env.example`.

Deliverable: compiling skeleton apps and documented setup.

## Phase 1 — Supabase foundation
Tasks:
- Create migrations for core schema.
- Add constraints, indexes and RLS.
- Create role-check helper functions.
- Add local/test fixtures clearly labelled synthetic.
- Write RLS tests.

Deliverable: reproducible database setup with passing access-control tests.

## Phase 2 — Content provenance and admin CMS
Tasks:
- Source registry and stream builder.
- Syllabus topic tree.
- Question editor and answer-key versioning.
- CSV staging/import validation.
- Reviewer approval workflow.
- Audit log.
- Research drafts pipeline.

Deliverable: admin can create and approve source-backed content; drafts never appear in student content APIs.

## Phase 3 — Exam engine
Tasks:
- Weighted selection by stream pattern.
- Unseen-question preference and pool sufficiency.
- Option/question randomization.
- Server timer and attempt state.
- Autosave, resume and idempotent submit.
- Server scoring and immutable result snapshots.

Deliverable: backend exam engine with unit/integration tests.

## Phase 4 — Flutter student app
Tasks:
- Authentication/profile.
- Multi-stream selection.
- Home and practice.
- CBT interface and palette.
- Timer sync and secure screen flag.
- Lifecycle warning and resume behavior.
- Results and question reporting.

Deliverable: end-to-end Android mock exam.

## Phase 5 — Notes and analytics
Tasks:
- Markdown notes CMS and student reader.
- Offline cache/bookmarks.
- Performance aggregates and charts.
- Empty states and sample-size warnings.

Deliverable: notes and real-data performance tracking.

## Phase 6 — Hardening and release
Tasks:
- Threat-model review.
- RLS and abuse tests.
- Accessibility and low-end device tests.
- Performance profiling.
- Backup/restore drill.
- Build APK/AAB.
- Deploy admin panel.
- Write runbooks and implementation report.

Deliverable: release candidate and handover package.

## Final output checklist

- [ ] Flutter source code.
- [ ] Android release APK; AAB if signing details supplied.
- [ ] React admin source and production build.
- [ ] Supabase migrations and Edge Functions.
- [ ] RLS policies and automated tests.
- [ ] CSV import template and validation docs.
- [ ] API documentation.
- [ ] ERD.
- [ ] `.env.example`, no real secrets.
- [ ] Deployment and rollback guide.
- [ ] Content provenance report.
- [ ] Test report.
- [ ] Security and privacy limitations.
- [ ] `IMPLEMENTATION_REPORT.md`.
- [ ] No fake questions, answer keys, metrics or official claims.

## Practical sequencing

Do not start by populating thousands of questions. First prove the end-to-end pipeline with a small set of **synthetic test fixtures** that are clearly labelled as non-production. Then load a small, manually verified real content batch. Scale only after the review and audit workflow is proven.
