import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/content.dart';

/// Offline cache of PUBLISHED note versions only. Exam content and answer
/// keys are never cached on the device.
class NotesCache {
  NotesCache(this._db);
  final Database _db;

  static Future<NotesCache> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), 'notes_cache.db');
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'create table notes (id text primary key, stream_id text not null, version integer not null, json text not null, cached_at text not null)',
          );
          await db.execute('create table meta (k text primary key, v text not null)');
          await db.execute('create table removals (id text primary key, reason text not null, retracted_reason text, title text)');
        },
      ),
    );
    return NotesCache(db);
  }

  Future<void> upsert(Note n) => _db.insert('notes', {
    'id': n.id,
    'stream_id': n.streamId,
    'version': n.version,
    'json': jsonEncode(n.toJson()),
    'cached_at': DateTime.now().toUtc().toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Note?> get(String id) async {
    final r = await _db.query('notes', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Note.fromJson(jsonDecode(r.first['json'] as String) as Map<String, dynamic>);
  }

  Future<List<Note>> all() async {
    final r = await _db.query('notes', orderBy: 'id');
    return [for (final row in r) Note.fromJson(jsonDecode(row['json'] as String) as Map<String, dynamic>)];
  }

  Future<Map<String, int>> knownVersions() async {
    final r = await _db.query('notes', columns: ['id', 'version']);
    return {for (final row in r) row['id'] as String: row['version'] as int};
  }

  /// Remove a cached note. If it was retracted, remember why so the reader
  /// can show a retraction notice instead of silently losing it.
  Future<void> remove(String id, {String? reason, String? retractedReason}) async {
    final existing = await get(id);
    await _db.delete('notes', where: 'id = ?', whereArgs: [id]);
    if (reason != null) {
      await _db.insert('removals', {
        'id': id,
        'reason': reason,
        'retracted_reason': retractedReason,
        'title': existing?.title,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<List<({String id, String reason, String? retractedReason, String? title})>> removals() async {
    final r = await _db.query('removals');
    return [
      for (final row in r)
        (id: row['id'] as String, reason: row['reason'] as String, retractedReason: row['retracted_reason'] as String?, title: row['title'] as String?),
    ];
  }

  Future<void> dismissRemoval(String id) => _db.delete('removals', where: 'id = ?', whereArgs: [id]);

  Future<void> clearAll() async {
    await _db.delete('notes');
    await _db.delete('removals');
    await _db.delete('meta');
  }

  Future<DateTime?> lastSync() async {
    final r = await _db.query('meta', where: 'k = ?', whereArgs: ['last_sync']);
    return r.isEmpty ? null : DateTime.parse(r.first['v'] as String);
  }

  Future<void> setLastSync(DateTime t) =>
      _db.insert('meta', {'k': 'last_sync', 'v': t.toUtc().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);
}
