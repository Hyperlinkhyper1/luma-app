import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../finance_scope.dart';
import '../logic/finance_logic.dart';
import '../../settings/settings_scope.dart';
import '../logic/planning.dart';
import '../logic/pots.dart';
import 'finance_form.dart';
import 'lookups.dart';
import 'planning_cards.dart';
import 'pot_actions.dart';
import 'pot_detail_page.dart';
import 'recurring_tab.dart';

const _potColors = <int>[
  0xFF7C5AD9,
  0xFF4CAF50,
  0xFF2196F3,
  0xFFFF9800,
  0xFFE91E63,
  0xFF009688,
  0xFFFFC107,
  0xFF9C27B0,
  0xFF00BCD4,
  0xFFF44336,
  0xFF3F51B5,
  0xFF607D8B,
];

final _potIcons = <int>[
  Icons.savings_rounded.codePoint,
  Icons.home_rounded.codePoint,
  Icons.flight_takeoff_rounded.codePoint,
  Icons.directions_car_rounded.codePoint,
  Icons.school_rounded.codePoint,
  Icons.favorite_rounded.codePoint,
  Icons.shopping_bag_rounded.codePoint,
  Icons.restaurant_rounded.codePoint,
  Icons.fitness_center_rounded.codePoint,
  Icons.pets_rounded.codePoint,
  Icons.card_giftcard_rounded.codePoint,
  Icons.beach_access_rounded.codePoint,
  Icons.phone_android_rounded.codePoint,
  Icons.computer_rounded.codePoint,
];

class PotsTab extends StatelessWidget {
  const PotsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    return StreamData<List<Pot>>(
      stream: repo.watchPots(),
      builder: (context, pots) => StreamData<List<FinanceTransaction>>(
        stream: repo.watchTransactions(),
        builder: (context, txns) => StreamData<List<AllocationRule>>(
          stream: repo.watchAllocationRules(),
          builder: (context, rules) {
            final balances = computeBalances(txns);
            final t = L.of(context);
            final now = DateTime.now();
            final summary = summarizePots(pots, balances.balanceForPot);
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: ListView(
                children: [
                  _PotsSummaryBar(
                    summary: summary,
                    mainCents: balances.mainCents,
                    onNewPot: () => _openEditor(context, repo),
                  ),
                  const SizedBox(height: 16),
                  if (pots.isEmpty)
                    SizedBox(
                      height: 320,
                      child: LumaEmptyState(
                        icon: Icons.savings_rounded,
                        title: t.financePotsEmptyTitle,
                        subtitle: t.financePotsEmptySubtitle,
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth < 300
                            ? constraints.maxWidth
                            : 300.0;
                        return Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            for (final (i, pot) in pots.indexed)
                              SizedBox(
                                width: width,
                                child: _PotCard(
                                  pot: pot,
                                  index: i,
                                  pots: pots,
                                  balances: balances,
                                  activity: potActivity(pot.id, txns, now),
                                  rules: [
                                    for (final r in rules)
                                      if (r.potId == pot.id && r.active) r,
                                  ],
                                  repo: repo,
                                  now: now,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PotsSummaryBar extends StatelessWidget {
  const _PotsSummaryBar({
    required this.summary,
    required this.mainCents,
    required this.onNewPot,
  });

  final PotsSummary summary;
  final int mainCents;
  final VoidCallback onNewPot;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 640;
        final tiles = [
          _SummaryTile(
            label: t.financePotsSummaryInPots,
            value: context.financeMoney.formatCents(summary.totalCents),
            icon: Icons.savings_rounded,
          ),
          _SummaryTile(
            label: t.financePotsSummaryAvailable,
            value: context.financeMoney.formatCents(mainCents),
            icon: Icons.account_balance_wallet_rounded,
            valueColor: mainCents < 0 ? luma.danger : null,
          ),
          _SummaryTile(
            label: t.financePotsSummaryGoals,
            value: summary.goalCount == 0
                ? t.financePotsSummaryNoGoals
                : '${(summary.goalFraction * 100).floor()}%',
            icon: Icons.flag_rounded,
            footer: summary.goalCount == 0
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: summary.goalFraction,
                          minHeight: 5,
                          backgroundColor: luma.surfaceHover,
                          valueColor: AlwaysStoppedAnimation(luma.accent),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t.financePotsSummaryGoalsReached(
                          summary.goalsReached,
                          summary.goalCount,
                        ),
                        style: TextStyle(color: luma.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
          ),
        ];
        final button = LumaPrimaryButton(
          label: t.financePotsNewPot,
          icon: Icons.add_rounded,
          expand: narrow,
          onTap: onNewPot,
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final tile in tiles) ...[tile, const SizedBox(height: 10)],
              button,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final tile in tiles) ...[
              Expanded(child: tile),
              const SizedBox(width: 12),
            ],
            Padding(padding: const EdgeInsets.only(top: 4), child: button),
          ],
        );
      },
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor,
    this.footer,
  });

  final String label;
  final String value;
  final IconData icon;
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: luma.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor ?? luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          ?footer,
        ],
      ),
    );
  }
}

class _PotCard extends StatelessWidget {
  const _PotCard({
    required this.pot,
    required this.index,
    required this.pots,
    required this.balances,
    required this.activity,
    required this.rules,
    required this.repo,
    required this.now,
  });

  final Pot pot;
  final int index;
  final List<Pot> pots;
  final Balances balances;
  final PotActivity activity;
  final List<AllocationRule> rules;
  final FinanceRepository repo;
  final DateTime now;

  int get _balance => balances.balanceForPot(pot.id);

  void _money(BuildContext context, PotMoneyMode mode) => showPotMoneyDialog(
    context,
    repo: repo,
    pot: pot,
    mode: mode,
    pots: pots,
    balances: balances.potCents,
    mainCents: balances.mainCents,
  );

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final color = Color(pot.colorValue);
    final balance = _balance;
    final goal = goalProgress(pot, balance, now);
    final pace = goal == null
        ? null
        : goalPaceLine(goal, activity.monthlyPaceCents, now, t);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => showPotDetail(context, repo: repo, potId: pot.id),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: luma.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  LumaIconBadge(
                    icon: materialIcon(pot.iconCodepoint),
                    color: color,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      pot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _PotMenu(
                    canMove: pots.length > 1,
                    canMoveEarlier: index > 0,
                    canMoveLater: index < pots.length - 1,
                    onSelected: (v) {
                      switch (v) {
                        case 'add':
                          _money(context, PotMoneyMode.add);
                        case 'withdraw':
                          _money(context, PotMoneyMode.withdraw);
                        case 'transfer':
                          _money(context, PotMoneyMode.transfer);
                        case 'autosave':
                          openAllocationEditor(
                            context,
                            repo,
                            pots,
                            potId: pot.id,
                          );
                        case 'earlier':
                          repo.reorderPots(reorderedPotIds(pots, pot.id, -1));
                        case 'later':
                          repo.reorderPots(reorderedPotIds(pots, pot.id, 1));
                        case 'edit':
                          _openEditor(context, repo, pot: pot);
                        case 'delete':
                          _confirmDelete(context, repo, pot);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                t.financePotsBalance,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                context.financeMoney.formatCents(balance),
                style: TextStyle(
                  color: balance < 0 ? luma.danger : luma.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (goal != null) ...[
                const SizedBox(height: 12),
                PotGoalBar(progress: goal, color: color, now: now),
                if (pace != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        pace.warn
                            ? Icons.trending_flat_rounded
                            : Icons.trending_up_rounded,
                        size: 14,
                        color: pace.warn ? luma.warning : luma.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          pace.text,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              if (rules.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in rules)
                      AutoSaveChip(
                        label: autoSaveLabel(context, r, t),
                        color: color,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: PotActionButton(
                      icon: Icons.add_rounded,
                      label: t.commonAdd,
                      color: luma.success,
                      onTap: () => _money(context, PotMoneyMode.add),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PotActionButton(
                      icon: Icons.remove_rounded,
                      label: t.financePotsWithdraw,
                      color: luma.danger,
                      onTap: () => _money(context, PotMoneyMode.withdraw),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PotMenu extends StatelessWidget {
  const _PotMenu({
    required this.canMove,
    required this.canMoveEarlier,
    required this.canMoveLater,
    required this.onSelected,
  });

  final bool canMove;
  final bool canMoveEarlier;
  final bool canMoveLater;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert_rounded, size: 18, color: luma.textMuted),
      color: luma.surface,
      onSelected: onSelected,
      itemBuilder: (context) => [
        _menuItem('add', Icons.add_rounded, t.financePotsAddMoney, luma),
        _menuItem(
          'withdraw',
          Icons.remove_rounded,
          t.financePotsWithdraw,
          luma,
        ),
        if (canMove)
          _menuItem(
            'transfer',
            Icons.swap_horiz_rounded,
            t.financePotsMoveMoney,
            luma,
          ),
        _menuItem(
          'autosave',
          Icons.autorenew_rounded,
          t.financePotsSetUpAutoSave,
          luma,
        ),
        const PopupMenuDivider(),
        _menuItem('edit', Icons.edit_rounded, t.commonEdit, luma),
        if (canMoveEarlier)
          _menuItem(
            'earlier',
            Icons.arrow_back_rounded,
            t.financePotsMoveEarlier,
            luma,
          ),
        if (canMoveLater)
          _menuItem(
            'later',
            Icons.arrow_forward_rounded,
            t.financePotsMoveLater,
            luma,
          ),
        _menuItem(
          'delete',
          Icons.delete_outline_rounded,
          t.commonDelete,
          luma,
          danger: true,
        ),
      ],
    );
  }
}

PopupMenuItem<String> _menuItem(
  String value,
  IconData icon,
  String label,
  LumaPalette luma, {
  bool danger = false,
}) {
  return PopupMenuItem<String>(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 18, color: danger ? luma.danger : luma.textSecondary),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(color: luma.textPrimary)),
      ],
    ),
  );
}

Future<void> _confirmDelete(
  BuildContext context,
  FinanceRepository repo,
  Pot pot,
) async {
  final luma = context.luma;
  final t = L.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: luma.surface,
      title: Text(
        t.financePotsDeleteTitle(pot.name),
        style: TextStyle(color: luma.textPrimary),
      ),
      content: Text(
        t.financePotsDeleteBody,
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
          child: Text(t.commonDelete, style: TextStyle(color: luma.danger)),
        ),
      ],
    ),
  );
  if (ok == true) await repo.deletePot(pot.id);
}

Future<void> _openEditor(
  BuildContext context,
  FinanceRepository repo, {
  Pot? pot,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: context.luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _PotEditor(repo: repo, pot: pot),
      ),
    ),
  );
}

class _PotEditor extends StatefulWidget {
  const _PotEditor({required this.repo, this.pot});
  final FinanceRepository repo;
  final Pot? pot;

  @override
  State<_PotEditor> createState() => _PotEditorState();
}

class _PotEditorState extends State<_PotEditor> {
  late final _money = context.financeMoney;
  late final TextEditingController _name = TextEditingController(
    text: widget.pot?.name ?? '',
  );
  late int _color = widget.pot?.colorValue ?? _potColors.first;
  late int _icon = widget.pot?.iconCodepoint ?? _potIcons.first;
  late final TextEditingController _goal = TextEditingController(
    text: widget.pot?.goalCents == null
        ? ''
        : _money.inputForCents(widget.pot!.goalCents!),
  );
  late DateTime? _goalDate = widget.pot?.goalDate;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _goal.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final goalText = _goal.text.trim();
    final goal = goalText.isEmpty
        ? null
        : _money.parseInput(goalText, originalCents: widget.pot?.goalCents);
    if (goalText.isNotEmpty && (goal == null || goal <= 0)) {
      setState(() => _error = L.of(context).financePotsGoalNotPositive);
      return;
    }
    final int potId;
    if (widget.pot == null) {
      potId = await widget.repo.createPot(
        name: name,
        colorValue: _color,
        iconCodepoint: _icon,
      );
    } else {
      potId = widget.pot!.id;
      await widget.repo.updatePot(
        widget.pot!.copyWith(
          name: name,
          colorValue: _color,
          iconCodepoint: _icon,
        ),
      );
    }
    await widget.repo.setPotGoal(potId, goalCents: goal, goalDate: _goalDate);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.pot == null ? t.financePotsNewPot : t.financePotsEditPot,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            style: TextStyle(color: luma.textPrimary),
            decoration: InputDecoration(
              hintText: t.financePotsNameHint,
              hintStyle: TextStyle(color: luma.textMuted),
              filled: true,
              fillColor: luma.background,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: luma.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: luma.accent),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            t.financePotsColor,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in _potColors)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == c
                            ? luma.textPrimary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            t.financePotsIcon,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final ic in _potIcons)
                GestureDetector(
                  onTap: () => setState(() => _icon = ic),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _icon == ic ? luma.accentSubtle : luma.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _icon == ic ? luma.accent : luma.border,
                      ),
                    ),
                    child: Icon(
                      materialIcon(ic),
                      size: 20,
                      color: _icon == ic ? luma.accent : luma.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FinanceField(
                  label: t.financePotsSavingsGoal,
                  controller: _goal,
                  hint: t.financePotsNoGoal,
                  prefix: '${_money.symbol} ',
                  number: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FinanceDateField(
                  label: t.financePotsReachBy,
                  date: _goalDate,
                  placeholder: t.financePotsAnyTime,
                  onChanged: (d) => setState(() => _goalDate = d),
                  onClear: () => setState(() => _goalDate = null),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: luma.danger, fontSize: 13)),
          ],
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LumaGhostButton(
                label: t.commonCancel,
                onTap: () => Navigator.pop(context),
              ),
              const SizedBox(width: 10),
              LumaPrimaryButton(
                label: widget.pot == null ? t.commonCreate : t.commonSave,
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
