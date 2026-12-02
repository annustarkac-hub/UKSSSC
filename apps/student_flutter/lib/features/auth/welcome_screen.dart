import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Icon(Icons.menu_book_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(t.appTitle, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(t.welcomeTitle, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(t.welcomeBody),
            const SizedBox(height: 16),
            Text(t.unofficialNotice, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 32),
            FilledButton(onPressed: () => context.go('/sign-in'), child: Text(t.getStarted)),
          ],
        ),
      ),
    );
  }
}
