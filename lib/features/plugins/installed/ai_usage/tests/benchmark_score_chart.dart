import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../leaderboard/vendor_logos.dart';
import 'ai_benchmark.dart';
import 'pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;

/// [entries] with a score on the current task set, best first; ties go to
/// the model name so the order never jumps between refreshes.
List<AiBenchmark> rankByScore(Iterable<AiBenchmark> entries) =>
    [
      for (final b in entries)
        if (b.hasScore) b,
    ]..sort((a, b) {
      final byScore = b.scoreFraction.compareTo(a.scoreFraction);
      return byScore != 0
          ? byScore
          : a.model.toLowerCase().compareTo(b.model.toLowerCase());
    });

/// A scored text test's results as one ranked bar per model: the share of
/// the task set's checks it got right, on a fixed 0–100% scale so a short
/// bar always means a weak result, never just "less than the leader".
class BenchmarkScoreChart extends StatelessWidget {
  const BenchmarkScoreChart({
    super.key,
    required this.entries,
    required this.onPick,
  });

  /// Every entry of the test; those without a current score are counted in
  /// a note under the bars instead of being charted.
  final List<AiBenchmark> entries;
  final ValueChanged<AiBenchmark> onPick;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final ranked = rankByScore(entries);
    final older = entries.length - ranked.length;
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
            LayoutBuilder(
              builder: (context, constraints) {
                // Below this width the name gets its own line above the bar.
                final compact = constraints.maxWidth < 460;
                final nameWidth = compact
                    ? 0.0
                    : (constraints.maxWidth * 0.34).clamp(120.0, 260.0);
                return Column(
                  children: [
                    for (final (i, b) in ranked.indexed)
                      _ScoreRow(
                        rank: i + 1,
                        entry: b,
                        nameWidth: nameWidth,
                        compact: compact,
                        onTap: () => onPick(b),
                      ),
                    _ScaleRow(nameWidth: nameWidth, compact: compact),
                  ],
                );
              },
            ),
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
    required this.nameWidth,
    required this.compact,
    required this.onTap,
  });

  final int rank;
  final AiBenchmark entry;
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
    final percent = (b.scoreFraction * 100).round();
    final checks = t.aiTestScoreChecks(b.scorePassed, b.scoreTotal);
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
    final bar = _Bar(fraction: b.scoreFraction);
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
  const _Bar({required this.fraction});

  final double fraction;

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
                color: luma.accent,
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
