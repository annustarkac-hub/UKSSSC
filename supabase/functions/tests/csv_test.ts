import { assertEquals, assertThrows } from '@std/assert';
import { csvTemplate, IMPORT_COLUMNS, parseCsv, parseQuestionCsv } from '../_shared/csv.ts';

Deno.test('parseCsv handles quotes, escaped quotes, CRLF, BOM and Devanagari', () => {
  const t = '﻿a,b,c\r\n"x, y","he said ""hi""",प्रश्न\r\n';
  assertEquals(parseCsv(t), [['a', 'b', 'c'], ['x, y', 'he said "hi"', 'प्रश्न']]);
});

Deno.test('parseCsv supports multi-line quoted fields and rejects unterminated quotes', () => {
  assertEquals(parseCsv('a\n"line1\nline2"\n'), [['a'], ['line1\nline2']]);
  assertThrows(() => parseCsv('a\n"oops'), Error, 'CSV_UNTERMINATED_QUOTE');
});

Deno.test('template contains only the header', () => {
  const t = csvTemplate();
  assertEquals(t.trim().split('\n').length, 1);
  assertEquals(t.trim().split(','), [...IMPORT_COLUMNS]);
});

Deno.test('header validation: missing and unknown columns', () => {
  const r = parseQuestionCsv('section_key,topic_id,foo\n');
  assertEquals(r.headerErrors.includes('MISSING_COLUMN:source_id'), true);
  assertEquals(r.headerErrors.includes('UNKNOWN_COLUMN:foo'), true);
});

Deno.test('row-level early checks', () => {
  const head =
    'section_key,topic_id,content_type,question_hi,correct_option,source_id,source_locator,option_a_hi,option_b_hi';
  const csv = [
    head,
    'gk,t1,ORIGINAL_PRACTICE,प्रश्न,A,s1,p.1,क,ख',
    'gk,,ORIGINAL_PRACTICE,प्रश्न,Z,,p.1,क,ख',
    'gk,t1,ORIGINAL_PRACTICE,bad\u0007,A,s1,p.1,क',
  ].join('\n');
  const r = parseQuestionCsv(csv);
  assertEquals(r.rows.length, 3);
  assertEquals(r.rows[0].row_number, 2);
  assertEquals(r.errors, [
    { row: 3, errors: ['SOURCE_REFERENCE_MISSING', 'TOPIC_MAPPING_MISSING', 'CORRECT_ANSWER_MISSING'] },
    { row: 4, errors: ['COLUMN_COUNT_MISMATCH', 'INVALID_TEXT_ENCODING'] },
  ]);
});
