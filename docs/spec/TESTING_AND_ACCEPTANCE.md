# Testing Strategy and Acceptance Checklist

## 1. Database/RLS tests

- Student can read own profile, not another student's profile.
- Student can read own attempts/responses, not another student's.
- Student cannot query answer-key table/view.
- Student cannot modify score, role, question approval or stream pattern.
- Reviewer can approve only permitted content.
- Support role cannot publish questions or change admin roles.
- Unauthenticated user cannot access private records.

## 2. Exam engine unit tests

- Correct answer receives configured marks.
- Wrong answer loses configured penalty.
- Unanswered answer receives configured marks (normally zero only when configured).
- Fractional penalty uses exact numeric arithmetic.
- Section counts match configured pattern.
- Unverified/rejected/retired question is never selected.
- Insufficient pool returns explicit error.
- Randomized option order preserves option identity and correct answer mapping.
- Same idempotency key does not create duplicate attempts.
- Duplicate submit does not change score.
- Expired attempt cannot accept answer changes.
- Server clock, not client clock, controls expiry.
- Revised answer key does not mutate finalized historical snapshot.

## 3. Flutter tests

- Registration/login states.
- Stream selection.
- Hindi and English rendering.
- Palette state persistence.
- Autosave/retry behavior.
- App background/resume and process restart recovery.
- Timer synchronization.
- Submit confirmation and timeout.
- Offline notes cache.
- Accessibility labels and text scaling.

## 4. Admin tests

- Role-based route and action restrictions.
- CSV validation and row-level errors.
- Draft cannot appear in student app.
- Approval requires source and locator.
- Publication validates pattern and topic completeness.
- Audit event generated for approval, rejection and suspension.
- Dashboard empty states show zero/no data, not fake fixtures.

## 5. End-to-end scenarios

1. Admin creates stream and pattern from a source-backed notification.
2. Reviewer approves pattern and questions.
3. Student registers and selects stream.
4. Student starts mock; server returns valid weighted paper.
5. Student answers, marks review, backgrounds app and resumes.
6. Student submits; server computes result.
7. Student views performance.
8. Student reports a question.
9. Admin reviews report and retires/corrects question.
10. New attempt excludes retired question.

## 6. Release gates

- `flutter analyze` clean.
- Flutter unit/widget/integration tests pass.
- Web lint/typecheck/build pass.
- Supabase migrations apply cleanly to a fresh project.
- RLS automated tests pass.
- Edge Function tests pass.
- No secrets in Git or client bundles.
- No fabricated production content.
- Android release APK built and installed on physical devices.
- Admin build deployed to staging and smoke-tested.
- Privacy, retention and content rights reviewed.
