import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models/result.dart';
import '../../l10n/app_localizations.dart';
import '../reports/report_dialog.dart';

final resultProvider = FutureProvider.family<AttemptResult, String>((ref, id) => ref.watch(examApiProvider).result(id));

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.attemptId});
  final String attemptId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final r = ref.watch(resultProvider(attemptId));
    return Scaffold(
      appBar: AppBar(
        title: Text(t.resultTitle),
        leading: IconButton(icon: const Icon(Icons.close), tooltip: t.close, onPressed: () => context.go('/home')),
      ),
      body: AsyncBody(
        value: r,
        onRetry: () => ref.invalidate(resultProvider(attemptId)),
        data: (res) => ResultBody(result: res),
      ),
    );
  }
}

class ResultBody extends StatelessWidget {
  const ResultBody({super.key, required this.result});
  final AttemptResult result;
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final r = result;
    Widget stat(String label, String value, Color? c) => Expanded(
      child: Semantics(
        label: '$label $value',
        child: ExcludeSemantics(
          child: Column(
            children: [
              Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: c)),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (r.review.any((x) => x.isSynthetic)) const SyntheticBanner(),
        Text(r.streamName, style: Theme.of(context).textTheme.titleMedium),
        if (r.finalizedReason == 'TIME_EXPIRED') Text(t.timeExpiredSubmitted),
        if (r.finalizedReason == 'INTEGRITY_POLICY') Text(t.policySubmitted),
        const SizedBox(height: 12),
        Text(t.score(r.score, r.maxScore), key: const Key('score'), style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            stat(t.correctCount, '${r.correct}', PaletteColors.answered),
            stat(t.wrongCount, '${r.wrong}', PaletteColors.notAnswered),
            stat(t.unansweredCount, '${r.unanswered}', null),
            stat(t.negativeMarks, r.negativeMarks, null),
          ],
        ),
        const SizedBox(height: 12),
        const DisclaimerText(),
        if (r.sections.isNotEmpty) ...[
          const Divider(height: 32),
          Text(t.sectionBreakdown, style: Theme.of(context).textTheme.titleMedium),
          for (final s in r.sections)
            ListTile(
              title: Text(s.name.resolve(lang)),
              subtitle: Text(
                '${t.correctCount} ${s.correct} · ${t.wrongCount} ${s.wrong} · ${t.unansweredCount} ${s.unanswered} · ${t.negativeMarks} ${s.negativeMarks}',
              ),
              trailing: Text('${s.score} / ${s.maxScore}'),
            ),
        ],
        if (r.topics.isNotEmpty) ...[
          Text(t.topicBreakdown, style: Theme.of(context).textTheme.titleMedium),
          for (final tp in r.topics) ListTile(dense: true, title: Text(tp.name.resolve(lang)), trailing: Text('${tp.correct}/${tp.total}')),
        ],
        const Divider(height: 32),
        Text(t.reviewAnswers, style: Theme.of(context).textTheme.titleMedium),
        if (!r.reviewAvailable) Padding(padding: const EdgeInsets.all(8), child: Text(t.reviewNotReleased)),
        for (final item in r.review) ReviewTile(item: item, attemptId: r.attemptId),
      ],
    );
  }
}

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.item, required this.attemptId});
  final ReviewItem item;
  final String attemptId;
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    String labelOf(String? id) {
      final i = item.options.indexWhere((o) => o.id == id);
      return i < 0 ? t.notAnswered : '${String.fromCharCode(65 + i)}. ${item.options[i].text.resolve(lang)}';
    }

    final icon = item.isCorrect == true
        ? Icons.check_circle
        : item.isCorrect == false
        ? Icons.cancel
        : Icons.remove_circle_outline;
    final color = item.isCorrect == true
        ? PaletteColors.answered
        : item.isCorrect == false
        ? PaletteColors.notAnswered
        : PaletteColors.notVisited;
    return ExpansionTile(
      leading: Icon(icon, color: color),
      title: Text('${item.position}. ${item.text.resolve(lang)}', maxLines: 2, overflow: TextOverflow.ellipsis),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.text.resolve(lang)),
        const SizedBox(height: 8),
        Text('${t.yourAnswer}: ${labelOf(item.selectedOptionId)}'),
        Text(t.correctAnswerIs(labelOf(item.correctOptionId)), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (!item.explanation.isEmpty) ...[
          const SizedBox(height: 8),
          Text(t.explanation, style: Theme.of(context).textTheme.titleSmall),
          Text(item.explanation.resolve(lang)),
        ],
        if (item.sourceTitle != null)
          Text(t.source('${item.sourceTitle}${item.sourceLocator != null ? ' — ${item.sourceLocator}' : ''}'), style: Theme.of(context).textTheme.bodySmall),
        TextButton.icon(
          onPressed: () => showReportDialog(context, questionId: item.questionId, attemptId: attemptId),
          icon: const Icon(Icons.flag_outlined),
          label: Text(t.reportQuestion),
        ),
      ],
    );
  }
}
