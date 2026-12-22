import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../leaderboard/vendor_logos.dart';
import 'ai_benchmark.dart';
import 'pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;

/// [entries] with a score on the current task set, best first; ties go to
/// the model name so the order never jumps between refreshes.
List<AiBenchmark> rankByScore(Iterable<AiBenchmark> entries) => [
  for (final b in entries)
    if (b.hasScore) b,
]..sort((a, b) => _byScore(a, b, (e) => e.scoreFraction));

/// The entries that only did part one, before part two existed, best first.
List<AiBenchmark> rankByPartOne(Iterable<AiBenchmark> entries) => [
  for (final b in entries)
    if (!b.hasScore && b.hasPartOneScore) b,
]..sort((a, b) => _byScore(a, b, (e) => e.partOnePassed / e.partOneTotal));

int _byScore(AiBenchmark a, AiBenchmark b, double Function(AiBenchmark) score) {
  final byScore = score(b).compareTo(score(a));
  return byScore != 0
      ? byScore
      : a.model.toLowerCase().compareTo(b.model.toLowerCase());
}

/// A scored text test's results as one ranked bar per model: the share of
/// the task set's checks it got right, on a fixed 0–100% scale so a short
/// bar always means a weak result, never just "less than the leader".
class BenchmarkScoreChart extends StatelessWidget {
  const BenchmarkScoreChart({
    super.key,
    required this.entries,
    required this.onPick,
  });

  /// Every entry of the test. Those that only did part one get their own bars
  /// below the ranking; those without any score are counted in a note.
  final List<AiBenchmark> entries;
  final ValueChanged<AiBenchmark> onPick;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final ranked = rankByScore(entries);
    final partOne = rankByPartOne(entries);
    final older = entries.length - ranked.length - partOne.length;
    return LumaCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.aiTestScoreChartTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ranked.isEmpty
                ? t.aiTestScoreChartEmpty
                : t.aiTestScoreChartSubtitle(ranked.first.scoreTotal),
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          if (ranked.isNotEmpty) ...[
            const SizedBox(height: 14),
            _ScoreRows(entries: ranked, onPick: onPick),
          ],
          if (partOne.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              t.aiTestScorePartOneTitle,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t.aiTestScorePartOneSubtitle,
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            _ScoreRows(entries: partOne, partOne: true, onPick: onPick),
          ],
          if (older > 0) ...[
            const SizedBox(height: 10),
            Text(
              t.aiTestScoreOlderSet(older),
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ranked bars over one 0–100% scale. With [partOne] they show the score on
/// part one alone, in a quieter colour.
class _ScoreRows extends StatelessWidget {
  const _ScoreRows({
    required this.entries,
    required this.onPick,
    this.partOne = false,
  });

  final List<AiBenchmark> entries;
  final ValueChanged<AiBenchmark> onPick;
  final bool partOne;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Below this width the name gets its own line above the bar.
      final compact = constraints.maxWidth < 460;
      final nameWidth = compact
          ? 0.0
          : (constraints.maxWidth * 0.34).clamp(120.0, 260.0);
      return Column(
        children: [
          for (final (i, b) in entries.indexed)
            _ScoreRow(
              rank: i + 1,
              entry: b,
              partOne: partOne,
              nameWidth: nameWidth,
              compact: compact,
              onTap: () => onPick(b),
            ),
          _ScaleRow(nameWidth: nameWidth, compact: compact),
        ],
      );
    },
  );
}

const _rowPadding = 6.0;
const _rankWidth = 26.0;
const _logoSize = 20.0;
const _logoGap = 10.0;
const _barGap = 12.0;
const _valueWidth = 56.0;

class _ScoreRow extends StatefulWidget {
  const _ScoreRow({
    required this.rank,
    required this.entry,
    required this.partOne,
    required this.nameWidth,
    required this.compact,
    required this.onTap,
  });

  final int rank;
  final AiBenchmark entry;
  final bool partOne;
  final double nameWidth;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_ScoreRow> createState() => _ScoreRowState();
}

class _ScoreRowState extends State<_ScoreRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final b = widget.entry;
    final (passed, total) = widget.partOne
        ? (b.partOnePassed, b.partOneTotal)
        : (b.scorePassed, b.scoreTotal);
    final percent = (passed / total * 100).round();
    final checks = t.aiTestScoreChecks(passed, total);
    const figures = [FontFeature.tabularFigures()];
    final rank = SizedBox(
      width: _rankWidth,
      child: Text(
        '${widget.rank}',
        style: TextStyle(
          color: luma.textMuted,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          fontFeatures: figures,
        ),
      ),
    );
    final logo = VendorLogo(
      vendor: pagodaVendorKey(b.model, vendor: b.vendor) ?? '',
      vendorName: pagodaVendorName(b.model, vendor: b.vendor),
      size: _logoSize,
    );
    final name = Text(
      b.isAgentRun ? '${b.model} · ${t.aiTestsHarnessAgent}' : b.model,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: luma.textPrimary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    final value = SizedBox(
      width: _valueWidth,
      child: Text(
        t.aiTestScorePercent(percent),
        textAlign: TextAlign.right,
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontFeatures: figures,
        ),
      ),
    );
    final bar = _Bar(
      fraction: passed / total,
      color: widget.partOne ? luma.textMuted : luma.accent,
    );
    return Tooltip(
      message: '${b.model}\n$checks',
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            label:
                '${widget.rank}. ${b.model}, '
                '${t.aiTestScorePercent(percent)}, $checks',
            excludeSemantics: true,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.all(_rowPadding),
              decoration: BoxDecoration(
                color: _hovered ? luma.surfaceHover : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: widget.compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            rank,
                            logo,
                            const SizedBox(width: _logoGap),
                            Expanded(child: name),
                            value,
                          ],
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: _rankWidth),
                          child: bar,
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        rank,
                        logo,
                        const SizedBox(width: _logoGap),
                        SizedBox(width: widget.nameWidth, child: name),
                        const SizedBox(width: _barGap),
                        Expanded(child: bar),
                        value,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thin bar on a faint 0–100% track, rounded only at its data end.
class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return SizedBox(
      height: 12,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: luma.border.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 0%, 50% and 100% under the bars, aligned with their track.
class _ScaleRow extends StatelessWidget {
  const _ScaleRow({required this.nameWidth, required this.compact});

  final double nameWidth;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final style = TextStyle(color: luma.textMuted, fontSize: 11);
    return Padding(
      padding: EdgeInsets.only(
        left: compact
            ? _rowPadding + _rankWidth
            : _rowPadding +
                  _rankWidth +
                  _logoSize +
                  _logoGap +
                  nameWidth +
                  _barGap,
        right: compact ? _rowPadding : _rowPadding + _valueWidth,
        top: 4,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(t.aiTestScorePercent(0), style: style),
          Text(t.aiTestScorePercent(50), style: style),
          Text(t.aiTestScorePercent(100), style: style),
        ],
      ),
    );
  }
}
