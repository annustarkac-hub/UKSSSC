import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../l10n/app_localizations.dart';

Future<void> showReportDialog(BuildContext context, {required String questionId, String? attemptId}) => showDialog<void>(
  context: context,
  builder: (_) => ReportDialog(questionId: questionId, attemptId: attemptId),
);

/// Reports go to a review queue; they never change live content directly.
class ReportDialog extends ConsumerStatefulWidget {
  const ReportDialog({super.key, required this.questionId, this.attemptId});
  final String questionId;
  final String? attemptId;
  @override
  ConsumerState<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<ReportDialog> {
  String _category = 'WRONG_ANSWER';
  final _comment = TextEditingController();
  final _url = TextEditingController();
  bool _busy = false;
  Object? _error;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cats = {
      'WRONG_ANSWER': t.reportWrongAnswer,
      'AMBIGUOUS_WORDING': t.reportAmbiguous,
      'SOURCE_MISMATCH': t.reportSourceMismatch,
      'OUTDATED_FACT': t.reportOutdated,
      'TYPO': t.reportTypo,
      'OTHER': t.reportOther,
    };
    final urlOk = _url.text.trim().isEmpty || RegExp(r'^https://\S+$').hasMatch(_url.text.trim());
    return AlertDialog(
      title: Text(t.reportQuestion),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: InputDecoration(labelText: t.reportCategory),
              items: [for (final e in cats.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              maxLength: 2000,
              maxLines: 4,
              decoration: InputDecoration(labelText: t.reportComment),
            ),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: t.reportEvidence, errorText: urlOk ? null : 'https://…'),
            ),
            if (_error != null) Text(failureText(context, _error!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
          onPressed: _busy || !urlOk
              ? null
              : () async {
                  setState(() => _busy = true);
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  try {
                    await ref
                        .read(contentApiProvider)
                        .reportQuestion(
                          questionId: widget.questionId,
                          attemptId: widget.attemptId,
                          category: _category,
                          comment: _comment.text,
                          evidenceUrl: _url.text,
                        );
                    if (context.mounted) Navigator.pop(context);
                    messenger?.showSnackBar(SnackBar(content: Text(t.reportSent)));
                  } catch (e) {
                    setState(() => _error = e);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(t.send),
        ),
      ],
    );
  }
}
