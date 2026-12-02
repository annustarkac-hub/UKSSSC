import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/attempt.dart';
import '../../l10n/app_localizations.dart';

/// Shows instructions, then asks the server to generate an attempt. The
/// idempotency key is kept for retries so a flaky network cannot create two.
Future<void> launchAttempt(BuildContext context, {required String streamId, required AttemptMode mode, Map<String, Object?> options = const {}}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _LaunchDialog(streamId: streamId, mode: mode, options: options),
    );

class _LaunchDialog extends ConsumerStatefulWidget {
  const _LaunchDialog({required this.streamId, required this.mode, required this.options});
  final String streamId;
  final AttemptMode mode;
  final Map<String, Object?> options;
  @override
  ConsumerState<_LaunchDialog> createState() => _LaunchDialogState();
}

class _LaunchDialogState extends ConsumerState<_LaunchDialog> {
  final String _key = const Uuid().v4();
  bool _busy = false;
  Object? _error;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await ref.read(examApiProvider).createAttempt(streamId: widget.streamId, mode: widget.mode, idempotencyKey: _key, options: widget.options);
      ref.invalidate(activeAttemptsProvider);
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      unawaited(router.push('/exam/${p.attemptId}'));
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final e = _error;
    return AlertDialog(
      title: Text(widget.mode == AttemptMode.mock ? t.mockInstructionsTitle : t.practiceSetup),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.mode == AttemptMode.mock) ...[
              Text(t.mockInstructions),
              const SizedBox(height: 8),
              Text(t.secureScreenNote, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            const DisclaimerText(),
            if (e != null) ...[
              const SizedBox(height: 12),
              Text(failureText(context, e), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (e is ApiFailure && e.code == 'INSUFFICIENT_VERIFIED_POOL')
                for (final s in (e.details['sections'] as List? ?? const []))
                  if (s is Map && s['section'] != null)
                    Text(t.sectionShortfall('${s['section']}', (s['available_verified'] as num?)?.toInt() ?? 0, (s['required'] as num?)?.toInt() ?? 0)),
              if (e is ApiFailure && e.code == 'ACTIVE_ATTEMPT_EXISTS' && e.details['attempt_id'] != null)
                TextButton(
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push('/exam/${e.details['attempt_id']}');
                  },
                  child: Text(t.continueAttempt),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.mode == AttemptMode.mock ? t.startMock : t.startPractice),
        ),
      ],
    );
  }
}
