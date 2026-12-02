import 'attempt.dart';
import 'localized.dart';

int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

class SectionScore {
  const SectionScore({
    required this.key,
    required this.name,
    required this.total,
    required this.correct,
    required this.wrong,
    required this.unanswered,
    required this.score,
    required this.maxScore,
    required this.negativeMarks,
  });
  final String key;
  final LocalizedText name;
  final int total, correct, wrong, unanswered;
  final String score, maxScore, negativeMarks;
  factory SectionScore.fromJson(Map<String, dynamic> j) => SectionScore(
    key: '${j['key']}',
    name: LocalizedText.fromJson(j['name']),
    total: _i(j['total']),
    correct: _i(j['correct']),
    wrong: _i(j['wrong']),
    unanswered: _i(j['unanswered']),
    score: '${j['score']}',
    maxScore: '${j['max_score']}',
    negativeMarks: '${j['negative_marks']}',
  );
}

class TopicScore {
  const TopicScore({required this.name, required this.total, required this.correct, required this.wrong});
  final LocalizedText name;
  final int total, correct, wrong;
  factory TopicScore.fromJson(Map<String, dynamic> j) =>
      TopicScore(name: LocalizedText.fromJson(j['name']), total: _i(j['total']), correct: _i(j['correct']), wrong: _i(j['wrong']));
}

class ReviewItem {
  const ReviewItem({
    required this.questionId,
    required this.position,
    required this.text,
    required this.options,
    required this.selectedOptionId,
    required this.correctOptionId,
    required this.isCorrect,
    required this.awardedMarks,
    required this.explanation,
    required this.sourceTitle,
    required this.sourceLocator,
    required this.isSynthetic,
  });
  final String questionId;
  final int position;
  final LocalizedText text;
  final List<OptionItem> options;
  final String? selectedOptionId;
  final String correctOptionId;
  final bool? isCorrect;
  final String awardedMarks;
  final LocalizedText explanation;
  final String? sourceTitle;
  final String? sourceLocator;
  final bool isSynthetic;
  factory ReviewItem.fromJson(Map<String, dynamic> j) {
    final src = j['source'] is Map ? j['source'] as Map : const {};
    return ReviewItem(
      questionId: '${j['question_id']}',
      position: _i(j['position']),
      text: LocalizedText.fromJson(j['text']),
      options: [for (final o in (j['options'] as List? ?? const [])) OptionItem.fromJson(Map<String, dynamic>.from(o as Map))],
      selectedOptionId: j['selected_option_id'] as String?,
      correctOptionId: '${j['correct_option_id']}',
      isCorrect: j['is_correct'] as bool?,
      awardedMarks: '${j['awarded_marks']}',
      explanation: LocalizedText.fromJson(j['explanation']),
      sourceTitle: src['title'] as String?,
      sourceLocator: src['locator'] as String?,
      isSynthetic: j['is_synthetic'] == true,
    );
  }
}

class AttemptResult {
  const AttemptResult({
    required this.attemptId,
    required this.streamName,
    required this.mode,
    required this.status,
    required this.finalizedReason,
    required this.total,
    required this.correct,
    required this.wrong,
    required this.unanswered,
    required this.score,
    required this.maxScore,
    required this.negativeMarks,
    required this.sections,
    required this.topics,
    required this.reviewAvailable,
    required this.review,
    required this.disclaimer,
    this.submittedAt,
    this.qualifying,
  });
  final String attemptId, streamName, status, score, maxScore, negativeMarks, disclaimer;
  final AttemptMode mode;
  final String? finalizedReason;
  final int total, correct, wrong, unanswered;
  final List<SectionScore> sections;
  final List<TopicScore> topics;
  final bool reviewAvailable;
  final List<ReviewItem> review;
  final DateTime? submittedAt;
  final Map<String, dynamic>? qualifying;

  factory AttemptResult.fromJson(Map<String, dynamic> j) => AttemptResult(
    attemptId: '${j['attempt_id']}',
    streamName: '${j['stream_name'] ?? ''}',
    mode: j['mode'] == 'PRACTICE' ? AttemptMode.practice : AttemptMode.mock,
    status: '${j['status']}',
    finalizedReason: j['finalized_reason'] as String?,
    total: _i(j['total_questions']),
    correct: _i(j['correct_count']),
    wrong: _i(j['wrong_count']),
    unanswered: _i(j['unanswered_count']),
    score: '${j['score']}',
    maxScore: '${j['max_score']}',
    negativeMarks: '${j['negative_marks']}',
    sections: [for (final s in (j['sections'] as List? ?? const [])) SectionScore.fromJson(Map<String, dynamic>.from(s as Map))],
    topics: [for (final s in (j['topics'] as List? ?? const [])) TopicScore.fromJson(Map<String, dynamic>.from(s as Map))],
    reviewAvailable: j['review_available'] == true,
    review: [for (final s in (j['review'] as List? ?? const [])) ReviewItem.fromJson(Map<String, dynamic>.from(s as Map))],
    disclaimer: '${j['disclaimer'] ?? ''}',
    submittedAt: j['submitted_at'] is String ? DateTime.parse(j['submitted_at'] as String) : null,
    qualifying: j['qualifying'] is Map ? Map<String, dynamic>.from(j['qualifying'] as Map) : null,
  );
}
