import '../models/attempt.dart';
import '../models/result.dart';

class SaveAck {
  const SaveAck({required this.applied, required this.savedAt, required this.clientSequence});
  final bool applied;
  final DateTime? savedAt;
  final int clientSequence;
}

class IntegrityAck {
  const IntegrityAck({required this.focusLossCount, required this.autoSubmitAfter, required this.autoSubmitted});
  final int focusLossCount;
  final int? autoSubmitAfter;
  final bool autoSubmitted;
}

class ActiveAttempt {
  const ActiveAttempt(this.attemptId, this.streamName, this.mode, this.expiresAt);
  final String attemptId, streamName, mode;
  final DateTime? expiresAt;
}

/// Server-authoritative exam operations. Implementations must never compute
/// scores or hold answer keys locally.
abstract class ExamApi {
  Future<AttemptPayload> createAttempt({
    required String streamId,
    required AttemptMode mode,
    required String idempotencyKey,
    Map<String, Object?> options = const {},
  });
  Future<AttemptPayload> getAttempt(String attemptId);
  Future<List<ActiveAttempt>> activeAttempts();
  Future<SaveAck> saveAnswer({
    required String attemptId,
    required String questionId,
    required String? optionId,
    required bool markedForReview,
    required int clientSequence,
  });
  Future<void> recordVisit(String attemptId, String questionId);
  Future<AttemptResult> submit(String attemptId, String idempotencyKey);
  Future<AttemptResult> result(String attemptId);
  Future<PracticeFeedback> checkPracticeAnswer(String attemptId, String questionId);
  Future<IntegrityAck> logIntegrityEvent({
    required String attemptId,
    required String eventType,
    required DateTime clientTime,
    required String appVersion,
    Map<String, Object?>? metadata,
  });
}
