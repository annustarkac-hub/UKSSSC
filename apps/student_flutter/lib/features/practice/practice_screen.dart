import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/models/attempt.dart';
import '../../data/models/content.dart';
import '../../l10n/app_localizations.dart';
import '../exam/exam_launcher.dart';

final sectionsProvider = FutureProvider.family<List<StreamSectionRef>, String>((ref, id) => ref.watch(contentApiProvider).sections(id));
final topicsProvider = FutureProvider.family<List<TopicRef>, String>((ref, id) => ref.watch(contentApiProvider).topics(id));

class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, this.initialStreamId});
  final String? initialStreamId;
  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  String? _stream;
  String? _section;
  String? _topic;
  double _count = 10;
  bool _pyq = false;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final streams = ref.watch(myStreamsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.practiceSetup)),
      body: AsyncBody(
        value: streams,
        onRetry: () => ref.invalidate(streamsProvider),
        data: (list) {
          if (list.isEmpty) return EmptyView(message: t.noStreamSelected);
          final stream = _stream ?? (list.any((s) => s.id == widget.initialStreamId) ? widget.initialStreamId! : list.first.id);
          final sections = ref.watch(sectionsProvider(stream)).value ?? const [];
          final topics = (ref.watch(topicsProvider(stream)).value ?? const []).where((x) => _section == null || x.sectionId == _section).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: stream,
                decoration: InputDecoration(labelText: t.selectStreams),
                isExpanded: true,
                items: [
                  for (final s in list)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(s.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _stream = v;
                  _section = null;
                  _topic = null;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: ValueKey('sec-$stream'),
                initialValue: _section,
                isExpanded: true,
                decoration: InputDecoration(labelText: t.section),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t.allSections)),
                  for (final s in sections) DropdownMenuItem<String?>(value: s.id, child: Text(s.name.resolve(lang))),
                ],
                onChanged: (v) => setState(() {
                  _section = v;
                  _topic = null;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: ValueKey('top-$stream-$_section'),
                initialValue: _topic,
                isExpanded: true,
                decoration: InputDecoration(labelText: t.topic),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t.allTopics)),
                  for (final x in topics) DropdownMenuItem<String?>(value: x.id, child: Text(x.name.resolve(lang))),
                ],
                onChanged: (v) => setState(() => _topic = v),
              ),
              const SizedBox(height: 12),
              Text('${t.numberOfQuestions}: ${_count.round()}'),
              Slider(value: _count, min: 5, max: 50, divisions: 9, label: '${_count.round()}', onChanged: (v) => setState(() => _count = v)),
              SwitchListTile(value: _pyq, onChanged: (v) => setState(() => _pyq = v), title: Text(t.pyqOnly)),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => launchAttempt(
                  context,
                  streamId: stream,
                  mode: AttemptMode.practice,
                  options: {'question_count': _count.round(), 'stream_section_id': ?_section, 'topic_id': ?_topic, if (_pyq) 'content_type': 'OFFICIAL_PYQ'},
                ),
                child: Text(t.startPractice),
              ),
              const SizedBox(height: 12),
              const DisclaimerText(),
            ],
          );
        },
      ),
    );
  }
}
