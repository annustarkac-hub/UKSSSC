import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/attempt.dart';
import '../../l10n/app_localizations.dart';
import '../exam/exam_launcher.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final streams = ref.watch(myStreamsProvider);
    final active = ref.watch(activeAttemptsProvider);
    final history = ref.watch(historyProvider);
    final perf = ref.watch(performanceProvider(null));
    return Scaffold(
      appBar: AppBar(title: Text(t.appTitle)),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(streamsProvider);
          ref.invalidate(selectedStreamIdsProvider);
          ref.invalidate(activeAttemptsProvider);
          ref.invalidate(historyProvider);
          ref.invalidate(performanceProvider(null));
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final a in active.value ?? const [])
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text(t.continueAttempt),
                  subtitle: Text('${a.streamName} · ${a.mode == 'MOCK' ? t.mockMode : t.practiceMode}'),
                  onTap: () => context.push('/exam/${a.attemptId}'),
                ),
              ),
            const SizedBox(height: 8),
            AsyncBody(
              value: streams,
              onRetry: () => ref.invalidate(streamsProvider),
              data: (list) => list.isEmpty
                  ? EmptyView(
                      message: t.noStreamSelected,
                      action: FilledButton(onPressed: () => context.push('/streams'), child: Text(t.selectStreams)),
                    )
                  : Column(
                      children: [
                        for (final s in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (s.isSynthetic) const SyntheticBanner(),
                                    Text(s.name, style: Theme.of(context).textTheme.titleMedium),
                                    Text('${s.recruitmentName} · ${s.postName}'),
                                    Text(t.notificationRef(s.notificationNumber ?? t.notSpecified), style: Theme.of(context).textTheme.bodySmall),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton.icon(
                                          onPressed: () => launchAttempt(context, streamId: s.id, mode: AttemptMode.mock),
                                          icon: const Icon(Icons.timer_outlined),
                                          label: Text(t.startMock),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => context.go('/practice?stream=${s.id}'),
                                          icon: const Icon(Icons.edit_note),
                                          label: Text(t.quickPractice),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 8),
            Text(t.recentResults, style: Theme.of(context).textTheme.titleMedium),
            AsyncBody(
              value: history,
              onRetry: () => ref.invalidate(historyProvider),
              data: (h) {
                final done = h.where((a) => a.status == 'SUBMITTED' || a.status == 'EXPIRED').take(3).toList();
                if (done.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(t.noResultsYet));
                return Column(
                  children: [
                    for (final a in done)
                      ListTile(
                        title: Text('${a.mode == 'MOCK' ? t.mockMode : t.practiceMode} · ${a.score ?? '—'} / ${a.maxScore ?? '—'}'),
                        subtitle: Text(a.submittedAt == null ? '' : DateFormat.yMMMd().add_jm().format(a.submittedAt!.toLocal())),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/result/${a.id}'),
                      ),
                  ],
                );
              },
            ),
            // Weak areas from real finalized attempts only, with sample-size guard.
            ...[
              for (final topic in (perf.value?.mock.topics ?? const []).where((x) => !x.lowSample && (x.accuracy ?? 1) < 0.5).take(3))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.trending_down),
                  title: Text(topic.name.resolve(Localizations.localeOf(context).languageCode)),
                  subtitle: Text('${t.accuracy}: ${((topic.accuracy ?? 0) * 100).toStringAsFixed(0)}% (${topic.attempted})'),
                ),
            ],
            const SizedBox(height: 16),
            Text(t.unofficialNotice, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
