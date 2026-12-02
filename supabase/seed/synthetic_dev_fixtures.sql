-- =============================================================================
-- SYNTHETIC DEVELOPMENT FIXTURES — NOT REAL EXAM CONTENT
--
-- Everything here is artificial test data for local development and demos of
-- the pipeline. It is NOT UKSSSC syllabus, NOT a real exam pattern, NOT a
-- previous-year question and NOT an answer key. All rows are flagged
-- `is_synthetic = true`, the source type is SYNTHETIC_TEST_FIXTURE and every
-- visible string is prefixed with [SYNTHETIC]. The student app shows a
-- "synthetic test content" banner for such attempts.
--
-- NEVER load this file into a production project.
-- Usage (local only): psql "$DATABASE_URL" -f supabase/seed/synthetic_dev_fixtures.sql
-- =============================================================================
do $$
declare
  v_reviewer uuid := '00000000-0000-4000-8000-00000000f1c5';  -- no-login fixture identity
  v_src uuid; v_stream uuid; v_pattern uuid;
  v_sec_a uuid; v_sec_b uuid; v_top_a uuid; v_top_b uuid;
  v_q uuid; v_opts jsonb; i int; sec record;
begin
  if exists (select 1 from public.exam_streams where slug = 'synthetic-demo-stream') then
    raise notice 'synthetic fixtures already present; skipping';
    return;
  end if;
  perform set_config('app.workflow', 'on', true);
  perform set_config('app.audit_reason', 'SYNTHETIC dev fixture seed', true);

  insert into auth.users(id, email, raw_user_meta_data)
  values (v_reviewer, 'synthetic-fixture-reviewer@example.invalid', '{"display_name":"[SYNTHETIC] Fixture reviewer"}')
  on conflict (id) do nothing;

  insert into public.sources(source_type, title, publisher, url, accessed_at, page_or_locator, rights_status, notes, is_synthetic)
  values ('SYNTHETIC_TEST_FIXTURE', '[SYNTHETIC] Development fixture source — not an official document',
          'Project test fixtures', 'https://example.invalid/synthetic-fixture', now(), 'n/a', 'OWN_WORK',
          'Artificial data for pipeline testing only.', true)
  returning id into v_src;

  insert into public.exam_streams(slug, name, recruitment_name, post_name, notification_number, source_id, is_synthetic, created_by)
  values ('synthetic-demo-stream', '[SYNTHETIC] Demo stream — not a real exam',
          '[SYNTHETIC] Fixture recruitment', '[SYNTHETIC] Fixture post', 'SYNTHETIC-0000', v_src, true, v_reviewer)
  returning id into v_stream;

  insert into public.stream_sections(stream_id, key, name) values
    (v_stream, 'synthetic-a', '{"hi":"[SYNTHETIC] खंड क","en":"[SYNTHETIC] Section A"}') returning id into v_sec_a;
  insert into public.stream_sections(stream_id, key, name) values
    (v_stream, 'synthetic-b', '{"hi":"[SYNTHETIC] खंड ख","en":"[SYNTHETIC] Section B"}') returning id into v_sec_b;

  -- Deliberately unusual marking values so they cannot be mistaken for a real rule.
  insert into public.stream_pattern_versions(stream_id, version, stage_name, duration_seconds, total_questions, total_marks,
      correct_marks, wrong_penalty, unanswered_marks, language_config, practice_explanations, review_release,
      integrity_auto_submit_after, source_id, source_locator, created_by)
  values (v_stream, 1, '[SYNTHETIC] Fixture MCQ stage', 900, 10, 20, 2, 0.5, 0,
          '{"languages":["hi","en"]}', true, 'AFTER_SUBMIT', 3, v_src, 'fixture', v_reviewer)
  returning id into v_pattern;
  insert into public.exam_sections(pattern_version_id, stream_section_id, question_count, display_order) values
    (v_pattern, v_sec_a, 5, 1), (v_pattern, v_sec_b, 5, 2);
  update public.stream_pattern_versions set approved_at = now(), approved_by = v_reviewer where id = v_pattern;

  insert into public.syllabus_topics(stream_id, stream_section_id, name, source_id, source_locator, status, created_by)
  values (v_stream, v_sec_a, '{"hi":"[SYNTHETIC] विषय 1","en":"[SYNTHETIC] Topic 1"}', v_src, 'fixture', 'ACTIVE', v_reviewer)
  returning id into v_top_a;
  insert into public.syllabus_topics(stream_id, stream_section_id, name, source_id, source_locator, status, created_by)
  values (v_stream, v_sec_b, '{"hi":"[SYNTHETIC] विषय 2","en":"[SYNTHETIC] Topic 2"}', v_src, 'fixture', 'ACTIVE', v_reviewer)
  returning id into v_top_b;

  for sec in select * from (values (v_sec_a, v_top_a, 'A'), (v_sec_b, v_top_b, 'B')) t(sid, tid, label) loop
    for i in 1..20 loop
      v_opts := jsonb_build_array(
        jsonb_build_object('id', gen_random_uuid(), 'text', jsonb_build_object('hi', '[SYNTHETIC] सही विकल्प', 'en', '[SYNTHETIC] Correct option')),
        jsonb_build_object('id', gen_random_uuid(), 'text', jsonb_build_object('hi', '[SYNTHETIC] विकल्प 2', 'en', '[SYNTHETIC] Distractor 2')),
        jsonb_build_object('id', gen_random_uuid(), 'text', jsonb_build_object('hi', '[SYNTHETIC] विकल्प 3', 'en', '[SYNTHETIC] Distractor 3')),
        jsonb_build_object('id', gen_random_uuid(), 'text', jsonb_build_object('hi', '[SYNTHETIC] विकल्प 4', 'en', '[SYNTHETIC] Distractor 4')));
      insert into public.questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation,
          status, verification_state, source_id, source_locator, is_synthetic, created_by, reviewed_by, approved_by, approved_at)
      values (v_stream, sec.tid, sec.sid, 'ORIGINAL_PRACTICE',
          jsonb_build_object('hi', format('[SYNTHETIC] परीक्षण प्रश्न %s-%s: "सही विकल्प" चुनें।', sec.label, i),
                             'en', format('[SYNTHETIC] Test item %s-%s: choose "Correct option".', sec.label, i)),
          v_opts,
          '{"hi":"[SYNTHETIC] यह केवल परीक्षण हेतु कृत्रिम प्रश्न है।","en":"[SYNTHETIC] Artificial item for pipeline testing only."}',
          'APPROVED', 'VERIFIED', v_src, format('fixture #%s-%s', sec.label, i), true, v_reviewer, v_reviewer, v_reviewer, now())
      returning id into v_q;
      insert into public.question_answer_keys(question_id, answer_version, correct_option_id, key_source_id, key_status, reason, created_by, approved_by)
      values (v_q, 1, (v_opts->0->>'id')::uuid, v_src, 'FINAL', '[SYNTHETIC] fixture key', v_reviewer, v_reviewer);
    end loop;
  end loop;

  insert into public.short_notes(stream_id, topic_id, language, title, body_markdown, status, source_id, source_locator,
                                 is_synthetic, created_by, reviewed_by, published_at, last_reviewed_at)
  values (v_stream, v_top_a, 'en', '[SYNTHETIC] Demo note',
          E'> **Synthetic test note.** Not study material.\n\n## Heading\n\n- Bullet one\n- Bullet two\n\nदेवनागरी रेंडरिंग जाँच: क्षत्रिय, ज्ञान, श्री।',
          'PUBLISHED', v_src, 'fixture', true, v_reviewer, v_reviewer, now(), now());

  update public.exam_streams set active_pattern_version_id = v_pattern, status = 'PUBLISHED',
    published_at = now(), published_by = v_reviewer where id = v_stream;
  raise notice 'SYNTHETIC fixtures loaded: stream %', v_stream;
end $$;
