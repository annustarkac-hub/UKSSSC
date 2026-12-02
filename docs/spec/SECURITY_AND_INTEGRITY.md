# Security, Privacy and Exam Integrity

## 1. Threat model

Protect against:
- unauthorized access to student data;
- privilege escalation;
- answer-key leakage;
- client-side score manipulation;
- replay/duplicate submission;
- timer manipulation;
- malicious CSV/file uploads;
- scraping and automated account abuse;
- accidental admin publication of unverified content.

A consumer mobile mock exam is not equivalent to a high-stakes proctored government CBT. Communicate this distinction.

## 2. Backend controls

- Supabase Auth with secure session handling.
- RLS on all exposed tables.
- Server-side role checks.
- Service role key only on trusted server.
- Server-side exam generation, timer, response validation and scoring.
- Rate limiting and abuse monitoring.
- Strict request schemas and payload size limits.
- Audit log for all content approval, publication, user suspension and role changes.
- Secure file upload validation and malware scanning strategy.
- Database backups and restore drills.
- No answer keys in public views, logs or client payloads.

## 3. Android controls

Implement where supported:
- `FLAG_SECURE` during exam screens to block ordinary screenshots and non-secure display capture.
- App lifecycle monitoring and warning when app goes inactive during an active mock.
- Detect obvious screen split/multi-window state where Android APIs expose it.
- Restore exam state after process death.
- Prevent accidental navigation and show clear confirmation before leaving.
- Optional device/session policy enforced by backend.

Limitations to document:
- FLAG_SECURE is not a guarantee against external cameras, rooted devices, modified operating systems or every capture path.
- Lifecycle callbacks cannot prove cheating; interruptions may be calls, accessibility services, OS events or legitimate app behavior.
- Floating windows/overlays cannot be comprehensively detected on all Android versions.
- Do not claim that notifications, screen recording or all overlays are universally blocked.
- Avoid aggressive device fingerprinting. Use a privacy-reviewed session token and account-level concurrency policy.

## 4. Violation policy

If configured:
- First and second detected focus-loss events show warning.
- Third event may submit/terminate only if the stream policy explicitly enables it.
- Record event type, server receive time, app version and minimal metadata.
- Do not label a student a cheater based solely on client telemetry.
- Provide an appeal/review process.
- Admin can inspect logs but must not alter historical events.

## 5. Single active device/session

- Maintain server-side active exam session.
- A new login/session may revoke an older session only under an explicit policy.
- During an active attempt, decide whether second device login is blocked, read-only or forces secure re-authentication.
- Handle lost phone, reinstall and connectivity failure.
- Do not rely on device IDs supplied by the client as strong identity proof.

## 6. Privacy

- Collect minimum personal data.
- Do not collect caste/category merely for speculative cutoff analytics.
- Publish privacy notice, retention policy, account deletion/export process and grievance contact.
- Avoid collecting precise location.
- Restrict student-level analytics to authorized staff.
- Do not expose student phone/email in general dashboard tables.
- Define retention and deletion rules for attempts and integrity events.
- Review applicable Indian privacy and consumer requirements with qualified counsel before public launch.

## 7. Security release gate

- RLS tests prove student A cannot read student B's records.
- Student cannot access correct answer keys.
- Student cannot edit marks, role or verification state.
- Expired attempt cannot accept answers.
- Duplicate submit is idempotent.
- Admin actions require correct role and are audited.
- Secrets are absent from repository and built client bundles.
