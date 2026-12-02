# Test execution report

Run on 2026-12-02 in the build container (Linux x86_64). Commands are the same ones CI runs
(`.github/workflows/ci.yml`).

| Suite | Command | Result |
|---|---|---|
| Database: migrations on a fresh DB + RLS + exam engine + admin workflow | `scripts/test-db.sh` | **44 / 44 passed** |
| Edge Functions (Deno): CSV parser + import handler | `deno test --allow-env tests/` · `deno lint` · `deno fmt --check` · `deno check` | **8 / 8 passed**, lint/fmt/typecheck clean |
| Admin web | `npm run lint` · `npm run typecheck` · `npm test` · `npm run build` · `npm run check-bundle-secrets` | **15 / 15 passed**, build OK, no secrets in bundle |
| Flutter | `flutter analyze` · `flutter test` · `dart format --set-exit-if-changed` | **27 / 27 passed**, analyzer clean |
| Android release APK | `flutter build apk --release --dart-define-from-file=<placeholder>` | **Built** (61.4 MB universal APK, `app.ukexamprep.student` 0.1.0+1, target SDK 36, **debug-signed**, placeholder backend URL — for testing only) |
| **Total** | | **94 automated tests, 0 failures** |

## Coverage of the spec's required scenarios (docs/spec/TESTING_AND_ACCEPTANCE.md)

| Requirement | Test |
|---|---|
| Student reads own profile only | `rls.test.mjs` › own profile only |
| Own attempts/responses only | `rls.test.mjs` › cross-student isolation; `exam_engine.test.mjs` › another student cannot… |
| Students cannot query answer keys | `rls.test.mjs` › cannot read questions/answer keys/attempt_questions |
| Students cannot modify score, role, approval, pattern | `rls.test.mjs` › cannot write scores, statuses, roles, keys or audit |
| Reviewer/support/content-admin boundaries | `rls.test.mjs` › support admin…; reviewer cannot manage roles… |
| Unauthenticated access | `rls.test.mjs` › anon role has no table access |
| Correct / wrong / unanswered marks, exact fractional penalty | `exam_engine.test.mjs` › scoring…; per-section overrides |
| Section counts match pattern | › paper follows section counts |
| Unverified/rejected/retired never selected | › paper follows…; › retired, rejected, unverified, overdue… excluded |
| Insufficient pool → explicit error | › insufficient verified pool… |
| Option randomization preserves identity | › paper follows… (permutation check) and scoring tests use option ids |
| Idempotent creation | › idempotent creation; one active mock |
| Duplicate submit does not change score | › duplicate submit (concurrent) |
| Expired attempt rejects answers; server clock controls expiry | › server expiry…; › client cannot set or extend timing; Flutter `ExamTimer` |
| Revised key does not mutate history | › revised answer key… |
| Admin: approval requires source/locator/key/checklist; maker-checker; audit | `admin_workflow.test.mjs` › question lifecycle…; › super admin role management is audited |
| Publication validates pattern/topic completeness | › stream builder → pattern approval → publish validation |
| CSV validation with row-level errors, drafts only | › CSV staging import…; Deno CSV tests |
| Drafts never visible to students | `rls.test.mjs` › students only see published…; engine excludes drafts |
| Dashboard shows zeros / empty states, not fixtures | admin `components.test.tsx` › dashboard |
| E2E 9–10: report → retire → new attempts exclude it | `admin_workflow.test.mjs` › E2E: report → reviewer retires… |
| Flutter: palette persistence, autosave/retry, restart recovery, timer sync, submit confirmation & timeout, Hindi/English, text scaling, a11y labels, offline notes | `exam_session_test.dart`, `widgets_test.dart`, `notes_cache_test.dart`, `domain_test.dart` |

## Not executed here (and why)

| Gate | Status |
|---|---|
| Edge Functions against a live Supabase project | Not run: no project credentials were provided and the Supabase CLI binary could not be downloaded in this environment. Handlers are unit-tested with injected clients. |
| Admin web / Flutter against a live backend (E2E 1–8 through the UIs) | Not run for the same reason. The underlying RPC flows are covered by the database tests. |
| Physical-device install, low-end device profiling | Requires hardware. |
| Backup/restore drill, staging deploy smoke test | Requires a Supabase project. |
