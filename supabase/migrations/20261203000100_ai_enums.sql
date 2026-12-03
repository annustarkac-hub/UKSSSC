-- AI automation (owner decision 2026-12-03): AI-generated practice questions,
-- clearly labelled, auto-verified by a second independent model.
-- Enum values must be committed before use, so they live in their own migration.
alter type public.content_type add value if not exists 'AI_PRACTICE';
alter type public.source_type add value if not exists 'AI_GENERATED';
