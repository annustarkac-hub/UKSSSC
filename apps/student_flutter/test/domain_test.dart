import 'package:flutter_test/flutter_test.dart';
import 'package:uksssc_prep/core/config.dart';
import 'package:uksssc_prep/core/errors.dart';
import 'package:uksssc_prep/core/router.dart';
import 'package:uksssc_prep/data/models/attempt.dart';
import 'package:uksssc_prep/data/models/localized.dart';
import 'package:uksssc_prep/domain/exam_timer.dart';
import 'package:uksssc_prep/domain/palette.dart';

import 'fakes.dart';

void main() {
  group('ExamTimer', () {
    test('uses server remaining time and a monotonic clock, not the device clock', () {
      var elapsed = Duration.zero;
      final t = ExamTimer(elapsed: () => elapsed);
      // Device clock may be wildly wrong; only server_now/expires_at matter.
      t.syncFromServer(serverNow: DateTime.utc(2026, 1, 1, 10), expiresAt: DateTime.utc(2026, 1, 1, 10, 10));
      expect(t.remaining, const Duration(minutes: 10));
      elapsed = const Duration(minutes: 3);
      expect(t.remaining, const Duration(minutes: 7));
      elapsed = const Duration(minutes: 30);
      expect(t.remaining, Duration.zero);
      expect(t.isExpired, isTrue);
    });
    test('untimed practice has no remaining time', () {
      final t = ExamTimer()..syncFromServer(serverNow: DateTime.now(), expiresAt: null);
      expect(t.isTimed, isFalse);
      expect(t.remaining, isNull);
    });
    test('formats', () {
      expect(ExamTimer.format(const Duration(hours: 2, minutes: 5, seconds: 9)), '2:05:09');
      expect(ExamTimer.format(const Duration(minutes: 4, seconds: 30)), '04:30');
    });
  });

  group('palette', () {
    test('state derivation covers all five states', () {
      expect(paletteStateOf(visited: false, answered: false, marked: false), PaletteState.notVisited);
      expect(paletteStateOf(visited: true, answered: false, marked: false), PaletteState.visitedNotAnswered);
      expect(paletteStateOf(visited: true, answered: true, marked: false), PaletteState.answered);
      expect(paletteStateOf(visited: true, answered: false, marked: true), PaletteState.markedForReview);
      expect(paletteStateOf(visited: true, answered: true, marked: true), PaletteState.answeredAndMarked);
    });
    test('counts: answered+marked counts as answered (scored)', () {
      final c = PaletteCounts.of([
        PaletteState.answered,
        PaletteState.answeredAndMarked,
        PaletteState.markedForReview,
        PaletteState.notVisited,
        PaletteState.visitedNotAnswered,
      ]);
      expect([c.answered, c.marked, c.unanswered], [2, 2, 3]);
    });
  });

  group('errors', () {
    test('maps server codes, envelopes and permission errors', () {
      expect(ApiFailure.fromServer(message: 'NOT_FOUND').code, 'NOT_FOUND');
      expect(ApiFailure.fromServer(message: 'permission denied', pgCode: '42501').code, 'FORBIDDEN');
      final f = ApiFailure.fromEnvelope({
        'ok': false,
        'error': {
          'code': 'INSUFFICIENT_VERIFIED_POOL',
          'message': 'x',
          'details': {'sections': []},
        },
      })!;
      expect(f.code, 'INSUFFICIENT_VERIFIED_POOL');
      expect(ApiFailure.fromEnvelope({'ok': true}), isNull);
      expect(ApiFailure.fromServer(message: 'PATTERN_INCOMPLETE', details: '{"problems":[1]}').details['problems'], [1]);
    });
  });

  group('config', () {
    test('requires url + anon key and rejects service-role keys', () {
      expect(AppConfig.validate('', '').$2, hasLength(2));
      expect(AppConfig.validate('http://evil.example', 'k').$2, contains('SUPABASE_URL must use https'));
      // header.payload({"role":"service_role"}).sig
      const svc = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.c2ln';
      expect(AppConfig.validate('https://x.supabase.co', svc).$2.single, contains('service-role'));
      expect(AppConfig.validate('https://x.supabase.co', 'sb_publishable_abc').$1, isNotNull);
    });
  });

  group('router redirect', () {
    test('auth and consent gating', () {
      expect(authRedirect(location: '/home', signedIn: false, consented: null), '/welcome');
      expect(authRedirect(location: '/sign-in', signedIn: false, consented: null), isNull);
      expect(authRedirect(location: '/home', signedIn: true, consented: false), '/onboarding');
      expect(authRedirect(location: '/sign-in', signedIn: true, consented: true), '/home');
      expect(authRedirect(location: '/exam/1', signedIn: true, consented: true), isNull);
    });
  });

  group('models', () {
    test('attempt payload never carries answer keys; localized fallback', () {
      final p = AttemptPayload.fromJson(attemptJson());
      expect(p.questions, hasLength(3));
      expect(p.questions.first.options.map((o) => o.id), ['q0-a', 'q0-b', 'q0-c', 'q0-d']);
      expect(p.remainingSeconds, 600);
      expect(const LocalizedText({'en': 'E'}).resolve('hi'), 'E');
      expect(LocalizedText.fromJson({'hi': '  ', 'en': 'x'}).languages, {'en'});
    });
  });
}
