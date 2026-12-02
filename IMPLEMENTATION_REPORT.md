# Implementation report

Date: 2026-12-02 · Branch: `claude/new-session-yjwzy2`

## Phase summary

| Phase (docs/spec/ROADMAP_AND_DELIVERABLES.md) | Status |
|---|---|
| 0 — Discovery & setup | Done. Spec copied to `docs/spec/`; monorepo layout as specified; decisions in `docs/DECISIONS.md`. |
| 1 — Supabase foundation | Done. 8 migrations; RLS on every table; role helpers; column-level privileges; audit trail; synthetic fixtures; DB test-suite with Supabase shim. |
| 2 — Content provenance & admin CMS | Done. Source registry (+ storage, SHA-256), stream/pattern builder, syllabus tree, question CMS with versioned keys, CSV staging, reviewer checklist + maker-checker, research drafts, notes, audit log UI. |
| 3 — Exam engine | Done. Weighted selection, unseen preference, pool-sufficiency errors, CSPRNG shuffling, server timer, autosave with sequence numbers, resume, idempotent submit, immutable snapshots, review release, pool health. |
| 4 — Flutter student app | Done (code + tests). Auth, onboarding/consent, multi-stream, home, practice, CBT + palette, timer sync, FLAG_SECURE, lifecycle/multi-window signals, resume, results/review, reporting. |
| 5 — Notes & analytics | Done. Markdown notes, bookmarks, SQLite offline cache with sync/retraction notices; analytics from finalized attempts only with sample-size flags; separate mock/practice. |
| 6 — Hardening & release | Partly done. Threat model + tests, a11y tests, CI, runbooks, secret scanning, release APK build verified. **Not done here:** signed distributable build (no keystore supplied), physical-device tests, staging deploy, backup/restore drill (need a Supabase project). |

## Build / test commands and results

| Component | Commands | Result |
|---|---|---|
| Database | `scripts/test-db.sh` | 44/44 pass |
| Edge Functions | `cd supabase/functions && deno task test && deno lint && deno fmt --check && deno task check` | 8/8 pass, clean |
| Admin web | `npm run lint && npm run typecheck && npm test && npm run build && npm run check-bundle-secrets` | 15/15 pass, build OK |
| Flutter | `flutter analyze && flutter test` | 27/27 pass, 0 issues |

Details: `docs/TEST_REPORT.md`.

## Artifacts

| Deliverable | Location / status |
|---|---|
| Flutter source | `apps/student_flutter` |
| Android release APK | Built in this environment: `flutter build apk --release` succeeded (61.4 MB, app id `app.ukexamprep.student`, target SDK 36). It is **debug-signed and points to a placeholder backend**, so it is for build verification only, not distribution. A distributable build needs `android/key.properties` + `env/prod.json`; AAB via `flutter build appbundle`. CI also builds the APK. |
| Admin source + production build | `apps/admin_web`; `npm run build` → `dist/` (verified) |
| Migrations, RLS, indexes, Edge Functions | `supabase/migrations`, `supabase/functions` |
| `.env.example` | root, `apps/admin_web/.env.example`, `apps/student_flutter/env/example.json` (names/placeholders only) |
| Synthetic seed | `supabase/seed/synthetic_dev_fixtures.sql` (clearly labelled, local only) |
| CSV template + guide | `supabase/seed/question_import_template.csv`, `docs/CSV_IMPORT_GUIDE.md` |
| API docs, ERD | `docs/API.md`, `docs/ERD.md` |
| Tests + report | `supabase/tests`, `supabase/functions/tests`, `apps/*/…test…`, `docs/TEST_REPORT.md` |
| Deployment, rollback, runbooks | `docs/DEPLOYMENT.md` |
| Security/privacy, threat model, limitations | `docs/SECURITY_PRIVACY.md` |
| Content provenance report | `docs/CONTENT_PROVENANCE_REPORT.md` — production content not populated |
| CI | `.github/workflows/ci.yml` |

## Known issues / limitations

- No official content is loaded; students will see "No verified content available" until admins add verified material.
- Edge Functions and both apps have not been exercised against a live Supabase project (no credentials provided;
  Supabase CLI download blocked in this environment). DB logic they rely on is fully tested.
- Android-specific behaviour (FLAG_SECURE, multi-window, wakelock) is implemented via platform channel/plugins but
  only verified with test doubles; verify on devices.
- Recalculated results after an official key revision are not offered (historic results stay frozen; see DECISIONS Q5).
- Privacy notice text is a placeholder pending legal review.
- Admin panel has unit/component tests; no browser E2E suite yet.

## Remaining manual steps

1. Create Supabase project(s); `supabase db push`; configure Auth (email OTP, SMTP, CAPTCHA, redirect URLs), secrets,
   deploy Edge Functions, schedule `expire-attempts` (optional) — `docs/DEPLOYMENT.md` §3.
2. Bootstrap the first super admin (`scripts/bootstrap-super-admin.sql`) and grant reviewer/content roles.
3. Load real content from official sources through the verification workflow (two people).
4. Decide the open questions in `docs/DECISIONS.md` (integrity policy, PYQ rights, key-revision policy, privacy text).
5. Generate the Android keystore, set the final `applicationId`, build APK/AAB, test on physical devices.
6. Deploy the admin build to a static host with the recommended headers; record plan quotas.

## Backend deployment status (2026-12-02)

Supabase project `ozyacxbjiqtplpknklbx` (region ap-southeast-2, PostgreSQL 17), deployed via the Management API:

| Item | Result (verified) |
|---|---|
| Migrations 0100–0900 | applied in order; recorded in `supabase_migrations.schema_migrations` (CLI-compatible) |
| Schema checks | 25 public tables, all with RLS; 51 policies; 24 admin RPCs; private `source-documents` bucket; signup trigger |
| Privilege checks (live, anon key) | `exam_streams`/`questions` → permission denied; `create_exam_attempt` → permission denied |
| Edge Functions | `admin-import-questions`, `admin-manage-student`, `delete-account`, `expire-attempts` ACTIVE, `verify_jwt=true`; unauthenticated calls return 401 |
| Secret | `ALLOWED_ORIGINS=http://localhost:5173` (add the hosted admin URL when known) |
| Auth config | redirect URLs `app.ukexamprep.student://login-callback`, `http://localhost:5173`; email OTP length 6 |
| Not done | Google provider (needs Google OAuth client ID/secret), first super admin (needs a signed-up user), synthetic seed intentionally **not** loaded, no content |
