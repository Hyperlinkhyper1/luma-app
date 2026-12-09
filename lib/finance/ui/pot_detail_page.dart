import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../logic/finance_logic.dart';
import '../../settings/settings_scope.dart';
import '../logic/planning.dart';
import '../logic/pots.dart';
import 'finance_form.dart';
import 'lookups.dart';
import 'planning_cards.dart';
import 'pot_actions.dart';
import 'recurring_tab.dart';

/// Opens a dialog for the pot with id [potId]: quick actions, this month's
/// activity, goal pace, auto-save rules, a balance-over-time chart, a
/// category breakdown and every transaction. It follows the ledger live, so
/// money moved from inside it shows straight away.
Future<void> showPotDetail(
  BuildContext context, {
  required FinanceRepository repo,
  required int potId,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: dialogContext.luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: (MediaQuery.of(dialogContext).size.height - 48).clamp(
            360.0,
            860.0,
          ),
        ),
        child: _PotDetailLoader(repo: repo, potId: potId),
      ),
    ),
  );
}

class _PotDetailLoader extends StatelessWidget {
  const _PotDetailLoader({required this.repo, required this.potId});

  final FinanceRepository repo;
  final int potId;

  @override
  Widget build(BuildContext context) {
    return StreamData<List<Pot>>(
      stream: repo.watchPots(),
      builder: (context, pots) => StreamData<List<FinanceTransaction>>(
        stream: repo.watchTransactions(),
        builder: (context, txns) => StreamData<List<AllocationRule>>(
          stream: repo.watchAllocationRules(),
          builder: (context, rules) => StreamData<List<Category>>(
            stream: repo.watchCategories(),
            builder: (context, categories) => StreamData<List<Merchant>>(
              stream: repo.watchMerchants(),
              builder: (context, merchants) {
                Pot? pot;
                for (final p in pots) {
                  if (p.id == potId) pot = p;
                }
                if (pot == null) return const SizedBox(height: 120);
                return _PotDetailView(
                  repo: repo,
                  pot: pot,
                  pots: pots,
                  allTxns: txns,
                  rules: [
                    for (final r in rules)
                      if (r.potId == potId) r,
                  ],
                  categories: categories,
                  merchants: merchants,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PotDetailView extends StatelessWidget {
  const _PotDetailView({
    required this.repo,
    required this.pot,
    required this.pots,
    required this.allTxns,
    required this.rules,
    required this.categories,
    required this.merchants,
  });

  final FinanceRepository repo;
  final Pot pot;
  final List<Pot> pots;
  final List<FinanceTransaction> allTxns;
  final List<AllocationRule> rules;
  final List<Category> categories;
  final List<Merchant> merchants;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final now = DateTime.now();
    final color = Color(pot.colorValue);
    final catById = {for (final c in categories) c.id: c};
    final merchantById = {for (final m in merchants) m.id: m};
    final balances = computeBalances(allTxns);
    final balance = balances.balanceForPot(pot.id);
    final activity = potActivity(pot.id, allTxns, now);
    final goal = goalProgress(pot, balance, now);
    final pace = goal == null
        ? null
        : goalPaceLine(goal, activity.monthlyPaceCents, now, t);

    final potTxns = allTxns.where((t) => t.potId == pot.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    void money(PotMoneyMode mode) => showPotMoneyDialog(
      context,
      repo: repo,
      pot: pot,
      mode: mode,
      pots: pots,
      balances: balances.potCents,
      mainCents: balances.mainCents,
    );

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(materialIcon(pot.iconCodepoint), color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.financeMoney.formatCents(balance),
                      style: TextStyle(
                        color: balance < 0 ? luma.danger : luma.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: luma.textMuted),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PotActionButton(
                icon: Icons.add_rounded,
                label: t.financePotsAddMoney,
                color: luma.success,
                onTap: () => money(PotMoneyMode.add),
              ),
              PotActionButton(
                icon: Icons.remove_rounded,
                label: t.financePotsWithdraw,
                color: luma.danger,
                onTap: () => money(PotMoneyMode.withdraw),
              ),
              if (pots.length > 1)
                PotActionButton(
                  icon: Icons.swap_horiz_rounded,
                  label: t.financePotsMoveMoney,
                  onTap: () => money(PotMoneyMode.transfer),
                ),
              PotActionButton(
                icon: Icons.autorenew_rounded,
                label: t.financePotsSetUpAutoSave,
                onTap: () =>
                    openAllocationEditor(context, repo, pots, potId: pot.id),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ActivityStats(activity: activity),
                  if (goal != null) ...[
                    const SizedBox(height: 14),
                    _Panel(
                      title: t.financePotsSavingsGoalTitle,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PotGoalBar(progress: goal, color: color, now: now),
                          if (pace != null) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  pace.warn
                                      ? Icons.trending_flat_rounded
                                      : Icons.trending_up_rounded,
                                  size: 16,
                                  color: pace.warn
                                      ? luma.warning
                                      : luma.success,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    pace.text,
                                    style: TextStyle(
                                      color: luma.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (rules.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _Panel(
                      title: t.financePotsAutoSave,
                      child: Column(
                        children: [
                          for (final r in rules)
                            _AutoSaveRow(
                              rule: r,
                              color: color,
                              onDelete: () => repo.deleteAllocationRule(r.id),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (potTxns.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          t.financePotDetailEmpty,
                          style: TextStyle(color: luma.textMuted),
                        ),
                      ),
                    )
                  else ...[
                    _BalanceOverTimeChart(txns: potTxns, color: color),
                    const SizedBox(height: 14),
                    _CategoryBreakdown(txns: potTxns, catById: catById),
                    const SizedBox(height: 20),
                    Text(
                      t.financePotDetailTransactions,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final t in potTxns) ...[
                      _PotTxnRow(
                        txn: t,
                        category: t.categoryId == null
                            ? null
                            : catById[t.categoryId],
                        merchant: t.merchantId == null
                            ? null
                            : merchantById[t.merchantId],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ActivityStats extends StatelessWidget {
  const _ActivityStats({required this.activity});

  final PotActivity activity;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final pace = activity.monthlyPaceCents;
    final stats = [
      (
        t.financePotDetailInThisMonth,
        context.financeMoney.formatCents(activity.inThisMonthCents),
        luma.success,
      ),
      (
        t.financePotDetailOutThisMonth,
        context.financeMoney.formatCents(activity.outThisMonthCents),
        luma.danger,
      ),
      (
        t.financePotDetailMonthlyPace,
        context.financeMoney.formatSignedCents(pace),
        pace < 0 ? luma.danger : luma.textPrimary,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 420
            ? constraints.maxWidth
            : (constraints.maxWidth - 20) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, value, color) in stats)
              SizedBox(
                width: width,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: luma.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: luma.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AutoSaveRow extends StatelessWidget {
  const _AutoSaveRow({
    required this.rule,
    required this.color,
    required this.onDelete,
  });

  final AllocationRule rule;
  final Color color;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Row(
      children: [
        Icon(Icons.autorenew_rounded, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                autoSaveLabel(context, rule, t),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                rule.active
                    ? t.financePotsAutoSaveNext(shortDate(rule.nextDue))
                    : t.financePotsAutoSavePaused,
                style: TextStyle(color: luma.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: t.commonDelete,
          icon: Icon(
            Icons.delete_outline_rounded,
            size: 18,
            color: luma.textMuted,
          ),
          onPressed: onDelete,
        ),
      ],
    );
  }
}

class _BalanceOverTimeChart extends StatelessWidget {
  const _BalanceOverTimeChart({required this.txns, required this.color});
  final List<FinanceTransaction> txns;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    final chronological = txns.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    var running = 0;
    final points = <double>[0];
    for (final t in chronological) {
      running += potDeltaCents(t);
      points.add(running.toDouble());
    }

    return _Panel(
      title: t.financePotDetailBalanceOverTime,
      child: SizedBox(
        height: 120,
        width: double.infinity,
        child: CustomPaint(
          painter: _LineChartPainter(
            points: points,
            lineColor: color,
            gridColor: luma.border,
          ),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
  });

  final List<double> points;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final minV = points.reduce((a, b) => a < b ? a : b);
    final maxV = points.reduce((a, b) => a > b ? a : b);
    final range = (maxV - minV).abs() < 1 ? 1.0 : (maxV - minV);

    double yFor(double v) => size.height - ((v - minV) / range) * size.height;
    double xFor(int i) => (i / (points.length - 1)) * size.width;

    if (minV < 0 && maxV > 0) {
      final zeroY = yFor(0);
      final gridPaint = Paint()
        ..color = gridColor
        ..strokeWidth = 1;
      canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), gridPaint);
    }

    final path = Path()..moveTo(xFor(0), yFor(points[0]));
    for (var i = 1; i < points.length; i++) {
      path.lineTo(xFor(i), yFor(points[i]));
    }

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    final fillPath = Path.from(path)
      ..lineTo(xFor(points.length - 1), size.height)
      ..lineTo(xFor(0), size.height)
      ..close();
    final fillPaint = Paint()..color = lineColor.withValues(alpha: 0.08);
    canvas.drawPath(fillPath, fillPaint);

    final dotPaint = Paint()..color = lineColor;
    canvas.drawCircle(
      Offset(xFor(points.length - 1), yFor(points.last)),
      3.2,
      dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.lineColor != lineColor;
}

class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({required this.txns, required this.catById});
  final List<FinanceTransaction> txns;
  final Map<int, Category> catById;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    final byCategory = <int?, int>{};
    var total = 0;
    for (final t in txns) {
      if (t.kind != TxnKind.expense) continue;
      byCategory[t.categoryId] =
          (byCategory[t.categoryId] ?? 0) + t.amountCents;
      total += t.amountCents;
    }

    if (total == 0) {
      return const SizedBox.shrink();
    }

    final entries = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxValue = entries.first.value;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t.financePotDetailSpendingByCategory,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                context.financeMoney.formatCents(total),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final e in entries) ...[
            _CategoryBar(
              category: e.key == null ? null : catById[e.key],
              amountCents: e.value,
              fraction: e.value / maxValue,
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.category,
    required this.amountCents,
    required this.fraction,
  });
  final Category? category;
  final int amountCents;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = category != null
        ? Color(category!.colorValue)
        : luma.textMuted;
    final name = category?.name ?? L.of(context).financePotDetailUncategorized;
    final icon = category != null
        ? materialIcon(category!.iconCodepoint)
        : Icons.help_outline_rounded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textPrimary, fontSize: 13),
              ),
            ),
            Text(
              context.financeMoney.formatCents(amountCents),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.04, 1.0),
            minHeight: 6,
            backgroundColor: luma.surfaceHover,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _PotTxnRow extends StatelessWidget {
  const _PotTxnRow({
    required this.txn,
    required this.category,
    required this.merchant,
  });
  final FinanceTransaction txn;
  final Category? category;
  final Merchant? merchant;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final withdrawal = txn.kind == TxnKind.allocation && txn.amountCents < 0;

    late final IconData icon;
    late final Color color;
    late final String title;

    switch (txn.kind) {
      case TxnKind.income:
        icon = Icons.south_west_rounded;
        color = luma.success;
        title = txn.note ?? t.financePotDetailIncome;
      case TxnKind.allocation:
        icon = withdrawal ? Icons.north_east_rounded : Icons.savings_rounded;
        color = withdrawal ? luma.textSecondary : luma.accent;
        title =
            txn.note ??
            (withdrawal
                ? t.financePotDetailWithdrawal
                : t.financePotDetailAllocation);
      case TxnKind.expense:
        icon = category != null
            ? materialIcon(category!.iconCodepoint)
            : Icons.shopping_bag_rounded;
        color = category != null ? Color(category!.colorValue) : luma.textMuted;
        title =
            merchant?.name ??
            category?.name ??
            txn.note ??
            t.financeTxnExpenseTitle;
    }

    final amountColor = switch (txn.kind) {
      TxnKind.income => luma.success,
      TxnKind.allocation => withdrawal ? luma.textSecondary : luma.accent,
      TxnKind.expense => luma.danger,
    };
    final amountText = switch (txn.kind) {
      TxnKind.allocation => context.financeMoney.allocationAmountText(
        txn.amountCents,
      ),
      TxnKind.income => context.financeMoney.formatSignedCents(txn.amountCents),
      TxnKind.expense => context.financeMoney.formatSignedCents(
        -txn.amountCents,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            shortDate(txn.date),
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
          const SizedBox(width: 10),
          Text(
            amountText,
            style: TextStyle(
              color: amountColor,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
