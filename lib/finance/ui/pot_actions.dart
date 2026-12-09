import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../../settings/settings_scope.dart';
import '../logic/planning.dart';
import '../logic/pots.dart';
import 'finance_form.dart';
import 'lookups.dart';

/// What the money dialog does with the amount.
enum PotMoneyMode { add, withdraw, transfer }

/// Label for an auto-save rule, e.g. "€50,00 · Monthly" or "10% · Weekly".
String autoSaveLabel(BuildContext context, AllocationRule rule, L t) {
  final amount = rule.mode == AllocMode.fixed
      ? context.financeMoney.formatCents(rule.valueCents)
      : '${(rule.percentBps / 100).toStringAsFixed(rule.percentBps % 100 == 0 ? 0 : 1)}%';
  final cadence = rule.cadence == Cadence.weekly
      ? t.financeRecurringWeekly
      : t.financeRecurringMonthly;
  return t.financePotsAutoSaveChip(amount, cadence);
}

/// One line on how the pot's recent pace compares with its goal, or null
/// when there is nothing useful to say.
({String text, bool warn})? goalPaceLine(
  GoalProgress progress,
  int monthlyPaceCents,
  DateTime now,
  L t,
) {
  if (progress.reached) return null;
  final projected = projectedGoalDate(progress, monthlyPaceCents, now);
  if (projected == null) return (text: t.financePotsPaceStalled, warn: true);
  final onPace = onPaceForGoal(progress, monthlyPaceCents, now);
  return switch (onPace) {
    true => (text: t.financePotsPaceOnTrack(monthYear(projected)), warn: false),
    false => (text: t.financePotsPaceBehind(monthYear(projected)), warn: true),
    null => (text: t.financePotsPaceProjected(monthYear(projected)), warn: false),
  };
}

/// Asks for an amount and adds it to, takes it out of, or moves it from
/// [pot]. [balances] maps every pot id to its balance; [mainCents] is what
/// is still unallocated.
Future<void> showPotMoneyDialog(
  BuildContext context, {
  required FinanceRepository repo,
  required Pot pot,
  required PotMoneyMode mode,
  required List<Pot> pots,
  required Map<int, int> balances,
  required int mainCents,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: context.luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _PotMoneyForm(
          repo: repo,
          pot: pot,
          mode: mode,
          pots: pots,
          balances: balances,
          mainCents: mainCents,
        ),
      ),
    ),
  );
}

class _PotMoneyForm extends StatefulWidget {
  const _PotMoneyForm({
    required this.repo,
    required this.pot,
    required this.mode,
    required this.pots,
    required this.balances,
    required this.mainCents,
  });

  final FinanceRepository repo;
  final Pot pot;
  final PotMoneyMode mode;
  final List<Pot> pots;
  final Map<int, int> balances;
  final int mainCents;

  @override
  State<_PotMoneyForm> createState() => _PotMoneyFormState();
}

class _PotMoneyFormState extends State<_PotMoneyForm> {
  late final _money = context.financeMoney;
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  late final List<Pot> _targets = [
    for (final p in widget.pots)
      if (p.id != widget.pot.id) p,
  ];
  late int? _targetId = _targets.isEmpty ? null : _targets.first.id;
  String? _error;
  bool _saving = false;
  int? _filledCents;

  int get _balance => widget.balances[widget.pot.id] ?? 0;
  bool get _takesOut => widget.mode != PotMoneyMode.add;
  bool get _requiresReason => widget.mode == PotMoneyMode.withdraw;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _fill(int cents) {
    _filledCents = cents;
    _amount.text = _money.inputForCents(cents);
    setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = L.of(context);
    final cents = _money.parseInput(_amount.text, originalCents: _filledCents);
    if (cents == null || cents <= 0) {
      setState(() => _error = t.financeEntryAmountInvalid);
      return;
    }
    if (_takesOut && cents > _balance) {
      setState(
        () => _error = t.financePotsNotEnough(
          context.financeMoney.formatCents(_balance < 0 ? 0 : _balance),
        ),
      );
      return;
    }
    final reason = _reason.text.trim();
    if (_requiresReason && reason.isEmpty) {
      setState(() => _error = t.financePotsWithdrawReasonRequired);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    switch (widget.mode) {
      case PotMoneyMode.add:
        await widget.repo.allocateToPot(widget.pot.id, cents);
      case PotMoneyMode.withdraw:
        await widget.repo.withdrawFromPot(widget.pot.id, cents, reason: reason);
      case PotMoneyMode.transfer:
        final target = _targets.firstWhere((p) => p.id == _targetId);
        await widget.repo.transferBetweenPots(
          fromPotId: widget.pot.id,
          toPotId: target.id,
          amountCents: cents,
          fromName: widget.pot.name,
          toName: target.name,
        );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final pot = widget.pot;
    final title = switch (widget.mode) {
      PotMoneyMode.add => t.financePotsAddMoneyTitle(pot.name),
      PotMoneyMode.withdraw => t.financePotsWithdrawTitle(pot.name),
      PotMoneyMode.transfer => t.financePotsMoveTitle(pot.name),
    };
    final helper = _takesOut
        ? t.financePotsInThisPot(context.financeMoney.formatCents(_balance))
        : t.financePotsAvailableToAllocate(
            context.financeMoney.formatCents(widget.mainCents),
          );

    final goal = pot.goalCents;
    final toGoal = goal == null ? 0 : goal - _balance;
    final quick = <(String, int)>[
      for (final c in const [1000, 2500, 5000, 10000])
        if (!_takesOut || c < _balance)
          (context.financeMoney.formatCents(c), c),
      if (_takesOut && _balance > 0)
        (
          t.financePotsAll(context.financeMoney.formatCents(_balance)),
          _balance,
        ),
      if (!_takesOut && toGoal > 0)
        (
          t.financePotsFillGoal(context.financeMoney.formatCents(toGoal)),
          toGoal,
        ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LumaIconBadge(
                icon: materialIcon(pot.iconCodepoint),
                color: Color(pot.colorValue),
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (widget.mode == PotMoneyMode.transfer) ...[
            const SizedBox(height: 18),
            Text(
              t.financePotsMoveTo,
              style: TextStyle(color: luma.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _targets)
                  _TargetChip(
                    pot: p,
                    selected: p.id == _targetId,
                    onTap: () => setState(() => _targetId = p.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          FinanceField(
            label: t.financePotsAmount,
            controller: _amount,
            hint: '0,00',
            prefix: '${_money.symbol} ',
            number: true,
          ),
          const SizedBox(height: 6),
          Text(helper, style: TextStyle(color: luma.textMuted, fontSize: 12)),
          if (quick.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, cents) in quick)
                  ActionChip(
                    label: Text(label),
                    labelStyle: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 12,
                    ),
                    backgroundColor: luma.background,
                    side: BorderSide(color: luma.border),
                    onPressed: () => _fill(cents),
                  ),
              ],
            ),
          ],
          if (_requiresReason) ...[
            const SizedBox(height: 12),
            FinanceField(
              label: t.financePotsWithdrawReason,
              controller: _reason,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: luma.danger, fontSize: 13)),
          ],
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: [
              LumaGhostButton(
                label: t.commonCancel,
                onTap: () => Navigator.pop(context),
              ),
              LumaPrimaryButton(
                label: switch (widget.mode) {
                  PotMoneyMode.add => t.commonAdd,
                  PotMoneyMode.withdraw => t.financePotsWithdraw,
                  PotMoneyMode.transfer => t.financePotsMove,
                },
                icon: switch (widget.mode) {
                  PotMoneyMode.add => Icons.add_rounded,
                  PotMoneyMode.withdraw => Icons.remove_rounded,
                  PotMoneyMode.transfer => Icons.swap_horiz_rounded,
                },
                loading: _saving,
                onTap: _saving ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TargetChip extends StatelessWidget {
  const _TargetChip({
    required this.pot,
    required this.selected,
    required this.onTap,
  });

  final Pot pot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = Color(pot.colorValue);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.16) : luma.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? color : luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(materialIcon(pot.iconCodepoint), size: 16, color: color),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  pot.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small text-and-icon button used on pot cards and the pot detail view.
class PotActionButton extends StatelessWidget {
  const PotActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final c = color ?? luma.textSecondary;
    return Material(
      color: luma.background,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: c),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill showing one auto-save rule.
class AutoSaveChip extends StatelessWidget {
  const AutoSaveChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.autorenew_rounded, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
