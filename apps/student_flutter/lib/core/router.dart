import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/analytics/performance_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/exam/exam_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/home_shell.dart';
import '../features/notes/note_reader_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/practice/practice_screen.dart';
import '../features/profile/onboarding_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/results/result_screen.dart';
import '../features/streams/stream_selection_screen.dart';
import 'providers.dart';
import 'widgets.dart';

/// Pure redirect rule so it can be unit-tested.
String? authRedirect({required String location, required bool signedIn, required bool? consented}) {
  const public = ['/welcome', '/sign-in'];
  if (!signedIn) return public.contains(location) ? null : '/welcome';
  if (consented == null) return null; // still loading
  if (!consented) return location == '/onboarding' ? null : '/onboarding';
  if (public.contains(location) || location == '/') return '/home';
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(userIdProvider, (_, _) => refresh.value++);
  ref.listen(consentProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final uid = ref.read(userIdProvider);
      if (uid.isLoading && !uid.hasValue) return null;
      final signedIn = uid.value != null;
      final consent = ref.read(consentProvider);
      return authRedirect(location: state.matchedLocation, signedIn: signedIn, consented: consent.hasValue ? consent.value : null);
    },
    errorBuilder: (_, state) => Scaffold(body: ErrorView(error: StateError('${state.uri}'))),
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/streams',
        builder: (_, s) => StreamSelectionScreen(onboarding: s.uri.queryParameters['onboarding'] == '1'),
      ),
      GoRoute(
        path: '/exam/:id',
        builder: (_, s) => ExamScreen(attemptId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/result/:id',
        builder: (_, s) => ResultScreen(attemptId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/notes/:id',
        builder: (_, s) => NoteReaderScreen(noteId: s.pathParameters['id']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/practice',
                builder: (_, s) => PracticeScreen(initialStreamId: s.uri.queryParameters['stream']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/notes', builder: (_, _) => const NotesScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/performance', builder: (_, _) => const PerformanceScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen())],
          ),
        ],
      ),
    ],
  );
});
