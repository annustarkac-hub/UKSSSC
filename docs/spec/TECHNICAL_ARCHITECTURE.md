# Technical Architecture

## 1. Recommended stack

| Layer | Choice | Notes |
|---|---|---|
| Android student app | Flutter + Dart + Material 3 | Feature-first architecture; Android release target |
| Admin web | React + TypeScript + Vite | Responsive dashboard |
| UI primitives | Tailwind CSS + accessible component library | Keep keyboard and screen-reader support |
| Backend | Supabase | PostgreSQL, Auth, Storage, Edge Functions |
| Database | PostgreSQL | Constraints, transactions, RLS and analytics |
| Server functions | Supabase Edge Functions (Deno/TypeScript) | Exam creation, answer save, finalize, score |
| Charts | Flutter chart library and web chart library | Charts only from real aggregate data |
| Offline notes | SQLite/Drift or Isar; choose one | Cache published note versions |
| State management | Riverpod (recommended) | Document choice and keep domain logic outside widgets |
| Web data fetching | TanStack Query (recommended) | Cache and invalidation |
| Hosting | Any supported static host with free tier | Verify current quotas before launch |
| CI | GitHub Actions | Free quota may vary by account/usage |

Do not add Cloudflare R2 or another storage vendor unless the actual quota and integration needs justify it. Supabase Storage may be sufficient for the MVP. Avoid unnecessary vendors.

## 2. Logical components

```mermaid
flowchart TD
  Student[Flutter Student App] --> Auth[Supabase Auth]
  Admin[React Admin Panel] --> Auth
  Student --> API[Edge Functions / RPC]
  Admin --> API
  API --> DB[(PostgreSQL)]
  API --> Storage[(Object Storage)]
  DB --> RLS[Row Level Security]
  Admin --> Review[Content Review Workflow]
  Review --> DB
  Research[Source Research / Upload] --> Draft[Staging Drafts]
  Draft --> Review
```

## 3. Trust boundaries

- Flutter/browser clients are untrusted.
- Supabase anon key is public by design; RLS must protect all exposed data.
- Service-role key exists only in Edge Function secrets or trusted server environment.
- Correct answer keys and unpublished content are server-only.
- Admin UI permissions are convenience; database and Edge Function checks are authoritative.
- Uploaded files are untrusted input; validate MIME type, size and content.

## 4. Application structure

### Flutter
- `core/`: config, routing, theme, localization, networking, errors.
- `features/auth/`
- `features/profile/`
- `features/streams/`
- `features/practice/`
- `features/exam/`
- `features/results/`
- `features/analytics/`
- `features/notes/`
- `features/reports/`
- `data/`: repositories and DTOs.
- `domain/`: entities and use cases.

### Admin web
- `src/app/`: routing, providers and guards.
- `src/features/dashboard/`
- `src/features/streams/`
- `src/features/syllabus/`
- `src/features/questions/`
- `src/features/research/`
- `src/features/pyq/`
- `src/features/notes/`
- `src/features/students/`
- `src/features/reports/`
- `src/features/audit/`
- `src/components/`
- `src/lib/`: Supabase client, validation, API clients.

## 5. Free-tier reality

“Free” means no initial subscription cost within current plan limits, not unlimited production capacity. Before launch, record:
- database size and egress limits;
- monthly active user limits;
- Edge Function invocation/runtime limits;
- storage and bandwidth limits;
- backup and point-in-time recovery availability;
- static hosting build and bandwidth limits;
- SMS OTP provider costs;
- domain and app-store account costs.

Email OTP or Google sign-in may be cheaper to start than SMS OTP. SMS is not guaranteed free. Google Play developer registration is not free; direct APK distribution avoids that fee but creates update and trust trade-offs.

## 6. Portability

- Keep business logic in typed domain services and SQL migrations.
- Avoid proprietary client-only query behavior.
- Export content as CSV/JSON and files.
- Document database backup and restore.
- Do not make a free vendor feature a hidden hard dependency without a fallback.
