import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/content_api.dart';
import '../data/api/exam_api.dart';
import '../data/local/notes_cache.dart';
import '../data/local/pending_store.dart';
import '../data/models/content.dart';
import '../data/models/performance.dart';
import 'auth_service.dart';
import 'secure_screen.dart';

// Dependency roots: overridden in main() with Supabase implementations and in
// tests with fakes.
final authServiceProvider = Provider<AuthService>((ref) => throw UnimplementedError('override in main'));
final examApiProvider = Provider<ExamApi>((ref) => throw UnimplementedError('override in main'));
final contentApiProvider = Provider<ContentApi>((ref) => throw UnimplementedError('override in main'));
final pendingStoreProvider = Provider<PendingStore>((ref) => PrefsPendingStore());
final notesCacheProvider = FutureProvider<NotesCache>((ref) => NotesCache.open());
final secureScreenProvider = Provider<SecureScreen>((ref) => const SecureScreen());
final appVersionProvider = Provider<String>((ref) => '0.1.0');

final userIdProvider = StreamProvider<String?>((ref) async* {
  final auth = ref.watch(authServiceProvider);
  yield auth.userId;
  yield* auth.userIdChanges;
});

final streamsProvider = FutureProvider<List<ExamStream>>((ref) {
  ref.watch(userIdProvider);
  return ref.watch(contentApiProvider).publishedStreams();
});

final selectedStreamIdsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(userIdProvider);
  return ref.watch(contentApiProvider).selectedStreamIds();
});

/// Published streams the student selected (drafts/unpublished drop out).
final myStreamsProvider = FutureProvider<List<ExamStream>>((ref) async {
  final all = await ref.watch(streamsProvider.future);
  final ids = await ref.watch(selectedStreamIdsProvider.future);
  return all.where((s) => ids.contains(s.id)).toList();
});

final profileProvider = FutureProvider<Profile>((ref) {
  ref.watch(userIdProvider);
  return ref.watch(contentApiProvider).profile();
});

final performanceProvider = FutureProvider.family<Performance, String?>((ref, streamId) => ref.watch(contentApiProvider).performance(streamId));
final historyProvider = FutureProvider<List<AttemptSummary>>((ref) => ref.watch(contentApiProvider).attemptHistory());
final activeAttemptsProvider = FutureProvider<List<ActiveAttempt>>((ref) {
  ref.watch(userIdProvider);
  return ref.watch(examApiProvider).activeAttempts();
});

final consentProvider = FutureProvider<bool>((ref) async => (await SharedPreferences.getInstance()).getBool('privacy_consent_v1') ?? false);

Future<void> recordConsent() async => (await SharedPreferences.getInstance()).setBool('privacy_consent_v1', true);

/// UI language: Hindi by default, then the profile preference.
class LocaleController extends Notifier<Locale> {
  @override
  Locale build() {
    final p = ref.watch(profileProvider).value;
    return Locale(p?.preferredLanguage ?? 'hi');
  }

  void set(Locale l) => state = l;
}

final localeProvider = NotifierProvider<LocaleController, Locale>(LocaleController.new);
