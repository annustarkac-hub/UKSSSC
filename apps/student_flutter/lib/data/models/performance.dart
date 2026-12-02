import 'localized.dart';

double? _d(Object? v) => v == null ? null : double.tryParse('$v');
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

class TrendPoint {
  const TrendPoint(this.attemptId, this.submittedAt, this.score, this.maxScore, this.accuracy);
  final String attemptId;
  final DateTime submittedAt;
  final double score, maxScore;
  final double? accuracy;
}

class TopicStat {
  const TopicStat(this.name, this.attempted, this.correct, this.accuracy, this.lowSample);
  final LocalizedText name;
  final int attempted, correct;
  final double? accuracy;
  final bool lowSample;
}

class SectionStat {
  const SectionStat(this.name, this.total, this.correct, this.wrong, this.accuracy, this.score);
  final LocalizedText name;
  final int total, correct, wrong;
  final double? accuracy;
  final String score;
}

class ModeSummary {
  const ModeSummary({
    required this.attempts,
    required this.correct,
    required this.wrong,
    required this.unanswered,
    required this.accuracy,
    required this.negativeMarks,
    required this.avgSecondsPerAnswered,
    required this.trend,
    required this.sections,
    required this.topics,
  });
  final int attempts, correct, wrong, unanswered;
  final double? accuracy, avgSecondsPerAnswered;
  final String negativeMarks;
  final List<TrendPoint> trend;
  final List<SectionStat> sections;
  final List<TopicStat> topics;
  bool get isEmpty => attempts == 0;

  factory ModeSummary.fromJson(Map<String, dynamic> j) => ModeSummary(
    attempts: _i(j['attempts']),
    correct: _i(j['correct']),
    wrong: _i(j['wrong']),
    unanswered: _i(j['unanswered']),
    accuracy: _d(j['accuracy']),
    negativeMarks: '${j['negative_marks'] ?? '0'}',
    avgSecondsPerAnswered: _d(j['avg_seconds_per_answered']),
    trend: [
      for (final t in (j['trend'] as List? ?? const []))
        TrendPoint('${t['attempt_id']}', DateTime.parse('${t['submitted_at']}'), _d(t['score']) ?? 0, _d(t['max_score']) ?? 0, _d(t['accuracy'])),
    ],
    sections: [
      for (final s in (j['sections'] as List? ?? const []))
        SectionStat(LocalizedText.fromJson(s['name']), _i(s['total']), _i(s['correct']), _i(s['wrong']), _d(s['accuracy']), '${s['score']}'),
    ],
    topics: [
      for (final t in (j['topics'] as List? ?? const []))
        TopicStat(LocalizedText.fromJson(t['name']), _i(t['attempted']), _i(t['correct']), _d(t['accuracy']), t['low_sample'] == true),
    ],
  );
}

class Performance {
  const Performance(this.mock, this.practice, this.generatedAt);
  final ModeSummary mock, practice;
  final DateTime generatedAt;
  factory Performance.fromJson(Map<String, dynamic> j) => Performance(
    ModeSummary.fromJson(Map<String, dynamic>.from(j['mock'] as Map)),
    ModeSummary.fromJson(Map<String, dynamic>.from(j['practice'] as Map)),
    DateTime.parse('${j['generated_at']}'),
  );
}
