import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/models/content.dart';

final notesListProvider = FutureProvider<List<Note>>((ref) async {
  final streams = await ref.watch(myStreamsProvider.future);
  return ref.watch(contentApiProvider).notes([for (final s in streams) s.id]);
});
final bookmarksProvider = FutureProvider<Set<String>>((ref) => ref.watch(contentApiProvider).bookmarkedNoteIds());
final cachedNotesProvider = FutureProvider<List<Note>>((ref) async => (await ref.watch(notesCacheProvider.future)).all());
final removalsProvider = FutureProvider((ref) async => (await ref.watch(notesCacheProvider.future)).removals());
final lastSyncProvider = FutureProvider<DateTime?>((ref) async => (await ref.watch(notesCacheProvider.future)).lastSync());
