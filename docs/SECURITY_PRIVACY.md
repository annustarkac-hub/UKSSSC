# Security, privacy and exam-integrity notes

## Threat model → controls → tests

| Threat | Control | Verified by |
|---|---|---|
| Reading another student's data | RLS on every `public` table; students have no grants on admin tables | `rls.test.mjs` cross-student isolation; `exam_engine.test.mjs` "another student cannot…" |
| Privilege escalation | Roles only in `user_roles`, written only by `admin_grant_role` (SUPER_ADMIN); role never read from the JWT/client; profile guard trigger | `rls.test.mjs` student/reviewer/support boundaries |
| Answer-key leakage | Keys in append-only `question_answer_keys` (no student grant); payloads built server-side without keys; review only after finalization/release; keys redacted from audit logs | payload scan test, `ADMIN_RELEASE` test, audit redaction test |
| Client-side score manipulation | Scoring only in `finalize_attempt` (exact `numeric`), columns not writable | `rls.test.mjs` write attempts; scoring tests |
| Replay / duplicate submission | Unique `(student_id, idempotency_key)`; row lock on submit; finalized attempts never rescored | idempotency + concurrent submit tests |
| Timer manipulation | `server_started_at/expires_at` set by the server; every write checks expiry; the app's countdown uses server remaining time + a monotonic stopwatch | expiry tests; Flutter `ExamTimer` test |
| Malicious CSV/file upload | Size/row/column limits, encoding checks, server re-validation of every row; staging only; storage bucket MIME/size allowlist; evidence files immutable with SHA-256 | Deno CSV tests; `admin_workflow.test.mjs` CSV test |
| Scraping / automated abuse | Per-student attempt rate limit (`max_attempts_per_hour`); integrity-event cap; Auth rate limits + CAPTCHA (configure in dashboard) | rate-limit test |
| Accidental publication of unverified content | Status columns not client-writable; approval requires evidence, checklist and (by default) a second person; eligibility function used by both paper generation and pool health | workflow tests; "unverified never selected" tests |
| Secret leakage | Only anon/publishable keys in clients; `AppConfig` rejects service-role keys; bundle secret scan; `.gitignore` for env/keystores; gitleaks in CI | Flutter config test; `check-bundle-secrets` |

## Android exam controls — and their limits

Implemented: `FLAG_SECURE` during active mock tests; lifecycle monitoring (background/resume) with warnings;
multi-window detection where Android exposes it (API 24+); guarded back navigation; restore after process
death (server state + persisted pending answers); keep-screen-on during mocks; optional per-stream auto-submit
after N focus-loss events (default off).

Limitations (also shown to students in the app):
- FLAG_SECURE blocks ordinary screenshots and non-secure capture only. It does **not** stop external cameras,
  rooted/modified devices, some accessibility or casting paths.
- Lifecycle callbacks cannot prove cheating: calls, notifications, OS dialogs and accessibility services trigger them.
- Floating windows/overlays cannot be detected reliably on all Android versions; notifications are not blocked.
- No device fingerprinting is used. One active mock per account is enforced server-side; a student can resume on
  another signed-in device.
- A consumer mock test is not a proctored government CBT. Results are labelled "practice estimate".

Integrity events are stored as advisory signals with server receive time, app version and minimal metadata. Admins
can annotate and record appeals but cannot alter the events.

## Privacy

- Collected: email and Google account name (Auth, when signing in with Google; profile photo is not stored in `profiles`), display name, optional district, preferred language, selected streams, attempts and
  responses, bookmarks, reports, integrity signals. **Not** collected: caste/category, phone, location, contacts,
  device identifiers.
- Admin student search never returns email or phone.
- Students can export their data (`export_my_data`) and delete their account (Edge Function; cascades).
- Logs: Edge Functions log structured events without tokens, OTPs, answer keys or personal data.
- Before public launch: privacy notice, retention periods for attempts/integrity events, grievance officer contact
  and applicable Indian law (DPDP Act 2023 and consumer rules) must be reviewed by qualified counsel.

## Residual risks / follow-ups

- Access tokens remain valid until JWT expiry after suspension; every student RPC re-checks suspension, but direct
  table reads (own data only) remain possible until expiry. Keep JWT expiry short.
- No malware scanning of uploaded evidence files (only MIME/size limits). Add a scanning step if files come from
  outside trusted staff.
- Rate limiting of raw PostgREST table reads relies on Supabase platform limits.
