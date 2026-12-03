import type { Localized } from './i18n';

export type StreamStatus = 'DRAFT' | 'REVIEW' | 'PUBLISHED' | 'ARCHIVED';
export type QuestionStatus = 'DRAFT' | 'IN_REVIEW' | 'APPROVED' | 'REJECTED' | 'RETIRED';
export type ContentType = 'ORIGINAL_PRACTICE' | 'OFFICIAL_PYQ' | 'TEXTBOOK_DERIVED' | 'CURRENT_AFFAIRS' | 'AI_PRACTICE';
export type KeyStatus = 'PROVISIONAL' | 'FINAL' | 'REVISED_FINAL';

export const SOURCE_TYPES = [
  'OFFICIAL_NOTIFICATION', 'OFFICIAL_SYLLABUS', 'OFFICIAL_CORRIGENDUM', 'OFFICIAL_QUESTION_PAPER',
  'OFFICIAL_ANSWER_KEY', 'GOVERNMENT_PORTAL', 'GAZETTE', 'TEXTBOOK', 'PIB_RELEASE', 'ORIGINAL_AUTHORED', 'OTHER_PRIMARY',
] as const;
export const RIGHTS = ['UNKNOWN', 'LINK_ONLY', 'REPRODUCTION_PERMITTED', 'OWN_WORK', 'PUBLIC_DOMAIN'] as const;
export const CONTENT_TYPES: ContentType[] = ['ORIGINAL_PRACTICE', 'OFFICIAL_PYQ', 'TEXTBOOK_DERIVED', 'CURRENT_AFFAIRS', 'AI_PRACTICE'];

export interface Source {
  id: string; source_type: string; title: string; publisher: string; url: string | null;
  published_on: string | null; accessed_at: string | null; file_path: string | null; sha256: string | null;
  page_or_locator: string | null; rights_status: string; notes: string | null; is_synthetic: boolean; created_at: string;
}
export interface Stream {
  id: string; slug: string; name: string; recruitment_name: string; post_name: string;
  notification_number: string | null; notification_date: string | null; source_id: string | null;
  active_pattern_version_id: string | null; status: StreamStatus; is_synthetic: boolean;
  review_released_at: string | null; published_at: string | null; created_at: string;
}
export interface StreamSection { id: string; stream_id: string; key: string; name: Localized }
export interface Pattern {
  id: string; stream_id: string; version: number; stage_name: string; duration_seconds: number; total_questions: number;
  total_marks: string | null; correct_marks: string | null; wrong_penalty: string | null; unanswered_marks: string;
  qualifying_rule: unknown; language_config: { languages?: string[] }; allow_repeat_questions: boolean;
  integrity_auto_submit_after: number | null; practice_explanations: boolean; review_release: 'AFTER_SUBMIT' | 'ADMIN_RELEASE';
  source_id: string | null; source_locator: string | null; effective_from: string | null; effective_to: string | null;
  approved_at: string | null; approved_by: string | null; created_at: string;
}
export interface ExamSection {
  id: string; pattern_version_id: string; stream_section_id: string; question_count: number;
  marks_per_correct: string | null; wrong_penalty: string | null; display_order: number;
}
export interface Topic {
  id: string; stream_id: string; parent_id: string | null; stream_section_id: string | null; name: Localized;
  description: string | null; source_id: string | null; source_locator: string | null; sort_order: number;
  status: 'DRAFT' | 'ACTIVE' | 'RETIRED';
}
export interface QOption { id: string; text: Localized }
export interface Question {
  id: string; stream_id: string; topic_id: string | null; stream_section_id: string | null; content_type: ContentType;
  question_text: Localized; options: QOption[]; explanation: Localized; difficulty: number | null;
  status: QuestionStatus; verification_state: 'UNVERIFIED' | 'VERIFIED' | 'REVOKED'; source_id: string;
  source_locator: string; evidence_excerpt: string | null; paper_year: number | null; shift: string | null;
  question_number: number | null; valid_from: string | null; valid_until: string | null; review_due_at: string | null;
  content_version: number; is_synthetic: boolean; created_by: string | null; last_edited_by: string | null;
  approved_by: string | null; approved_at: string | null; updated_at: string; created_at: string;
}
export interface AnswerKey {
  question_id: string; answer_version: number; correct_option_id: string; key_source_id: string | null;
  key_status: KeyStatus; effective_at: string; superseded_at: string | null; reason: string | null;
}
export interface Note {
  id: string; stream_id: string; topic_id: string | null; language: 'hi' | 'en'; title: string; body_markdown: string;
  status: 'DRAFT' | 'IN_REVIEW' | 'PUBLISHED' | 'RETRACTED'; version: number; source_id: string | null;
  source_locator: string | null; is_synthetic: boolean; published_at: string | null; retracted_reason: string | null;
  updated_at: string;
}
export interface Report {
  id: string; student_id: string; question_id: string; attempt_id: string | null; category: string;
  comment: string | null; evidence_url: string | null; status: string; assigned_to: string | null;
  resolution_note: string | null; created_at: string;
}
export interface ResearchDraft {
  id: string; stream_id: string; topic_id: string | null; draft_payload: Record<string, unknown>; source_id: string;
  source_locator: string; evidence_excerpt: string | null; extraction_method: string; status: string;
  reviewer_notes: string | null; promoted_question_id: string | null; created_at: string;
}
