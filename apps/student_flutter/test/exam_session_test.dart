import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uksssc_prep/data/local/pending_store.dart';
import 'package:uksssc_prep/data/models/attempt.dart';
import 'package:uksssc_prep/domain/exam_session.dart';
import 'package:uksssc_prep/domain/exam_timer.dart';
import 'package:uksssc_prep/domain/palette.dart';

import 'fakes.dart';

void main() {
  ExamSession make(FakeExamApi api, PendingStore store, {Duration Function()? elapsed}) => ExamSession(
    api: api,
    store: store,
    appVersion: 'test',
    timer: ExamTimer(elapsed: elapsed),
    retryBase: const Duration(seconds: 1),
    newKey: () => 'submit-key',
  );

  test('autosave sends each choice with increasing sequence; palette updates', () {
    fakeAsync((async) {
      final api = FakeExamApi();
      final s = make(api, MemoryPendingStore());
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      expect(s.stateOf('q0'), PaletteState.visitedNotAnswered);
      expect(s.stateOf('q1'), PaletteState.notVisited);
      s.select('q0-b');
      s.select('q0-c');
      s.toggleMark();
      async.elapse(const Duration(milliseconds: 10));
      expect(s.overallStatus, SaveStatus.saved);
      expect(api.serverSeq['q0'], greaterThanOrEqualTo(3));
      expect(api.saves.last, {'q': 'q0', 'o': 'q0-c', 'm': true, 's': api.serverSeq['q0']});
      expect(s.stateOf('q0'), PaletteState.answeredAndMarked);
      s.next();
      expect(s.stateOf('q1'), PaletteState.visitedNotAnswered);
      expect(api.visits, contains('q1'));
      s.dispose();
    });
  });

  test('network failure keeps answers pending, persists them, and retries with backoff', () {
    fakeAsync((async) {
      final api = FakeExamApi();
      final store = MemoryPendingStore();
      final s = make(api, store);
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      api.offline = true;
      s.select('q0-a');
      async.elapse(const Duration(milliseconds: 10));
      expect(s.overallStatus, SaveStatus.pending);
      expect(s.pendingCount, 1);
      expect(store.load('att-1'), completion(contains('q0')));
      async.elapse(const Duration(seconds: 1));
      expect(s.pendingCount, 1); // still offline
      api.offline = false;
      async.elapse(const Duration(seconds: 5));
      expect(s.pendingCount, 0);
      expect(s.overallStatus, SaveStatus.saved);
      expect(api.serverSeq['q0'], isNotNull);
      s.dispose();
    });
  });

  test('pending answers survive an app restart and are re-sent', () {
    fakeAsync((async) {
      final api = FakeExamApi();
      final store = MemoryPendingStore();
      store.save('att-1', {'q2': const PendingAnswer(questionId: 'q2', optionId: 'q2-d', marked: false, sequence: 7)});
      final s = make(api, store);
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      expect(s.responses['q2']!.optionId, 'q2-d');
      expect(api.saves.single, {'q': 'q2', 'o': 'q2-d', 'm': false, 's': 7});
      expect(s.pendingCount, 0);
      s.dispose();
    });
  });

  test('stale local pending (older than server) is discarded on resume', () {
    fakeAsync((async) {
      final api = FakeExamApi(
        attempt: attemptJson(
          responses: {
            0: {'selected_option_id': 'q0-a', 'marked_for_review': false, 'visited': true, 'client_sequence': 9},
          },
        ),
      );
      final store = MemoryPendingStore();
      store.save('att-1', {'q0': const PendingAnswer(questionId: 'q0', optionId: 'q0-b', marked: false, sequence: 4)});
      final s = make(api, store);
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      expect(s.responses['q0']!.optionId, 'q0-a');
      expect(api.saves, isEmpty);
      // resumes at first unanswered question
      expect(s.index, 1);
      s.dispose();
    });
  });

  test('server expiry finalizes the session and loads the result', () {
    fakeAsync((async) {
      final api = FakeExamApi();
      final s = make(api, MemoryPendingStore());
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      api.expired = true;
      s.select('q0-a');
      async.elapse(const Duration(milliseconds: 10));
      expect(s.phase, SessionPhase.finished);
      expect(s.result!.status, 'EXPIRED');
      // further changes are ignored
      s.select('q0-b');
      expect(api.saves, isEmpty);
      s.dispose();
    });
  });

  test('timer reaching zero auto-submits; submit key is stable across retries', () {
    fakeAsync((async) {
      var elapsed = Duration.zero;
      final api = FakeExamApi();
      final s = make(api, MemoryPendingStore(), elapsed: () => elapsed);
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      api.offline = true;
      elapsed = const Duration(minutes: 11);
      async.elapse(const Duration(seconds: 1));
      expect(s.phase, SessionPhase.active); // submit failed offline, will retry
      api.offline = false;
      async.elapse(const Duration(seconds: 20));
      expect(s.phase, SessionPhase.finished);
      expect(api.submitKeys.toSet(), {'submit-key'});
      s.dispose();
    });
  });

  test('integrity auto-submit policy ends the session', () {
    fakeAsync((async) {
      final api = FakeExamApi(attempt: attemptJson(autoSubmitAfter: 2));
      final s = make(api, MemoryPendingStore());
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      s.reportIntegrityEvent('APP_PAUSED');
      async.elapse(const Duration(milliseconds: 10));
      expect(s.focusLossCount, 1);
      expect(s.phase, SessionPhase.active);
      s.reportIntegrityEvent('APP_PAUSED');
      async.elapse(const Duration(milliseconds: 10));
      expect(s.phase, SessionPhase.finished);
      s.dispose();
    });
  });

  test('practice: checked answer is locked', () {
    fakeAsync((async) {
      final api = FakeExamApi(attempt: attemptJson(mode: 'PRACTICE'));
      final s = make(api, MemoryPendingStore());
      s.start(AttemptPayload.fromJson(api.attempt));
      async.elapse(const Duration(milliseconds: 10));
      expect(s.timer.isTimed, isFalse);
      s.select('q0-b');
      async.elapse(const Duration(milliseconds: 10));
      s.checkPracticeAnswer();
      async.elapse(const Duration(milliseconds: 10));
      expect(s.feedback['q0']!.correctOptionId, 'q0-a');
      final before = api.saves.length;
      s.select('q0-a');
      async.elapse(const Duration(milliseconds: 10));
      expect(api.saves.length, before);
      expect(s.responses['q0']!.optionId, 'q0-b');
      // practice sessions never send integrity events
      s.reportIntegrityEvent('APP_PAUSED');
      async.elapse(const Duration(milliseconds: 10));
      expect(api.integrity, isEmpty);
      s.dispose();
    });
  });
}
