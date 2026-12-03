import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/providers.dart';
import '../../core/secure_screen.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models/attempt.dart';
import '../../domain/exam_session.dart';
import '../../domain/exam_timer.dart';
import '../../domain/palette.dart';
import '../../l10n/app_localizations.dart';
import '../reports/report_dialog.dart';

/// Loads the attempt from the server (also used to resume after restart).
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({super.key, required this.attemptId, this.enableWakelock = true});
  final String attemptId;
  final bool enableWakelock;
  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> with WidgetsBindingObserver {
  ExamSession? _session;
  Object? _loadError;
  late final SecureScreen _secure;
  String _lang = 'hi';
  bool _wentBackground = false;

  @override
  void initState() {
    super.initState();
    _secure = ref.read(secureScreenProvider);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final p = await ref.read(examApiProvider).getAttempt(widget.attemptId);
      final s = ExamSession(api: ref.read(examApiProvider), store: ref.read(pendingStoreProvider), appVersion: ref.read(appVersionProvider));
      s.addListener(_onSession);
      if (!mounted) return;
      _lang = p.languages.contains(Localizations.localeOf(context).languageCode) ? Localizations.localeOf(context).languageCode : p.languages.first;
      setState(() => _session = s);
      await s.start(p);
      if (p.mode == AttemptMode.mock && p.isActive) {
        await _secure.enable();
        if (widget.enableWakelock) unawaited(WakelockPlus.enable().catchError((Object _) {}));
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _onSession() {
    final s = _session!;
    if (s.phase == SessionPhase.finished && mounted) {
      ref.invalidate(activeAttemptsProvider);
      ref.invalidate(historyProvider);
      context.pushReplacement('/result/${s.payload.attemptId}');
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = _session;
    if (s == null || s.phase != SessionPhase.active || s.isPractice) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (!_wentBackground) {
        _wentBackground = true;
        unawaited(s.reportIntegrityEvent('APP_PAUSED'));
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_wentBackground) {
        _wentBackground = false;
        unawaited(s.reportIntegrityEvent('APP_RESUMED'));
        _showIntegrityWarning(s);
      }
      unawaited(s.resync());
      unawaited(_checkMultiWindow(s));
    }
  }

  @override
  void didChangeMetrics() {
    final s = _session;
    if (s != null && s.phase == SessionPhase.active && !s.isPractice) unawaited(_checkMultiWindow(s));
  }

  Future<void> _checkMultiWindow(ExamSession s) async {
    if (await _secure.isInMultiWindow() && mounted) {
      unawaited(s.reportIntegrityEvent('MULTI_WINDOW'));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).multiWindowWarning)));
    }
  }

  void _showIntegrityWarning(ExamSession s) {
    if (!mounted) return;
    final t = AppLocalizations.of(context);
    final limit = s.payload.autoSubmitAfter;
    final count = s.focusLossCount + 1; // server count arrives asynchronously
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(duration: const Duration(seconds: 6), content: Text(limit == null ? t.integrityWarning(count) : t.integrityWarningLimit(count, limit))),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session?.removeListener(_onSession);
    _session?.dispose();
    unawaited(_secure.disable());
    if (widget.enableWakelock) unawaited(WakelockPlus.disable().catchError((Object _) {}));
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    final t = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(t.leaveExamTitle),
            content: Text(t.leaveExamBody),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t.stay)),
              TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t.leave)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _confirmSubmit(ExamSession s) async {
    final t = AppLocalizations.of(context);
    final c = s.counts;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.submitConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.submitSummary(c.answered, c.unanswered, c.marked)),
            if (s.hasUnsaved) ...[const SizedBox(height: 8), Text(t.unsavedWarning(s.pendingCount), style: TextStyle(color: Theme.of(ctx).colorScheme.error))],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t.submit)),
        ],
      ),
    );
    if (ok == true) await s.submit();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final s = _session;
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(),
        body: ErrorView(error: _loadError!, onRetry: _load),
      );
    }
    if (s == null || s.questions.isEmpty) return const Scaffold(body: LoadingView());
    if (s.phase == SessionPhase.finished) return const Scaffold(body: LoadingView());

    final q = s.current;
    final r = s.responses[q.id]!;
    final fb = s.feedback[q.id];
    final section = s.payload.sections.where((x) => x.id == q.sectionId).firstOrNull;
    final remaining = s.timer.remaining;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.payload.streamName, style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis),
          actions: [
            if (s.payload.languages.length > 1)
              IconButton(
                tooltip: _lang == 'hi' ? 'English' : 'हिन्दी',
                onPressed: () => setState(() => _lang = _lang == 'hi' ? 'en' : 'hi'),
                icon: Text(_lang == 'hi' ? 'EN' : 'हि', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            Builder(
              builder: (c) => IconButton(tooltip: t.palette, icon: const Icon(Icons.grid_view), onPressed: () => Scaffold.of(c).openEndDrawer()),
            ),
            IconButton(tooltip: t.submit, icon: const Icon(Icons.task_alt), onPressed: s.phase == SessionPhase.active ? () => _confirmSubmit(s) : null),
          ],
        ),
        endDrawer: Drawer(
          child: SafeArea(
            child: PaletteView(
              session: s,
              onSelect: (i) {
                Navigator.pop(context);
                s.goTo(i);
              },
            ),
          ),
        ),
        body: Column(
          children: [
            SaveStatusBar(session: s, remaining: remaining),
            if (s.phase == SessionPhase.submitting) LinearProgressIndicator(semanticsLabel: t.submitting),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (s.payload.containsSynthetic) const Padding(padding: EdgeInsets.only(bottom: 8), child: SyntheticBanner()),
                  if (s.payload.repeatsUsed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(t.repeatsNotice, style: Theme.of(context).textTheme.bodySmall),
                    ),
                  if (s.payload.notice?['code'] == 'PRACTICE_POOL_SMALL')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(t.practicePoolSmall((s.payload.notice!['served'] as num).toInt(), (s.payload.notice!['requested'] as num).toInt())),
                    ),
                  Row(
                    children: [
                      Expanded(child: Text(t.questionOf(s.index + 1, s.questions.length), style: Theme.of(context).textTheme.labelLarge)),
                      if (section != null)
                        Flexible(
                          child: Text(section.name.resolve(_lang), style: Theme.of(context).textTheme.labelMedium, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                  ),
                  if (q.contentType == 'AI_PRACTICE')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Chip(avatar: const Icon(Icons.auto_awesome, size: 16), label: Text(t.aiPracticeLabel), visualDensity: VisualDensity.compact),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(q.text.resolve(_lang), style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 16),
                  RadioGroup<String>(
                    groupValue: r.optionId,
                    onChanged: (v) {
                      if (v != null && fb == null) s.select(v);
                    },
                    child: Column(
                      children: [
                        for (var i = 0; i < q.options.length; i++)
                          OptionTile(
                            label: String.fromCharCode(65 + i),
                            text: q.options[i].text.resolve(_lang),
                            value: q.options[i].id,
                            selected: r.optionId == q.options[i].id,
                            correct: fb == null ? null : (q.options[i].id == fb.correctOptionId ? true : (r.optionId == q.options[i].id ? false : null)),
                            enabled: s.phase == SessionPhase.active && fb == null,
                          ),
                      ],
                    ),
                  ),
                  if (fb != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      fb.isCorrect ? t.youAreCorrect : t.youAreWrong,
                      style: TextStyle(fontWeight: FontWeight.bold, color: fb.isCorrect ? PaletteColors.answered : PaletteColors.notAnswered),
                    ),
                    if (!fb.explanation.isEmpty) ...[Text(t.explanation, style: Theme.of(context).textTheme.titleSmall), Text(fb.explanation.resolve(_lang))],
                  ],
                  if (s.isPractice && s.payload.practiceExplanations && fb == null && r.optionId != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(onPressed: () => s.checkPracticeAnswer(), child: Text(t.checkAnswer)),
                    ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => showReportDialog(context, questionId: q.id, attemptId: s.payload.attemptId),
                      icon: const Icon(Icons.flag_outlined),
                      label: Text(t.reportQuestion),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              // One scrollable row keeps the question area usable at large text sizes.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    OutlinedButton(onPressed: s.index > 0 ? s.previous : null, child: Text(t.previous)),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: fb == null ? s.toggleMark : null, child: Text(r.marked ? t.unmarkReview : t.markForReview)),
                    const SizedBox(width: 8),
                    TextButton(onPressed: (r.optionId != null && fb == null) ? s.clear : null, child: Text(t.clearResponse)),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: s.index < s.questions.length - 1 ? s.next : () => _confirmSubmit(s),
                      child: Text(s.index < s.questions.length - 1 ? t.saveNext : t.submit),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OptionTile extends StatelessWidget {
  const OptionTile({super.key, required this.label, required this.text, required this.value, required this.selected, required this.enabled, this.correct});
  final String label, text, value;
  final bool selected, enabled;
  final bool? correct;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = correct == true
        ? PaletteColors.answered
        : correct == false
        ? PaletteColors.notAnswered
        : selected
        ? scheme.primary
        : scheme.outlineVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: border, width: selected || correct != null ? 2 : 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: RadioListTile<String>(
          value: value,
          enabled: enabled,
          title: Text('$label. $text'),
          secondary: correct == true
              ? const Icon(Icons.check_circle, color: PaletteColors.answered, semanticLabel: 'correct')
              : correct == false
              ? const Icon(Icons.cancel, color: PaletteColors.notAnswered, semanticLabel: 'incorrect')
              : null,
        ),
      ),
    );
  }
}

class SaveStatusBar extends StatelessWidget {
  const SaveStatusBar({super.key, required this.session, this.remaining});
  final ExamSession session;
  final Duration? remaining;
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final (icon, text, color) = switch (session.overallStatus) {
      SaveStatus.saved => (Icons.cloud_done_outlined, t.saved, PaletteColors.answered),
      SaveStatus.saving => (Icons.cloud_upload_outlined, t.saving, Theme.of(context).colorScheme.onSurfaceVariant),
      SaveStatus.pending => (Icons.cloud_off_outlined, t.offlinePending(session.pendingCount), PaletteColors.notAnswered),
      SaveStatus.failed => (Icons.error_outline, t.saveFailed, PaletteColors.notAnswered),
    };
    final r = remaining;
    final timeText = r == null ? t.untimed : t.timeLeft(ExamTimer.format(r));
    final low = r != null && r.inMinutes < 5;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            timeText,
            key: const Key('timer'),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: low ? Theme.of(context).colorScheme.error : null,
            ),
          ),
          Semantics(
            liveRegion: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Flexible(child: Text(text, key: const Key('save-status'))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PaletteView extends StatelessWidget {
  const PaletteView({super.key, required this.session, required this.onSelect});
  final ExamSession session;
  final ValueChanged<int> onSelect;

  static (Color, IconData?, String) styleOf(PaletteState s, AppLocalizations t) => switch (s) {
    PaletteState.notVisited => (PaletteColors.notVisited, null, t.stateNotVisited),
    PaletteState.visitedNotAnswered => (PaletteColors.notAnswered, Icons.remove, t.stateNotAnswered),
    PaletteState.answered => (PaletteColors.answered, Icons.check, t.stateAnswered),
    PaletteState.markedForReview => (PaletteColors.marked, Icons.bookmark_outline, t.stateMarked),
    PaletteState.answeredAndMarked => (PaletteColors.marked, Icons.bookmark_added, t.stateAnsweredMarked),
  };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final c = session.counts;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.palette, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(t.submitSummary(c.answered, c.unanswered, c.marked)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < session.questions.length; i++)
              Builder(
                builder: (context) {
                  final st = session.stateOf(session.questions[i].id);
                  final (color, icon, label) = styleOf(st, t);
                  return Semantics(
                    button: true,
                    selected: i == session.index,
                    label: '${i + 1}: $label',
                    child: InkWell(
                      key: Key('palette-$i'),
                      onTap: () => onSelect(i),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: st == PaletteState.notVisited ? null : color,
                          border: Border.all(color: i == session.index ? Theme.of(context).colorScheme.primary : color, width: i == session.index ? 3 : 1.5),
                          borderRadius: BorderRadius.circular(st == PaletteState.markedForReview || st == PaletteState.answeredAndMarked ? 24 : 8),
                        ),
                        alignment: Alignment.center,
                        child: ExcludeSemantics(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${i + 1}',
                                style: TextStyle(color: st == PaletteState.notVisited ? null : Colors.white, fontWeight: FontWeight.w600),
                              ),
                              if (icon != null) Icon(icon, size: 12, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const Divider(height: 32),
        for (final st in PaletteState.values)
          Builder(
            builder: (context) {
              final (color, icon, label) = styleOf(st, t);
              return ListTile(
                dense: true,
                leading: Icon(icon ?? Icons.crop_square, color: color),
                title: Text(label),
              );
            },
          ),
      ],
    );
  }
}
