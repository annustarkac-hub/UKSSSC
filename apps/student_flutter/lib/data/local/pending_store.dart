import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A response the student chose that the server has not acknowledged yet.
class PendingAnswer {
  const PendingAnswer({required this.questionId, required this.optionId, required this.marked, required this.sequence});
  final String questionId;
  final String? optionId;
  final bool marked;
  final int sequence;

  Map<String, Object?> toJson() => {'q': questionId, 'o': optionId, 'm': marked, 's': sequence};
  factory PendingAnswer.fromJson(Map<String, dynamic> j) =>
      PendingAnswer(questionId: '${j['q']}', optionId: j['o'] as String?, marked: j['m'] == true, sequence: (j['s'] as num).toInt());
}

/// Survives app restarts so a transient network failure never silently loses
/// an answer. Contains only the student's own selections — never answer keys.
abstract class PendingStore {
  Future<Map<String, PendingAnswer>> load(String attemptId);
  Future<void> save(String attemptId, Map<String, PendingAnswer> pending);
  Future<void> clear(String attemptId);
}

class MemoryPendingStore implements PendingStore {
  final Map<String, Map<String, PendingAnswer>> _data = {};
  @override
  Future<Map<String, PendingAnswer>> load(String attemptId) async => Map.of(_data[attemptId] ?? const {});
  @override
  Future<void> save(String attemptId, Map<String, PendingAnswer> pending) async => _data[attemptId] = Map.of(pending);
  @override
  Future<void> clear(String attemptId) async => _data.remove(attemptId);
}

class PrefsPendingStore implements PendingStore {
  String _key(String a) => 'pending_answers_$a';
  @override
  Future<Map<String, PendingAnswer>> load(String attemptId) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(attemptId));
    if (raw == null) return {};
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    return {for (final j in list) '${j['q']}': PendingAnswer.fromJson(j)};
  }

  @override
  Future<void> save(String attemptId, Map<String, PendingAnswer> pending) async {
    final p = await SharedPreferences.getInstance();
    if (pending.isEmpty) {
      await p.remove(_key(attemptId));
    } else {
      await p.setString(_key(attemptId), jsonEncode([for (final v in pending.values) v.toJson()]));
    }
  }

  @override
  Future<void> clear(String attemptId) async => (await SharedPreferences.getInstance()).remove(_key(attemptId));
}
