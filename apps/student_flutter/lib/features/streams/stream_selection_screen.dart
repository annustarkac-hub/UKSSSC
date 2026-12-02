import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../l10n/app_localizations.dart';

class StreamSelectionScreen extends ConsumerStatefulWidget {
  const StreamSelectionScreen({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  ConsumerState<StreamSelectionScreen> createState() => _StreamSelectionScreenState();
}

class _StreamSelectionScreenState extends ConsumerState<StreamSelectionScreen> {
  String _q = '';
  final Set<String> _busy = {};
  Object? _error;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final streams = ref.watch(streamsProvider);
    final selected = ref.watch(selectedStreamIdsProvider).value ?? const <String>{};
    return Scaffold(
      appBar: AppBar(title: Text(t.selectStreams)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: t.searchStreams),
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
          ),
          if (_error != null) Text(failureText(context, _error!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          Expanded(
            child: AsyncBody(
              value: streams,
              onRetry: () => ref.invalidate(streamsProvider),
              data: (list) {
                final items = list.where((s) => '${s.name} ${s.recruitmentName} ${s.postName}'.toLowerCase().contains(_q)).toList();
                if (list.isEmpty) return EmptyView(message: t.noStreams);
                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final s = items[i];
                    return CheckboxListTile(
                      value: selected.contains(s.id),
                      onChanged: _busy.contains(s.id)
                          ? null
                          : (v) async {
                              setState(() {
                                _busy.add(s.id);
                                _error = null;
                              });
                              try {
                                await ref.read(contentApiProvider).setStreamSelected(s.id, v ?? false);
                                ref.invalidate(selectedStreamIdsProvider);
                              } catch (e) {
                                setState(() => _error = e);
                              } finally {
                                if (mounted) setState(() => _busy.remove(s.id));
                              }
                            },
                      title: Text(s.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s.recruitmentName} · ${s.postName}'),
                          Text(t.notificationRef('${s.notificationNumber ?? t.notSpecified}${s.notificationDate != null ? ' (${s.notificationDate})' : ''}')),
                          Row(
                            children: [
                              Icon(s.hasVerifiedPattern ? Icons.verified_outlined : Icons.hourglass_empty, size: 16),
                              const SizedBox(width: 4),
                              Flexible(child: Text(s.hasVerifiedPattern ? t.patternVerified : t.patternAwaiting)),
                            ],
                          ),
                          if (s.isSynthetic) Text(t.syntheticBanner, style: const TextStyle(color: Color(0xFF6B0F5B))),
                        ],
                      ),
                      isThreeLine: true,
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(onPressed: selected.isEmpty ? null : () => widget.onboarding ? context.go('/home') : context.pop(), child: Text(t.save)),
            ),
          ),
        ],
      ),
    );
  }
}
