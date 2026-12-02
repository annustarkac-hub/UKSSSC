# Exam Engine Specification

## 1. Paper generation

Input:
- authenticated student;
- selected published stream;
- requested mode;
- idempotency key.

Server procedure:
1. Validate user and stream status.
2. Load the exact active, approved pattern version.
3. Verify each section's configured question count and marks.
4. Select only questions with `status=APPROVED`, `verification_state=VERIFIED`, valid source, valid topic mapping and active review status.
5. Exclude previously attempted questions where possible.
6. Select per-section counts using configured weightage.
7. If unseen verified pool is insufficient, do not silently fill with unverified or wrong-topic content. Either:
   - return `INSUFFICIENT_VERIFIED_POOL` with section-level counts; or
   - use previously seen verified questions only if the stream policy explicitly allows repeats, and disclose this before start.
8. Randomize question order and option order server-side using a cryptographically secure random source.
9. Store exact question IDs, content versions, answer-key versions, option order, marks and penalties in `attempt_questions`.
10. Set `server_started_at=now()` and `server_expires_at=now()+duration`.
11. Return student-safe question payload without correct answers, explanations (unless practice mode), or answer-key metadata.

A separate paper per student is probabilistic, not an absolute guarantee of zero overlap. If there are only 100 approved questions for a 100-question test, unique papers are impossible. Show pool health in admin.

## 2. Timer

- Server timestamps are authoritative.
- Client countdown is display-only and synchronized with server time.
- Answer save checks attempt status and server expiry.
- If current server time is beyond expiry, finalize as expired.
- Client clock changes must not extend the attempt.
- Reconnect fetches remaining time from server.
- Do not allow client to set start/expiry timestamps.

## 3. Answer saving

- Save one response per attempt/question.
- Validate question belongs to attempt and selected option belongs to that question.
- Upsert is idempotent.
- Return server save time and attempt status.
- Use a local pending queue only for transient network failure; retry with idempotency.
- Clearly show unsaved/pending state to student.
- On final submission, server processes all persisted responses. Warn if local unsent responses remain.

## 4. Status and navigation

Palette states:
- Not visited.
- Visited, not answered.
- Answered.
- Marked for review.
- Answered and marked for review.

Persist response and review state on server. Palette state must survive app restart/reconnect.

## 5. Scoring

Generic scoring formula per section:
`score = correct_count * marks_per_correct - wrong_count * wrong_penalty + unanswered_count * unanswered_marks`

For the supplied example only, if a specific official notification confirms +1 / -0.25 / 0, configure those values for that stream. Do not hard-code this as the UKSSSC-wide rule.

- Wrong penalty is stored as positive `0.25` and subtracted.
- Use decimal/numeric arithmetic, not floating point.
- Do not round intermediate values.
- Store raw score and display formatting separately.
- Qualifying criteria must be evaluated only when specified by official notification and must distinguish section-wise and overall thresholds.
- Skill tests/typing/shorthand stages must be represented separately and not falsely converted into MCQ marks.

## 6. Submission and answer key revision

- Finalization is a database transaction.
- Lock attempt row to prevent concurrent finalization.
- Compute counts and score server-side.
- Set final status and timestamp once.
- Duplicate submit returns the existing result and does not recalculate.
- Preserve the exact answer-key version used.
- If official key later changes, do not silently mutate historic result. Provide an audited recalculation policy and mark recalculated results distinctly.

## 7. Result payload

Return:
- attempt ID, stream and pattern version;
- status and timestamps;
- total/correct/wrong/unanswered counts;
- raw score and negative marks;
- section breakdown;
- question review payload and explanations only after permitted release time;
- note that result is a practice estimate, not an official result or selection guarantee.

## 8. Pool-health monitoring

Admin dashboard should show per stream/section:
- approved verified question count;
- required count per paper;
- unseen pool remaining (approximate);
- stale/overdue content count;
- question reuse rate;
- failed generation count.

Do not advertise “every student gets a completely unique paper” unless the pool size mathematically supports it.
