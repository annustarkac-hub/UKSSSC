import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../core/errors.dart';
import '../data/api/exam_api.dart';
import '../data/local/pending_store.dart';
import '../data/models/attempt.dart';
import '../data/models/result.dart';
import 'exam_timer.dart';
import 'palette.dart';

enum SaveStatus { saved, saving, pending, failed }

enum SessionPhase { active, submitting, finished, error }

class LocalResponse {
  LocalResponse({this.optionId, this.marked = false, this.visited = false});
  String? optionId;
  bool marked;
  bool visited;
}

/// Client-side state for one attempt. The server is authoritative for time,
/// validity and scoring; this class only mirrors state and makes sure every
/// choice reaches the server (autosave with retry, persisted pending queue).
class ExamSession extends ChangeNotifier {
  ExamSession({
    required this.api,
    required this.store,
    required this.appVersion,
    ExamTimer? timer,
    this.retryBase = const Duration(seconds: 2),
    this.maxRetry = const Duration(seconds: 30),
    String Function()? newKey,
  }) : timer = timer ?? ExamTimer(),
       _newKey = newKey ?? _randomKey;

  final ExamApi api;
  final PendingStore store;
  final String appVersion;
  final ExamTimer timer;
  final Duration retryBase;
  final Duration maxRetry;
  final String Function() _newKey;

  late AttemptPayload payload;
  final Map<String, LocalResponse> responses = {};
  final Map<String, SaveStatus> saveStatus = {};
  final Map<String, PracticeFeedback> feedback = {};
  final Map<String, PendingAnswer> _pending = {};
  final Set<String> _inflight = {};
  int _sequence = 1;
  int index = 0;
  SessionPhase phase = SessionPhase.active;
  AttemptResult? result;
  ApiFailure? lastError;
  int focusLossCount = 0;
  bool _disposed = false;
  Timer? _ticker;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  String? _submitKey;

  static String _randomKey() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  List<AttemptQuestion> get questions => payload.questions;
  AttemptQuestion get current => questions[index];
  bool get isPractice => payload.mode == AttemptMode.practice;
  int get pendingCount => _pending.length;
  bool get hasUnsaved => _pending.isNotEmpty || _inflight.isNotEmpty;

  SaveStatus get overallStatus {
    if (saveStatus.values.contains(SaveStatus.failed)) return SaveStatus.failed;
    if (_pending.values.any((p) => !_inflight.contains(p.questionId)) && _retryTimer != null) return SaveStatus.pending;
    if (_inflight.isNotEmpty || _pending.isNotEmpty) return SaveStatus.saving;
    return SaveStatus.saved;
  }

  PaletteState stateOf(String questionId) {
    final r = responses[questionId]!;
    return paletteStateOf(visited: r.visited, answered: r.optionId != null, marked: r.marked);
  }

  PaletteCounts get counts => PaletteCounts.of(questions.map((q) => stateOf(q.id)));

  /// Initialise from a server payload, then re-apply any unsent answers saved
  /// on this device (e.g. after the app was killed while offline).
  Future<void> start(AttemptPayload p) async {
    payload = p;
    focusLossCount = p.integrityEventCount;
    var maxSeq = 0;
    for (final q in p.questions) {
      responses[q.id] = LocalResponse(
        optionId: q.response.selectedOptionId,
        marked: q.response.markedForReview,
        visited: q.response.visited || q.response.savedAt != null,
      );
      saveStatus[q.id] = SaveStatus.saved;
      maxSeq = max(maxSeq, q.response.clientSequence);
      if (q.feedback != null) feedback[q.id] = q.feedback!;
    }
    final stored = await store.load(p.attemptId);
    for (final e in stored.entries) {
      final server = p.questions.where((q) => q.id == e.key).firstOrNull;
      if (server == null || e.value.sequence <= server.response.clientSequence) continue;
      _pending[e.key] = e.value;
      responses[e.key]!
        ..optionId = e.value.optionId
        ..marked = e.value.marked
        ..visited = true;
      saveStatus[e.key] = SaveStatus.saving;
      maxSeq = max(maxSeq, e.value.sequence);
    }
    _sequence = maxSeq + 1;
    timer.syncFromServer(serverNow: p.serverNow, expiresAt: p.expiresAt);
    if (!p.isActive) {
      phase = SessionPhase.finished;
      await _loadResult();
      return;
    }
    // Resume at the first question that was not answered yet.
    final firstOpen = questions.indexWhere((q) => responses[q.id]!.optionId == null);
    index = firstOpen < 0 ? 0 : firstOpen;
    _markVisited(current.id);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    unawaited(flush());
    _notify();
  }

  void _onTick() {
    if (phase != SessionPhase.active) return;
    if (timer.isTimed && timer.isExpired) {
      unawaited(submit(auto: true));
    }
    _notify();
  }

  void goTo(int i) {
    if (i < 0 || i >= questions.length || phase != SessionPhase.active) return;
    index = i;
    _markVisited(current.id);
    _notify();
  }

  void next() => goTo(index + 1);
  void previous() => goTo(index - 1);

  void _markVisited(String qid) {
    final r = responses[qid]!;
    if (r.visited) return;
    r.visited = true;
    api.recordVisit(payload.attemptId, qid).catchError((Object _) {}); // best effort; palette also survives via saves
  }

  void select(String optionId) => _change(current.id, optionId: optionId, marked: responses[current.id]!.marked);
  void clear() => _change(current.id, optionId: null, marked: responses[current.id]!.marked);
  void toggleMark() => _change(current.id, optionId: responses[current.id]!.optionId, marked: !responses[current.id]!.marked);

  void _change(String qid, {required String? optionId, required bool marked}) {
    if (phase != SessionPhase.active) return;
    if (feedback.containsKey(qid)) return; // practice answer locked after checking
    final r = responses[qid]!
      ..optionId = optionId
      ..marked = marked
      ..visited = true;
    _pending[qid] = PendingAnswer(questionId: qid, optionId: r.optionId, marked: r.marked, sequence: _sequence++);
    saveStatus[qid] = SaveStatus.saving;
    unawaited(store.save(payload.attemptId, _pending));
    _notify();
    unawaited(flush());
  }

  /// Send every pending answer once. Network failures schedule a retry with
  /// exponential backoff; the pending queue is persisted across restarts.
  Future<void> flush() async {
    if (phase == SessionPhase.finished) return;
    final batch = _pending.values.where((p) => !_inflight.contains(p.questionId)).toList();
    var networkFailed = false;
    await Future.wait(
      batch.map((p) async {
        _inflight.add(p.questionId);
        try {
          final ack = await api.saveAnswer(
            attemptId: payload.attemptId,
            questionId: p.questionId,
            optionId: p.optionId,
            markedForReview: p.marked,
            clientSequence: p.sequence,
          );
          if (_pending[p.questionId]?.sequence == p.sequence || ack.clientSequence >= (_pending[p.questionId]?.sequence ?? 0)) {
            _pending.remove(p.questionId);
            saveStatus[p.questionId] = SaveStatus.saved;
          }
        } on ApiFailure catch (e) {
          if (e.isNetwork) {
            networkFailed = true;
            saveStatus[p.questionId] = SaveStatus.pending;
          } else if (e.isExpired) {
            await _handleServerFinalized();
          } else {
            _pending.remove(p.questionId);
            saveStatus[p.questionId] = SaveStatus.failed;
            lastError = e;
          }
        } finally {
          _inflight.remove(p.questionId);
        }
      }),
    );
    await store.save(payload.attemptId, _pending);
    if (networkFailed && phase == SessionPhase.active) {
      _scheduleRetry();
    } else if (_pending.isEmpty) {
      _retryAttempt = 0;
      _retryTimer?.cancel();
      _retryTimer = null;
    } else if (_pending.values.any((p) => !_inflight.contains(p.questionId))) {
      unawaited(flush()); // answers changed while saving
    }
    _notify();
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    final ms = min(maxRetry.inMilliseconds, retryBase.inMilliseconds * pow(2, _retryAttempt).toInt());
    _retryAttempt = min(_retryAttempt + 1, 10);
    _retryTimer = Timer(Duration(milliseconds: ms), () {
      _retryTimer = null;
      unawaited(flush());
    });
  }

  /// Re-fetch server state (after resume/reconnect): re-sync timer and status.
  Future<void> resync() async {
    try {
      final p = await api.getAttempt(payload.attemptId);
      timer.syncFromServer(serverNow: p.serverNow, expiresAt: p.expiresAt);
      if (!p.isActive) {
        await _handleServerFinalized();
      } else {
        unawaited(flush());
      }
    } on ApiFailure catch (e) {
      if (!e.isNetwork) lastError = e;
    }
    _notify();
  }

  Future<void> checkPracticeAnswer() async {
    final qid = current.id;
    await flush();
    if (_pending.containsKey(qid)) {
      lastError = const ApiFailure('NETWORK', 'Answer not saved yet');
      _notify();
      return;
    }
    try {
      feedback[qid] = await api.checkPracticeAnswer(payload.attemptId, qid);
    } on ApiFailure catch (e) {
      lastError = e;
    }
    _notify();
  }

  /// Advisory signal for the server. Returns the server's count.
  Future<IntegrityAck?> reportIntegrityEvent(String type, {Map<String, Object?>? metadata}) async {
    if (phase != SessionPhase.active || isPractice) return null;
    try {
      final ack = await api.logIntegrityEvent(
        attemptId: payload.attemptId,
        eventType: type,
        clientTime: DateTime.now(),
        appVersion: appVersion,
        metadata: metadata,
      );
      focusLossCount = ack.focusLossCount;
      if (ack.autoSubmitted) await _handleServerFinalized();
      _notify();
      return ack;
    } on ApiFailure catch (e) {
      if (e.isExpired) await _handleServerFinalized();
      return null;
    }
  }

  /// Final submission. Pending answers are flushed first; whatever the server
  /// holds is what gets scored. Safe to call repeatedly (server is idempotent).
  Future<void> submit({bool auto = false}) async {
    if (phase == SessionPhase.submitting || phase == SessionPhase.finished) return;
    phase = SessionPhase.submitting;
    _notify();
    await flush().timeout(const Duration(seconds: 15), onTimeout: () {});
    _submitKey ??= _newKey();
    try {
      result = await api.submit(payload.attemptId, _submitKey!);
      await _finish();
    } on ApiFailure catch (e) {
      lastError = e;
      phase = e.isNetwork ? SessionPhase.active : SessionPhase.error;
      if (e.isNetwork && auto) _scheduleSubmitRetry();
      _notify();
    }
  }

  void _scheduleSubmitRetry() {
    Timer(const Duration(seconds: 5), () {
      if (phase == SessionPhase.active) unawaited(submit(auto: true));
    });
  }

  Future<void> _handleServerFinalized() async {
    if (phase == SessionPhase.finished) return;
    phase = SessionPhase.submitting;
    await _loadResult();
  }

  Future<void> _loadResult() async {
    try {
      result = await api.result(payload.attemptId);
      await _finish();
    } on ApiFailure catch (e) {
      lastError = e;
      phase = SessionPhase.error;
      _notify();
    }
  }

  Future<void> _finish() async {
    phase = SessionPhase.finished;
    _ticker?.cancel();
    _retryTimer?.cancel();
    await store.clear(payload.attemptId);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
