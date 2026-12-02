import '../data/api/content_api.dart';
import '../data/local/notes_cache.dart';

class SyncReport {
  const SyncReport(this.updated, this.removed);
  final int updated, removed;
}

/// Bring the offline cache in line with the server: download changed
/// published versions, drop retracted/unavailable notes (keeping a notice).
Future<SyncReport> syncNotes({required ContentApi api, required NotesCache cache, required List<String> streamIds}) async {
  final known = await cache.knownVersions();
  if (known.isEmpty) return const SyncReport(0, 0);
  final res = await api.notesSync(streamIds, known);
  final changedCached = res.changedIds.where(known.containsKey).toList();
  final fresh = await api.notesByIds(changedCached);
  for (final n in fresh) {
    await cache.upsert(n);
  }
  for (final e in res.removed.entries) {
    await cache.remove(e.key, reason: e.value.$1, retractedReason: e.value.$2);
  }
  await cache.setLastSync(DateTime.now());
  return SyncReport(fresh.length, res.removed.length);
}
