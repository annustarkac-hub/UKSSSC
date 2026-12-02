import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/content.dart';
import '../../l10n/app_localizations.dart';
import 'notes_providers.dart';

/// Online: the published version from the server. Offline: the cached copy.
final noteProvider = FutureProvider.family<(Note, bool), String>((ref, id) async {
  final cache = await ref.watch(notesCacheProvider.future);
  try {
    final list = await ref.watch(contentApiProvider).notesByIds([id]);
    if (list.isNotEmpty) return (list.first, await cache.get(id) != null);
  } catch (_) {
    final cached = await cache.get(id);
    if (cached != null) return (cached, true);
    rethrow;
  }
  final cached = await cache.get(id);
  if (cached != null) return (cached, true);
  throw StateError('not found');
});

class NoteReaderScreen extends ConsumerWidget {
  const NoteReaderScreen({super.key, required this.noteId});
  final String noteId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final v = ref.watch(noteProvider(noteId));
    final bookmarked = ref.watch(bookmarksProvider).value?.contains(noteId) ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(v.value?.$1.title ?? ''),
        actions: [
          IconButton(
            tooltip: bookmarked ? t.removeBookmark : t.bookmark,
            icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_outline),
            onPressed: () async {
              await ref.read(contentApiProvider).setBookmark(noteId, !bookmarked);
              ref.invalidate(bookmarksProvider);
            },
          ),
          if (v.value != null)
            IconButton(
              tooltip: v.value!.$2 ? t.removeOffline : t.saveOffline,
              icon: Icon(v.value!.$2 ? Icons.download_done : Icons.download_for_offline_outlined),
              onPressed: () async {
                final cache = await ref.read(notesCacheProvider.future);
                if (v.value!.$2) {
                  await cache.remove(noteId);
                } else {
                  await cache.upsert(v.value!.$1);
                }
                ref.invalidate(noteProvider(noteId));
                ref.invalidate(cachedNotesProvider);
              },
            ),
        ],
      ),
      body: AsyncBody(
        value: v,
        onRetry: () => ref.invalidate(noteProvider(noteId)),
        data: (pair) {
          final n = pair.$1;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (n.isSynthetic) const SyntheticBanner(),
              Text(
                t.noteMeta(n.version, n.lastReviewedAt == null ? '—' : DateFormat.yMMMd().format(n.lastReviewedAt!.toLocal())),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (pair.$2) Text(t.offlineCopy, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              // Markdown only; raw HTML in note bodies is not rendered.
              MarkdownBody(data: n.body, selectable: true),
              const Divider(height: 32),
              if (n.sourceTitle != null)
                Text(t.source('${n.sourceTitle}${n.sourceLocator != null ? ' — ${n.sourceLocator}' : ''}'), style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}
