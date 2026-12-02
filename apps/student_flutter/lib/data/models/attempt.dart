import 'localized.dart';

enum AttemptMode { practice, mock }

AttemptMode _mode(Object? v) => v == 'PRACTICE' ? AttemptMode.practice : AttemptMode.mock;
DateTime? _dt(Object? v) => v is String ? DateTime.parse(v) : null;
int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

class OptionItem {
  const OptionItem(this.id, this.text);
  final String id;
  final LocalizedText text;
  factory OptionItem.fromJson(Map<String, dynamic> j) => OptionItem('${j['id']}', LocalizedText.fromJson(j['text']));
}

class SavedResponse {
  const SavedResponse({this.selectedOptionId, this.markedForReview = false, this.visited = false, this.clientSequence = 0, this.savedAt});
  final String? selectedOptionId;
  final bool markedForReview;
  final bool visited;
  final int clientSequence;
  final DateTime? savedAt;
  factory SavedResponse.fromJson(Map<String, dynamic>? j) => j == null
      ? const SavedResponse()
      : SavedResponse(
          selectedOptionId: j['selected_option_id'] as String?,
          markedForReview: j['marked_for_review'] == true,
          visited: j['visited'] == true,
          clientSequence: _int(j['client_sequence']) ?? 0,
          savedAt: _dt(j['saved_at']),
        );
}

class PracticeFeedback {
  const PracticeFeedback({required this.correctOptionId, required this.isCorrect, required this.explanation});
  final String correctOptionId;
  final bool isCorrect;
  final LocalizedText explanation;
  static PracticeFeedback? fromJson(Object? j) => j is Map
      ? PracticeFeedback(
          correctOptionId: '${j['correct_option_id']}',
          isCorrect: j['is_correct'] == true,
          explanation: LocalizedText.fromJson(j['explanation']),
        )
      : null;
}

class AttemptQuestion {
  const AttemptQuestion({
    required this.id,
    required this.position,
    required this.sectionId,
    required this.text,
    required this.options,
    required this.contentType,
    required this.isSynthetic,
    required this.response,
    this.feedback,
  });
  final String id;
  final int position;
  final String sectionId;
  final LocalizedText text;
  final List<OptionItem> options;
  final String contentType;
  final bool isSynthetic;
  final SavedResponse response;
  final PracticeFeedback? feedback;

  factory AttemptQuestion.fromJson(Map<String, dynamic> j) => AttemptQuestion(
    id: '${j['question_id']}',
    position: _int(j['position']) ?? 0,
    sectionId: '${j['stream_section_id']}',
    text: LocalizedText.fromJson(j['text']),
    options: [for (final o in (j['options'] as List? ?? const [])) OptionItem.fromJson(Map<String, dynamic>.from(o as Map))],
    contentType: '${j['content_type']}',
    isSynthetic: j['is_synthetic'] == true,
    response: SavedResponse.fromJson(j['response'] == null ? null : Map<String, dynamic>.from(j['response'] as Map)),
    feedback: PracticeFeedback.fromJson(j['practice_feedback']),
  );
}

class SectionInfo {
  const SectionInfo(this.id, this.key, this.name, this.questionCount);
  final String id;
  final String key;
  final LocalizedText name;
  final int questionCount;
  factory SectionInfo.fromJson(Map<String, dynamic> j) =>
      SectionInfo('${j['stream_section_id']}', '${j['key']}', LocalizedText.fromJson(j['name']), _int(j['question_count']) ?? 0);
}

class AttemptPayload {
  const AttemptPayload({
    required this.attemptId,
    required this.streamId,
    required this.streamName,
    required this.mode,
    required this.status,
    required this.serverNow,
    required this.expiresAt,
    required this.remainingSeconds,
    required this.durationSeconds,
    required this.languages,
    required this.practiceExplanations,
    required this.repeatsUsed,
    required this.containsSynthetic,
    required this.autoSubmitAfter,
    required this.integrityEventCount,
    required this.sections,
    required this.questions,
    required this.disclaimer,
    this.notice,
  });

  final String attemptId;
  final String streamId;
  final String streamName;
  final AttemptMode mode;
  final String status;
  final DateTime serverNow;
  final DateTime? expiresAt;
  final int? remainingSeconds;
  final int? durationSeconds;
  final List<String> languages;
  final bool practiceExplanations;
  final bool repeatsUsed;
  final bool containsSynthetic;
  final int? autoSubmitAfter;
  final int integrityEventCount;
  final List<SectionInfo> sections;
  final List<AttemptQuestion> questions;
  final String disclaimer;
  final Map<String, dynamic>? notice;

  bool get isActive => status == 'IN_PROGRESS';

  factory AttemptPayload.fromJson(Map<String, dynamic> j) => AttemptPayload(
    attemptId: '${j['attempt_id']}',
    streamId: '${j['stream_id']}',
    streamName: '${j['stream_name'] ?? ''}',
    mode: _mode(j['mode']),
    status: '${j['status']}',
    serverNow: DateTime.parse('${j['server_now']}'),
    expiresAt: _dt(j['expires_at']),
    remainingSeconds: _int(j['remaining_seconds']),
    durationSeconds: _int(j['duration_seconds']),
    languages: [
      for (final l in ((j['language_config'] as Map?)?['languages'] as List? ?? const ['hi'])) '$l',
    ],
    practiceExplanations: j['practice_explanations'] == true,
    repeatsUsed: j['repeats_used'] == true,
    containsSynthetic: j['contains_synthetic_content'] == true,
    autoSubmitAfter: _int(j['integrity_auto_submit_after']),
    integrityEventCount: _int(j['integrity_event_count']) ?? 0,
    sections: [for (final s in (j['sections'] as List? ?? const [])) SectionInfo.fromJson(Map<String, dynamic>.from(s as Map))],
    questions: [for (final q in (j['questions'] as List? ?? const [])) AttemptQuestion.fromJson(Map<String, dynamic>.from(q as Map))],
    disclaimer: '${j['disclaimer'] ?? ''}',
    notice: j['notice'] is Map ? Map<String, dynamic>.from(j['notice'] as Map) : null,
  );
}
