import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/performance.dart';
import '../../l10n/app_localizations.dart';

class PerformanceScreen extends ConsumerWidget {
  const PerformanceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final perf = ref.watch(performanceProvider(null));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.navPerformance),
          bottom: TabBar(
            tabs: [
              Tab(text: t.mockTests),
              Tab(text: t.practiceSets),
            ],
          ),
        ),
        body: AsyncBody(
          value: perf,
          onRetry: () => ref.invalidate(performanceProvider(null)),
          data: (p) => TabBarView(
            children: [
              ModeView(summary: p.mock, emptyText: t.perfEmpty, showTrend: true),
              ModeView(summary: p.practice, emptyText: t.perfPracticeEmpty, showTrend: false),
            ],
          ),
        ),
      ),
    );
  }
}

class ModeView extends StatelessWidget {
  const ModeView({super.key, required this.summary, required this.emptyText, required this.showTrend});
  final ModeSummary summary;
  final String emptyText;
  final bool showTrend;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final s = summary;
    if (s.isEmpty) return EmptyView(message: emptyText, icon: Icons.insights_outlined);
    String pct(double? v) => v == null ? t.notApplicable : '${(v * 100).toStringAsFixed(1)}%';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _Kpi(t.attempts, '${s.attempts}'),
            _Kpi(t.accuracy, pct(s.accuracy)),
            _Kpi(t.negativeMarks, s.negativeMarks),
            _Kpi(t.avgTime, s.avgSecondsPerAnswered == null ? t.notApplicable : '${s.avgSecondsPerAnswered!.toStringAsFixed(0)} s'),
          ],
        ),
        Text(t.timeCaveat, style: Theme.of(context).textTheme.bodySmall),
        if (showTrend && s.trend.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(t.scoreTrend, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SizedBox(height: 200, child: TrendChart(points: s.trend)),
          // Accessible alternative to the chart.
          for (final p in s.trend)
            Semantics(label: '${DateFormat.yMMMd().format(p.submittedAt.toLocal())}: ${p.score} / ${p.maxScore}', child: const SizedBox.shrink()),
        ],
        if (s.sections.isNotEmpty) ...[
          const Divider(height: 32),
          for (final sec in s.sections)
            ListTile(title: Text(sec.name.resolve(lang)), subtitle: Text('${t.accuracy}: ${pct(sec.accuracy)}'), trailing: Text(sec.score)),
        ],
        if (s.topics.isNotEmpty) ...[
          const Divider(height: 32),
          Text(t.topicAccuracy, style: Theme.of(context).textTheme.titleMedium),
          for (final tp in (List.of(s.topics)..sort((a, b) => (a.accuracy ?? 2).compareTo(b.accuracy ?? 2))))
            ListTile(
              dense: true,
              title: Text(tp.name.resolve(lang)),
              subtitle: tp.lowSample ? Text('${tp.attempted} · ${t.lowSample}') : Text('${tp.correct}/${tp.attempted}'),
              trailing: SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(pct(tp.accuracy)),
                    const SizedBox(width: 8),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: _heat(tp)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  static Color _heat(TopicStat t) {
    if (t.lowSample || t.accuracy == null) return Colors.grey;
    if (t.accuracy! >= 0.75) return const Color(0xFF1B7F3B);
    if (t.accuracy! >= 0.5) return const Color(0xFFB58100);
    return const Color(0xFFB3261E);
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.points});
  final List<TrendPoint> points;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final maxY = points.map((p) => p.maxScore).fold<double>(1, (a, b) => b > a ? b : a);
    return ExcludeSemantics(
      child: LineChart(
        LineChartData(
          minY: points.map((p) => p.score).fold<double>(0, (a, b) => b < a ? b : a),
          maxY: maxY,
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          titlesData: const FlTitlesData(topTitles: AxisTitles(), rightTitles: AxisTitles()),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < points.length; i++) FlSpot(i + 1, points[i].score)],
              color: color,
              barWidth: 3,
              dotData: const FlDotData(show: true),
            ),
          ],
        ),
      ),
    );
  }
}
