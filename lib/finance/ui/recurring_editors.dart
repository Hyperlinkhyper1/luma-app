import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import 'finance_form.dart';
import 'finance_pickers.dart';

/// Opens the editor for a recurring entry: a new one, or [existing] to change.
Future<void> openRecurringEditor(
  BuildContext context,
  FinanceRepository repo,
  List<Pot> pots,
  List<Category> categories, {
  RecurringRule? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _EditorDialog(
      child: _RecurringEditor(
        repo: repo,
        pots: pots,
        categories: categories,
        existing: existing,
      ),
    ),
  );
}

/// Opens the editor for an auto-allocation rule: a new one with [potId]
/// picked when it is given, or [existing] to change.
Future<void> openAllocationEditor(
  BuildContext context,
  FinanceRepository repo,
  List<Pot> pots, {
  int? potId,
  AllocationRule? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _EditorDialog(
      child: _AllocationEditor(
        repo: repo,
        pots: pots,
        potId: potId,
        existing: existing,
      ),
    ),
  );
}

/// Asks before a rule is deleted. Entries it already booked stay.
Future<bool> confirmDeleteRule(BuildContext context, String name) async {
  final t = L.of(context);
  final luma = context.luma;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: luma.surface,
      title: Text(
        t.financeRecurringDeleteTitle(name),
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Text(
        t.financeRecurringDeleteBody,
        style: TextStyle(color: luma.textSecondary, fontSize: 13),
      ),
      actions: [
        LumaGhostButton(
          label: t.commonCancel,
          onTap: () => Navigator.pop(ctx, false),
        ),
        LumaPrimaryButton(
          label: t.commonDelete,
          icon: Icons.delete_outline_rounded,
          onTap: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _EditorDialog extends StatelessWidget {
  const _EditorDialog({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.luma.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(child: child),
      ),
    );
  }
}

class _RecurringEditor extends StatefulWidget {
  const _RecurringEditor({
    required this.repo,
    required this.pots,
    required this.categories,
    this.existing,
  });
  final FinanceRepository repo;
  final List<Pot> pots;
  final List<Category> categories;
  final RecurringRule? existing;

  @override
  State<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<_RecurringEditor> {
  late final _money = context.financeMoney;
  late final RecurringRule? _old = widget.existing;
  late final _name = TextEditingController(text: _old?.name ?? '');
  late final _amount = TextEditingController(
    text: _old == null ? '' : _money.inputForCents(_old.amountCents),
  );
  late TxnKind _kind = _old?.kind ?? TxnKind.expense;
  late Cadence _cadence = _old?.cadence ?? Cadence.monthly;
  late DateTime _firstDue = _old?.nextDue ?? DateTime.now();
  late int? _potId = _knownPot(_old?.potId);
  late int? _categoryId = _knownCategory(_old?.categoryId);
  late List<Category> _categories = [...widget.categories];
  late bool _isBill = _old?.isBill ?? false;
  late final _reminderDays = TextEditingController(
    text: '${_old?.reminderDaysBefore ?? 7}',
  );
  String? _error;

  int? _knownPot(int? id) => widget.pots.any((p) => p.id == id) ? id : null;
  int? _knownCategory(int? id) =>
      widget.categories.any((c) => c.id == id) ? id : null;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _reminderDays.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = L.of(context);
    final name = _name.text.trim();
    final cents = _money.parseInput(
      _amount.text,
      originalCents: _old?.amountCents,
    );
    if (name.isEmpty || cents == null || cents <= 0) {
      setState(() => _error = t.financeRecurringEnterNameAndAmount);
      return;
    }
    final isBill = _kind == TxnKind.expense && _isBill;
    var reminderDays = _old?.reminderDaysBefore ?? 7;
    if (isBill) {
      final parsed = int.tryParse(_reminderDays.text.trim());
      if (parsed == null || parsed < 0) {
        setState(() => _error = t.financeRecurringInvalidReminder);
        return;
      }
      reminderDays = parsed;
    }
    final old = _old;
    if (old == null) {
      await widget.repo.createRecurring(
        RecurringRulesCompanion.insert(
          name: name,
          kind: _kind,
          amountCents: cents,
          cadence: _cadence,
          nextDue: _firstDue,
          potId: Value(_potId),
          categoryId: Value(_categoryId),
          isBill: Value(isBill),
          reminderDaysBefore: Value(reminderDays),
        ),
      );
    } else {
      await widget.repo.updateRecurring(
        old.id,
        RecurringRulesCompanion(
          name: Value(name),
          kind: Value(_kind),
          amountCents: Value(cents),
          cadence: Value(_cadence),
          nextDue: Value(_firstDue),
          potId: Value(_potId),
          categoryId: Value(_categoryId),
          isBill: Value(isBill),
          reminderDaysBefore: Value(reminderDays),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final isExpense = _kind == TxnKind.expense;
    final editing = _old != null;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EditorTitle(
            icon: isExpense
                ? Icons.autorenew_rounded
                : Icons.south_west_rounded,
            color: isExpense ? luma.danger : luma.success,
            text: editing
                ? t.financeRecurringEditEntry
                : t.financeRecurringNewEntry,
          ),
          const SizedBox(height: 16),
          LumaSegmentedTabs(
            tabs: [t.financeRecurringFixedCost, t.financeRecurringFixedIncome],
            selectedIndex: isExpense ? 0 : 1,
            onSelect: (i) => setState(
              () => _kind = i == 0 ? TxnKind.expense : TxnKind.income,
            ),
          ),
          const SizedBox(height: 16),
          _editorField(
            luma,
            t.commonName,
            _name,
            hint: t.financeRecurringNameHint,
          ),
          const SizedBox(height: 12),
          _editorField(
            luma,
            t.commonAmount,
            _amount,
            hint: '0,00',
            prefix: '${_money.symbol} ',
            number: true,
          ),
          const SizedBox(height: 12),
          _label(luma, t.financeRecurringRepeats),
          _CadenceToggle(
            cadence: _cadence,
            onChanged: (c) => setState(() => _cadence = c),
          ),
          const SizedBox(height: 12),
          _label(
            luma,
            editing ? t.financeRecurringNextDue : t.financeRecurringFirstDue,
          ),
          _DateRow(
            date: _firstDue,
            onChanged: (d) => setState(() => _firstDue = d),
          ),
          const SizedBox(height: 12),
          _label(luma, t.financeRecurringPotOptional),
          FinancePotPicker(
            pots: widget.pots,
            value: _potId,
            emptyLabel: isExpense
                ? t.financeRecurringFromMain
                : t.financeRecurringToMain,
            onChanged: (v) => setState(() => _potId = v),
          ),
          const SizedBox(height: 12),
          _label(luma, t.financeRecurringCategoryOptional),
          FinanceCategoryPicker(
            categories: _categories,
            value: _categoryId,
            emptyLabel: t.financeRecurringNoCategory,
            repo: widget.repo,
            onCreated: (c) => setState(
              () => _categories = [..._categories, c]
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                ),
            ),
            onChanged: (v) => setState(() => _categoryId = v),
          ),
          if (isExpense) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _isBill = !_isBill),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Checkbox(
                      value: _isBill,
                      onChanged: (v) => setState(() => _isBill = v ?? false),
                      activeColor: luma.accent,
                    ),
                    Expanded(
                      child: Text(
                        t.financeRecurringTreatAsBill,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_isBill) ...[
              const SizedBox(height: 8),
              _editorField(
                luma,
                t.financeRecurringRemindDays,
                _reminderDays,
                hint: '7',
                number: true,
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: luma.danger, fontSize: 13)),
          ],
          const SizedBox(height: 20),
          _editorActions(context, _save, editing ? t.commonSave : t.commonAdd),
        ],
      ),
    );
  }
}

class _AllocationEditor extends StatefulWidget {
  const _AllocationEditor({
    required this.repo,
    required this.pots,
    this.potId,
    this.existing,
  });
  final FinanceRepository repo;
  final List<Pot> pots;
  final int? potId;
  final AllocationRule? existing;

  @override
  State<_AllocationEditor> createState() => _AllocationEditorState();
}

class _AllocationEditorState extends State<_AllocationEditor> {
  late final _money = context.financeMoney;
  late final AllocationRule? _old = widget.existing;
  late int _potId = _pickPot();
  late AllocMode _mode = _old?.mode ?? AllocMode.fixed;
  late Cadence _cadence = _old?.cadence ?? Cadence.monthly;
  late DateTime _firstDue = _old?.nextDue ?? DateTime.now();
  late final _value = TextEditingController(text: _initialValue());
  String? _error;

  int _pickPot() {
    final wanted = _old?.potId ?? widget.potId;
    return widget.pots.any((p) => p.id == wanted)
        ? wanted!
        : widget.pots.first.id;
  }

  String _initialValue() {
    final old = _old;
    if (old == null) return '';
    if (old.mode == AllocMode.fixed) {
      return _money.inputForCents(old.valueCents);
    }
    final pct = old.percentBps / 100;
    return pct.toStringAsFixed(old.percentBps % 100 == 0 ? 0 : 2);
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = L.of(context);
    int valueCents = 0;
    int percentBps = 0;
    if (_mode == AllocMode.fixed) {
      final old = _old;
      final cents = _money.parseInput(
        _value.text,
        originalCents: old?.mode == AllocMode.fixed ? old!.valueCents : null,
      );
      if (cents == null || cents <= 0) {
        setState(() => _error = t.financeRecurringEnterValidAmount);
        return;
      }
      valueCents = cents;
    } else {
      final pct = double.tryParse(_value.text.replaceAll(',', '.'));
      if (pct == null || pct <= 0 || pct > 100) {
        setState(() => _error = t.financeRecurringPercentRange);
        return;
      }
      percentBps = (pct * 100).round();
    }
    final old = _old;
    if (old == null) {
      await widget.repo.createAllocationRule(
        AllocationRulesCompanion.insert(
          potId: _potId,
          mode: _mode,
          cadence: _cadence,
          nextDue: _firstDue,
          valueCents: Value(valueCents),
          percentBps: Value(percentBps),
        ),
      );
    } else {
      await widget.repo.updateAllocationRule(
        old.id,
        AllocationRulesCompanion(
          potId: Value(_potId),
          mode: Value(_mode),
          cadence: Value(_cadence),
          nextDue: Value(_firstDue),
          valueCents: Value(valueCents),
          percentBps: Value(percentBps),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final editing = _old != null;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EditorTitle(
            icon: Icons.savings_rounded,
            color: luma.accent,
            text: editing
                ? t.financeRecurringEditRule
                : t.financeRecurringNewRule,
          ),
          const SizedBox(height: 16),
          _label(luma, t.financeRecurringPot),
          FinancePotPicker(
            pots: widget.pots,
            value: _potId,
            emptyLabel: t.financeRecurringPot,
            allowEmpty: false,
            onChanged: (v) {
              if (v != null) setState(() => _potId = v);
            },
          ),
          const SizedBox(height: 12),
          _label(luma, t.financeRecurringAmountType),
          LumaSegmentedTabs(
            tabs: [
              t.financeRecurringFixedEuro,
              t.financeRecurringPercentOfBalance,
            ],
            selectedIndex: _mode == AllocMode.fixed ? 0 : 1,
            onSelect: (i) => setState(
              () => _mode = i == 0 ? AllocMode.fixed : AllocMode.percent,
            ),
          ),
          const SizedBox(height: 12),
          _editorField(
            luma,
            _mode == AllocMode.fixed
                ? t.financeRecurringAmountPerPeriod
                : t.financeRecurringPercent,
            _value,
            hint: _mode == AllocMode.fixed
                ? '0,00'
                : t.financeRecurringPercentHint,
            prefix: _mode == AllocMode.fixed ? '${_money.symbol} ' : null,
            number: true,
          ),
          const SizedBox(height: 12),
          _label(luma, t.financeRecurringRepeats),
          _CadenceToggle(
            cadence: _cadence,
            onChanged: (c) => setState(() => _cadence = c),
          ),
          const SizedBox(height: 12),
          _label(
            luma,
            editing ? t.financeRecurringNextDue : t.financeRecurringFirstRun,
          ),
          _DateRow(
            date: _firstDue,
            onChanged: (d) => setState(() => _firstDue = d),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: luma.danger, fontSize: 13)),
          ],
          const SizedBox(height: 20),
          _editorActions(
            context,
            _save,
            editing ? t.commonSave : t.financeRecurringAddRule,
          ),
        ],
      ),
    );
  }
}

// ---- Small shared editor widgets ------------------------------------------

class _EditorTitle extends StatelessWidget {
  const _EditorTitle({
    required this.icon,
    required this.color,
    required this.text,
  });
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        LumaIconBadge(icon: icon, color: color, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: context.luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

Widget _label(LumaPalette luma, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: Text(
    text,
    style: TextStyle(
      color: luma.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
  ),
);

Widget _editorField(
  LumaPalette luma,
  String label,
  TextEditingController controller, {
  String? hint,
  String? prefix,
  bool number = false,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _label(luma, label),
      TextField(
        controller: controller,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        style: TextStyle(color: luma.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: TextStyle(color: luma.textMuted),
          prefixText: prefix,
          prefixStyle: TextStyle(color: luma.textSecondary),
          filled: true,
          fillColor: luma.background,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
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
    ],
  );
}

Widget _editorActions(BuildContext context, VoidCallback onSave, String label) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      LumaGhostButton(
        label: L.of(context).commonCancel,
        onTap: () => Navigator.pop(context),
      ),
      const SizedBox(width: 10),
      LumaPrimaryButton(label: label, icon: Icons.check_rounded, onTap: onSave),
    ],
  );
}

class _CadenceToggle extends StatelessWidget {
  const _CadenceToggle({required this.cadence, required this.onChanged});
  final Cadence cadence;
  final ValueChanged<Cadence> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return LumaSegmentedTabs(
      tabs: [t.financeRecurringWeekly, t.financeRecurringMonthly],
      selectedIndex: cadence == Cadence.weekly ? 0 : 1,
      onSelect: (i) => onChanged(i == 0 ? Cadence.weekly : Cadence.monthly),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({required this.date, required this.onChanged});
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2015),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: luma.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: luma.border),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: luma.textSecondary,
            ),
            const SizedBox(width: 10),
            Text(longDate(date), style: TextStyle(color: luma.textPrimary)),
          ],
        ),
      ),
    );
  }
}
