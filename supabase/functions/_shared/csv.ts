// RFC 4180 CSV parser + question-import row mapping. Dependency-free so it is
// shared by the admin web app (preview) and the `admin-import-questions` Edge
// Function. The database (`admin_stage_import`) re-validates every row; this
// module only parses and performs early, user-friendly checks.

export const IMPORT_COLUMNS = [
  'section_key',
  'topic_id',
  'content_type',
  'question_hi',
  'question_en',
  'option_a_hi',
  'option_a_en',
  'option_b_hi',
  'option_b_en',
  'option_c_hi',
  'option_c_en',
  'option_d_hi',
  'option_d_en',
  'option_e_hi',
  'option_e_en',
  'option_f_hi',
  'option_f_en',
  'correct_option',
  'explanation_hi',
  'explanation_en',
  'source_id',
  'source_locator',
  'evidence_excerpt',
  'key_source_id',
  'key_status',
  'paper_year',
  'shift',
  'question_number',
  'difficulty',
  'valid_from',
  'valid_until',
  'review_due_at',
] as const;

export const REQUIRED_COLUMNS = [
  'section_key',
  'topic_id',
  'content_type',
  'correct_option',
  'source_id',
  'source_locator',
] as const;

export const MAX_IMPORT_BYTES = 5 * 1024 * 1024;
export const MAX_IMPORT_ROWS = 2000;

export type ImportRow = Record<string, string> & { row_number: number };

export interface ParseResult {
  rows: ImportRow[];
  errors: { row: number; errors: string[] }[];
  headerErrors: string[];
}

/** Parse CSV text into an array of string arrays (handles quotes, CRLF, BOM). */
export function parseCsv(text: string): string[][] {
  const out: string[][] = [];
  let row: string[] = [];
  let field = '';
  let i = 0;
  let inQuotes = false;
  if (text.charCodeAt(0) === 0xfeff) i = 1; // strip BOM
  for (; i < text.length; i++) {
    const ch = text[i];
    if (inQuotes) {
      if (ch === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i++;
        } else inQuotes = false;
      } else {
        field += ch;
      }
      continue;
    }
    if (ch === '"' && field === '') {
      inQuotes = true;
      continue;
    }
    if (ch === ',') {
      row.push(field);
      field = '';
      continue;
    }
    if (ch === '\r') continue;
    if (ch === '\n') {
      row.push(field);
      out.push(row);
      row = [];
      field = '';
      continue;
    }
    field += ch;
  }
  if (inQuotes) throw new Error('CSV_UNTERMINATED_QUOTE');
  if (field !== '' || row.length > 0) {
    row.push(field);
    out.push(row);
  }
  return out.filter((r) => !(r.length === 1 && (r[0] ?? '').trim() === ''));
}

// deno-lint-ignore no-control-regex -- intentionally matches control characters
const INVALID_TEXT = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F�]/;

/** Map CSV to import rows and run early checks. Row numbers are 1-based incl. header. */
export function parseQuestionCsv(text: string): ParseResult {
  if (new TextEncoder().encode(text).length > MAX_IMPORT_BYTES) {
    return { rows: [], errors: [], headerErrors: ['FILE_TOO_LARGE'] };
  }
  let table: string[][];
  try {
    table = parseCsv(text);
  } catch (e) {
    return { rows: [], errors: [], headerErrors: [(e as Error).message] };
  }
  if (table.length === 0) return { rows: [], errors: [], headerErrors: ['EMPTY_FILE'] };
  const header = (table[0] ?? []).map((h) => h.trim().toLowerCase());
  const headerErrors: string[] = [];
  for (const c of REQUIRED_COLUMNS) if (!header.includes(c)) headerErrors.push(`MISSING_COLUMN:${c}`);
  for (const h of header) {
    if (!(IMPORT_COLUMNS as readonly string[]).includes(h)) headerErrors.push(`UNKNOWN_COLUMN:${h}`);
  }
  if (new Set(header).size !== header.length) headerErrors.push('DUPLICATE_COLUMN');
  if (table.length - 1 > MAX_IMPORT_ROWS) headerErrors.push(`TOO_MANY_ROWS:${MAX_IMPORT_ROWS}`);
  if (headerErrors.length) return { rows: [], errors: [], headerErrors };

  const rows: ImportRow[] = [];
  const errors: { row: number; errors: string[] }[] = [];
  table.slice(1).forEach((cells, idx) => {
    const rowNumber = idx + 2;
    const errs: string[] = [];
    if (cells.length !== header.length) errs.push('COLUMN_COUNT_MISMATCH');
    const rec: ImportRow = { row_number: rowNumber } as ImportRow;
    header.forEach((h, j) => {
      rec[h] = (cells[j] ?? '').trim();
    });
    if (Object.values(rec).some((v) => typeof v === 'string' && INVALID_TEXT.test(v))) {
      errs.push('INVALID_TEXT_ENCODING');
    }
    if (!rec.question_hi && !rec.question_en) errs.push('QUESTION_TEXT_MISSING');
    if (!rec.source_id) errs.push('SOURCE_REFERENCE_MISSING');
    if (!rec.topic_id) errs.push('TOPIC_MAPPING_MISSING');
    if (!/^[a-fA-F]$/.test(rec.correct_option ?? '')) errs.push('CORRECT_ANSWER_MISSING');
    if (rec.status && rec.status !== 'DRAFT') errs.push('STATUS_MUST_BE_DRAFT');
    if (errs.length) errors.push({ row: rowNumber, errors: errs });
    rows.push(rec);
  });
  return { rows, errors, headerErrors };
}

/** Template header (and nothing else). Real rows must come from verified sources. */
export function csvTemplate(): string {
  return IMPORT_COLUMNS.join(',') + '\n';
}
