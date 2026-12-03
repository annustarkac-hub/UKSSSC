# AI content policy ("human-less" mode)

The owner chose to run the platform without human reviewers. This document
explains what the AI is allowed to do, what it is not allowed to do, and how
mistakes are contained. The code is `supabase/functions/ai-content-pipeline`,
`supabase/functions/_shared/{ai,llm}.ts`, and migrations `20261203000100`–`000500`.

## What students see

- Every AI question is stored as `content_type = AI_PRACTICE` with source type
  `AI_GENERATED`. It is labelled as an **AI practice question**, never as a
  previous-year (PYQ) or official question.
- Exam patterns (duration, question count, marks, negative marking, sections)
  come only from the commission's official notification. They are not made up.

## Question generation

1. A cron job calls the pipeline every 10 minutes. Each run fills one topic,
   choosing the topic with the fewest questions; the target is 40 per topic.
2. A generator model writes one batch of up to 8 MCQs. It is told to use only
   stable, well-established facts (no current affairs, no office-holders, no
   statistics, nothing after 2023) and to stay inside the syllabus topic.
3. Deterministic checks reject:
   - a question without Devanagari text, or without exactly 4 distinct options;
   - an "all/none of the above" option;
   - a missing explanation;
   - a time-sensitive fact;
   - a near-duplicate of an existing question (Jaccard ≥ 0.7).
4. **Two blind verifiers** solve each question independently. Each verifier
   comes from a model family different from the generator and from the other
   verifier. Options are shuffled, and the generator's answer is not shown.
   A question is published only if **both** verifiers:
   - pick the same answer as the generator;
   - report confidence ≥ 0.75;
   - do not flag the question as ambiguous, flawed, misspelled or invented.
5. Each accepted question is stored with a FINAL answer key and an audit event
   that records the generator, both verifiers and their confidence.

## Taking bad questions down

- Students can report a question. When **3 different students** report an AI
  question (reports of category TYPO don't count), it is retired automatically
  and stops appearing in new tests.
- An admin can still retire or edit any question from the admin panel.

## Importing official notifications

- Only PDFs from official UKSSSC hosts or the commission's NIC CDN are fetched.
- Every number in the pattern must be backed by a quote copied from the PDF
  text. If a value cannot be verified, the stream stays DRAFT and is not
  published.
- Many UKSSSC PDFs are scanned images and have no text layer. Those are refused
  with `PDF_HAS_NO_TEXT` and need OCR or manual entry.

## Known limits

- Free AI models make mistakes, especially in Hindi grammar (संधि, समास).
  Requiring two verifiers lowers the error rate but does not remove it.
  Student reports and auto-retire are the safety net.
- Provider free tiers can rate-limit or slow down. A run that times out is
  marked FAILED, and the next cron run continues.
- API keys exist only as Supabase Edge Function secrets. They are never in the
  app, the admin panel, or this repository.
