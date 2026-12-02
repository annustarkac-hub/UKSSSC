import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../l10n/app_localizations.dart';
import 'onboarding_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final profile = ref.watch(profileProvider);
    final streams = ref.watch(myStreamsProvider);
    final history = ref.watch(historyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.profileTitle)),
      body: AsyncBody(
        value: profile,
        onRetry: () => ref.invalidate(profileProvider),
        data: (p) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(p.displayName),
              subtitle: Text(p.district ?? ''),
              trailing: const Icon(Icons.edit),
              onTap: () => context.push('/onboarding'),
            ),
            ListTile(
              leading: const Icon(Icons.translate),
              title: Text(t.language),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'hi', label: Text('हि')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {Localizations.localeOf(context).languageCode},
                onSelectionChanged: (s) async {
                  ref.read(localeProvider.notifier).set(Locale(s.first));
                  await ref.read(contentApiProvider).updateProfile(displayName: p.displayName, district: p.district, preferredLanguage: s.first);
                },
              ),
            ),
            const Divider(),
            ListTile(
              title: Text(t.myExams, style: Theme.of(context).textTheme.titleMedium),
              trailing: TextButton(onPressed: () => context.push('/streams'), child: Text(t.editExams)),
            ),
            for (final s in streams.value ?? const []) ListTile(dense: true, title: Text(s.name), subtitle: Text(s.postName)),
            const Divider(),
            ExpansionTile(
              title: Text(t.history),
              children: [
                for (final a in history.value ?? const [])
                  ListTile(
                    dense: true,
                    title: Text(
                      '${a.mode == 'MOCK' ? t.mockMode : t.practiceMode} · ${a.status == 'IN_PROGRESS' ? t.inProgress : '${a.score ?? '—'} / ${a.maxScore ?? '—'}'}',
                    ),
                    subtitle: Text(DateFormat.yMMMd().add_jm().format(a.createdAt.toLocal())),
                    onTap: () => context.push(a.status == 'IN_PROGRESS' ? '/exam/${a.id}' : '/result/${a.id}'),
                  ),
              ],
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(t.privacyNotice),
              onTap: () => showDialog<void>(context: context, builder: (_) => const PrivacyNoticeDialog()),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: Text(t.exportData),
              onTap: () async {
                try {
                  final data = await ref.read(contentApiProvider).exportMyData();
                  final text = const JsonEncoder.withIndent('  ').convert(data);
                  if (!context.mounted) return;
                  await showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(t.exportReady),
                      content: SizedBox(
                        width: double.maxFinite,
                        child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(fontSize: 12))),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
                          child: const Icon(Icons.copy, semanticLabel: 'copy'),
                        ),
                        TextButton(onPressed: () => Navigator.pop(c), child: Text(t.close)),
                      ],
                    ),
                  );
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureText(context, e))));
                }
              },
            ),
            ListTile(leading: const Icon(Icons.logout), title: Text(t.signOut), onTap: () => ref.read(authServiceProvider).signOut()),
            ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: Theme.of(context).colorScheme.error),
              title: Text(t.deleteAccount, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    content: Text(t.deleteConfirm),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t.cancel)),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t.delete)),
                    ],
                  ),
                );
                if (ok != true) return;
                try {
                  await ref.read(contentApiProvider).deleteAccount();
                  await (await ref.read(notesCacheProvider.future)).clearAll();
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureText(context, e))));
                }
              },
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(t.unofficialNotice, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}
