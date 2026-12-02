import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uksssc_prep/core/l10n.dart';
import 'package:uksssc_prep/core/providers.dart';
import 'package:uksssc_prep/core/secure_screen.dart';
import 'package:uksssc_prep/core/theme.dart';
import 'package:uksssc_prep/data/local/pending_store.dart';
import 'package:uksssc_prep/data/models/result.dart';
import 'package:uksssc_prep/features/analytics/performance_screen.dart';
import 'package:uksssc_prep/features/auth/sign_in_screen.dart';
import 'package:uksssc_prep/features/exam/exam_screen.dart';
import 'package:uksssc_prep/features/results/result_screen.dart';
import 'package:uksssc_prep/features/streams/stream_selection_screen.dart';
import 'package:uksssc_prep/l10n/app_localizations.dart';

import 'fakes.dart';

class RecordingSecureScreen extends NoopSecureScreen {
  RecordingSecureScreen();
  final List<String> calls = [];
  @override
  Future<void> enable() async => calls.add('enable');
  @override
  Future<void> disable() async => calls.add('disable');
}

/// Scroll an item to the middle of its list (clear of the fixed bottom bar), then tap.
Future<void> tapInList(WidgetTester tester, Finder f) async {
  await Scrollable.ensureVisible(tester.element(f), alignment: 0.4);
  await tester.pump();
  await tester.tap(f);
}

Widget harness({
  required Widget home,
  FakeAuth? auth,
  FakeExamApi? exam,
  FakeContentApi? content,
  SecureScreen? secure,
  Locale locale = const Locale('hi'),
  double textScale = 1,
}) {
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => home),
      GoRoute(
        path: '/result/:id',
        builder: (_, s) => Scaffold(body: Text('RESULT ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('HOME')),
      ),
    ],
  );
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      examApiProvider.overrideWithValue(exam ?? FakeExamApi()),
      contentApiProvider.overrideWithValue(content ?? FakeContentApi()),
      authServiceProvider.overrideWithValue(auth ?? FakeAuth('u1')),
      pendingStoreProvider.overrideWithValue(MemoryPendingStore()),
      secureScreenProvider.overrideWithValue(secure ?? const NoopSecureScreen()),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: const Size(360, 720), textScaler: TextScaler.linear(textScale)),
      child: MaterialApp.router(
        theme: buildTheme(Brightness.light),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        routerConfig: router,
      ),
    ),
  );
}

void main() {
  testWidgets('CBT: Hindi question, autosave indicator, palette states, submit summary', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeExamApi();
    final secure = RecordingSecureScreen();
    await tester.pumpWidget(
      harness(
        home: const ExamScreen(attemptId: 'att-1', enableWakelock: false),
        exam: api,
        secure: secure,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('परीक्षण प्रश्न 1'), findsOneWidget);
    expect(find.text('कृत्रिम परीक्षण सामग्री — वास्तविक परीक्षा सामग्री नहीं'), findsOneWidget);
    expect(find.byKey(const Key('timer')), findsOneWidget);
    expect(secure.calls, ['enable']);

    await tapInList(tester, find.textContaining('B. विकल्प b'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.saves.last['o'], 'q0-b');
    expect(find.text('सभी उत्तर सहेजे गए'), findsOneWidget);

    // Language toggle to English
    await tester.tap(find.text('EN'));
    await tester.pump();
    expect(find.text('[SYNTHETIC] Test question 1'), findsOneWidget);

    // Mark for review on Q2 without answering
    await tapInList(tester, find.text('सहेजें और अगला'));
    await tester.pump(const Duration(milliseconds: 50));
    await tapInList(tester, find.text('समीक्षा हेतु चिह्नित करें'));
    await tester.pump(const Duration(milliseconds: 50));

    // Palette with semantics labels for each state
    await tester.tap(find.byTooltip('प्रश्न पैलेट'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('1: उत्तर दिया'), findsOneWidget);
    expect(find.bySemanticsLabel('2: समीक्षा हेतु चिह्नित'), findsOneWidget);
    expect(find.bySemanticsLabel('3: नहीं देखा'), findsOneWidget);
    await tester.tap(find.byKey(const Key('palette-2')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // Submit confirmation shows server-relevant counts, then navigates to result
    await tester.tap(find.byTooltip('जमा करें'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('उत्तर दिए 1 · अनुत्तरित 2 · चिह्नित 1'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'जमा करें')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.submitKeys, hasLength(1));
    expect(find.text('RESULT att-1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1)); // route transition completes, exam screen disposed
    expect(secure.calls.last, 'disable');
    semantics.dispose();
  });

  testWidgets('back navigation during an active exam asks for confirmation', (tester) async {
    await tester.pumpWidget(
      harness(
        home: const ExamScreen(attemptId: 'att-1', enableWakelock: false),
        locale: const Locale('en'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final dynamic state = tester.state(find.byType(Navigator).last);
    await (state as NavigatorState).maybePop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Leave the test?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.textContaining('Test question 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no layout overflow with Hindi at 2x text scale on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness(home: const ExamScreen(attemptId: 'att-1', enableWakelock: false), textScale: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.textContaining('क्षत्रिय'), 100, scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('practice instant feedback shows correct answer and explanation', (tester) async {
    final api = FakeExamApi(attempt: attemptJson(mode: 'PRACTICE'));
    await tester.pumpWidget(
      harness(
        home: const ExamScreen(attemptId: 'att-1', enableWakelock: false),
        exam: api,
        locale: const Locale('en'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Untimed'), findsOneWidget);
    expect(find.text('Check answer'), findsNothing);
    await tapInList(tester, find.textContaining('B. Option b'));
    await tester.pump(const Duration(milliseconds: 50));
    await tapInList(tester, find.text('Check answer'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Incorrect'), findsOneWidget);
    expect(find.text('Synthetic explanation'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('stream selection shows notification reference and pattern status', (tester) async {
    await tester.pumpWidget(harness(home: const StreamSelectionScreen(), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Pattern verified from notification'), findsOneWidget);
    expect(find.text('Pattern awaiting verification'), findsOneWidget);
    expect(find.text('Notification: not specified'), findsOneWidget);
    expect(find.text('Notification: ADV-1 (2026-01-01)'), findsOneWidget);
  });

  testWidgets('performance shows honest empty state with no fabricated numbers', (tester) async {
    await tester.pumpWidget(harness(home: const PerformanceScreen(), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No finished mock tests yet'), findsOneWidget);
    expect(find.byType(TrendChart), findsNothing);
  });

  testWidgets('result screen: score, counts and withheld review', (tester) async {
    final r = AttemptResult.fromJson(resultJson(review: false));
    await tester.pumpWidget(
      harness(
        home: Scaffold(body: ResultBody(result: r)),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Score 0.7500 / 3.0000'), findsOneWidget);
    expect(find.textContaining('available after the administrator releases'), findsOneWidget);
    expect(find.textContaining('not an official UKSSSC'), findsOneWidget);
  });

  testWidgets('accessibility: tap targets and labels on the exam screen', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      harness(
        home: const ExamScreen(attemptId: 'att-1', enableWakelock: false),
        locale: const Locale('en'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sign-in: Google is the primary button; email is a fallback; failures are shown', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(harness(home: const SignInScreen(), auth: auth));
    await tester.pumpAndSettle();
    expect(find.text('Google से जारी रखें'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byKey(const Key('google-sign-in')));
    await tester.pumpAndSettle();
    expect(auth.googleCalls, 1);
    auth.googleFails = true;
    await tester.tap(find.byKey(const Key('google-sign-in')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google साइन-इन शुरू नहीं हो सका'), findsOneWidget);
    await tester.tap(find.text('इसके बजाय ईमेल कोड से'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });
}
