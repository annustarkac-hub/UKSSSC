# Environment, Local Development and Deployment

## 1. Environment variables

Create `.env.example` with names only, for example:
```dotenv
SUPABASE_URL=
SUPABASE_ANON_KEY=
SUPABASE_SERVICE_ROLE_KEY=
SUPABASE_PROJECT_REF=
ADMIN_APP_URL=
```

Rules:
- `SUPABASE_SERVICE_ROLE_KEY` must never be included in Flutter or browser builds.
- Use Edge Function secrets for privileged credentials.
- `.env`, keystores, signing files and service credentials must be gitignored.
- Validate required variables at startup and fail with a clear message.

## 2. Local development

Document exact commands for:
- Flutter SDK version.
- Node.js/package manager version.
- Supabase CLI version.
- Local Supabase startup.
- Database migration/reset.
- Edge Function serve/test/deploy.
- Admin dev server/build.
- Flutter analyze/test/run/build APK.

Pin tool versions where practical and keep a lockfile.

## 3. Deployment

### Backend
- Create Supabase project.
- Apply migrations.
- Configure Auth redirect URLs and providers.
- Configure Storage buckets and access policies.
- Set Edge Function secrets.
- Run RLS smoke tests.
- Enable backups appropriate to plan and export periodic backups.

### Admin
- Build static production bundle.
- Configure environment variables.
- Deploy to selected static host.
- Restrict admin access through Auth and server-side roles.
- Configure allowed redirect origins.

### Android
- Configure app ID, version and signing.
- Build release APK/AAB.
- Test install/update on physical devices.
- Do not commit signing keys.
- Provide direct APK distribution instructions if not using Play Store.
- Explain that Google Play developer registration has a fee; it is not part of a zero-cost promise.

## 4. Operational runbooks

Include:
- Restore database from backup.
- Revoke compromised admin session.
- Roll back a bad content publication.
- Retire an incorrect question.
- Handle revised official answer key.
- Handle a reported question.
- Handle active exam interrupted by network loss.
- Respond to suspected data exposure.

## 5. Cost transparency

Before production launch, record current vendor plan limits and likely usage. Explicitly identify possible costs: SMS OTP, domain, backups, bandwidth, storage, monitoring, app store registration and future scale. Never describe the whole platform as guaranteed free forever.
