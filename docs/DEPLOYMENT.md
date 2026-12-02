# Deployment, operations and runbooks

> "Free" means no subscription cost **within current plan limits**. Supabase, static hosting,
> GitHub Actions and email quotas change over time. Check current limits at launch and
> record them in the table at the end. SMS OTP, a domain, backups/PITR, extra bandwidth and
> Google Play registration all cost money.

## 1. Tool versions used for this build

| Tool | Version |
|---|---|
| PostgreSQL (tests) | 16.x (Supabase projects run 15/16/17; migrations use only PG 15+ features) |
| Node.js | 22.x (npm 10) |
| Deno (Edge Functions) | 2.x |
| Flutter | 3.50.1 stable (Dart 3.12), Java 17 for Android builds |
| Supabase CLI | current stable (`npx supabase@latest`) |

## 2. Local development

```bash
# Database + tests on a throwaway PostgreSQL (no Docker needed)
scripts/test-db.sh                       # applies shim + migrations to a fresh DB and runs 44 tests

# Or a full local Supabase stack (Docker required)
npx supabase start                       # applies supabase/migrations and the SYNTHETIC seed
npx supabase functions serve             # Edge Functions on :54321/functions/v1
DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:54322/postgres scripts/test-db.sh

# Edge Functions
cd supabase/functions && deno task test && deno lint && deno check */index.ts

# Admin web
cd apps/admin_web && cp .env.example .env.local   # set VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY
npm ci && npm run dev        # http://localhost:5173
npm run lint && npm run typecheck && npm test && npm run build && npm run check-bundle-secrets

# Flutter
cd apps/student_flutter && cp env/example.json env/dev.json   # fill in URL + anon key
flutter pub get && flutter analyze && flutter test
flutter run --dart-define-from-file=env/dev.json
```

Android emulator → local Supabase: use `http://10.0.2.2:54321` as `SUPABASE_URL` (debug only;
release builds disallow cleartext traffic).

## 3. Backend (Supabase project)

1. Create a project (choose the region closest to Uttarakhand users, e.g. Mumbai).
2. `npx supabase link --project-ref <ref>` then `npx supabase db push` (applies `supabase/migrations`).
   **Do not** run the synthetic seed in production.
3. **Google sign-in (primary sign-up/login):**
   - Google Cloud Console → APIs & Services → OAuth consent screen (app name, support email, privacy policy URL;
     scopes `openid email profile` only). Publish it, otherwise only test users can sign in.
   - Credentials → Create OAuth client ID → type **Web application** → Authorized redirect URI:
     `https://<project-ref>.supabase.co/auth/v1/callback` (local: `http://127.0.0.1:54321/auth/v1/callback`).
   - Supabase → Auth → Providers → Google: enable, paste Client ID + Secret.
   - Supabase → Auth → URL Configuration → Redirect URLs: add `app.ukexamprep.student://login-callback`
     (student app) and the admin origin (e.g. `https://admin.example.org`). If you change the Android
     `applicationId`, change the scheme in `AndroidManifest.xml` and `lib/core/auth_service.dart` too.
   - No SHA-1/Android client is needed: the app uses the browser OAuth flow and returns via the deep link.
   Also enable **Email** (OTP) as a fallback for students without a Google account. Set *Site URL* to the admin URL and add
   redirect URLs for the admin origin. Consider custom SMTP (the built-in sender is rate-limited).
   Configure CAPTCHA (hCaptcha/Turnstile) for sign-ups to reduce automated abuse.
4. Auth → JWT expiry ≤ 1 hour (suspension is enforced immediately in SQL, and refresh tokens are revoked).
5. Storage: the `source-documents` bucket is created by migration (private, 25 MB, PDF/PNG/JPEG/CSV).
6. Edge Functions:
   ```bash
   npx supabase secrets set ALLOWED_ORIGINS=https://admin.example.org
   npx supabase functions deploy admin-import-questions admin-manage-student delete-account expire-attempts
   ```
   `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` are injected by the platform.
7. Schedule the expiry sweep (optional; attempts also expire lazily): Integrations → Cron, every 5 min,
   HTTP POST to `/functions/v1/expire-attempts` with the service-role key, or `select public.system_expire_overdue_attempts();`.
8. Bootstrap the first super admin: sign up in the admin panel, then
   `psql "$DB_URL" -v email='you@domain' -f scripts/bootstrap-super-admin.sql`.
9. Smoke test (RLS): point `DATABASE_URL` at a **staging** project's direct connection and run
   `scripts/test-db.sh` — it creates and drops its own `uksssc_test` database. Never run it against production.
10. Backups: enable the plan's daily backups; additionally schedule `pg_dump --format=custom` exports to
    storage you control (weekly) and keep 4+ copies.

## 4. Admin web hosting

Any static host (Cloudflare Pages, Netlify, Vercel, GitHub Pages, Supabase-hosted bucket + CDN).
Build: `cd apps/admin_web && npm ci && npm run build` → `dist/`. Configure SPA fallback (all paths → `index.html`).
Environment at build time: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` only. Recommended headers:
`Content-Security-Policy: default-src 'self'; connect-src 'self' https://<ref>.supabase.co; img-src 'self' data:; frame-ancestors 'none'`,
`X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`. `npm run check-bundle-secrets` fails if a
service-role token appears in `dist/`.

## 5. Android release

1. Choose the final `applicationId` in `android/app/build.gradle.kts` (cannot change after release).
2. Create an upload keystore (`keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`),
   copy `android/key.properties.example` → `android/key.properties`. Both are gitignored — keep offline backups.
3. `flutter build apk --release --dart-define-from-file=env/prod.json` (direct distribution) and/or
   `flutter build appbundle --release --dart-define-from-file=env/prod.json` (Google Play; one-time developer fee).
4. Without `key.properties` the release APK is **debug-signed** and must not be distributed.
5. Install on at least one low-end and one recent physical device; test Hindi rendering, background/resume
   during a mock, airplane-mode autosave, and FLAG_SECURE (screenshot should be blocked).
6. Direct APK distribution: publish the SHA-256 of the APK alongside the download; users must allow
   "install unknown apps"; there are no automatic updates — announce new versions in-app via a notice.

## 6. Rollback

- **App/admin**: redeploy the previous static build / previous APK.
- **Database**: migrations are forward-only. Write a new corrective migration; for data, restore from backup into a
  new project and copy the affected rows, or use PITR if the plan includes it.
- **Content**: unpublish with `admin_reopen_question` / `admin_retire_question` / note `RETRACT`; nothing is hard-deleted.

## 7. Runbooks

| Situation | Steps |
|---|---|
| Restore database | Dashboard → Backups → restore (or `pg_restore` the latest custom dump into a new project) → point apps to it → re-run RLS smoke test → re-deploy functions/secrets. |
| Compromised admin | Settings & Roles → revoke the role (reason) → Student Management → *Sign out everywhere* for that user → rotate the service-role key if a server secret may be exposed → review audit log for the actor. |
| Bad content publication | Question Bank → Reopen as draft or Retire (removed from new papers immediately; finalized attempts keep their snapshot). Stream: *Unpublish to review*. |
| Incorrect question | Retire; fix via a new draft; second reviewer approves. Optionally answer the related student reports. |
| Revised official answer key | Register the revised key PDF as `OFFICIAL_ANSWER_KEY` → *New key version* with `REVISED_FINAL` (reviewer). New attempts use it; historic results are unchanged (see DECISIONS open question 5). |
| Reported question | Question Reports → assign → investigate against source → accept/reject with a resolution note → if accepted, reopen/retire through the normal workflow. |
| Exam interrupted by network loss | Nothing to do server-side: answers queue on the device and retry; the timer continues on the server; the student resumes from Home. If time ran out, the attempt was finalized with whatever reached the server. |
| Suspected data exposure | Revoke affected sessions; rotate keys; snapshot audit logs; identify scope from `audit_logs` and Supabase logs; notify affected users per legal advice; record the incident. |

## 8. Cost / quota record

Researched 2026-12-02 via web search (mostly third-party summaries; supabase.com was not reachable
from the build environment). **Re-check on the official pricing pages on launch day.**

| Item | Figure found | Source | Notes |
|---|---|---|---|
| Supabase Free: database | 500 MB per project | [Supabase docs](https://supabase.com/docs/pricing), [DEV summary](https://dev.to/mahdi_benrhouma_fe1c6005/supabase-free-tier-limits-in-2026-what-you-actually-get-and-when-you-will-hit-them-4mhe) | 2 active free projects |
| Supabase Free: auth MAU | 50,000 | [Automation Atlas](https://automationatlas.io/answers/supabase-free-tier-limits-2026/) | |
| Supabase Free: egress / storage | 5 GB egress, 1 GB file storage | [Activepieces](https://www.activepieces.com/blog/supabase-pricing-free-tier-limits-pro-costs-egress) | |
| Supabase Free: pausing / backups | pauses after 7 days inactivity; no backups/PITR | [JetAdmin](https://www.jetadmin.io/blog/supabase-pricing-2026-guide-to-plans-limits-and-real-world-costs/) | **Not suitable for production with real users** — take your own `pg_dump` or use Pro |
| Supabase Pro | US$25/month per org (8 GB disk, 250 GB bandwidth included) | same | recommended at launch (backups, no pausing) |
| Edge Function invocations (Free) | not found | — | check the official page |
| Google Play developer account | US$25 one-time (+ applicable taxes) | [Google Play Console Help](https://support.google.com/googleplay/android-developer/answer/6112435) | optional if distributing the APK directly |
| Static hosting (admin) | not researched | — | Cloudflare Pages / Netlify free tiers are typically enough for an internal admin panel |
| Email (SMTP) | provider-dependent | — | Supabase built-in sender is rate-limited; Google sign-in avoids most email traffic |
| SMS OTP | not used | — | |
| Domain | ~₹800–1,500/year typical | — | optional |
