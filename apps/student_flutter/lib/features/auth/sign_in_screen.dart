import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../l10n/app_localizations.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = AppLocalizations.of(context);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim())) return;
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).sendEmailCode(_email.text);
      setState(() {
        _codeSent = true;
        _message = t.codeSent;
      });
    } catch (_) {
      // Same message either way: do not reveal whether an address exists.
      setState(() => _message = t.codeSent);
      _codeSent = true;
    } finally {
      if (mounted) setState(() => _busy = false);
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
          TextField(
            controller: _email,
            enabled: !_codeSent && !_busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: t.emailLabel),
          ),
          const SizedBox(height: 16),
          if (!_codeSent) FilledButton(onPressed: _busy ? null : _send, child: Text(t.sendCode)),
          if (_codeSent) ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 10,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: InputDecoration(labelText: t.codeLabel),
            ),
            FilledButton(onPressed: _busy ? null : _verify, child: Text(t.verify)),
          ],
          if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_message!, semanticsLabel: _message),
            ),
        ],
      ),
    );
  }
}
