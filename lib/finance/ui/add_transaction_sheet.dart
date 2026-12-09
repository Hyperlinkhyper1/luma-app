import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../logic/money.dart';
import 'finance_pickers.dart';

/// Opens the dialog for adding an expense or income entry. Pass [existing] to
/// edit that entry in place instead of creating a new one.
Future<void> showAddTransaction(
  BuildContext context, {
  required FinanceRepository repo,
  required List<Merchant> merchants,
  required List<Category> categories,
  required List<Pot> pots,
  FinanceTransaction? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: context.luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: _AddTransactionForm(
          money: context.financeMoney,
          repo: repo,
          merchants: merchants,
          categories: categories,
          pots: pots,
          existing: existing,
        ),
      ),
    ),
  );
}

class _AddTransactionForm extends StatefulWidget {
  const _AddTransactionForm({
    required this.money,
    required this.repo,
    required this.merchants,
    required this.categories,
    required this.pots,
    this.existing,
  });
  final FinanceMoney money;
  final FinanceRepository repo;
  final List<Merchant> merchants;
  final List<Category> categories;
  final List<Pot> pots;
  final FinanceTransaction? existing;

  @override
  State<_AddTransactionForm> createState() => _AddTransactionFormState();
}

class _AddTransactionFormState extends State<_AddTransactionForm> {
  TxnKind _kind = TxnKind.expense;
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _date = DateTime.now();
  Merchant? _merchant;
  int? _categoryId;
  int? _potId;
  String? _error;
  bool _saving = false;
  late List<Category> _categories = [...widget.categories];

  /// Editing an allocation that took money back out of its pot; it keeps its
  /// negative sign while it stays an allocation.
  bool _withdrawal = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    if (t != null) {
      _kind = t.kind;
      _withdrawal = t.kind == TxnKind.allocation && t.amountCents < 0;
      _amountController.text = widget.money.inputForCents(t.amountCents.abs());
      _noteController.text = t.note ?? '';
      _date = t.date;
      _categoryId = t.categoryId;
      _potId = t.potId;
      if (t.merchantId != null) {
        for (final m in widget.merchants) {
          if (m.id == t.merchantId) {
            _merchant = m;
            break;
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onMerchantPicked(Merchant? m) {
    setState(() {
      _merchant = m;
      if (m?.defaultCategoryId != null) _categoryId = m!.defaultCategoryId;
    });
  }

  Future<void> _save() async {
    final parsed = widget.money.parseInput(
      _amountController.text,
      originalCents: widget.existing?.amountCents.abs(),
    );
    if (parsed == null || parsed <= 0) {
      setState(() => _error = L.of(context).financeEntryAmountInvalid);
      return;
    }
    final cents = _withdrawal && _kind == TxnKind.allocation
        ? -parsed
        : parsed;
    setState(() {
      _saving = true;
      _error = null;
    });
    final note = _noteController.text.trim().isEmpty
        ? null
        : _noteController.text.trim();
    final merchantId = _kind == TxnKind.expense ? _merchant?.id : null;
    final categoryId = _kind == TxnKind.allocation ? null : _categoryId;
    if (_isEditing) {
      await widget.repo.updateTransaction(
        id: widget.existing!.id,
        kind: _kind,
        amountCents: cents,
        date: _date,
        note: note,
        potId: _potId,
        merchantId: merchantId,
        categoryId: categoryId,
      );
    } else {
      await widget.repo.addTransaction(
        kind: _kind,
        amountCents: cents,
        date: _date,
        note: note,
        potId: _potId,
        merchantId: merchantId,
        categoryId: categoryId,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final isExpense = _kind == TxnKind.expense;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        22,
        22,
        22 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isEditing ? t.financeEntryEdit : t.financeEntryNew,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          if (_kind == TxnKind.allocation)
            Text(
              t.financeEntryAllocationToPot,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            )
          else
            LumaSegmentedTabs(
              tabs: [t.financeKindExpense, t.financeKindIncome],
              selectedIndex: isExpense ? 0 : 1,
              onSelect: (i) => setState(
                  () => _kind = i == 0 ? TxnKind.expense : TxnKind.income),
            ),
          const SizedBox(height: 16),
          _FieldLabel(t.commonAmount),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            style: TextStyle(color: luma.textPrimary),
            decoration: _inputDecoration(
              luma,
              hint: '0,00',
              prefix: '${widget.money.symbol} ',
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 14),
          _FieldLabel(t.commonDate),
          _DateField(
            date: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          if (isExpense) ...[
            const SizedBox(height: 14),
            _FieldLabel(t.financeCompany),
            _MerchantField(
              merchants: widget.merchants,
              selected: _merchant,
              onPicked: _onMerchantPicked,
            ),
          ],
          if (_kind != TxnKind.allocation) ...[
            const SizedBox(height: 14),
            _FieldLabel(t.commonCategory),
            FinanceCategoryPicker(
              categories: _categories,
              value: _categoryId,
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
          ],
          const SizedBox(height: 14),
          _FieldLabel(t.financePot),
          FinancePotPicker(
            pots: widget.pots,
            value: _potId,
            emptyLabel:
                isExpense ? t.financeFromMainBalance : t.financeToMainBalance,
            onChanged: (v) => setState(() => _potId = v),
          ),
          const SizedBox(height: 14),
          _FieldLabel(t.financeNoteOptional),
          TextField(
            controller: _noteController,
            style: TextStyle(color: luma.textPrimary),
            decoration: _inputDecoration(luma, hint: t.financeNoteHint),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: luma.danger, fontSize: 13)),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LumaGhostButton(
                label: t.commonCancel,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 10),
              LumaPrimaryButton(
                label: _isEditing ? t.financeSaveChanges : t.financeAddEntry,
                icon: Icons.check_rounded,
                loading: _saving,
                onTap: _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

InputDecoration _inputDecoration(LumaPalette luma,
    {String? hint, String? prefix}) {
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c),
      );
  return InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: TextStyle(color: luma.textMuted),
    prefixText: prefix,
    prefixStyle: TextStyle(color: luma.textSecondary),
    filled: true,
    fillColor: luma.background,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: border(luma.border),
    focusedBorder: border(luma.accent),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: TextStyle(
            color: context.luma.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onChanged});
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
            Icon(Icons.calendar_today_rounded, size: 16, color: luma.textSecondary),
            const SizedBox(width: 10),
            Text(
              '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year}',
              style: TextStyle(color: luma.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

class _MerchantField extends StatelessWidget {
  const _MerchantField({
    required this.merchants,
    required this.selected,
    required this.onPicked,
  });
  final List<Merchant> merchants;
  final Merchant? selected;
  final ValueChanged<Merchant?> onPicked;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final result = await showDialog<Merchant>(
          context: context,
          builder: (_) => _MerchantSearchDialog(merchants: merchants),
        );
        if (result != null) onPicked(result);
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
            Icon(Icons.storefront_rounded, size: 16, color: luma.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                selected?.name ?? t.financePickCompany,
                style: TextStyle(
                  color: selected == null ? luma.textMuted : luma.textPrimary,
                ),
              ),
            ),
            if (selected != null)
              GestureDetector(
                onTap: () => onPicked(null),
                child: Icon(Icons.close_rounded, size: 16, color: luma.textMuted),
              )
            else
              Icon(Icons.search_rounded, size: 16, color: luma.textMuted),
          ],
        ),
      ),
    );
  }
}

class _MerchantSearchDialog extends StatefulWidget {
  const _MerchantSearchDialog({required this.merchants});
  final List<Merchant> merchants;

  @override
  State<_MerchantSearchDialog> createState() => _MerchantSearchDialogState();
}

class _MerchantSearchDialogState extends State<_MerchantSearchDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final filtered = widget.merchants
        .where((m) => m.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Dialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                style: TextStyle(color: luma.textPrimary),
                decoration: _inputDecoration(luma, hint: t.financeSearchCompanies),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final m = filtered[i];
                    return ListTile(
                      dense: true,
                      title: Text(m.name,
                          style: TextStyle(color: luma.textPrimary)),
                      onTap: () => Navigator.of(context).pop(m),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
