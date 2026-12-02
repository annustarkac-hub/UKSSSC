# Architecture decisions and open questions

Spec documents live in `docs/spec/` (copied unchanged from the supplied package).
This file records where the implementation refines the spec, and what still needs
a human decision. Nothing listed under "Open questions" has been guessed.

## Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | **Server-side exam engine in PostgreSQL** (`SECURITY DEFINER` RPCs: `create_exam_attempt`, `save_answer`, `submit_exam`, …) instead of Deno Edge Functions. | Generation, row locking, idempotency and scoring need one transaction. SQL functions give that, are testable on plain PostgreSQL, and avoid a second network hop. Edge Functions are used only where SQL cannot act (Auth admin API, CSV parsing, scheduled sweeps). |
| D2 | **Answer keys never live on `questions`.** `question_answer_keys` is an append-only versioned table; students have no grant on it. Students also have **no** grant on `questions` or `attempt_questions`; they receive question content only through RPC payloads. | Spec §"split student-safe question data from answer-key data". Defence in depth: even a bug in an RLS policy cannot leak keys through those tables. |
| D3 | **Stable `stream_sections`** per stream + per-pattern `exam_sections` (counts/marks). Topics and questions reference the stable section. | The spec puts `section_id` on topics/questions but sections on pattern versions; a pattern revision would orphan every question. |
| D4 | **NULL marking values mean NOT_SPECIFIED.** A pattern cannot be approved until `correct_marks` and `wrong_penalty` are filled from the notification. | Spec: "If a field is absent from the notification, store NOT_SPECIFIED; do not infer". No UKSSSC-wide +1/−0.25 rule is hard-coded anywhere. |
| D5 | **Frozen question snapshot** (`attempt_questions.question_snapshot`) + key version per attempt question. | Later edits/retirements/key revisions never change a finalized result. Tested. |
| D6 | **Status/approval columns are not client-writable** (column-level `GRANT`s) and guarded by triggers; transitions only through audited RPCs that check role + evidence. | Hiding buttons is not security; a content admin cannot `UPDATE questions SET status='APPROVED'`. |
| D7 | **Maker-checker** (`require_distinct_reviewer`, default `true`): the creator/last editor cannot approve their own question, pattern or note. | Spec asks for human verification and optional second reviewer; with the setting on, every approval is a second person. Super admin can change it (audited). |
| D8 | **Generic audit trigger** on every admin-managed table + reason captured from RPCs (`app.audit_reason`). Answer-key values are redacted from audit payloads; audit rows are immutable. | Every privileged change is auditable without relying on the UI. |
| D9 | **Section order kept, questions shuffled within sections; options shuffled per attempt** with `gen_random_uuid()` (PostgreSQL CSPRNG). | Mirrors real CBT section flow while satisfying "randomize server-side using a cryptographically secure random source". |
| D10 | **Practice attempts reuse the engine** (mode `PRACTICE`): same eligibility rules, optional duration, per-question `check_practice_answer` that locks the answer. Practice and mock analytics are separated. | One code path for eligibility = no way for practice to leak unverified content. |
| D11 | **Seen-question history counts practice and mock.** | "Exclude previously attempted questions where possible." |
| D12 | **Business errors return an envelope** `{ok:false,error:{code,message,details}}` from student RPCs; authorization failures raise. | State changes before the error (finalizing an expired attempt, logging a failed generation) must commit. |
| D13 | Flutter: **Riverpod** (DI + data), **ChangeNotifier `ExamSession`** for the exam state machine, **go_router**, **sqflite** for offline notes, **shared_preferences** for the pending-answer queue. | `ExamSession` is pure Dart and fully unit-tested with fake time. sqflite avoids code generation. |
| D14 | Flutter 3.50 moved Material into `material_ui`; the app imports `package:material_ui`. Localization delegates are built explicitly (`lib/core/l10n.dart`) because gen-l10n's default list still points at the deprecated classes (Hindi AppBar crashed without this; covered by tests). | Toolchain change discovered during implementation. |
| D15 | Admin web: **React 18 + Vite 6 + Tailwind 3 + TanStack Query**, native `<dialog>` and semantic HTML instead of a component library; `eslint-plugin-jsx-a11y` enforces accessibility rules. | Fewer dependencies; keyboard/screen-reader behaviour comes from native elements. |
| D16 | **Google sign-in is the primary sign-up/login** (Supabase OAuth, browser flow returning to `app.ukexamprep.student://login-callback`; admin panel too). Email OTP stays as a fallback. A new Google account gets a profile with only its display name; no admin role is ever granted by signing in. | Requested by the owner. Browser flow needs no Android SHA-1 registration and no extra native SDK; only the Google OAuth client configured in Supabase. |
| D17 | Android `applicationId` is `app.ukexamprep.student`, app label "UK Exam Prep", and the UI states "unofficial". | Avoid implying the app is published by UKSSSC. The owner should choose the final ID before the first public release (it cannot change afterwards). |
| D18 | Student-visible privacy consent is stored on the device (`privacy_consent_v1`). | No consent column exists in the spec's `profiles`; adding a server-side consent log is listed below as an open question. |

## Open questions (need an owner decision)

1. **Official source pack.** No UKSSSC notification, syllabus annexure, question paper or answer key was supplied. Production content is therefore empty. See `CONTENT_PROVENANCE_REPORT.md`.
2. **Reproduction rights for PYQs.** The system blocks approval of PYQs whose source has `rights_status` `UNKNOWN`/`LINK_ONLY`. A legal decision is needed before any full paper is reproduced.
3. **Integrity policy per stream.** Whether a third focus-loss auto-submits is configurable per pattern (`integrity_auto_submit_after`); the default is warnings only. Choose a policy and an appeal process.
4. **Second-device policy during an active mock.** Implemented: one active mock per account; the attempt can be resumed from any signed-in device (server state is authoritative). If a stricter policy is wanted (block or force re-auth), decide it.
5. **Recalculation after official key revision.** Historic results are never mutated (tested). A distinct, audited "recalculated result" feature is not built yet — decide whether students should see recalculated estimates.
6. **Privacy notice, grievance contact, retention periods** must be written/approved by counsel; the in-app notice is a placeholder that says so.
7. **Server-side consent record** (see D18) — needed if counsel requires proof of consent.
8. **Hosting choice** for the admin panel (any static host) and Supabase plan; current free-tier limits must be checked at launch time.
9. **Android signing keystore** and whether to publish on Google Play (registration fee) or distribute the APK directly.
