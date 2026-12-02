import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../l10n/app_localizations.dart';

/// Google sign-in is the primary way to sign up / log in. Email code remains as
/// a fallback for students without a Google account.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _showEmail = false;
  bool _codeSent = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(authServiceProvider).signInWithGoogle();
    } catch (_) {
      if (mounted) setState(() => _message = t.googleFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final t = AppLocalizations.of(context);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim())) return;
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).sendEmailCode(_email.text);
    } catch (_) {
      // Same message either way: do not reveal whether an address exists.
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _codeSent = true;
          _message = t.codeSent;
        });
      }
    }
  }

  Future<void> _verify() async {
    final t = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).verifyEmailCode(_email.text, _code.text);
    } catch (_) {
      if (mounted) setState(() => _message = t.signInFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.appTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          FilledButton.icon(
            key: const Key('google-sign-in'),
            onPressed: _busy ? null : _google,
            icon: const Icon(Icons.account_circle_outlined),
            label: Text(t.continueWithGoogle),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
          const SizedBox(height: 8),
          Text(t.googleHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          if (!_showEmail)
            TextButton(onPressed: _busy ? null : () => setState(() => _showEmail = true), child: Text(t.useEmailInstead))
          else ...[
            const Divider(),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              enabled: !_codeSent && !_busy,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: t.emailLabel),
            ),
            const SizedBox(height: 16),
            if (!_codeSent) OutlinedButton(onPressed: _busy ? null : _send, child: Text(t.sendCode)),
            if (_codeSent) ...[
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 10,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: InputDecoration(labelText: t.codeLabel),
              ),
              OutlinedButton(onPressed: _busy ? null : _verify, child: Text(t.verify)),
            ],
          ],
          if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
          if (_message != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_message!)),
        ],
      ),
    );
  }
}
