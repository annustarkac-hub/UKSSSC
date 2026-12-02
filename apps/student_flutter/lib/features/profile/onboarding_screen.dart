import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../l10n/app_localizations.dart';

/// Minimal profile + explicit privacy consent. No sensitive attributes
/// (caste/category, phone, location) are collected.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  final _district = TextEditingController();
  String _lang = 'hi';
  bool _consent = false;
  bool _busy = false;
  Object? _error;
  bool _filled = false;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final profile = ref.watch(profileProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.profileTitle)),
      body: AsyncBody(
        value: profile,
        onRetry: () => ref.invalidate(profileProvider),
        data: (p) {
          if (!_filled) {
            _filled = true;
            _name.text = p.displayName == 'Student' ? '' : p.displayName;
            _district.text = p.district ?? '';
            _lang = p.preferredLanguage;
          }
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: InputDecoration(labelText: t.displayName),
              ),
              TextField(
                controller: _district,
                maxLength: 80,
                decoration: InputDecoration(labelText: t.district),
              ),
              const SizedBox(height: 8),
              Text(t.language),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'hi', label: Text('हिन्दी')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {_lang},
                onSelectionChanged: (s) => setState(() => _lang = s.first),
              ),
              const SizedBox(height: 16),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                title: Text(t.consentText),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              TextButton(
                onPressed: () => showDialog<void>(context: context, builder: (_) => const PrivacyNoticeDialog()),
                child: Text(t.privacyNotice),
              ),
              if (_error != null) Text(failureText(context, _error!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: (!_consent || _name.text.trim().isEmpty || _busy)
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await ref.read(contentApiProvider).updateProfile(displayName: _name.text, district: _district.text, preferredLanguage: _lang);
                          await recordConsent();
                          ref.invalidate(consentProvider);
                          ref.invalidate(profileProvider);
                          if (context.mounted) context.go('/streams?onboarding=1');
                        } catch (e) {
                          setState(() => _error = e);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: Text(t.save),
              ),
            ],
          );
        },
      ),
    );
  }
}

class PrivacyNoticeDialog extends StatelessWidget {
  const PrivacyNoticeDialog({super.key});
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(t.privacyNotice),
      content: const SingleChildScrollView(
        child: Text(
          'What we store: your sign-in email (by the authentication provider), display name, optional district, '
          'preferred language, selected exams, test attempts and answers, bookmarks, question reports, and test-integrity '
          'signals (e.g. app moved to background during a mock test).\n\n'
          'What we do not collect: caste/category, phone contacts, precise location or device identifiers.\n\n'
          'Integrity signals are advisory and never treated as proof of misconduct.\n\n'
          'You can export your data or delete your account at any time from Profile. Deleting the account removes '
          'your profile, attempts, bookmarks, reports and integrity events.\n\n'
          'Operator contact and grievance details are published by the operator of this app. '
          'This notice must be reviewed by qualified counsel before public launch.',
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
    );
  }
}
