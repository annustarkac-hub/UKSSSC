import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/content.dart';
import '../../domain/notes_sync.dart';
import '../../l10n/app_localizations.dart';
import 'notes_providers.dart';

class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.navNotes),
          bottom: TabBar(
            tabs: [
              Tab(text: t.allNotes),
              Tab(text: t.bookmarked),
              Tab(text: t.offlineNotes),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AsyncBody(
              value: ref.watch(notesListProvider),
              onRetry: () => ref.invalidate(notesListProvider),
              data: (notes) => notes.isEmpty ? EmptyView(message: t.noNotes) : _NoteList(notes: notes),
            ),
            AsyncBody(
              value: ref.watch(notesListProvider),
              onRetry: () => ref.invalidate(notesListProvider),
              data: (notes) {
                final ids = ref.watch(bookmarksProvider).value ?? const <String>{};
                final b = notes.where((n) => ids.contains(n.id)).toList();
                return b.isEmpty ? EmptyView(message: t.noNotes, icon: Icons.bookmark_outline) : _NoteList(notes: b);
              },
            ),
            const _OfflineTab(),
          ],
        ),
      ),
    );
  }
}

class _NoteList extends StatelessWidget {
  const _NoteList({required this.notes});
  final List<Note> notes;
  @override
  Widget build(BuildContext context) => ListView.separated(
    itemCount: notes.length,
    separatorBuilder: (_, _) => const Divider(height: 1),
    itemBuilder: (_, i) => ListTile(
      title: Text(notes[i].title),
      subtitle: Text(
        AppLocalizations.of(context)
            .noteMeta(notes[i].version, notes[i].lastReviewedAt == null ? '—' : DateFormat.yMMMd().format(notes[i].lastReviewedAt!.toLocal())),
      ),
      trailing: notes[i].isSynthetic ? const Icon(Icons.science_outlined, semanticLabel: 'synthetic') : const Icon(Icons.chevron_right),
      onTap: () => context.push('/notes/${notes[i].id}'),
    ),
  );
}

class _OfflineTab extends ConsumerStatefulWidget {
  const _OfflineTab();
  @override
  ConsumerState<_OfflineTab> createState() => _OfflineTabState();
}

class _OfflineTabState extends ConsumerState<_OfflineTab> {
  bool _busy = false;
  Object? _error;

  Future<void> _sync() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cache = await ref.read(notesCacheProvider.future);
      final streams = await ref.read(myStreamsProvider.future);
      await syncNotes(api: ref.read(contentApiProvider), cache: cache, streamIds: [for (final s in streams) s.id]);
      ref.invalidate(cachedNotesProvider);
      ref.invalidate(removalsProvider);
      ref.invalidate(lastSyncProvider);
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final last = ref.watch(lastSyncProvider).value;
    final removals = ref.watch(removalsProvider).value ?? const [];
    return Column(
      children: [
        ListTile(
          title: Text(last == null ? t.neverSynced : t.lastSynced(DateFormat.yMMMd().add_jm().format(last.toLocal()))),
          trailing: FilledButton.tonal(onPressed: _busy ? null : _sync, child: Text(t.syncNow)),
        ),
        if (_error != null) Text(failureText(context, _error!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        for (final r in removals)
          MaterialBanner(
            content: Text(r.reason == 'RETRACTED' ? t.noteRetracted(r.title ?? r.id, r.retractedReason ?? '') : t.noteUnavailable(r.title ?? r.id)),
            actions: [
              TextButton(
                onPressed: () async {
                  await (await ref.read(notesCacheProvider.future)).dismissRemoval(r.id);
                  ref.invalidate(removalsProvider);
                },
                child: Text(t.close),
              ),
            ],
          ),
        Expanded(
          child: AsyncBody(
            value: ref.watch(cachedNotesProvider),
            data: (notes) => notes.isEmpty ? EmptyView(message: t.noNotes, icon: Icons.download_for_offline_outlined) : _NoteList(notes: notes),
          ),
        ),
      ],
    );
  }
}
