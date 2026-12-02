import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'errors.dart';

String failureText(BuildContext context, Object error) {
  final t = AppLocalizations.of(context);
  if (error is ApiFailure) {
    switch (error.code) {
      case 'NETWORK':
        return t.networkError;
      case 'INSUFFICIENT_VERIFIED_POOL':
        return t.insufficientPool;
      case 'ACTIVE_ATTEMPT_EXISTS':
        return t.activeAttemptExists;
      case 'STREAM_NOT_AVAILABLE':
      case 'PATTERN_NOT_VERIFIED':
        return t.patternAwaiting;
    }
    return '${t.errorGeneric} (${error.code})';
  }
  return t.errorGeneric;
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 40, color: Theme.of(context).colorScheme.error, semanticLabel: 'error'),
          const SizedBox(height: 12),
          Text(failureText(context, error), textAlign: TextAlign.center),
          if (onRetry != null) ...[const SizedBox(height: 12), FilledButton.tonal(onPressed: onRetry, child: Text(AppLocalizations.of(context).retry))],
        ],
      ),
    ),
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(label: AppLocalizations.of(context).loading, child: const CircularProgressIndicator()),
  );
}

/// Standard loading / error+retry / data rendering for a Riverpod AsyncValue.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.data, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T) data;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => value.when(
    data: data,
    loading: () => const LoadingView(),
    error: (e, _) => ErrorView(error: e, onRetry: onRetry),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.message, this.icon = Icons.inbox_outlined, this.action});
  final String message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    ),
  );
}

class SyntheticBanner extends StatelessWidget {
  const SyntheticBanner({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Container(
      width: double.infinity,
      color: const Color(0xFFFCE4F6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        AppLocalizations.of(context).syntheticBanner,
        style: const TextStyle(color: Color(0xFF6B0F5B), fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class DisclaimerText extends StatelessWidget {
  const DisclaimerText({super.key});
  @override
  Widget build(BuildContext context) => Text(AppLocalizations.of(context).estimateDisclaimer, style: Theme.of(context).textTheme.bodySmall);
}
