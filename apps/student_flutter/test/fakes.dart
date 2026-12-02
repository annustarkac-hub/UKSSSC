// Test doubles. All content here is synthetic test data.
import 'dart:async';

import 'package:uksssc_prep/core/auth_service.dart';
import 'package:uksssc_prep/core/errors.dart';
import 'package:uksssc_prep/data/api/content_api.dart';
import 'package:uksssc_prep/data/api/exam_api.dart';
import 'package:uksssc_prep/data/models/attempt.dart';
import 'package:uksssc_prep/data/models/content.dart';
import 'package:uksssc_prep/data/models/localized.dart';
import 'package:uksssc_prep/data/models/performance.dart';
import 'package:uksssc_prep/data/models/result.dart';

Map<String, dynamic> attemptJson({
  String id = 'att-1',
  String mode = 'MOCK',
  String status = 'IN_PROGRESS',
  int questions = 3,
  int remaining = 600,
  Map<int, Map<String, dynamic>> responses = const {},
  List<String> languages = const ['hi', 'en'],
  bool synthetic = true,
  int? autoSubmitAfter,
}) {
  final now = DateTime.utc(2026, 1, 1, 10);
  return {
    'ok': true,
    'attempt_id': id,
    'stream_id': 'stream-1',
    'stream_name': '[SYNTHETIC] Demo stream',
    'mode': mode,
    'status': status,
    'server_now': now.toIso8601String(),
    'expires_at': mode == 'MOCK' ? now.add(Duration(seconds: remaining)).toIso8601String() : null,
    'remaining_seconds': mode == 'MOCK' ? remaining : null,
    'language_config': {'languages': languages},
    'practice_explanations': mode == 'PRACTICE',
    'repeats_used': false,
    'contains_synthetic_content': synthetic,
    'integrity_auto_submit_after': autoSubmitAfter,
    'integrity_event_count': 0,
    'sections': [
      {
        'stream_section_id': 'sec-a',
        'key': 'a',
        'name': {'hi': 'खंड क', 'en': 'Section A'},
        'question_count': questions,
      },
    ],
    'questions': [
      for (var i = 0; i < questions; i++)
        {
          'question_id': 'q$i',
          'position': i + 1,
          'stream_section_id': 'sec-a',
          'text': {
            'hi': '[SYNTHETIC] परीक्षण प्रश्न ${i + 1}: सबसे लंबा विकल्प चुनें जिसमें देवनागरी संयुक्ताक्षर क्षत्रिय ज्ञान श्री हैं',
            'en': '[SYNTHETIC] Test question ${i + 1}',
          },
          'options': [
            for (final o in ['a', 'b', 'c', 'd'])
              {
                'id': 'q$i-$o',
                'text': {'hi': 'विकल्प $o — बहुत लंबा हिन्दी पाठ यह जाँचने के लिए कि पाठ कटे नहीं', 'en': 'Option $o'},
              },
          ],
          'content_type': 'ORIGINAL_PRACTICE',
          'is_synthetic': synthetic,
          'response': responses[i],
          'practice_feedback': null,
        },
    ],
    'disclaimer': 'Practice estimate',
  };
}

Map<String, dynamic> resultJson({String id = 'att-1', String status = 'SUBMITTED', String? reason = 'STUDENT_SUBMIT', bool review = true}) => {
  'ok': true,
  'attempt_id': id,
  'stream_name': '[SYNTHETIC] Demo stream',
  'mode': 'MOCK',
  'status': status,
  'finalized_reason': reason,
  'total_questions': 3,
  'correct_count': 1,
  'wrong_count': 1,
  'unanswered_count': 1,
  'score': '0.7500',
  'max_score': '3.0000',
  'negative_marks': '0.2500',
  'sections': [
    {
      'key': 'a',
      'name': {'hi': 'खंड क', 'en': 'Section A'},
      'total': 3,
      'correct': 1,
      'wrong': 1,
      'unanswered': 1,
      'score': '0.7500',
      'max_score': '3.0000',
      'negative_marks': '0.2500',
    },
  ],
  'topics': [],
  'review_available': review,
  'review': review
      ? [
          {
            'question_id': 'q0',
            'position': 1,
            'text': {'en': 'Q1'},
            'options': [
              {
                'id': 'q0-a',
                'text': {'en': 'A'},
              },
              {
                'id': 'q0-b',
                'text': {'en': 'B'},
              },
            ],
            'selected_option_id': 'q0-b',
            'correct_option_id': 'q0-a',
            'is_correct': false,
            'awarded_marks': '-0.2500',
            'explanation': {'en': 'Because.'},
            'source': {'title': 'Fixture', 'locator': 'p.1'},
            'is_synthetic': true,
          },
        ]
      : null,
  'disclaimer': 'Practice estimate only.',
};

/// Simulates the server contract (sequence-aware saves, expiry, idempotent submit).
class FakeExamApi implements ExamApi {
  FakeExamApi({Map<String, dynamic>? attempt}) : attempt = attempt ?? attemptJson();
  Map<String, dynamic> attempt;
  bool offline = false;
  bool expired = false;
  final List<Map<String, Object?>> saves = [];
  final Map<String, int> serverSeq = {};
  final List<String> submitKeys = [];
  final List<String> integrity = [];
  final List<String> visits = [];
  int focusLoss = 0;

  @override
  Future<AttemptPayload> getAttempt(String attemptId) async {
    if (offline) throw const ApiFailure('NETWORK', 'offline');
    return AttemptPayload.fromJson(attempt);
  }

  @override
  Future<AttemptPayload> createAttempt({
    required String streamId,
    required AttemptMode mode,
    required String idempotencyKey,
    Map<String, Object?> options = const {},
  }) async => AttemptPayload.fromJson(attempt);

  @override
  Future<List<ActiveAttempt>> activeAttempts() async => const [];

  @override
  Future<SaveAck> saveAnswer({
    required String attemptId,
    required String questionId,
    required String? optionId,
    required bool markedForReview,
    required int clientSequence,
  }) async {
    await Future<void>.delayed(Duration.zero);
    if (offline) throw const ApiFailure('NETWORK', 'offline');
    if (expired) throw const ApiFailure('ATTEMPT_EXPIRED', 'expired');
    saves.add({'q': questionId, 'o': optionId, 'm': markedForReview, 's': clientSequence});
    final applied = clientSequence >= (serverSeq[questionId] ?? 0);
    if (applied) serverSeq[questionId] = clientSequence;
    return SaveAck(applied: applied, savedAt: DateTime.now(), clientSequence: serverSeq[questionId]!);
  }

  @override
  Future<void> recordVisit(String attemptId, String questionId) async {
    if (offline) throw const ApiFailure('NETWORK', 'offline');
    visits.add(questionId);
  }

  @override
  Future<AttemptResult> submit(String attemptId, String idempotencyKey) async {
    if (offline) throw const ApiFailure('NETWORK', 'offline');
    submitKeys.add(idempotencyKey);
    return AttemptResult.fromJson(resultJson(id: attemptId));
  }

  @override
  Future<AttemptResult> result(String attemptId) async =>
      AttemptResult.fromJson(resultJson(id: attemptId, status: expired ? 'EXPIRED' : 'SUBMITTED', reason: expired ? 'TIME_EXPIRED' : 'STUDENT_SUBMIT'));

  @override
  Future<PracticeFeedback> checkPracticeAnswer(String attemptId, String questionId) async =>
      PracticeFeedback(correctOptionId: '$questionId-a', isCorrect: false, explanation: LocalizedText.fromJson(const {'en': 'Synthetic explanation'}));

  @override
  Future<IntegrityAck> logIntegrityEvent({
    required String attemptId,
    required String eventType,
    required DateTime clientTime,
    required String appVersion,
    Map<String, Object?>? metadata,
  }) async {
    integrity.add(eventType);
    if (eventType == 'APP_PAUSED' || eventType == 'MULTI_WINDOW') focusLoss++;
    final limit = attempt['integrity_auto_submit_after'] as int?;
    final auto = limit != null && focusLoss >= limit;
    if (auto) expired = true;
    return IntegrityAck(focusLossCount: focusLoss, autoSubmitAfter: limit, autoSubmitted: auto);
  }
}

class FakeContentApi implements ContentApi {
  List<ExamStream> streams = [
    const ExamStream(
      id: 'stream-1',
      name: '[SYNTHETIC] Demo stream',
      recruitmentName: '[SYNTHETIC] Recruitment',
      postName: '[SYNTHETIC] Post',
      notificationNumber: null,
      notificationDate: null,
      hasVerifiedPattern: true,
      isSynthetic: true,
      status: 'PUBLISHED',
    ),
    const ExamStream(
      id: 'stream-2',
      name: '[SYNTHETIC] Awaiting',
      recruitmentName: 'R',
      postName: 'P',
      notificationNumber: 'ADV-1',
      notificationDate: '2026-01-01',
      hasVerifiedPattern: false,
      isSynthetic: true,
      status: 'PUBLISHED',
    ),
  ];
  Set<String> selected = {'stream-1'};
  List<Note> serverNotes = [];
  Map<String, (String, String?)> removed = {};
  final List<Map<String, Object?>> reports = [];
  Map<String, dynamic> perf = {
    'generated_at': '2026-01-01T00:00:00Z',
    'mock': {
      'attempts': 0,
      'correct': 0,
      'wrong': 0,
      'unanswered': 0,
      'accuracy': null,
      'negative_marks': '0',
      'avg_seconds_per_answered': null,
      'trend': [],
      'sections': [],
      'topics': [],
    },
    'practice': {
      'attempts': 0,
      'correct': 0,
      'wrong': 0,
      'unanswered': 0,
      'accuracy': null,
      'negative_marks': '0',
      'avg_seconds_per_answered': null,
      'trend': [],
      'sections': [],
      'topics': [],
    },
  };

  @override
  Future<List<ExamStream>> publishedStreams() async => streams;
  @override
  Future<Set<String>> selectedStreamIds() async => selected;
  @override
  Future<void> setStreamSelected(String streamId, bool sel) async => sel ? selected.add(streamId) : selected.remove(streamId);
  @override
  Future<List<StreamSectionRef>> sections(String streamId) async => const [];
  @override
  Future<List<TopicRef>> topics(String streamId) async => const [];
  @override
  Future<List<Note>> notes(List<String> streamIds) async => serverNotes;
  @override
  Future<List<Note>> notesByIds(List<String> ids) async => serverNotes.where((n) => ids.contains(n.id)).toList();
  @override
  Future<NotesSyncResult> notesSync(List<String> streamIds, Map<String, int> known) async => NotesSyncResult(
    [
      for (final n in serverNotes)
        if (known[n.id] != null && known[n.id] != n.version) n.id,
    ],
    {
      for (final e in removed.entries)
        if (known.containsKey(e.key)) e.key: e.value,
    },
  );
  @override
  Future<Set<String>> bookmarkedNoteIds() async => {};
  @override
  Future<void> setBookmark(String noteId, bool on) async {}
  @override
  Future<Profile> profile() async => const Profile(id: 'u1', displayName: 'Test', district: null, preferredLanguage: 'hi');
  @override
  Future<void> updateProfile({required String displayName, String? district, required String preferredLanguage}) async {}
  @override
  Future<Performance> performance(String? streamId) async => Performance.fromJson(perf);
  @override
  Future<List<AttemptSummary>> attemptHistory() async => const [];
  @override
  Future<void> reportQuestion({required String questionId, String? attemptId, required String category, String? comment, String? evidenceUrl}) async =>
      reports.add({'q': questionId, 'c': category, 'comment': comment});
  @override
  Future<Map<String, dynamic>> exportMyData() async => {'profile': {}};
  @override
  Future<void> deleteAccount() async {}
}

class FakeAuth implements AuthService {
  FakeAuth([this.userId]);
  @override
  String? userId;
  final _c = StreamController<String?>.broadcast();
  @override
  Stream<String?> get userIdChanges => _c.stream;
  int googleCalls = 0;
  bool googleFails = false;
  @override
  Future<void> signInWithGoogle() async {
    googleCalls++;
    if (googleFails) throw const ApiFailure('AUTH_ERROR', 'x');
  }

  @override
  Future<void> sendEmailCode(String email) async {}
  @override
  Future<void> verifyEmailCode(String email, String code) async {
    userId = 'u1';
    _c.add(userId);
  }

  @override
  Future<void> signOut() async {
    userId = null;
    _c.add(null);
  }
}
