import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_scope.dart';
import '../logic/insights.dart';
import '../../settings/settings_scope.dart';
import 'reports_cards.dart';

/// Monthly and yearly reports: income against spending, where the money
/// went compared with the period before, top merchants, and a CSV export.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  ReportPeriod _period = ReportPeriod(ReportSpan.month, DateTime.now());
  bool _exporting = false;

  void _setSpan(ReportSpan span) {
    if (span == _period.span) return;
    final now = DateTime.now();
    // Keep the year in view; land on its current month when there is one.
    final anchor = span == ReportSpan.month && _period.start.year == now.year
        ? now
        : _period.start;
    setState(() => _period = ReportPeriod(span, anchor));
  }

  String _label(ReportPeriod p) => p.span == ReportSpan.month
      ? DateFormat('MMMM y').format(p.start)
      : '${p.start.year}';

  Future<void> _export(
    PeriodReport report,
    List<Category> categories,
    List<Merchant> merchants,
    List<Pot> pots,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    if (report.transactions.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.financeReportsNothingToExport)),
      );
      return;
    }
    setState(() => _exporting = true);
    try {
      final csv = transactionsToCsv(
        txns: report.transactions,
        categoryNames: {for (final c in categories) c.id: c.name},
        merchantNames: {for (final m in merchants) m.id: m.name},
        potNames: {for (final p in pots) p.id: p.name},
      );
      final start = report.period.start;
      final stamp = report.period.span == ReportSpan.month
          ? '${start.year}-${start.month.toString().padLeft(2, '0')}'
          : '${start.year}';
      // A BOM lets Excel open the file as UTF-8 (€, accents) instead of
      // guessing the system code page.
      final bytes = utf8.encode('﻿$csv');
      final path = await FilePicker.saveFile(
        dialogTitle: t.financeReportsExportTitle,
        fileName: 'luma-finance-$stamp.csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: bytes,
      );
      if (path != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(t.financeReportsExported(report.transactions.length)),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.financeReportsExportFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _open(ReportPeriod period) => setState(() => _period = period);

  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    return StreamData<List<FinanceTransaction>>(
      stream: repo.watchTransactions(),
      builder: (context, txns) => StreamData<List<Category>>(
        stream: repo.watchCategories(),
        builder: (context, categories) => StreamData<List<Merchant>>(
          stream: repo.watchMerchants(),
          builder: (context, merchants) => StreamData<List<Pot>>(
            stream: repo.watchPots(),
            builder: (context, pots) {
              final now = DateTime.now();
              final merchantNames = {for (final m in merchants) m.id: m.name};
              final report = PeriodReport.build(
                period: _period,
                txns: txns,
                merchantNames: merchantNames,
              );
              final isYear = _period.span == ReportSpan.year;
              final header = _Header(
                period: _period,
                label: _label(_period),
                canGoNext:
                    !_period.contains(now) && _period.start.isBefore(now),
                exporting: _exporting,
                onSpan: _setSpan,
                onOpen: _open,
                onExport: () => _export(report, categories, merchants, pots),
              );

              final List<Widget> body;
              if (report.transactions.isEmpty) {
                final nearest = nearestPeriodWithEntries(txns, _period);
                body = [
                  _EmptyReport(
                    title: L
                        .of(context)
                        .financeReportsNoEntriesTitle(_label(_period)),
                    jumpLabel: nearest == null
                        ? null
                        : L.of(context).financeReportsJumpTo(_label(nearest)),
                    onJump: nearest == null ? null : () => _open(nearest),
                  ),
                ];
              } else {
                final months = isYear
                    ? [
                        for (var m = 1; m <= 12; m++)
                          if (!DateTime(_period.start.year, m).isAfter(now))
                            PeriodReport.build(
                              period: ReportPeriod(
                                ReportSpan.month,
                                DateTime(_period.start.year, m),
                              ),
                              txns: txns,
                              merchantNames: merchantNames,
                              topMerchantCount: 0,
                              largestCount: 0,
                            ),
                      ]
                    : const <PeriodReport>[];
                body = [
                  _Summary(report: report),
                  if (report.expenseCents > 0 ||
                      report.previousExpenseCents > 0)
                    SpendingPaceCard(report: report, now: now, label: _label),
                  if (isYear)
                    MonthByMonthCard(
                      months: months,
                      onOpenMonth: (m) =>
                          _open(ReportPeriod(ReportSpan.month, m)),
                    ),
                  CategoryBreakdownCard(
                    report: report,
                    categories: categories,
                    merchantNames: merchantNames,
                  ),
                  _Pair(
                    left: report.topMerchants.isEmpty
                        ? null
                        : TopMerchantsCard(report: report),
                    right: report.largestExpenses.isEmpty
                        ? null
                        : LargestExpensesCard(
                            report: report,
                            merchantNames: merchantNames,
                            categories: categories,
                          ),
                  ),
                  if (report.incomeByCategory.isNotEmpty)
                    IncomeSourcesCard(report: report, categories: categories),
                ];
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    for (final w in body) ...[const SizedBox(height: 16), w],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Month/year switch, the period stepper and the export button. On a narrow
/// screen the export button drops below the stepper.
class _Header extends StatelessWidget {
  const _Header({
    required this.period,
    required this.label,
    required this.canGoNext,
    required this.exporting,
    required this.onSpan,
    required this.onOpen,
    required this.onExport,
  });
  final ReportPeriod period;
  final String label;
  final bool canGoNext;
  final bool exporting;
  final ValueChanged<ReportSpan> onSpan;
  final ValueChanged<ReportPeriod> onOpen;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final now = DateTime.now();
    final isCurrent = period.contains(now);
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LumaSegmentedTabs(
          tabs: [t.financeReportsMonthTab, t.financeReportsYearTab],
          selectedIndex: period.span == ReportSpan.month ? 0 : 1,
          onSelect: (i) => onSpan(i == 0 ? ReportSpan.month : ReportSpan.year),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: t.commonPrevious,
          icon: Icon(Icons.chevron_left_rounded, color: luma.textSecondary),
          onPressed: () => onOpen(period.previous),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 110),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: luma.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        IconButton(
          tooltip: t.commonNext,
          icon: Icon(
            Icons.chevron_right_rounded,
            color: canGoNext ? luma.textSecondary : luma.textMuted,
          ),
          onPressed: canGoNext ? () => onOpen(period.next) : null,
        ),
        if (!isCurrent)
          TextButton(
            onPressed: () => onOpen(ReportPeriod(period.span, now)),
            child: Text(
              period.span == ReportSpan.month
                  ? DateFormat('MMM y').format(now)
                  : '${now.year}',
              style: TextStyle(color: luma.accent, fontSize: 13),
            ),
          ),
      ],
    );
    final export = LumaGhostButton(
      label: exporting ? t.financeReportsExporting : t.dataMgmtExportCsv,
      icon: Icons.download_rounded,
      onTap: exporting ? null : onExport,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: stepper,
              ),
              const SizedBox(height: 10),
              export,
            ],
          );
        }
        return Row(children: [stepper, const Spacer(), export]);
      },
    );
  }
}

class _EmptyReport extends StatelessWidget {
  const _EmptyReport({required this.title, this.jumpLabel, this.onJump});
  final String title;
  final String? jumpLabel;
  final VoidCallback? onJump;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: Column(
          children: [
            LumaIconBadge(
              icon: Icons.insights_rounded,
              color: luma.accent,
              size: 56,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                L.of(context).financeReportsNoEntriesBody,
                textAlign: TextAlign.center,
                style: TextStyle(color: luma.textMuted, fontSize: 13),
              ),
            ),
            if (jumpLabel != null) ...[
              const SizedBox(height: 18),
              LumaGhostButton(
                label: jumpLabel!,
                icon: Icons.history_rounded,
                onTap: onJump,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Two cards side by side on a wide screen, stacked on a narrow one. Either
/// may be missing.
class _Pair extends StatelessWidget {
  const _Pair({this.left, this.right});
  final Widget? left;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    final cards = [?left, ?right];
    if (cards.isEmpty) return const SizedBox.shrink();
    if (cards.length == 1) return cards.single;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 820) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [cards[0], const SizedBox(height: 16), cards[1]],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 16),
              Expanded(child: cards[1]),
            ],
          ),
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report});
  final PeriodReport report;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final previousName = report.period.span == ReportSpan.month
        ? t.financeReportsLastMonth
        : t.financeReportsLastYear;
    final hadPrevious =
        report.previousIncomeCents > 0 || report.previousExpenseCents > 0;

    Color tone(int delta, {bool upIsGood = true}) => delta == 0
        ? luma.textMuted
        : (delta > 0) == upIsGood
        ? luma.success
        : luma.danger;

    final incomeDelta = report.incomeCents - report.previousIncomeCents;
    final spendDelta = report.expenseCents - report.previousExpenseCents;
    final netDelta = report.netCents - report.previousNetCents;
    final rate = report.savingsRate;
    final prevRate = report.previousSavingsRate;
    final ratePoints = rate == null || prevRate == null
        ? null
        : ((rate - prevRate) * 100).round();

    final stats = [
      _Stat(
        icon: Icons.south_west_rounded,
        label: t.financeReportsIncome,
        value: context.financeMoney.formatCents(report.incomeCents),
        color: luma.success,
        footnote: report.previousIncomeCents == 0
            ? null
            : t.financeReportsVsPrevious(
                context.financeMoney.formatSignedCents(incomeDelta),
                previousName,
              ),
        footnoteColor: tone(incomeDelta),
      ),
      _Stat(
        icon: Icons.north_east_rounded,
        label: t.financeReportsSpent,
        value: context.financeMoney.formatCents(report.expenseCents),
        color: luma.danger,
        footnote: report.previousExpenseCents == 0
            ? null
            : t.financeReportsVsPrevious(
                context.financeMoney.formatSignedCents(spendDelta),
                previousName,
              ),
        footnoteColor: tone(spendDelta, upIsGood: false),
      ),
      _Stat(
        icon: Icons.account_balance_wallet_outlined,
        label: t.financeReportsNet,
        value: context.financeMoney.formatSignedCents(report.netCents),
        color: report.netCents >= 0 ? luma.success : luma.danger,
        footnote: !hadPrevious
            ? null
            : t.financeReportsVsPrevious(
                context.financeMoney.formatSignedCents(netDelta),
                previousName,
              ),
        footnoteColor: tone(netDelta),
      ),
      _Stat(
        icon: Icons.savings_outlined,
        label: t.financeReportsSavingsRate,
        value: rate == null ? '—' : '${(rate * 100).round()}%',
        color: rate == null
            ? luma.textPrimary
            : rate >= 0
            ? luma.success
            : luma.danger,
        footnote: ratePoints == null
            ? t.financeReportsSavingsRateNote
            : t.financeReportsRatePoints(
                '${ratePoints > 0 ? '+' : ''}$ratePoints',
                previousName,
              ),
        footnoteColor: ratePoints == null ? luma.textMuted : tone(ratePoints),
        progress: rate?.clamp(0.0, 1.0),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final perRow = constraints.maxWidth < 620 ? 2 : 4;
        final width = (constraints.maxWidth - 12 * (perRow - 1)) / perRow;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final s in stats) SizedBox(width: width, child: s)],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.footnoteColor,
    this.footnote,
    this.progress,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final String? footnote;
  final Color footnoteColor;

  /// Drawn as a thin bar under the value when set (0–1).
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ),
              LumaIconBadge(icon: icon, color: color, size: 26),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 4,
            child: progress == null
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: luma.surfaceHover,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            footnote ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: footnoteColor, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
