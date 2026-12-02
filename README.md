# UKSSSC Exam Preparation Platform (unofficial)

Mock tests, practice and short notes for candidates preparing for specific UKSSSC recruitments.
**Accuracy and provenance before content volume:** nothing reaches students until a reviewer has
verified it against a cited primary source. This project is not affiliated with UKSSSC.

| Part | Path | Stack |
|---|---|---|
| Student Android app | `apps/student_flutter` | Flutter 3.50, Material 3, Riverpod, go_router, SQLite |
| Admin panel | `apps/admin_web` | React 18, TypeScript (strict), Vite 6, Tailwind 3, TanStack Query |
| Backend | `supabase/` | PostgreSQL (RLS + SECURITY DEFINER RPCs), Supabase Auth/Storage, Deno Edge Functions |
| Docs | `docs/` | spec (`docs/spec/`), decisions, ERD, API, deployment, security, reports |

## What works

- **Content provenance:** source registry (checksummed evidence files), stream builder from a specific
  notification, versioned patterns (unknown marking values stay *NOT SPECIFIED* and block approval),
  syllabus tree, question CMS with append-only answer-key versions, evidence checklist,
  maker-checker approval, CSV import into drafts only, research drafts, notes workflow, immutable audit log.
- **Exam engine (server-authoritative):** weighted per-section selection of verified questions only,
  unseen-first with an explicit `INSUFFICIENT_VERIFIED_POOL` error (repeats only if the pattern allows and
  disclosed), CSPRNG question/option shuffling, frozen question + key snapshots, server timer, idempotent
  creation/autosave/submission, exact decimal scoring, review release control, integrity signals.
- **Student app:** email-OTP sign-in, minimal profile with consent, multi-stream selection, CBT screen with
  palette, autosave queue that survives restarts, server-synced timer, FLAG_SECURE, lifecycle warnings,
  practice with instant feedback, results and review, performance analytics from real attempts,
  offline notes with retraction handling, question reporting, data export and account deletion. Hindi/English.
- **Admin panel:** all sections of the admin spec, each backed by real queries; dashboards show real
  aggregates with refresh time and honest empty states.

## Quick start

```bash
scripts/test-db.sh                       # fresh PostgreSQL + migrations + 44 DB tests (no Docker needed)
npx supabase start                       # optional full local stack (Docker) with SYNTHETIC fixtures
cd apps/admin_web && npm ci && npm run dev
cd apps/student_flutter && flutter pub get && flutter run --dart-define-from-file=env/dev.json
```

Full instructions: [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md). Environment variable names: [`.env.example`](.env.example).

## Status

See [`IMPLEMENTATION_REPORT.md`](IMPLEMENTATION_REPORT.md). In short: all code paths are implemented and
tested (94 automated tests). **No real exam content is loaded** — no official source pack was supplied
([`docs/CONTENT_PROVENANCE_REPORT.md`](docs/CONTENT_PROVENANCE_REPORT.md)). The Android APK must be built
where the Android SDK is available (CI does this).

## Repository layout

```text
apps/student_flutter/   Flutter app (lib/core, lib/data, lib/domain, lib/features, test/)
apps/admin_web/         React admin (src/app, src/features/*, src/components, src/lib)
supabase/migrations/    schema, RLS, workflow RPCs, exam engine, analytics/import, storage
supabase/functions/     Edge Functions + shared CSV parser + Deno tests
supabase/seed/          SYNTHETIC dev fixtures (local only) + CSV import template
supabase/tests/         Node test-suite (RLS, engine, workflow) + test-only Supabase shim
scripts/                local PostgreSQL helpers, test runner, super-admin bootstrap
docs/                   spec + decisions, ERD, API, CSV guide, deployment, security, reports
.github/workflows/      CI (DB, Deno, admin, Flutter + APK, secret scan)
```
