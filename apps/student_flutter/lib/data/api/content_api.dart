import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../models/content.dart';
import '../models/performance.dart';
import 'supabase_rpc.dart';

class NotesSyncResult {
  const NotesSyncResult(this.changedIds, this.removed);
  final List<String> changedIds;

  /// id -> (reason, retracted_reason)
  final Map<String, (String, String?)> removed;
}

abstract class ContentApi {
  Future<List<ExamStream>> publishedStreams();
  Future<Set<String>> selectedStreamIds();
  Future<void> setStreamSelected(String streamId, bool selected);
  Future<List<StreamSectionRef>> sections(String streamId);
  Future<List<TopicRef>> topics(String streamId);
  Future<List<Note>> notes(List<String> streamIds);
  Future<List<Note>> notesByIds(List<String> ids);
  Future<NotesSyncResult> notesSync(List<String> streamIds, Map<String, int> known);
  Future<Set<String>> bookmarkedNoteIds();
  Future<void> setBookmark(String noteId, bool on);
  Future<Profile> profile();
  Future<void> updateProfile({required String displayName, String? district, required String preferredLanguage});
  Future<Performance> performance(String? streamId);
  Future<List<AttemptSummary>> attemptHistory();
  Future<void> reportQuestion({required String questionId, String? attemptId, required String category, String? comment, String? evidenceUrl});
  Future<Map<String, dynamic>> exportMyData();
  Future<void> deleteAccount();
}

class SupabaseContentApi implements ContentApi {
  SupabaseContentApi(this._c);
  final SupabaseClient _c;
  String get _uid => _c.auth.currentUser?.id ?? (throw const ApiFailure('UNAUTHORIZED', 'Please sign in'));

  @override
  Future<List<ExamStream>> publishedStreams() => guardQuery(() async {
    final rows = await _c.from('exam_streams').select().eq('status', 'PUBLISHED').order('name');
    return [for (final r in rows) ExamStream.fromJson(r)];
  });

  @override
  Future<Set<String>> selectedStreamIds() => guardQuery(() async {
    final rows = await _c.from('student_streams').select('stream_id').eq('student_id', _uid);
    return {for (final r in rows) '${r['stream_id']}'};
  });

  @override
  Future<void> setStreamSelected(String streamId, bool selected) => guardQuery(() async {
    if (selected) {
      await _c.from('student_streams').upsert({'stream_id': streamId}, onConflict: 'student_id,stream_id', ignoreDuplicates: true);
    } else {
      await _c.from('student_streams').delete().eq('stream_id', streamId).eq('student_id', _uid);
    }
  });

  @override
  Future<List<StreamSectionRef>> sections(String streamId) => guardQuery(() async {
    final rows = await _c.from('stream_sections').select().eq('stream_id', streamId).order('key');
    return [for (final r in rows) StreamSectionRef.fromJson(r)];
  });

  @override
  Future<List<TopicRef>> topics(String streamId) => guardQuery(() async {
    final rows = await _c.from('syllabus_topics').select().eq('stream_id', streamId).order('sort_order');
    return [for (final r in rows) TopicRef.fromJson(r)];
  });

  static const _noteCols =
      'id,stream_id,topic_id,title,body_markdown,language,version,published_at,last_reviewed_at,source_locator,is_synthetic,sources(title)';

  @override
  Future<List<Note>> notes(List<String> streamIds) => guardQuery(() async {
    if (streamIds.isEmpty) return <Note>[];
    final rows = await _c.from('short_notes').select(_noteCols).inFilter('stream_id', streamIds).order('title');
    return [for (final r in rows) Note.fromJson(r)];
  });

  @override
  Future<List<Note>> notesByIds(List<String> ids) => guardQuery(() async {
    if (ids.isEmpty) return <Note>[];
    final rows = await _c.from('short_notes').select(_noteCols).inFilter('id', ids);
    return [for (final r in rows) Note.fromJson(r)];
  });

  @override
  Future<NotesSyncResult> notesSync(List<String> streamIds, Map<String, int> known) async {
    final r = await callRpc(_c, 'notes_sync', {'p_stream_ids': streamIds, 'p_known': known});
    return NotesSyncResult(
      [for (final c in (r['changed'] as List? ?? const [])) '${c['id']}'],
      {for (final x in (r['removed'] as List? ?? const [])) '${x['id']}': ('${x['reason']}', x['retracted_reason'] as String?)},
    );
  }

  @override
  Future<Set<String>> bookmarkedNoteIds() => guardQuery(() async {
    final rows = await _c.from('note_bookmarks').select('note_id').eq('student_id', _uid);
    return {for (final r in rows) '${r['note_id']}'};
  });

  @override
  Future<void> setBookmark(String noteId, bool on) => guardQuery(() async {
    if (on) {
      await _c.from('note_bookmarks').upsert({'note_id': noteId}, onConflict: 'student_id,note_id', ignoreDuplicates: true);
    } else {
      await _c.from('note_bookmarks').delete().eq('note_id', noteId).eq('student_id', _uid);
    }
  });

  @override
  Future<Profile> profile() => guardQuery(() async => Profile.fromJson(await _c.from('profiles').select().eq('id', _uid).single()));

  @override
  Future<void> updateProfile({required String displayName, String? district, required String preferredLanguage}) => guardQuery(() async {
    await _c
        .from('profiles')
        .update({
          'display_name': displayName.trim(),
          'district': (district ?? '').trim().isEmpty ? null : district!.trim(),
          'preferred_language': preferredLanguage,
        })
        .eq('id', _uid);
  });

  @override
  Future<Performance> performance(String? streamId) async => Performance.fromJson(await callRpc(_c, 'my_performance', {'p_stream_id': streamId}));

  @override
  Future<List<AttemptSummary>> attemptHistory() => guardQuery(() async {
    final rows = await _c
        .from('exam_attempts')
        .select('id,stream_id,mode,status,score,max_score,submitted_at,created_at')
        .eq('student_id', _uid)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) AttemptSummary.fromJson(r)];
  });

  @override
  Future<void> reportQuestion({required String questionId, String? attemptId, required String category, String? comment, String? evidenceUrl}) =>
      guardQuery(() async {
        await _c.from('reported_questions').insert({
          'question_id': questionId,
          'attempt_id': attemptId,
          'category': category,
          'comment': (comment ?? '').trim().isEmpty ? null : comment!.trim(),
          'evidence_url': (evidenceUrl ?? '').trim().isEmpty ? null : evidenceUrl!.trim(),
        });
      });

  @override
  Future<Map<String, dynamic>> exportMyData() => callRpc(_c, 'export_my_data');

  @override
  Future<void> deleteAccount() async {
    try {
      await _c.functions.invoke('delete-account', body: const {});
    } on FunctionException catch (e) {
      final d = e.details;
      final code = d is Map && d['error'] is Map ? '${(d['error'] as Map)['code']}' : 'DELETE_FAILED';
      throw ApiFailure(code, code);
    }
    await _c.auth.signOut();
  }
}
