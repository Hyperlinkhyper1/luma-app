import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../finance_scope.dart';
import '../../settings/settings_scope.dart';
import '../logic/planning.dart';
import 'finance_form.dart';

/// Loans and IOUs: what's left on each, a payoff projection, and a payment
/// log. Debts count toward net worth on the overview.
class DebtsTab extends StatelessWidget {
  const DebtsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    return StreamData<List<Debt>>(
      stream: repo.watchDebts(),
      builder: (context, debts) => StreamData<List<DebtPayment>>(
        stream: repo.watchDebtPayments(),
        builder: (context, payments) =>
            _DebtsBody(repo: repo, debts: debts, payments: payments),
      ),
    );
  }
}

class _DebtsBody extends StatelessWidget {
  const _DebtsBody({
    required this.repo,
    required this.debts,
    required this.payments,
  });

  final FinanceRepository repo;
  final List<Debt> debts;
  final List<DebtPayment> payments;

  void _add(BuildContext context, [DebtDirection? direction]) =>
      showFinanceDialog<void>(
        context,
        _DebtEditor(repo: repo, initialDirection: direction),
      );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final now = DateTime.now();
    final owe = _SideTotals(), owed = _SideTotals();
    DateTime? debtFreeBy;
    var payoffKnown = true;
    final open = <Debt>[], settled = <Debt>[];
    final balances = <int, int>{};
    for (final d in debts) {
      final balance = debtBalanceCents(d, payments);
      balances[d.id] = balance;
      final side = d.direction == DebtDirection.owe ? owe : owed;
      side.add(d.principalCents, balance);
      if (balance <= 0) {
        settled.add(d);
        continue;
      }
      open.add(d);
      if (d.direction != DebtDirection.owe) continue;
      final p = d.monthlyPaymentCents <= 0
          ? null
          : projectPayoff(
              balanceCents: balance,
              interestBps: d.interestBps,
              monthlyPaymentCents: d.monthlyPaymentCents,
              from: now,
            );
      if (p == null) {
        payoffKnown = false;
      } else if (debtFreeBy == null || p.payoffDate.isAfter(debtFreeBy)) {
        debtFreeBy = p.payoffDate;
      }
    }
    open.sort((a, b) => balances[b.id]!.compareTo(balances[a.id]!));

    final String? netFooter;
    if (owe.count == 0) {
      netFooter = null;
    } else if (owe.open == 0) {
      netFooter = t.financeDebtsDebtFree;
    } else if (payoffKnown && debtFreeBy != null) {
      netFooter = t.financeDebtsDebtFreeBy(monthYear(debtFreeBy));
    } else {
      netFooter = null;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          _DebtsSummaryBar(
            owe: owe,
            owed: owed,
            netFooter: netFooter,
            onAdd: () => _add(context),
          ),
          const SizedBox(height: 20),
          if (debts.isEmpty)
            SizedBox(
              height: 360,
              child: LumaEmptyState(
                icon: Icons.handshake_rounded,
                title: t.financeDebtsEmpty,
                subtitle: t.financeDebtsEmptySubtitle,
                action: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    // The ghost button centers its label, which makes it fill
                    // whatever width it is given; size it to the label.
                    IntrinsicWidth(
                      child: LumaGhostButton(
                        label: t.financeDebtsIOwe,
                        icon: Icons.account_balance_rounded,
                        onTap: () => _add(context, DebtDirection.owe),
                      ),
                    ),
                    IntrinsicWidth(
                      child: LumaGhostButton(
                        label: t.financeDebtsOwedToMe,
                        icon: Icons.volunteer_activism_rounded,
                        onTap: () => _add(context, DebtDirection.owed),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            _DebtGrid(repo: repo, debts: open, payments: payments),
            if (settled.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionLabel(
                label: t.financeDebtsSettledSection,
                count: settled.length,
              ),
              const SizedBox(height: 10),
              _DebtGrid(repo: repo, debts: settled, payments: payments),
            ],
          ],
        ],
      ),
    );
  }
}

/// Running totals for one direction (what you owe, or what's owed to you).
class _SideTotals {
  int count = 0, open = 0, principal = 0, outstanding = 0;

  void add(int principalCents, int balanceCents) {
    count++;
    principal += principalCents;
    if (balanceCents > 0) {
      open++;
      outstanding += balanceCents;
    }
  }

  double get paidFraction => principal <= 0
      ? 0
      : (1 - outstanding / principal).clamp(0.0, 1.0).toDouble();
}

class _DebtsSummaryBar extends StatelessWidget {
  const _DebtsSummaryBar({
    required this.owe,
    required this.owed,
    required this.netFooter,
    required this.onAdd,
  });

  final _SideTotals owe;
  final _SideTotals owed;
  final String? netFooter;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final net = owed.outstanding - owe.outstanding;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 640;
        final tiles = [
          _SummaryTile(
            label: t.financeYouOwe,
            value: context.financeMoney.formatCents(owe.outstanding),
            icon: Icons.account_balance_rounded,
            accent: luma.danger,
            valueColor: owe.outstanding > 0 ? luma.danger : null,
            totals: owe,
          ),
          _SummaryTile(
            label: t.financeOwedToYou,
            value: context.financeMoney.formatCents(owed.outstanding),
            icon: Icons.volunteer_activism_rounded,
            accent: luma.success,
            valueColor: owed.outstanding > 0 ? luma.success : null,
            totals: owed,
          ),
          _SummaryTile(
            label: t.financeDebtsNet,
            value: net == 0
                ? context.financeMoney.formatCents(0)
                : context.financeMoney.formatSignedCents(net),
            icon: Icons.balance_rounded,
            accent: luma.accent,
            valueColor: net == 0
                ? null
                : (net > 0 ? luma.success : luma.danger),
            note: netFooter,
          ),
        ];
        final button = LumaPrimaryButton(
          label: t.financeAddDebt,
          icon: Icons.add_rounded,
          expand: narrow,
          onTap: onAdd,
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
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final tile in tiles) ...[
                Expanded(child: tile),
                const SizedBox(width: 12),
              ],
              Align(alignment: Alignment.topCenter, child: button),
            ],
          ),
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
    required this.accent,
    this.valueColor,
    this.totals,
    this.note,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color? valueColor;
  final _SideTotals? totals;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final side = totals;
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
              LumaIconBadge(icon: icon, color: accent, size: 26),
              const SizedBox(width: 8),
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
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor ?? luma.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (side != null && side.count > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: side.paidFraction,
                minHeight: 5,
                backgroundColor: luma.surfaceHover,
                valueColor: AlwaysStoppedAnimation(accent),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t.financeDebtsOpenSummary(
                side.open,
                (side.paidFraction * 100).floor(),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 11),
            ),
          ],
          if (note != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.event_available_rounded, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.count});
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            color: luma.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: luma.surfaceHover,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$count',
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Divider(color: luma.border, height: 1)),
      ],
    );
  }
}

/// Debt cards laid out in as many columns as fit, so a wide window doesn't
/// stretch one card across the whole screen.
class _DebtGrid extends StatelessWidget {
  const _DebtGrid({
    required this.repo,
    required this.debts,
    required this.payments,
  });

  final FinanceRepository repo;
  final List<Debt> debts;
  final List<DebtPayment> payments;

  @override
  Widget build(BuildContext context) {
    const spacing = 12.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 460).floor().clamp(1, 3);
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final d in debts)
              SizedBox(
                width: width,
                child: _DebtCard(
                  repo: repo,
                  debt: d,
                  payments: payments.where((p) => p.debtId == d.id).toList(),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.repo,
    required this.debt,
    required this.payments,
  });

  final FinanceRepository repo;
  final Debt debt;
  final List<DebtPayment> payments;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final balance = debtBalanceCents(debt, payments);
    final owe = debt.direction == DebtDirection.owe;
    final settled = balance <= 0;
    final color = owe ? luma.danger : luma.success;
    final paidFraction = debt.principalCents <= 0
        ? 1.0
        : (1 - balance / debt.principalCents).clamp(0.0, 1.0);

    final String outlook;
    Color outlookColor = luma.textMuted;
    if (settled) {
      outlook = owe ? t.financePaidOff : t.financeFullyRepaid;
      outlookColor = luma.success;
    } else if (debt.monthlyPaymentCents <= 0) {
      outlook = t.financeDebtsSetMonthlyPayment;
    } else {
      final p = projectPayoff(
        balanceCents: balance,
        interestBps: debt.interestBps,
        monthlyPaymentCents: debt.monthlyPaymentCents,
        from: DateTime.now(),
      );
      if (p == null) {
        outlook = t.financeDebtsDoesNotCoverInterest(
          context.financeMoney.formatCents(debt.monthlyPaymentCents),
        );
        outlookColor = luma.danger;
      } else {
        final interest = p.totalInterestCents > 0
            ? ' · ${t.financeDebtsInterest(context.financeMoney.formatCents(p.totalInterestCents))}'
            : '';
        outlook = t.financeDebtsPayoffOutlook(
          owe ? t.financePaidOff : t.financeRepaid,
          monthYear(p.payoffDate),
          p.months,
          interest,
        );
      }
    }

    final metaLine = [
      owe ? t.financeYouOwe : t.financeOwedToYou,
      if (debt.interestBps > 0)
        t.financeDebtsInterestRate((debt.interestBps / 100).toStringAsFixed(2)),
      if (debt.monthlyPaymentCents > 0)
        t.financeDebtsMonthlyAmount(
          context.financeMoney.formatCents(debt.monthlyPaymentCents),
        ),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 460;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  LumaIconBadge(
                    icon: owe
                        ? Icons.account_balance_rounded
                        : Icons.volunteer_activism_rounded,
                    color: settled ? luma.textMuted : color,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          debt.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (!narrow)
                          Text(
                            metaLine,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        context.financeMoney.formatCents(
                          balance < 0 ? 0 : balance,
                        ),
                        style: TextStyle(
                          color: settled ? luma.textMuted : luma.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        t.financeDebtsOfTotal(
                          context.financeMoney.formatCents(debt.principalCents),
                        ),
                        style: TextStyle(color: luma.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: luma.textMuted,
                    ),
                    color: luma.surface,
                    onSelected: (v) => _onMenu(context, v, balance),
                    itemBuilder: (context) => [
                      _item(
                        'pay',
                        Icons.payments_rounded,
                        owe
                            ? t.financeDebtsLogPayment
                            : t.financeDebtsLogRepayment,
                        luma,
                      ),
                      _item(
                        'adjust',
                        Icons.tune_rounded,
                        t.financeDebtsUpdateBalance,
                        luma,
                      ),
                      _item(
                        'history',
                        Icons.history_rounded,
                        t.financeDebtsPaymentHistory,
                        luma,
                      ),
                      _item(
                        'edit',
                        Icons.edit_rounded,
                        t.financeEntryEdit,
                        luma,
                      ),
                      _item(
                        'delete',
                        Icons.delete_outline_rounded,
                        t.commonDelete,
                        luma,
                        danger: true,
                      ),
                    ],
                  ),
                ],
              ),
              if (narrow) ...[
                const SizedBox(height: 6),
                Text(
                  metaLine,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: paidFraction,
                  minHeight: 6,
                  backgroundColor: luma.surfaceHover,
                  valueColor: AlwaysStoppedAnimation(
                    settled ? luma.success : luma.accent,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                owe
                    ? t.financeDebtsProgressPaid(
                        '${(paidFraction * 100).floor()}',
                        outlook,
                      )
                    : t.financeDebtsProgressRepaid(
                        '${(paidFraction * 100).floor()}',
                        outlook,
                      ),
                style: TextStyle(color: outlookColor, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _onMenu(BuildContext context, String action, int balance) async {
    switch (action) {
      case 'pay':
        await showFinanceDialog<void>(
          context,
          _PaymentEditor(
            repo: repo,
            debt: debt,
            suggestedCents: debt.monthlyPaymentCents,
          ),
        );
      case 'adjust':
        await showFinanceDialog<void>(
          context,
          _AdjustEditor(repo: repo, debt: debt, current: balance),
        );
      case 'history':
        await showFinanceDialog<void>(
          context,
          _History(repo: repo, debt: debt, payments: payments),
          maxWidth: 480,
        );
      case 'edit':
        await showFinanceDialog<void>(
          context,
          _DebtEditor(repo: repo, debt: debt),
        );
      case 'delete':
        final ok = await confirmFinanceDelete(
          context,
          L.of(context).financeDebtsDeleteTitle(debt.name),
          L.of(context).financeDebtsDeleteMessage,
        );
        if (ok) await repo.deleteDebt(debt.id);
    }
  }
}

PopupMenuItem<String> _item(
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

class _DebtEditor extends StatefulWidget {
  const _DebtEditor({required this.repo, this.debt, this.initialDirection});
  final FinanceRepository repo;
  final Debt? debt;
  final DebtDirection? initialDirection;

  @override
  State<_DebtEditor> createState() => _DebtEditorState();
}

class _DebtEditorState extends State<_DebtEditor> {
  late final _money = context.financeMoney;
  late final _name = TextEditingController(text: widget.debt?.name ?? '');
  late final _principal = TextEditingController(
    text: widget.debt == null
        ? ''
        : _money.inputForCents(widget.debt!.principalCents),
  );
  late final _interest = TextEditingController(
    text: (widget.debt?.interestBps ?? 0) == 0
        ? ''
        : (widget.debt!.interestBps / 100).toString().replaceAll('.', ','),
  );
  late final _monthly = TextEditingController(
    text: (widget.debt?.monthlyPaymentCents ?? 0) == 0
        ? ''
        : _money.inputForCents(widget.debt!.monthlyPaymentCents),
  );
  late final _note = TextEditingController(text: widget.debt?.note ?? '');
  late DebtDirection _direction =
      widget.debt?.direction ??
      widget.initialDirection ??
      DebtDirection.owe;
  late DateTime _start = widget.debt?.startDate ?? DateTime.now();
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _principal, _interest, _monthly, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final principal = _money.parseInput(
      _principal.text,
      originalCents: widget.debt?.principalCents,
    );
    final interestText = _interest.text.trim().replaceAll(',', '.');
    final interest = interestText.isEmpty ? 0.0 : double.tryParse(interestText);
    final monthlyText = _monthly.text.trim();
    final monthly = monthlyText.isEmpty
        ? 0
        : _money.parseInput(
            monthlyText,
            originalCents: widget.debt?.monthlyPaymentCents,
          );
    if (name.isEmpty || principal == null || principal <= 0) {
      setState(() => _error = L.of(context).financeDebtsNameAmountRequired);
      return;
    }
    if (interest == null || interest < 0 || monthly == null || monthly < 0) {
      setState(() => _error = L.of(context).financeDebtsNumbersRequired);
      return;
    }
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final bps = (interest * 100).round();
    final existing = widget.debt;
    if (existing == null) {
      await widget.repo.createDebt(
        DebtsCompanion.insert(
          name: name,
          direction: _direction,
          principalCents: principal,
          interestBps: Value(bps),
          monthlyPaymentCents: Value(monthly),
          startDate: _start,
          note: Value(note),
        ),
      );
    } else {
      await widget.repo.updateDebt(
        existing.copyWith(
          name: name,
          direction: _direction,
          principalCents: principal,
          interestBps: bps,
          monthlyPaymentCents: monthly,
          startDate: _start,
          note: Value(note),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return FinanceDialogScaffold(
      title: widget.debt == null ? t.financeAddDebt : t.financeEditDebt,
      confirmLabel: widget.debt == null ? t.commonAdd : t.commonSave,
      onConfirm: _save,
      error: _error,
      children: [
        LumaSegmentedTabs(
          tabs: [t.financeDebtsIOwe, t.financeDebtsOwedToMe],
          selectedIndex: _direction == DebtDirection.owe ? 0 : 1,
          onSelect: (i) => setState(
            () => _direction = i == 0 ? DebtDirection.owe : DebtDirection.owed,
          ),
        ),
        const SizedBox(height: 14),
        FinanceField(
          label: L.of(context).commonName,
          controller: _name,
          autofocus: widget.debt == null,
          hint: _direction == DebtDirection.owe
              ? t.financeDebtsNameHintOwe
              : t.financeDebtsNameHintOwed,
        ),
        const SizedBox(height: 12),
        FinanceField(
          label: L.of(context).financeDebtsOriginalAmount,
          controller: _principal,
          hint: '0,00',
          prefix: '${_money.symbol} ',
          number: true,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: FinanceField(
                label: L.of(context).financeDebtsInterestOptional,
                controller: _interest,
                hint: '0',
                suffix: t.financeDebtsPerYear,
                number: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FinanceField(
                label: L.of(context).financeDebtsMonthlyPayment,
                controller: _monthly,
                hint: '0,00',
                prefix: '${_money.symbol} ',
                number: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FinanceDateField(
          label: L.of(context).financeDebtsStarted,
          date: _start,
          onChanged: (d) => setState(() => _start = d),
        ),
        const SizedBox(height: 12),
        FinanceField(
          label: L.of(context).financeNoteOptional,
          controller: _note,
        ),
      ],
    );
  }
}

class _PaymentEditor extends StatefulWidget {
  const _PaymentEditor({
    required this.repo,
    required this.debt,
    required this.suggestedCents,
  });
  final FinanceRepository repo;
  final Debt debt;
  final int suggestedCents;

  @override
  State<_PaymentEditor> createState() => _PaymentEditorState();
}

class _PaymentEditorState extends State<_PaymentEditor> {
  late final _money = context.financeMoney;
  late final _amount = TextEditingController(
    text: widget.suggestedCents == 0
        ? ''
        : _money.inputForCents(widget.suggestedCents),
  );
  DateTime _date = DateTime.now();
  bool _book = true;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = _money.parseInput(
      _amount.text,
      originalCents: widget.suggestedCents,
    );
    if (cents == null || cents <= 0) {
      setState(() => _error = L.of(context).financeDebtsAmountAboveZero);
      return;
    }
    await widget.repo.addDebtPayment(
      debt: widget.debt,
      amountCents: cents,
      date: _date,
      bookInLedger: _book,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final owe = widget.debt.direction == DebtDirection.owe;
    return FinanceDialogScaffold(
      title: owe
          ? L.of(context).financeDebtsPaymentOn(widget.debt.name)
          : L.of(context).financeDebtsRepaymentFrom(widget.debt.name),
      confirmLabel: L.of(context).financeDebtsLog,
      onConfirm: _save,
      error: _error,
      children: [
        FinanceField(
          label: L.of(context).commonAmount,
          controller: _amount,
          autofocus: true,
          hint: '0,00',
          prefix: '${_money.symbol} ',
          number: true,
        ),
        const SizedBox(height: 12),
        FinanceDateField(
          label: L.of(context).commonDate,
          date: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 8),
        FinanceCheckRow(
          value: _book,
          onChanged: (v) => setState(() => _book = v),
          label: owe
              ? L.of(context).financeDebtsBookExpense
              : L.of(context).financeDebtsBookIncome,
        ),
      ],
    );
  }
}

class _AdjustEditor extends StatefulWidget {
  const _AdjustEditor({
    required this.repo,
    required this.debt,
    required this.current,
  });
  final FinanceRepository repo;
  final Debt debt;
  final int current;

  @override
  State<_AdjustEditor> createState() => _AdjustEditorState();
}

class _AdjustEditorState extends State<_AdjustEditor> {
  late final _money = context.financeMoney;
  late final _amount = TextEditingController(
    text: widget.current <= 0 ? '0' : _money.inputForCents(widget.current),
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = _money.parseInput(
      _amount.text,
      originalCents: widget.current > 0 ? widget.current : null,
    );
    if (cents == null || cents < 0) {
      setState(() => _error = L.of(context).financeDebtsEnterBalance);
      return;
    }
    await widget.repo.adjustDebtBalance(widget.debt, cents);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return FinanceDialogScaffold(
      title: L.of(context).financeDebtsUpdateBalance,
      confirmLabel: L.of(context).commonSave,
      onConfirm: _save,
      error: _error,
      children: [
        Text(
          L.of(context).financeDebtsAdjustExplainer,
          style: TextStyle(color: luma.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        FinanceField(
          label: L.of(context).financeDebtsCurrentBalance,
          controller: _amount,
          autofocus: true,
          prefix: '${_money.symbol} ',
          number: true,
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({
    required this.repo,
    required this.debt,
    required this.payments,
  });
  final FinanceRepository repo;
  final Debt debt;
  final List<DebtPayment> payments;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            L.of(context).financeDebtsHistoryTitle(debt.name),
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          if (payments.isEmpty)
            Text(
              L.of(context).financeDebtsNoPayments,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in payments)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        p.note ??
                            (p.transactionId != null
                                ? L.of(context).financeDebtsPaymentBooked
                                : L.of(context).financeDebtsPayment),
                        style: TextStyle(color: luma.textPrimary),
                      ),
                      subtitle: Text(
                        longDate(p.date),
                        style: TextStyle(color: luma.textMuted),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.financeMoney.formatSignedCents(
                              -p.amountCents,
                            ),
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          IconButton(
                            tooltip: L.of(context).commonDelete,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: luma.textMuted,
                            ),
                            onPressed: () async {
                              await repo.deleteDebtPayment(p);
                              if (context.mounted) Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: LumaGhostButton(
              label: L.of(context).commonClose,
              onTap: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
