import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import 'note_proofing.dart';

/// Wavy underline colours: red for spelling, blue for grammar, like a word
/// processor. Fixed rather than themed so they read on every paper colour.
const Color proofSpellingColor = Color(0xFFE53935);
const Color proofGrammarColor = Color(0xFF1E88E5);

Color proofColor(ProofKind kind) =>
    kind == ProofKind.spelling ? proofSpellingColor : proofGrammarColor;

/// The sentence the editor shows for an issue's rule.
String proofRuleLabel(L t, ProofRule rule) => switch (rule) {
  ProofRule.spelling => t.notesProofRuleSpelling,
  ProofRule.repeatedWord => t.notesProofRuleRepeatedWord,
  ProofRule.capitalization => t.notesProofRuleCapitalization,
  ProofRule.lowercaseI => t.notesProofRuleLowercaseI,
  ProofRule.article => t.notesProofRuleArticle,
  ProofRule.doubleSpace => t.notesProofRuleDoubleSpace,
  ProofRule.spaceBeforePunctuation => t.notesProofRuleSpaceBefore,
  ProofRule.missingSpace => t.notesProofRuleMissingSpace,
  ProofRule.wordChoice => t.notesProofRuleWordChoice,
  ProofRule.agreement => t.notesProofRuleAgreement,
};

/// How a suggestion reads on a button: spaces made visible, deletion named.
String proofSuggestionLabel(L t, String suggestion) {
  if (suggestion.isEmpty) return t.notesProofDelete;
  if (suggestion.trim().isEmpty) return '␣';
  return suggestion.replaceAll('  ', ' ␣');
}

/// The Spelling & Grammar pane beside the page: every issue in the note
/// with its words in context, a tap on a suggestion to fix it, Ignore, and
/// Add to dictionary for spelling.
class NoteProofPanel extends StatelessWidget {
  const NoteProofPanel({
    super.key,
    required this.issues,
    required this.checking,
    required this.enabled,
    required this.text,
    required this.onSelect,
    required this.onApply,
    required this.onNeedSuggestions,
    required this.onIgnore,
    required this.onAddWord,
    required this.onEnable,
    required this.onClose,
    this.missingDictionary,
  });

  final ValueNotifier<List<ProofIssue>> issues;
  final ValueNotifier<bool> checking;

  /// Whether checking is on at all.
  final bool enabled;

  /// The note's current plain text, for each issue's surrounding words.
  final String Function() text;

  /// The language whose dictionary is missing, when only the built-in list
  /// of common misspellings is checking spelling.
  final String? missingDictionary;

  final ValueChanged<ProofIssue> onSelect;
  final void Function(ProofIssue issue, String suggestion) onApply;

  /// Called for an issue on screen whose suggestions were not looked up.
  final ValueChanged<ProofIssue> onNeedSuggestions;
  final ValueChanged<ProofIssue> onIgnore;
  final ValueChanged<ProofIssue> onAddWord;
  final VoidCallback onEnable;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Material(
      color: luma.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(luma, t),
          Divider(height: 1, thickness: 1, color: luma.border),
          Expanded(
            child: !enabled
                ? _off(luma, t)
                : ValueListenableBuilder<List<ProofIssue>>(
                    valueListenable: issues,
                    builder: (context, list, _) {
                      final body = text();
                      final head = [
                        if (missingDictionary != null)
                          _Notice(
                            text: t.notesProofNoDictionary(missingDictionary!),
                          ),
                        _summary(luma, t, list),
                        const SizedBox(height: 10),
                        if (list.isEmpty) _empty(luma, t),
                      ];
                      // Built lazily: a long paste can raise thousands of
                      // issues, and only the cards on screen are made.
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                        itemCount: head.length + list.length,
                        itemBuilder: (context, index) {
                          if (index < head.length) return head[index];
                          final issue = list[index - head.length];
                          if (issue.suggestionsPending) {
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => onNeedSuggestions(issue),
                            );
                          }
                          return _IssueCard(
                            key: ValueKey(
                              '${issue.start}:${issue.rule.name}:${issue.text}',
                            ),
                            issue: issue,
                            context: _contextOf(body, issue),
                            onSelect: () => onSelect(issue),
                            onApply: (s) => onApply(issue, s),
                            onIgnore: () => onIgnore(issue),
                            onAddWord: issue.kind == ProofKind.spelling
                                ? () => onAddWord(issue)
                                : null,
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _header(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
    child: Row(
      children: [
        Icon(Icons.spellcheck_rounded, size: 18, color: luma.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t.notesProofSpellingGrammar,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: checking,
          builder: (context, busy, _) => busy && enabled
              ? Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: luma.textMuted,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        IconButton(
          tooltip: t.commonClose,
          iconSize: 18,
          color: luma.textSecondary,
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );

  Widget _summary(LumaPalette luma, L t, List<ProofIssue> list) {
    final spelling = list.where((i) => i.kind == ProofKind.spelling).length;
    final grammar = list.length - spelling;
    Widget pill(String label, int count, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label  $count',
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        pill(t.notesProofSpelling, spelling, proofSpellingColor),
        pill(t.notesProofGrammar, grammar, proofGrammarColor),
      ],
    );
  }

  Widget _empty(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
    child: Column(
      children: [
        Icon(Icons.task_alt_rounded, size: 36, color: luma.success),
        const SizedBox(height: 10),
        Text(
          t.notesProofNoIssues,
          textAlign: TextAlign.center,
          style: TextStyle(color: luma.textSecondary, fontSize: 13),
        ),
      ],
    ),
  );

  Widget _off(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      children: [
        const SizedBox(height: 20),
        Icon(Icons.spellcheck_rounded, size: 34, color: luma.textMuted),
        const SizedBox(height: 10),
        Text(
          t.notesProofOff,
          textAlign: TextAlign.center,
          style: TextStyle(color: luma.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onEnable, child: Text(t.notesProofTurnOn)),
      ],
    ),
  );

  /// The issue's line, cut to a few words either side of it.
  static ({String before, String after}) _contextOf(
    String text,
    ProofIssue issue,
  ) {
    if (issue.end > text.length) return (before: '', after: '');
    var from = text.lastIndexOf('\n', issue.start > 0 ? issue.start - 1 : 0);
    from = from < 0 ? 0 : from + 1;
    if (from > issue.start) from = issue.start;
    var to = text.indexOf('\n', issue.end);
    if (to < 0) to = text.length;
    var before = text.substring(from, issue.start).replaceAll('￼', '');
    var after = text.substring(issue.end, to).replaceAll('￼', '');
    if (before.length > 34) {
      final cut = before.indexOf(' ', before.length - 34);
      before = '…${before.substring(cut < 0 ? before.length - 34 : cut)}';
    }
    if (after.length > 34) {
      final cut = after.lastIndexOf(' ', 34);
      after = '${after.substring(0, cut <= 0 ? 34 : cut)}…';
    }
    return (before: before, after: after);
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: luma.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: luma.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: luma.textSecondary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({
    super.key,
    required this.issue,
    required this.context,
    required this.onSelect,
    required this.onApply,
    required this.onIgnore,
    this.onAddWord,
  });

  final ProofIssue issue;
  final ({String before, String after}) context;
  final VoidCallback onSelect;
  final ValueChanged<String> onApply;
  final VoidCallback onIgnore;
  final VoidCallback? onAddWord;

  @override
  Widget build(BuildContext buildContext) {
    final luma = buildContext.luma;
    final t = L.of(buildContext);
    final color = proofColor(issue.kind);
    final flagged = issue.text.trim().isEmpty
        ? issue.text.replaceAll(' ', '␣')
        : issue.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: luma.background,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onSelect,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border(left: BorderSide(color: color, width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  proofRuleLabel(t, issue.rule),
                  style: TextStyle(
                    color: luma.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    children: [
                      TextSpan(text: context.before),
                      TextSpan(
                        text: flagged,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.wavy,
                          decorationColor: color,
                        ),
                      ),
                      TextSpan(text: context.after),
                    ],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (issue.suggestionsPending)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: luma.textMuted,
                        ),
                      )
                    else if (issue.suggestions.isEmpty)
                      Text(
                        t.notesProofNoSuggestions,
                        style: TextStyle(color: luma.textMuted, fontSize: 12),
                      ),
                    for (final s in issue.suggestions)
                      _SuggestionChip(
                        label: proofSuggestionLabel(t, s),
                        onTap: () => onApply(s),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _TextAction(label: t.notesProofIgnore, onTap: onIgnore),
                    if (onAddWord != null)
                      _TextAction(
                        label: t.notesProofAddToDictionary,
                        onTap: onAddWord!,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.accentSubtle,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              color: luma.accent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.luma.textSecondary,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 30),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 12),
    ),
    child: Text(label),
  );
}
