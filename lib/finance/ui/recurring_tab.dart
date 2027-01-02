import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../finance_scope.dart';
import '../../settings/settings_scope.dart';
import '../logic/recurring.dart';
import 'finance_form.dart';
import 'lookups.dart';
import 'recurring_editors.dart';
import 'subscription_suggestions.dart';

export 'recurring_editors.dart' show openAllocationEditor;

class RecurringTab extends StatelessWidget {
  const RecurringTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    return StreamData<List<Pot>>(
      stream: repo.watchPots(),
      builder: (context, pots) => StreamData<List<Category>>(
        stream: repo.watchCategories(),
        builder: (context, categories) => StreamData<List<RecurringRule>>(
          stream: repo.watchRecurring(),
          builder: (context, rules) => StreamData<List<AllocationRule>>(
            stream: repo.watchAllocationRules(),
            builder: (context, allocations) => StreamData<List<RecurringRule>>(
              stream: repo.watchDueBills(),
              builder: (context, dueBills) => _RecurringBody(
                repo: repo,
                pots: pots,
                categories: categories,
                rules: rules,
                allocations: allocations,
                dueBills: dueBills,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecurringBody extends StatefulWidget {
  const _RecurringBody({
    required this.repo,
    required this.pots,
    required this.categories,
    required this.rules,
    required this.allocations,
    required this.dueBills,
  });
  final FinanceRepository repo;
  final List<Pot> pots;
  final List<Category> categories;
  final List<RecurringRule> rules;
  final List<AllocationRule> allocations;
  final List<RecurringRule> dueBills;

  @override
  State<_RecurringBody> createState() => _RecurringBodyState();
}

class _RecurringBodyState extends State<_RecurringBody> {
  RecurringFilter _filter = RecurringFilter.all;

  FinanceRepository get repo => widget.repo;

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _applyDue() async {
    final t = L.of(context);
    final n = await repo.applyDue(DateTime.now());
    if (mounted) _snack(t.financeRecurringApplied(n));
  }

  void _addRule() =>
      openRecurringEditor(context, repo, widget.pots, widget.categories);

  void _addAllocation() {
    if (widget.pots.isEmpty) {
      _snack(L.of(context).financeRecurringCreatePotFirst);
      return;
    }
    openAllocationEditor(context, repo, widget.pots);
  }

  Future<void> _ruleAction(RecurringRule r, _RowAction action) async {
    final t = L.of(context);
    switch (action) {
      case _RowAction.edit:
        await openRecurringEditor(
          context,
          repo,
          widget.pots,
          widget.categories,
          existing: r,
        );
      case _RowAction.skip:
        await repo.skipRecurring(r);
        if (mounted) _snack(t.financeRecurringSkipped(r.name));
      case _RowAction.toggle:
        await repo.setRecurringActive(r.id, !r.active);
      case _RowAction.delete:
        if (await confirmDeleteRule(context, r.name)) {
          await repo.deleteRecurring(r.id);
        }
    }
  }

  Future<void> _allocationAction(
    AllocationRule a,
    String name,
    _RowAction action,
  ) async {
    final t = L.of(context);
    switch (action) {
      case _RowAction.edit:
        await openAllocationEditor(context, repo, widget.pots, existing: a);
      case _RowAction.skip:
        await repo.skipAllocation(a);
        if (mounted) _snack(t.financeRecurringSkipped(name));
      case _RowAction.toggle:
        await repo.setAllocationActive(a.id, !a.active);
      case _RowAction.delete:
        if (await confirmDeleteRule(context, name)) {
          await repo.deleteAllocationRule(a.id);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final now = DateTime.now();
    final phone = context.isPhoneWidth;
    final summary = summarizeRecurring(widget.rules, widget.allocations);
    final potById = {for (final p in widget.pots) p.id: p};
    final categoryById = {for (final c in widget.categories) c.id: c};
    final dueCount = dueNowCount(widget.rules, widget.allocations, now);

    final fixedSection = _SectionCard(
      title: t.financeRecurringFixedHeader,
      count: widget.rules.length,
      onAdd: _addRule,
      child: _FixedList(
        rules: widget.rules,
        filter: _filter,
        onFilter: (f) => setState(() => _filter = f),
        potById: potById,
        categoryById: categoryById,
        now: now,
        onAdd: _addRule,
        onAction: _ruleAction,
      ),
    );

    final allocationSection = _SectionCard(
      title: t.financeRecurringAutoHeader,
      subtitle: t.financeRecurringAutoHint,
      count: widget.allocations.length,
      onAdd: _addAllocation,
      child: widget.allocations.isEmpty
          ? _InlineEmpty(
              icon: Icons.savings_rounded,
              text: widget.pots.isEmpty
                  ? t.financeRecurringCreatePotFirst
                  : t.financeRecurringNoRules,
            )
          : Column(
              children: [
                for (final (i, a) in widget.allocations.indexed) ...[
                  if (i > 0) const _RowDivider(),
                  _AllocationRow(
                    rule: a,
                    pot: potById[a.potId],
                    now: now,
                    onAction: (action) => _allocationAction(
                      a,
                      t.financeRecurringToPot(
                        potById[a.potId]?.name ?? t.financeRecurringPotFallback,
                      ),
                      action,
                    ),
                  ),
                ],
              ],
            ),
    );

    final comingUp = _ComingUpCard(
      items: upcomingOccurrences(
        rules: widget.rules,
        allocations: widget.allocations,
        now: now,
      ),
      potById: potById,
      now: now,
      dueCount: dueCount,
      onApplyDue: _applyDue,
    );

    final breakdown = _BreakdownCard(
      slices: fixedCostsByCategory(widget.rules),
      categoryById: categoryById,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(phone ? 16 : 24, 8, phone ? 16 : 24, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SummaryBar(summary: summary),
              const SizedBox(height: 16),
              if (widget.dueBills.isNotEmpty) ...[
                _BillsDueSoonCard(bills: widget.dueBills, now: now),
                const SizedBox(height: 16),
              ],
              SubscriptionSuggestions(repo: repo, rules: widget.rules),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          fixedSection,
                          const SizedBox(height: 16),
                          allocationSection,
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          comingUp,
                          const SizedBox(height: 16),
                          breakdown,
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                comingUp,
                const SizedBox(height: 16),
                fixedSection,
                const SizedBox(height: 16),
                allocationSection,
                const SizedBox(height: 16),
                breakdown,
              ],
            ],
          ),
        );
      },
    );
  }
}

enum _RowAction { edit, skip, toggle, delete }

// ---- Summary ----------------------------------------------------------------

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.summary});
  final RecurringSummary summary;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final left = summary.leftOverMonthlyCents;
    final tiles = [
      _StatTile(
        label: t.financeRecurringIncomeMonthly,
        value: context.financeMoney.formatCents(summary.incomeMonthlyCents),
        icon: Icons.south_west_rounded,
        color: luma.success,
        footer: Text(
          t.financeRecurringPerYear(
            context.financeMoney.formatCents(summary.incomeMonthlyCents * 12),
          ),
          style: TextStyle(color: luma.textMuted, fontSize: 11),
        ),
      ),
      _StatTile(
        label: t.financeRecurringCostsMonthly,
        value: context.financeMoney.formatCents(summary.costsMonthlyCents),
        icon: Icons.north_east_rounded,
        color: luma.danger,
        footer: summary.incomeMonthlyCents <= 0
            ? Text(
                t.financeRecurringPerYear(
                  context.financeMoney.formatCents(
                    summary.costsMonthlyCents * 12,
                  ),
                ),
                style: TextStyle(color: luma.textMuted, fontSize: 11),
              )
            : _ShareBar(
                fraction: summary.costShareOfIncome,
                color: luma.danger,
                label: t.financeRecurringCostShare(
                  (summary.costShareOfIncome * 100).round(),
                ),
              ),
      ),
      _StatTile(
        label: t.financeRecurringToPotsMonthly,
        value: context.financeMoney.formatCents(summary.toPotsMonthlyCents),
        icon: Icons.savings_rounded,
        color: luma.accent,
        footer: Text(
          summary.percentRuleCount > 0
              ? t.financeRecurringPercentRulesExtra(summary.percentRuleCount)
              : t.financeRecurringPerYear(
                  context.financeMoney.formatCents(
                    summary.toPotsMonthlyCents * 12,
                  ),
                ),
          style: TextStyle(color: luma.textMuted, fontSize: 11),
        ),
      ),
      _StatTile(
        label: t.financeRecurringLeftOver,
        value: context.financeMoney.formatSignedCents(left),
        icon: Icons.account_balance_wallet_rounded,
        color: left < 0 ? luma.danger : luma.warning,
        valueColor: left < 0 ? luma.danger : luma.success,
        footer: Text(
          left < 0
              ? t.financeRecurringLeftOverShort
              : t.financeRecurringLeftOverHint,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: luma.textMuted, fontSize: 11),
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          final width = (constraints.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final tile in tiles) SizedBox(width: width, child: tile),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, tile) in tiles.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: tile),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.valueColor,
    this.footer,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color? valueColor;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(color.withValues(alpha: 0.07), luma.surface),
            luma.surface,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LumaIconBadge(icon: icon, color: color, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? luma.textPrimary,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (footer != null) ...[const SizedBox(height: 6), footer!],
        ],
      ),
    );
  }
}

class _ShareBar extends StatelessWidget {
  const _ShareBar({
    required this.fraction,
    required this.color,
    required this.label,
  });
  final double fraction;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 4,
            backgroundColor: luma.surfaceHover,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: luma.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}

// ---- Bills due soon ---------------------------------------------------------

/// A prominent reminder banner for bills inside their reminder window — the
/// closest thing to a push notification this app can do without a platform
/// notification plugin, shown where the user actually looks.
class _BillsDueSoonCard extends StatelessWidget {
  const _BillsDueSoonCard({required this.bills, required this.now});
  final List<RecurringRule> bills;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final total = bills.fold<int>(0, (sum, b) => sum + b.amountCents);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: luma.danger.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LumaIconBadge(
                icon: Icons.notifications_active_rounded,
                color: luma.danger,
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t.financeRecurringBillsDueSoon(bills.length),
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                context.financeMoney.formatCents(total),
                style: TextStyle(
                  color: luma.danger,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bill in bills)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: luma.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: luma.border),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: bill.name,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text:
                              '  ${context.financeMoney.formatCents(bill.amountCents)}  ·  ',
                          style: TextStyle(color: luma.textSecondary),
                        ),
                        TextSpan(
                          text: _dueLabel(t, bill.nextDue, now),
                          style: TextStyle(
                            color: luma.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _dueLabel(L t, DateTime due, DateTime now) {
  final days = daysUntil(due, now);
  if (days < 0) return t.financeRecurringOverdue;
  if (days == 0) return t.financeRecurringDueToday;
  if (days == 1) return t.financeRecurringDueTomorrow;
  return t.financeRecurringDueInDays(days);
}

// ---- Section shell ----------------------------------------------------------

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.count,
    required this.onAdd,
    required this.child,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final int count;
  final VoidCallback onAdd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LumaCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 8),
                      _CountPill(count),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _AddButton(label: t.commonAdd, onTap: onAdd),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          color: luma.accent,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A compact accent "+ Add" for a section header, where a full primary
/// button would dominate the card.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.accent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 16, color: luma.onAccent),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: luma.onAccent,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: luma.background.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: luma.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: context.luma.border);
}

// ---- Fixed costs & income ---------------------------------------------------

class _FixedList extends StatelessWidget {
  const _FixedList({
    required this.rules,
    required this.filter,
    required this.onFilter,
    required this.potById,
    required this.categoryById,
    required this.now,
    required this.onAdd,
    required this.onAction,
  });

  final List<RecurringRule> rules;
  final RecurringFilter filter;
  final ValueChanged<RecurringFilter> onFilter;
  final Map<int, Pot> potById;
  final Map<int, Category> categoryById;
  final DateTime now;
  final VoidCallback onAdd;
  final void Function(RecurringRule, _RowAction) onAction;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (rules.isEmpty) {
      return _InlineEmpty(
        icon: Icons.autorenew_rounded,
        text: t.financeRecurringEmpty,
      );
    }
    final filters = RecurringFilter.values;
    final labels = {
      RecurringFilter.all: t.financeRecurringFilterAll,
      RecurringFilter.costs: t.financeRecurringFilterCosts,
      RecurringFilter.income: t.financeRecurringFilterIncome,
      RecurringFilter.bills: t.financeRecurringFilterBills,
      RecurringFilter.paused: t.financeRecurringFilterPaused,
    };
    final shown = [
      for (final r in rules)
        if (matchesRecurringFilter(r, filter)) r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaSegmentedTabs(
          scrollable: true,
          tabs: [
            for (final f in filters)
              '${labels[f]} (${rules.where((r) => matchesRecurringFilter(r, f)).length})',
          ],
          selectedIndex: filters.indexOf(filter),
          onSelect: (i) => onFilter(filters[i]),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _InlineEmpty(
              icon: Icons.filter_alt_off_rounded,
              text: t.financeRecurringNoMatches,
            ),
          )
        else
          for (final (i, r) in shown.indexed) ...[
            if (i > 0) const _RowDivider(),
            _RecurringRow(
              rule: r,
              pot: potById[r.potId],
              category: categoryById[r.categoryId],
              now: now,
              onAction: (a) => onAction(r, a),
            ),
          ],
      ],
    );
  }
}

class _RecurringRow extends StatelessWidget {
  const _RecurringRow({
    required this.rule,
    required this.pot,
    required this.category,
    required this.now,
    required this.onAction,
  });
  final RecurringRule rule;
  final Pot? pot;
  final Category? category;
  final DateTime now;
  final ValueChanged<_RowAction> onAction;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final isIncome = rule.kind == TxnKind.income;
    final color = isIncome ? luma.success : luma.danger;
    final cat = category;
    final badgeIcon = cat != null
        ? materialIcon(cat.iconCodepoint)
        : (isIncome ? Icons.south_west_rounded : Icons.autorenew_rounded);
    final badgeColor = cat != null ? Color(cat.colorValue) : color;
    final details = [
      _cadenceLabel(t, rule.cadence),
      ?cat?.name,
      ?pot?.name,
    ].join(' · ');
    final days = daysUntil(rule.nextDue, now);
    return _RuleRowShell(
      active: rule.active,
      onTap: () => onAction(_RowAction.edit),
      leading: LumaIconBadge(icon: badgeIcon, color: badgeColor, size: 38),
      title: rule.name,
      tags: [
        if (rule.isBill) _Tag(t.financeRecurringBillTag, luma.warning),
        if (!rule.active) _Tag(t.financeRecurringPausedTag, luma.textMuted),
      ],
      details: details,
      due: rule.active
          ? _DueText(
              label: _nextLabel(context, t, rule.nextDue, now),
              urgent: days <= (rule.isBill ? rule.reminderDaysBefore : 2),
            )
          : null,
      amount: context.financeMoney.formatSignedCents(
        isIncome ? rule.amountCents : -rule.amountCents,
      ),
      amountColor: color,
      amountFooter: t.financeRecurringPerYear(
        context.financeMoney.formatCents(
          yearlyCents(rule.amountCents, rule.cadence),
        ),
      ),
      onAction: onAction,
    );
  }
}

class _AllocationRow extends StatelessWidget {
  const _AllocationRow({
    required this.rule,
    required this.pot,
    required this.now,
    required this.onAction,
  });
  final AllocationRule rule;
  final Pot? pot;
  final DateTime now;
  final ValueChanged<_RowAction> onAction;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final fixed = rule.mode == AllocMode.fixed;
    final percent =
        '${(rule.percentBps / 100).toStringAsFixed(rule.percentBps % 100 == 0 ? 0 : 1)}%';
    return _RuleRowShell(
      active: rule.active,
      onTap: () => onAction(_RowAction.edit),
      leading: LumaIconBadge(
        icon: pot != null
            ? materialIcon(pot!.iconCodepoint)
            : Icons.savings_rounded,
        color: pot != null ? Color(pot!.colorValue) : luma.accent,
        size: 38,
      ),
      title: t.financeRecurringToPot(
        pot?.name ?? t.financeRecurringPotFallback,
      ),
      tags: [
        if (!rule.active) _Tag(t.financeRecurringPausedTag, luma.textMuted),
      ],
      details: _cadenceLabel(t, rule.cadence),
      due: rule.active
          ? _DueText(
              label: _nextLabel(context, t, rule.nextDue, now),
              urgent: false,
            )
          : null,
      amount: fixed
          ? '→ ${context.financeMoney.formatCents(rule.valueCents)}'
          : '→ $percent',
      amountColor: luma.accent,
      amountFooter: fixed
          ? t.financeRecurringPerYear(
              context.financeMoney.formatCents(
                yearlyCents(rule.valueCents, rule.cadence),
              ),
            )
          : t.financeRecurringOfMainBalance,
      onAction: onAction,
    );
  }
}

String _cadenceLabel(L t, Cadence c) =>
    c == Cadence.weekly ? t.financeRecurringWeekly : t.financeRecurringMonthly;

/// The shared look of a rule row: badge, title with tags, a details line,
/// the next run, the amount with its yearly total, and an actions menu.
class _RuleRowShell extends StatefulWidget {
  const _RuleRowShell({
    required this.active,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.tags,
    required this.details,
    required this.due,
    required this.amount,
    required this.amountColor,
    required this.amountFooter,
    required this.onAction,
  });

  final bool active;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final List<Widget> tags;
  final String details;
  final Widget? due;
  final String amount;
  final Color amountColor;
  final String amountFooter;
  final ValueChanged<_RowAction> onAction;

  @override
  State<_RuleRowShell> createState() => _RuleRowShellState();
}

class _RuleRowShellState extends State<_RuleRowShell> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Opacity(
            opacity: widget.active ? 1 : 0.55,
            child: Row(
              children: [
                widget.leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          for (final tag in widget.tags) ...[
                            const SizedBox(width: 6),
                            tag,
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textMuted, fontSize: 12),
                      ),
                      if (widget.due != null) ...[
                        const SizedBox(height: 2),
                        widget.due!,
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (context) => ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            widget.amount,
                            style: TextStyle(
                              color: widget.amountColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.amountFooter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(color: luma.textMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
                _RowMenu(active: widget.active, onAction: widget.onAction),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DueText extends StatelessWidget {
  const _DueText({required this.label, required this.urgent});
  final String label;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = urgent ? luma.warning : luma.textSecondary;
    return Row(
      children: [
        Icon(Icons.event_rounded, size: 12, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: urgent ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}

class _RowMenu extends StatelessWidget {
  const _RowMenu({required this.active, required this.onAction});
  final bool active;
  final ValueChanged<_RowAction> onAction;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    PopupMenuItem<_RowAction> item(
      _RowAction value,
      IconData icon,
      String label, {
      Color? color,
    }) => PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color ?? luma.textSecondary),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: color ?? luma.textPrimary)),
        ],
      ),
    );
    return PopupMenuButton<_RowAction>(
      tooltip: '',
      color: luma.surface,
      icon: Icon(Icons.more_vert_rounded, size: 18, color: luma.textMuted),
      onSelected: onAction,
      itemBuilder: (_) => [
        item(_RowAction.edit, Icons.edit_rounded, t.commonEdit),
        if (active)
          item(
            _RowAction.skip,
            Icons.skip_next_rounded,
            t.financeRecurringSkipNext,
          ),
        item(
          _RowAction.toggle,
          active ? Icons.pause_rounded : Icons.play_arrow_rounded,
          active ? t.commonPause : t.commonResume,
        ),
        item(
          _RowAction.delete,
          Icons.delete_outline_rounded,
          t.commonDelete,
          color: luma.danger,
        ),
      ],
    );
  }
}

// ---- Coming up --------------------------------------------------------------

class _ComingUpCard extends StatefulWidget {
  const _ComingUpCard({
    required this.items,
    required this.potById,
    required this.now,
    required this.dueCount,
    required this.onApplyDue,
  });
  final List<UpcomingItem> items;
  final Map<int, Pot> potById;
  final DateTime now;
  final int dueCount;
  final VoidCallback onApplyDue;

  @override
  State<_ComingUpCard> createState() => _ComingUpCardState();
}

class _ComingUpCardState extends State<_ComingUpCard> {
  static const _collapsedCount = 8;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final items = widget.items;
    final visible = _showAll ? items : items.take(_collapsedCount).toList();
    final totals = upcomingTotals(items);

    final children = <Widget>[];
    DateTime? lastDay;
    for (final item in visible) {
      if (item.date != lastDay) {
        lastDay = item.date;
        children.add(
          Padding(
            padding: EdgeInsets.only(top: children.isEmpty ? 0 : 10, bottom: 4),
            child: Text(
              _dayHeader(t, item.date, widget.now),
              style: TextStyle(
                color: luma.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
          ),
        );
      }
      children.add(_UpcomingLine(item: item, potById: widget.potById));
    }

    return LumaCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.event_note_rounded, size: 18, color: luma.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.financeRecurringComingUp,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      t.financeRecurringNext30Days,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (widget.dueCount > 0)
                _ApplyDueButton(
                  label: t.financeRecurringApplyDueCount(widget.dueCount),
                  onTap: widget.onApplyDue,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            _InlineEmpty(
              icon: Icons.event_available_rounded,
              text: t.financeRecurringComingUpEmpty,
            )
          else ...[
            ...children,
            if (items.length > _collapsedCount)
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _showAll = !_showAll),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _showAll
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 16,
                          color: luma.accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _showAll
                              ? t.financeRecurringShowLess
                              : t.financeRecurringShowMore(
                                  items.length - _collapsedCount,
                                ),
                          style: TextStyle(
                            color: luma.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const _RowDivider(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _TotalChip(
                    label: t.financeRecurringIn,
                    value: context.financeMoney.formatCents(totals.inCents),
                    color: luma.success,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TotalChip(
                    label: t.financeRecurringOut,
                    value: context.financeMoney.formatCents(totals.outCents),
                    color: luma.danger,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TotalChip(
                    label: t.financeRecurringNet,
                    value: context.financeMoney.formatSignedCents(
                      totals.inCents - totals.outCents,
                    ),
                    color: totals.inCents >= totals.outCents
                        ? luma.success
                        : luma.danger,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _dayHeader(L t, DateTime day, DateTime now) {
  final days = daysUntil(day, now);
  if (days <= 0) return t.financeRecurringToday.toUpperCase();
  if (days == 1) return t.financeRecurringTomorrow.toUpperCase();
  return DateFormat('EEE d MMM').format(day).toUpperCase();
}

class _ApplyDueButton extends StatelessWidget {
  const _ApplyDueButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.accentSubtle,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_arrow_rounded, size: 16, color: luma.accent),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: luma.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingLine extends StatelessWidget {
  const _UpcomingLine({required this.item, required this.potById});
  final UpcomingItem item;
  final Map<int, Pot> potById;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final pot = item.potId == null ? null : potById[item.potId];
    final (Color color, String name, String amount) = switch (item.kind) {
      TxnKind.income => (
        luma.success,
        item.rule!.name,
        context.financeMoney.formatSignedCents(item.signedCents),
      ),
      TxnKind.expense => (
        luma.danger,
        item.rule!.name,
        context.financeMoney.formatSignedCents(item.signedCents),
      ),
      TxnKind.allocation => (
        pot != null ? Color(pot.colorValue) : luma.accent,
        t.financeRecurringToPot(pot?.name ?? t.financeRecurringPotFallback),
        item.amountCents != null
            ? '→ ${context.financeMoney.formatCents(item.amountCents!)}'
            : '→ ${(item.percentBps! / 100).toStringAsFixed(item.percentBps! % 100 == 0 ? 0 : 1)}%',
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amount,
            style: TextStyle(
              color: item.kind == TxnKind.allocation ? luma.accent : color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalChip extends StatelessWidget {
  const _TotalChip({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: luma.textMuted, fontSize: 11)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Fixed costs breakdown --------------------------------------------------

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.slices, required this.categoryById});
  final List<CostSlice> slices;
  final Map<int, Category> categoryById;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final total = slices.fold<int>(0, (s, c) => s + c.monthlyCents);
    Color colorOf(CostSlice s) {
      final c = categoryById[s.categoryId];
      return c != null ? Color(c.colorValue) : luma.textMuted;
    }

    return LumaCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumaResponsiveRow(
            breakpoint: 360,
            spacing: 8,
            runSpacing: 4,
            stackedCrossAxisAlignment: CrossAxisAlignment.start,
            primary: Row(
              children: [
                Icon(Icons.donut_large_rounded, size: 18, color: luma.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.financeRecurringWhereCostsGo,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            trailing: total > 0
                ? Text(
                    t.financeRecurringPerMonth(
                      context.financeMoney.formatCents(total),
                    ),
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          if (total <= 0)
            _InlineEmpty(
              icon: Icons.pie_chart_outline_rounded,
              text: t.financeRecurringNoCosts,
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, s) in slices.indexed) ...[
                      if (i > 0)
                        SizedBox(
                          width: 2,
                          child: ColoredBox(color: luma.surface),
                        ),
                      Expanded(
                        flex: s.monthlyCents,
                        child: ColoredBox(color: colorOf(s)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final s in slices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colorOf(s),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        categoryById[s.categoryId]?.name ??
                            t.financeRecurringUncategorized,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      context.financeMoney.formatCents(s.monthlyCents),
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${(s.monthlyCents * 100 / total).round()}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(color: luma.textMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// "Next 7 Dec · Due in 3 days", or just "Due in 3 days" on a phone where
/// the date would push the useful half off the row.
String _nextLabel(BuildContext context, L t, DateTime due, DateTime now) {
  final relative = _dueLabel(t, due, now);
  if (context.isPhoneWidth) return relative;
  return t.financeRecurringNextOn(shortDate(due), relative);
}
