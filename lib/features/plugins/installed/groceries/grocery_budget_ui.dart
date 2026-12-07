import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../finance/data/database.dart';
import '../../../../finance/finance_repository.dart';
import '../../../../finance/finance_scope.dart';
import '../../../../finance/logic/finance_logic.dart';
import '../../../../finance/ui/lookups.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'groceries_repository.dart';
import 'grocery_budget.dart';

String _euroCents(int cents) {
  final sign = cents < 0 ? '-' : '';
  return '$sign€${(cents.abs() / 100).toStringAsFixed(2)}';
}

/// The Finance repository when the app has one above this widget; widget
/// tests and builds without Finance simply get no budget features.
FinanceRepository? groceryFinanceOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<FinanceScope>()?.repository;

/// "€80.00 per week" / "per month".
String groceryBudgetLabel(L t, GroceryBudget budget) {
  final amount = _euroCents(budget.budgetCents);
  return budget.period == GroceryBudgetPeriod.week
      ? t.groceriesBudgetAmountWeek(amount)
      : t.groceriesBudgetAmountMonth(amount);
}

/// "€80/wk" for the small badge on a list card.
String groceryBudgetShortLabel(L t, GroceryBudget budget) {
  final amount = _euroCents(budget.budgetCents);
  return budget.period == GroceryBudgetPeriod.week
      ? t.groceriesBudgetShortWeek(amount)
      : t.groceriesBudgetShortMonth(amount);
}

/// Lets the user pick a Finance pot, an amount and week/month for a list,
/// or unlink it. Saves straight to [repo].
Future<void> showGroceryBudgetDialog(
  BuildContext context, {
  required int listId,
  required GroceriesRepository repo,
  required FinanceRepository finance,
  GroceryBudget? current,
}) async {
  final pots = await finance.allPots();
  if (!context.mounted) return;
  final result = await showDialog<_BudgetDialogResult>(
    context: context,
    builder: (_) => _BudgetDialog(pots: pots, current: current),
  );
  if (result == null) return;
  await repo.setBudget(listId, result.budget);
}

class _BudgetDialogResult {
  const _BudgetDialogResult(this.budget);
  final GroceryBudget? budget;
}

class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({required this.pots, this.current});

  final List<Pot> pots;
  final GroceryBudget? current;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late int? _potId = widget.pots.any((p) => p.id == widget.current?.potId)
      ? widget.current!.potId
      : (widget.pots.isEmpty ? null : widget.pots.first.id);
  late GroceryBudgetPeriod _period =
      widget.current?.period ?? GroceryBudgetPeriod.week;
  late final TextEditingController _amount = TextEditingController(
    text: widget.current == null
        ? ''
        : (widget.current!.budgetCents / 100).toStringAsFixed(2),
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final cents = parseEuroCents(_amount.text);
    if (cents == null) {
      setState(() => _error = L.of(context).groceriesBudgetInvalidAmount);
      return;
    }
    Navigator.pop(
      context,
      _BudgetDialogResult(
        GroceryBudget(potId: _potId!, budgetCents: cents, period: _period),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final noPots = widget.pots.isEmpty;

    InputDecoration field(String label) => InputDecoration(
          isDense: true,
          labelText: label,
          labelStyle: TextStyle(color: luma.textMuted),
          filled: true,
          fillColor: luma.background,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.accent),
          ),
        );

    return AlertDialog(
      backgroundColor: luma.surface,
      title: Text(
        t.groceriesBudgetDialogTitle,
        style: TextStyle(color: luma.textPrimary),
      ),
      content: SizedBox(
        width: 380,
        child: noPots
            ? Text(
                t.groceriesBudgetNoPots,
                style: TextStyle(color: luma.textSecondary, height: 1.4),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t.groceriesLinkPotHint,
                    style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    initialValue: _potId,
                    dropdownColor: luma.surface,
                    decoration: field(t.groceriesBudgetPot),
                    style: TextStyle(color: luma.textPrimary),
                    items: [
                      for (final pot in widget.pots)
                        DropdownMenuItem(
                          value: pot.id,
                          child: Row(
                            children: [
                              Icon(
                                materialIcon(pot.iconCodepoint),
                                size: 18,
                                color: Color(pot.colorValue),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  pot.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _potId = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amount,
                    autofocus: widget.current == null,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(color: luma.textPrimary),
                    decoration: field(t.groceriesBudgetAmount).copyWith(
                      prefixText: '€ ',
                      prefixStyle: TextStyle(color: luma.textSecondary),
                      errorText: _error,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<GroceryBudgetPeriod>(
                    segments: [
                      ButtonSegment(
                        value: GroceryBudgetPeriod.week,
                        label: Text(t.groceriesBudgetPerWeek),
                      ),
                      ButtonSegment(
                        value: GroceryBudgetPeriod.month,
                        label: Text(t.groceriesBudgetPerMonth),
                      ),
                    ],
                    selected: {_period},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) =>
                        setState(() => _period = s.first),
                  ),
                ],
              ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _BudgetDialogResult(null)),
            child: Text(
              t.groceriesBudgetUnlink,
              style: TextStyle(color: luma.danger),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        if (!noPots)
          TextButton(
            onPressed: _save,
            child: Text(t.commonSave, style: TextStyle(color: luma.accent)),
          ),
      ],
    );
  }
}

/// The small "€80/wk" badge on an overview list card.
class GroceryBudgetBadge extends StatelessWidget {
  const GroceryBudgetBadge({super.key, required this.budget});

  final GroceryBudget budget;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Tooltip(
      message: groceryBudgetLabel(t, budget),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: ShapeDecoration(
          color: luma.accent.withValues(alpha: 0.12),
          shape: context.lumaDecor.pillShape(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.savings_rounded, size: 13, color: luma.accent),
            const SizedBox(width: 5),
            Text(
              groceryBudgetShortLabel(t, budget),
              style: TextStyle(
                color: luma.accent,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The budget panel on a list's page: which pot pays, how much of this
/// period's budget is spent, whether the list still fits, and a button that
/// books the list as an expense from the pot. With no link yet it is a slim
/// prompt to add one.
class GroceryBudgetCard extends StatelessWidget {
  const GroceryBudgetCard({
    super.key,
    required this.listId,
    required this.listName,
    required this.listCents,
    required this.repo,
    required this.finance,
  });

  final int listId;
  final String listName;
  final int listCents;
  final GroceriesRepository repo;
  final FinanceRepository finance;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<GroceryBudget?>(
      stream: repo.watchBudget(listId),
      builder: (context, snap) {
        final budget = snap.data;
        if (budget == null) return _LinkPrompt(onTap: () => _edit(context, null));
        return StreamBuilder<List<Pot>>(
          stream: finance.watchPots(),
          builder: (context, potsSnap) => StreamBuilder<List<FinanceTransaction>>(
            stream: finance.watchTransactions(),
            builder: (context, txSnap) {
              if (!potsSnap.hasData || !txSnap.hasData) {
                return const SizedBox.shrink();
              }
              final pot = potsSnap.data!
                  .where((p) => p.id == budget.potId)
                  .firstOrNull;
              final txns = txSnap.data!;
              final status = GroceryBudgetStatus(
                budgetCents: budget.budgetCents,
                spentCents: potSpentInPeriod(
                  txns,
                  budget.potId,
                  budget.period,
                  DateTime.now(),
                ),
                listCents: listCents,
                potBalanceCents:
                    computeBalances(txns).balanceForPot(budget.potId),
              );
              return _BudgetPanel(
                budget: budget,
                pot: pot,
                status: status,
                onEdit: () => _edit(context, budget),
                onBook: pot == null || listCents <= 0
                    ? null
                    : () => _book(context, pot),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, GroceryBudget? current) =>
      showGroceryBudgetDialog(
        context,
        listId: listId,
        repo: repo,
        finance: finance,
        current: current,
      );

  Future<void> _book(BuildContext context, Pot pot) async {
    final luma = context.luma;
    final t = L.of(context);
    final amount = _euroCents(listCents);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: luma.surface,
        title: Text(
          t.groceriesBudgetBookTitle(amount, pot.name),
          style: TextStyle(color: luma.textPrimary),
        ),
        content: Text(
          t.groceriesBudgetBookBody,
          style: TextStyle(color: luma.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              t.commonCancel,
              style: TextStyle(color: luma.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              t.groceriesBudgetBook,
              style: TextStyle(color: luma.accent),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final categories = await finance.allCategories();
    final groceries =
        categories.where((c) => c.name == 'Groceries').firstOrNull;
    await finance.addTransaction(
      kind: TxnKind.expense,
      amountCents: listCents,
      date: DateTime.now(),
      note: listName,
      potId: pot.id,
      categoryId: groceries?.id,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(t.groceriesBudgetBooked(amount, pot.name))),
    );
  }
}

class _LinkPrompt extends StatelessWidget {
  const _LinkPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LumaCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Icon(Icons.savings_outlined, size: 20, color: luma.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              t.groceriesLinkPotHint,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 12),
          LumaGhostButton(
            label: t.groceriesLinkPot,
            icon: Icons.link_rounded,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

class _BudgetPanel extends StatelessWidget {
  const _BudgetPanel({
    required this.budget,
    required this.pot,
    required this.status,
    required this.onEdit,
    required this.onBook,
  });

  final GroceryBudget budget;
  final Pot? pot;
  final GroceryBudgetStatus status;
  final VoidCallback onEdit;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final potColor = pot == null ? luma.textMuted : Color(pot!.colorValue);
    final over = !status.listFits;
    final weekly = budget.period == GroceryBudgetPeriod.week;

    final budgetCents = status.budgetCents <= 0 ? 1 : status.budgetCents;
    final spentShare = (status.spentCents / budgetCents).clamp(0.0, 1.0);
    final listShare =
        (status.listCents / budgetCents).clamp(0.0, 1.0 - spentShare);

    Widget line(String label, String value, {Color? color, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: color ?? luma.textPrimary,
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        );

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LumaIconBadge(
                icon: pot == null
                    ? Icons.link_off_rounded
                    : materialIcon(pot!.iconCodepoint),
                color: potColor,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      decor.labelText(
                        pot == null
                            ? t.groceriesBudget
                            : '${t.groceriesBudget} · ${pot!.name}',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: decor.labelStyle(
                        TextStyle(
                          color: luma.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      groceryBudgetLabel(t, budget),
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.groceriesBudgetDialogTitle,
                icon: Icon(Icons.tune_rounded, color: luma.textMuted, size: 20),
                onPressed: onEdit,
              ),
            ],
          ),
          if (pot == null) ...[
            const SizedBox(height: 10),
            Text(
              t.groceriesBudgetPotMissing,
              style: TextStyle(color: luma.warning, fontSize: 13),
            ),
          ] else ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(decor.notched ? 0 : 5),
              child: SizedBox(
                height: 10,
                child: ColoredBox(
                  color: luma.background,
                  child: LayoutBuilder(
                    builder: (context, c) => Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: c.maxWidth * spentShare,
                          child: ColoredBox(color: potColor),
                        ),
                        SizedBox(
                          width: c.maxWidth * listShare,
                          child: ColoredBox(
                            color: (over ? luma.danger : potColor)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            line(
              weekly ? t.groceriesBudgetSpentWeek : t.groceriesBudgetSpentMonth,
              _euroCents(status.spentCents),
            ),
            line(t.groceriesBudgetThisList, _euroCents(status.listCents)),
            line(
              over ? t.groceriesBudgetOverLabel : t.groceriesBudgetLeftAfter,
              _euroCents(status.leftAfterListCents.abs()),
              color: over ? luma.danger : luma.success,
              bold: true,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Text(
                  t.groceriesBudgetInPot(
                    pot!.name,
                    _euroCents(status.potBalanceCents),
                  ),
                  style: TextStyle(
                    color: status.potCoversList
                        ? luma.textMuted
                        : luma.warning,
                    fontSize: 12.5,
                  ),
                ),
                LumaGhostButton(
                  label: t.groceriesBudgetBook,
                  icon: Icons.receipt_long_rounded,
                  onTap: onBook,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
