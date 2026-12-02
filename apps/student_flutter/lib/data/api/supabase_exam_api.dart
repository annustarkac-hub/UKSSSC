import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/attempt.dart';
import '../models/result.dart';
import 'exam_api.dart';
import 'supabase_rpc.dart';

class SupabaseExamApi implements ExamApi {
  SupabaseExamApi(this._client);
  final SupabaseClient _client;

  @override
  Future<AttemptPayload> createAttempt({
    required String streamId,
    required AttemptMode mode,
    required String idempotencyKey,
    Map<String, Object?> options = const {},
  }) async => AttemptPayload.fromJson(
    await callRpc(_client, 'create_exam_attempt', {
      'p_stream_id': streamId,
      'p_mode': mode == AttemptMode.mock ? 'MOCK' : 'PRACTICE',
      'p_idempotency_key': idempotencyKey,
      'p_options': options,
    }),
  );

  @override
  Future<AttemptPayload> getAttempt(String attemptId) async => AttemptPayload.fromJson(await callRpc(_client, 'get_attempt', {'p_attempt_id': attemptId}));

  @override
  Future<List<ActiveAttempt>> activeAttempts() async {
    final r = await callRpc(_client, 'get_active_attempts');
    return [
      for (final a in (r['attempts'] as List? ?? const []))
        ActiveAttempt(
          '${a['attempt_id']}',
          '${a['stream_name']}',
          '${a['mode']}',
          a['expires_at'] is String ? DateTime.parse(a['expires_at'] as String) : null,
        ),
    ];
  }

  @override
  Future<SaveAck> saveAnswer({
    required String attemptId,
    required String questionId,
    required String? optionId,
    required bool markedForReview,
    required int clientSequence,
  }) async {
    final r = await callRpc(_client, 'save_answer', {
      'p_attempt_id': attemptId,
      'p_question_id': questionId,
      'p_selected_option_id': optionId,
      'p_marked_for_review': markedForReview,
      'p_client_sequence': clientSequence,
    });
    return SaveAck(
      applied: r['applied'] == true,
      savedAt: r['saved_at'] is String ? DateTime.parse(r['saved_at'] as String) : null,
      clientSequence: ((r['response'] as Map?)?['client_sequence'] as num?)?.toInt() ?? clientSequence,
    );
  }

  @override
  Future<void> recordVisit(String attemptId, String questionId) async {
    await callRpc(_client, 'record_visit', {'p_attempt_id': attemptId, 'p_question_id': questionId});
  }

  @override
  Future<AttemptResult> submit(String attemptId, String idempotencyKey) async =>
      AttemptResult.fromJson(await callRpc(_client, 'submit_exam', {'p_attempt_id': attemptId, 'p_idempotency_key': idempotencyKey}));

  @override
  Future<AttemptResult> result(String attemptId) async => AttemptResult.fromJson(await callRpc(_client, 'get_attempt_result', {'p_attempt_id': attemptId}));

  @override
  Future<PracticeFeedback> checkPracticeAnswer(String attemptId, String questionId) async =>
      PracticeFeedback.fromJson(await callRpc(_client, 'check_practice_answer', {'p_attempt_id': attemptId, 'p_question_id': questionId}))!;

  @override
  Future<IntegrityAck> logIntegrityEvent({
    required String attemptId,
    required String eventType,
    required DateTime clientTime,
    required String appVersion,
    Map<String, Object?>? metadata,
  }) async {
    final r = await callRpc(_client, 'log_integrity_event', {
      'p_attempt_id': attemptId,
      'p_event_type': eventType,
      'p_client_timestamp': clientTime.toUtc().toIso8601String(),
      'p_app_version': appVersion,
      'p_metadata': metadata,
    });
    return IntegrityAck(
      focusLossCount: (r['focus_loss_count'] as num?)?.toInt() ?? 0,
      autoSubmitAfter: (r['auto_submit_after'] as num?)?.toInt(),
      autoSubmitted: r['auto_submitted'] == true,
    );
  }
}
