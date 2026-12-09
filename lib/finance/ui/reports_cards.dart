import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../logic/insights.dart';
import '../../settings/settings_scope.dart';
import 'lookups.dart';

/// Card heading shared by every report section.
class ReportCardTitle extends StatelessWidget {
  const ReportCardTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A coloured dot and a label, for chart legends.
class ReportLegend extends StatelessWidget {
  const ReportLegend({
    super.key,
    required this.color,
    required this.label,
    this.dashed = false,
  });
  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dashed)
        for (var i = 0; i < 2; i++)
          Container(
            width: 5,
            height: 3,
            margin: EdgeInsets.only(right: i == 0 ? 4 : 0),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          )
      else
        Container(
          width: 14,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(color: context.luma.textMuted, fontSize: 11),
      ),
    ],
  );
}

/// The name a ledger entry is best known by: its merchant, its note, or its
/// category when it has neither.
String entryName(
  BuildContext context,
  FinanceTransaction t,
  Map<int, String> merchantNames,
  Map<int, Category> categories,
) {
  final merchant = t.merchantId == null ? null : merchantNames[t.merchantId];
  if (merchant != null) return merchant;
  final note = t.note?.trim();
  if (note != null && note.isNotEmpty) return note;
  return categories[t.categoryId]?.name ?? L.of(context).financeUnknownMerchant;
}

// ---- Spending pace ----------------------------------------------------------

/// Running total of spending across the period, drawn over the previous
/// period's, with a dashed projection to the end of the current one.
class SpendingPaceCard extends StatelessWidget {
  const SpendingPaceCard({
    super.key,
    required this.report,
    required this.now,
    required this.label,
  });
  final PeriodReport report;
  final DateTime now;
  final String Function(ReportPeriod) label;

  static List<FlSpot> _running(List<int> buckets, int upto) {
    var sum = 0;
    return [
      const FlSpot(0, 0),
      for (var i = 0; i < upto; i++) FlSpot(i + 1.0, (sum += buckets[i]) / 100),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final period = report.period;
    final isMonth = period.span == ReportSpan.month;
    final count = period.bucketCount;
    final elapsed = period.elapsedBuckets(now);
    final current = _running(report.spendingByBucket, elapsed);
    final previous = _running(
      report.previousSpendingByBucket,
      report.previousSpendingByBucket.length,
    );
    final projected = report.projectedExpenseCents(now);
    final perDay = report.averageDailySpend(now);
    // A year in its last month has no slice left to draw the projection
    // across; the chip above still says where it lands.
    final projection =
        projected == null || current.length < 2 || elapsed >= count
        ? null
        : [current.last, FlSpot(count.toDouble(), projected / 100)];

    final maxY = [
      ...current.map((s) => s.y),
      ...previous.map((s) => s.y),
      ...?projection?.map((s) => s.y),
      1.0,
    ].reduce(math.max);
    final top = maxY * 1.12;
    final previousColor = luma.textMuted.withValues(alpha: 0.7);

    final stats = [
      if (perDay != null && report.expenseCents > 0)
        t.financeReportsPerDay(context.financeMoney.formatCents(perDay)),
      if (projected != null)
        t.financeReportsProjected(context.financeMoney.formatCents(projected)),
      if (report.expenseCount > 0)
        t.financeReportsExpenseCount(report.expenseCount),
    ];

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(
            t.financeReportsSpendingPace,
            subtitle: isMonth
                ? t.financeReportsPaceMonth
                : t.financeReportsPaceYear,
          ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [for (final s in stats) _Chip(s)],
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: count.toDouble(),
                minY: 0,
                maxY: top,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: luma.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 46,
                      interval: top / 4,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.max) return const SizedBox.shrink();
                        return Text(
                          context.financeMoney.compact(value),
                          style: TextStyle(color: luma.textMuted, fontSize: 10),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        if (value != i || i < 1 || i > count) {
                          return const SizedBox.shrink();
                        }
                        // Weekly ticks plus the last day, skipping a weekly
                        // tick that would crowd it.
                        final weekly = i % 7 == 1 && count - i >= 3;
                        if (isMonth && !weekly && i != count) {
                          return const SizedBox.shrink();
                        }
                        final text = isMonth
                            ? '$i'
                            : DateFormat(
                                'MMMMM',
                              ).format(DateTime(period.start.year, i));
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            text,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => luma.surfaceHover,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        s.barIndex == 2
                            ? null
                            : LineTooltipItem(
                                context.financeMoney.formatCents(
                                  (s.y * 100).round(),
                                ),
                                TextStyle(
                                  color: s.barIndex == 0
                                      ? luma.accent
                                      : luma.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: current,
                    color: luma.accent,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          luma.accent.withValues(alpha: 0.25),
                          luma.accent.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                  LineChartBarData(
                    spots: previous,
                    color: previousColor,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: projection ?? const [],
                    show: projection != null,
                    color: luma.accent.withValues(alpha: 0.55),
                    barWidth: 2,
                    dashArray: const [5, 5],
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              ReportLegend(color: luma.accent, label: label(period)),
              ReportLegend(color: previousColor, label: label(period.previous)),
              if (projection != null)
                ReportLegend(
                  color: luma.accent.withValues(alpha: 0.55),
                  label: t.financeReportsProjection,
                  dashed: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: luma.surfaceHover,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: luma.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ---- Month by month ---------------------------------------------------------

/// Income against spending for each month of a year; tapping a month opens
/// its own report.
class MonthByMonthCard extends StatelessWidget {
  const MonthByMonthCard({
    super.key,
    required this.months,
    required this.onOpenMonth,
  });

  /// One report per month that has begun, January first.
  final List<PeriodReport> months;
  final ValueChanged<DateTime> onOpenMonth;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final biggest = months.fold<int>(
      1,
      (m, r) => math.max(m, math.max(r.incomeCents, r.expenseCents)),
    );
    final top = biggest / 100 * 1.12;

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(
            t.financeReportsMonthByMonth,
            subtitle: months.isEmpty ? null : t.financeReportsTapMonth,
          ),
          const SizedBox(height: 14),
          if (months.isEmpty)
            Text(
              t.financeReportsYearNotStarted,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            )
          else ...[
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: top,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: top / 4,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: luma.border, strokeWidth: 1),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 46,
                        interval: top / 4,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.max) return const SizedBox.shrink();
                          return Text(
                            context.financeMoney.compact(value),
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 10,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          if (i < 0 || i >= months.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              DateFormat('MMM').format(months[i].period.start),
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 10,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchCallback: (event, response) {
                      final spot = response?.spot;
                      if (event is FlTapUpEvent && spot != null) {
                        onOpenMonth(
                          months[spot.touchedBarGroupIndex].period.start,
                        );
                      }
                    },
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => luma.surfaceHover,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        if (rodIndex != 0) return null;
                        final r = months[groupIndex];
                        return BarTooltipItem(
                          '${DateFormat('MMMM').format(r.period.start)}\n',
                          TextStyle(
                            color: luma.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            TextSpan(
                              text:
                                  '${t.financeReportsIncome} ${context.financeMoney.formatCents(r.incomeCents)}\n',
                              style: TextStyle(
                                color: luma.success,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '${t.financeReportsSpent} ${context.financeMoney.formatCents(r.expenseCents)}\n',
                              style: TextStyle(
                                color: luma.danger,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '${t.financeReportsNet} ${context.financeMoney.formatSignedCents(r.netCents)}',
                              style: TextStyle(
                                color: luma.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 3,
                        barRods: [
                          _rod(months[i].incomeCents, luma.success),
                          _rod(months[i].expenseCents, luma.danger),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              children: [
                ReportLegend(
                  color: luma.success,
                  label: t.financeReportsIncome,
                ),
                ReportLegend(color: luma.danger, label: t.financeReportsSpent),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                // 12, 6, 4 or 3 to a row, so the months never leave one
                // straggler on a line of its own.
                final perRow = [12, 6, 4, 3].firstWhere(
                  (n) => (constraints.maxWidth - 8 * (n - 1)) / n >= 92,
                  orElse: () => 2,
                );
                final width =
                    (constraints.maxWidth - 8 * (perRow - 1)) / perRow;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in months)
                      SizedBox(
                        width: width,
                        child: _MonthNet(
                          report: r,
                          onTap: () => onOpenMonth(r.period.start),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  static BarChartRodData _rod(int cents, Color color) => BarChartRodData(
    toY: cents / 100,
    color: color,
    width: 9,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
  );
}

class _MonthNet extends StatelessWidget {
  const _MonthNet({required this.report, required this.onTap});
  final PeriodReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final net = report.netCents;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          border: Border.all(color: luma.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('MMM').format(report.period.start),
              style: TextStyle(color: luma.textMuted, fontSize: 11),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                context.financeMoney.formatSignedCents(net),
                style: TextStyle(
                  color: net > 0
                      ? luma.success
                      : net < 0
                      ? luma.danger
                      : luma.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Spending by category ---------------------------------------------------

/// A donut of where the money went, beside a row per category with its
/// change against the period before. A row opens to list its entries.
class CategoryBreakdownCard extends StatefulWidget {
  const CategoryBreakdownCard({
    super.key,
    required this.report,
    required this.categories,
    required this.merchantNames,
  });
  final PeriodReport report;
  final List<Category> categories;
  final Map<int, String> merchantNames;

  @override
  State<CategoryBreakdownCard> createState() => _CategoryBreakdownCardState();
}

class _CategoryBreakdownCardState extends State<CategoryBreakdownCard> {
  static const _none = -1;
  int? _open;

  @override
  void didUpdateWidget(CategoryBreakdownCard old) {
    super.didUpdateWidget(old);
    if (old.report.period != widget.report.period) _open = null;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final report = widget.report;
    final catById = {for (final c in widget.categories) c.id: c};
    final ids = {...report.byCategory.keys, ...report.previousByCategory.keys};
    final rows = ids.toList()
      ..sort((a, b) {
        final byNow = (report.byCategory[b] ?? 0).compareTo(
          report.byCategory[a] ?? 0,
        );
        return byNow != 0
            ? byNow
            : (report.previousByCategory[b] ?? 0).compareTo(
                report.previousByCategory[a] ?? 0,
              );
      });
    final isMonth = report.period.span == ReportSpan.month;
    Color colorOf(int? id) => id == null || catById[id] == null
        ? luma.textMuted
        : Color(catById[id]!.colorValue);

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final id in rows)
          _CategoryRow(
            category: id == null ? null : catById[id],
            color: colorOf(id),
            cents: report.byCategory[id] ?? 0,
            previousCents: report.previousByCategory[id] ?? 0,
            totalCents: report.expenseCents,
            budgetCents: isMonth && id != null
                ? catById[id]?.monthlyBudgetCents
                : null,
            open: _open == (id ?? _none),
            onTap: (report.byCategory[id] ?? 0) <= 0
                ? null
                : () => setState(
                    () => _open = _open == (id ?? _none) ? null : id ?? _none,
                  ),
            entries: [
              for (final e in report.transactions)
                if (e.kind == TxnKind.expense && e.categoryId == id) e,
            ],
            merchantNames: widget.merchantNames,
            categories: catById,
          ),
      ],
    );

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(
            t.financeReportsSpendingByCategory,
            subtitle: isMonth
                ? t.financeReportsComparedMonth
                : t.financeReportsComparedYear,
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            Text(
              t.financeReportsNoSpending,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final donut = report.expenseCents <= 0
                    ? null
                    : _Donut(
                        slices: [
                          for (final id in rows)
                            if ((report.byCategory[id] ?? 0) > 0)
                              (report.byCategory[id]!, colorOf(id)),
                        ],
                        totalCents: report.expenseCents,
                        label: t.financeReportsSpent,
                      );
                if (donut == null) return list;
                if (constraints.maxWidth < 620) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: donut),
                      const SizedBox(height: 18),
                      list,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 28, top: 4),
                      child: donut,
                    ),
                    Expanded(child: list),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.totalCents,
    required this.label,
  });
  final List<(int, Color)> slices;
  final int totalCents;
  final String label;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    const size = 180.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              startDegreeOffset: -90,
              sectionsSpace: 2,
              centerSpaceRadius: size * 0.31,
              pieTouchData: PieTouchData(enabled: false),
              sections: [
                for (final (cents, color) in slices)
                  PieChartSectionData(
                    value: cents.toDouble(),
                    color: color,
                    radius: size * 0.17,
                    showTitle: false,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(color: luma.textMuted, fontSize: 11),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    context.financeMoney.formatCents(totalCents),
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.color,
    required this.cents,
    required this.previousCents,
    required this.totalCents,
    required this.open,
    required this.onTap,
    required this.entries,
    required this.merchantNames,
    required this.categories,
    this.budgetCents,
  });
  final Category? category;
  final Color color;
  final int cents;
  final int previousCents;
  final int totalCents;
  final int? budgetCents;
  final bool open;
  final VoidCallback? onTap;
  final List<FinanceTransaction> entries;
  final Map<int, String> merchantNames;
  final Map<int, Category> categories;

  static const _shown = 8;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final delta = cents - previousCents;
    final share = totalCents <= 0 ? 0.0 : cents / totalCents;
    final budget = budgetCents;
    final overBudget = budget != null && budget > 0 && cents > budget;
    final details = [
      t.financeReportsPercentOfSpending((share * 100).round()),
      if (budget != null && budget > 0)
        overBudget
            ? t.financeReportsOverBudget(
                context.financeMoney.formatCents(cents - budget),
              )
            : t.financeReportsWithinBudget(
                context.financeMoney.formatCents(budget),
              ),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        category != null
                            ? materialIcon(category!.iconCodepoint)
                            : Icons.help_outline_rounded,
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          category?.name ?? t.financeReportsUncategorized,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (previousCents > 0 || cents > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                delta > 0
                                    ? Icons.arrow_upward_rounded
                                    : delta < 0
                                    ? Icons.arrow_downward_rounded
                                    : Icons.remove_rounded,
                                size: 12,
                                color: delta > 0
                                    ? luma.danger
                                    : delta < 0
                                    ? luma.success
                                    : luma.textMuted,
                              ),
                              Text(
                                context.financeMoney.formatCents(delta.abs()),
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        context.financeMoney.formatCents(cents),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(
                        width: 22,
                        child: onTap == null
                            ? null
                            : Icon(
                                open
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 16,
                                color: luma.textMuted,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: share.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: luma.surfaceHover,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    details,
                    style: TextStyle(
                      color: overBudget ? luma.danger : luma.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Container(
              margin: const EdgeInsets.fromLTRB(28, 2, 4, 8),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: color, width: 2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in entries.take(_shown))
                    ReportEntryRow(
                      entry: e,
                      name: entryName(context, e, merchantNames, categories),
                    ),
                  if (entries.length > _shown)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        t.financeReportsMoreCount(entries.length - _shown),
                        style: TextStyle(color: luma.textMuted, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One ledger entry as a date, a name and an amount.
class ReportEntryRow extends StatelessWidget {
  const ReportEntryRow({
    super.key,
    required this.entry,
    required this.name,
    this.leading,
  });
  final FinanceTransaction entry;
  final String name;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          ?leading,
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormat('d MMM').format(entry.date),
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
          const SizedBox(width: 12),
          Text(
            context.financeMoney.formatCents(entry.amountCents),
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Lists ------------------------------------------------------------------

class TopMerchantsCard extends StatelessWidget {
  const TopMerchantsCard({super.key, required this.report});
  final PeriodReport report;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final top = report.topMerchants;
    final biggest = top.isEmpty ? 1 : top.first.cents;
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(L.of(context).financeReportsTopMerchants),
          const SizedBox(height: 8),
          for (var i = 0; i < top.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: luma.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          top[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: luma.textPrimary),
                        ),
                      ),
                      Text(
                        '${top[i].count}×',
                        style: TextStyle(color: luma.textMuted, fontSize: 12),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        context.financeMoney.formatCents(top[i].cents),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 22),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (top[i].cents / biggest).clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: luma.surfaceHover,
                        valueColor: AlwaysStoppedAnimation(
                          luma.accent.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class LargestExpensesCard extends StatelessWidget {
  const LargestExpensesCard({
    super.key,
    required this.report,
    required this.merchantNames,
    required this.categories,
  });
  final PeriodReport report;
  final Map<int, String> merchantNames;
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final catById = {for (final c in categories) c.id: c};
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(L.of(context).financeReportsLargestExpenses),
          const SizedBox(height: 8),
          for (final e in report.largestExpenses)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: ReportEntryRow(
                entry: e,
                name: entryName(context, e, merchantNames, catById),
                leading: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: LumaIconBadge(
                    icon: catById[e.categoryId] != null
                        ? materialIcon(catById[e.categoryId]!.iconCodepoint)
                        : Icons.receipt_long_rounded,
                    color: catById[e.categoryId] != null
                        ? Color(catById[e.categoryId]!.colorValue)
                        : luma.textMuted,
                    size: 28,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where income came from, as one stacked bar and a row per category.
class IncomeSourcesCard extends StatelessWidget {
  const IncomeSourcesCard({
    super.key,
    required this.report,
    required this.categories,
  });
  final PeriodReport report;
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final catById = {for (final c in categories) c.id: c};
    final rows = report.incomeByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = math.max(report.incomeCents, 1);
    Color colorOf(int? id) => id == null || catById[id] == null
        ? luma.success
        : Color(catById[id]!.colorValue);

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportCardTitle(t.financeReportsIncomeSources),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final e in rows)
                    Expanded(
                      flex: math.max(1, (e.value * 1000 / total).round()),
                      child: Container(
                        margin: const EdgeInsets.only(right: 2),
                        color: colorOf(e.key),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final e in rows)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colorOf(e.key),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      catById[e.key]?.name ?? t.financeReportsUncategorized,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textPrimary, fontSize: 13),
                    ),
                  ),
                  Text(
                    '${(e.value * 100 / total).round()}%',
                    style: TextStyle(color: luma.textMuted, fontSize: 11),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    context.financeMoney.formatCents(e.value),
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
