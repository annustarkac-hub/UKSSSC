# Analytics and Short Notes

## 1. Analytics definitions

Use consistent definitions:
- `accuracy = correct / attempted` (display N/A if attempted=0).
- `negative_marks = wrong_count * configured_wrong_penalty`.
- `net_score = correct_marks - negative_marks + unanswered_marks`.
- `average_time_per_answered_question = total active attempt time / answered count`, with clear caveat that background time and interruptions may affect interpretation.
- Topic accuracy uses only questions mapped to that topic and finalized attempts.
- Trend chart uses finalized mock attempts in chronological order.

Do not infer mastery from one or two questions. Display sample size.

## 2. Student views

- Overall mock score trend.
- Section-wise score and accuracy.
- Topic-wise strengths and weaknesses.
- Negative-mark loss.
- Time spent and speed distribution.
- Attempt history and review.
- Practice activity separate from mock tests.

## 3. Short notes content model

Each note includes:
- title;
- stream and topic;
- Markdown body;
- language;
- source references;
- author/reviewer;
- version;
- status;
- published and last-reviewed dates;
- optional asset references.

## 4. Offline behavior

- Cache only published note versions.
- Store note version, source metadata and last sync.
- Allow user to remove cached notes.
- On sync, download changed versions and handle deleted/retracted notes.
- Do not cache exam answer keys.
- If note content is retracted, show a retraction notice when online and remove it from future downloads.
