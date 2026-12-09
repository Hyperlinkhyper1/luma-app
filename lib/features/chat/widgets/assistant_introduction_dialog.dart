import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../assistant_introduction.dart';
import '../memory/assistant_memory_repository.dart';

class AssistantIntroductionDialog extends StatefulWidget {
  const AssistantIntroductionDialog({
    super.key,
    required this.loadQuestions,
    required this.memory,
  });

  final Future<List<AssistantIntroductionQuestion>> Function() loadQuestions;
  final AssistantMemoryRepository memory;

  @override
  State<AssistantIntroductionDialog> createState() =>
      _AssistantIntroductionDialogState();
}

class _AssistantIntroductionDialogState
    extends State<AssistantIntroductionDialog> {
  late Future<List<AssistantIntroductionQuestion>> _questions = widget
      .loadQuestions();
  final _text = TextEditingController();
  int _index = 0;
  String? _choice;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _advance(
    List<AssistantIntroductionQuestion> questions, {
    String? answer,
  }) async {
    if (_saving || !widget.memory.memoryEnabled) return;
    final title = L.of(context).assistantIntroductionMemoryTitle;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      if (answer != null) {
        final line = answer.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');
        await widget.memory.rememberFacts(
          entryId: 'assistant-introduction',
          section: MemorySection.you,
          title: title,
          facts: ['${questions[_index].text} $line'],
        );
      }
      if (_index == questions.length - 1) {
        await widget.memory.completeIntroduction();
      }
      if (!mounted) return;
      _text.clear();
      setState(() {
        _index++;
        _choice = null;
      });
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.memory,
    builder: (context, _) {
      final t = L.of(context);
      final close = TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: Text(t.commonClose),
      );
      return PopScope(
        canPop: !_saving,
        child: FutureBuilder<List<AssistantIntroductionQuestion>>(
          future: _questions,
          builder: (context, snapshot) {
            final questions = snapshot.data;
            if (!widget.memory.memoryEnabled) {
              return _dialog(Text(t.assistantIntroductionMemoryOff), [close]);
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return _dialog(
                Row(
                  children: [
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t.assistantIntroductionLoading)),
                  ],
                ),
                [close],
              );
            }
            if (questions == null) {
              return _dialog(Text(t.assistantIntroductionLoadFailed), [
                close,
                FilledButton(
                  onPressed: () =>
                      setState(() => _questions = widget.loadQuestions()),
                  child: Text(t.commonTryAgain),
                ),
              ]);
            }
            if (_index == questions.length) {
              return _dialog(Text(t.assistantIntroductionComplete), [
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t.commonDone),
                ),
              ]);
            }
            final question = questions[_index];
            final answer = question.options.isEmpty
                ? _text.text.trim()
                : _choice;
            return _dialog(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t.assistantIntroductionMemoryNotice,
                    style: TextStyle(color: context.luma.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  Text('${_index + 1} / ${questions.length}'),
                  const SizedBox(height: 4),
                  Text(
                    question.text,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (question.options.isEmpty)
                    TextField(
                      key: ValueKey(_index),
                      controller: _text,
                      enabled: !_saving,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 800,
                      decoration: InputDecoration(
                        labelText: t.assistantIntroductionAnswer,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    )
                  else
                    RadioGroup<String>(
                      groupValue: _choice,
                      onChanged: (value) => setState(() => _choice = value),
                      child: Column(
                        children: [
                          for (final option in question.options)
                            RadioListTile<String>(
                              value: option,
                              enabled: !_saving,
                              title: Text(option),
                              contentPadding: EdgeInsets.zero,
                            ),
                        ],
                      ),
                    ),
                  if (_saveFailed)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        t.assistantIntroductionSaveFailed,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              [
                close,
                TextButton(
                  onPressed: _saving ? null : () => _advance(questions),
                  child: Text(t.assistantIntroductionSkip),
                ),
                FilledButton(
                  onPressed: _saving || answer == null || answer.isEmpty
                      ? null
                      : () => _advance(questions, answer: answer),
                  child: Text(t.assistantIntroductionSave),
                ),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _dialog(Widget content, List<Widget> actions) {
    final luma = context.luma;
    return AlertDialog(
      title: Text(L.of(context).assistantIntroductionTitle),
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: luma.border),
      ),
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 460),
      content: SizedBox(width: 400, child: content),
      actions: actions,
    );
  }
}
