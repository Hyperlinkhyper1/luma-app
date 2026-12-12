import 'package:flutter/material.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../logic/money.dart';
import '../ui/finance_pickers.dart';
import 'import_models.dart';
import 'statement_model_api.dart';

/// Imports a statement and lets the user confirm the remaining entries.
/// Reconciliation can also open this dialog in manual review mode.
class ImportReviewDialog extends StatefulWidget {
  const ImportReviewDialog({
    super.key,
    required this.repo,
    required this.entries,
    required this.pots,
    required this.categories,
    required this.merchants,
    this.automatic = false,
    this.modelApi,
  });

  final FinanceRepository repo;
  final List<ParsedBankEntry> entries;
  final List<Pot> pots;
  final List<Category> categories;
  final List<Merchant> merchants;
  final bool automatic;
  final StatementModelApi? modelApi;

  @override
  State<ImportReviewDialog> createState() => _ImportReviewDialogState();
}

class _ImportReviewDialogState extends State<ImportReviewDialog> {
  late List<ParsedBankEntry> _entries = widget.entries;
  late List<Pot> _pots = widget.pots;
  Map<ParsedBankEntry, int?> _suggestedPotIds = const {};
  bool _started = false;
  bool _modelAvailable = false;
  bool _useModel = false;
  bool _modelIncomplete = false;
  int? _defaultExpensePotId;
  int _index = 0;
  int? _potId;
  int? _categoryId;
  late List<Category> _categories = [...widget.categories];
  Merchant? _merchant;
  bool _saving = false;
  int _savedCount = 0;
  int _skippedCount = 0;
  List<FinanceImportMatch> _matches = [];
  FinanceImportMatch? _match;
  bool _loadingMatches = true;
  String? _error;
  _ImportPhase? _phase;
  bool _modelPhaseUsed = false;
  int _progressDone = 0;
  int _progressTotal = 0;

  ParsedBankEntry get _current => _entries[_index];

  @override
  void initState() {
    super.initState();
    if (!widget.automatic && _entries.isNotEmpty) {
      _defaultExpensePotId = _pots.firstOrNull?.id;
      _prepareCurrent();
      _loadMatches();
    }
    if (widget.automatic && widget.modelApi != null) _checkModel();
  }

  Future<void> _checkModel() async {
    final available = await widget.modelApi!.available();
    if (mounted && !_started && available) {
      setState(() => _modelAvailable = true);
    }
  }

  Future<void> _startImport() async {
    if (_saving) return;
    final t = L.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      Map<ParsedBankEntry, StatementPotDecision>? decisions;
      var modelComplete = true;
      if (_useModel && _pots.isEmpty) {
        // Nothing to choose between: it all belongs to the main balance.
        decisions = {
          for (final entry in widget.entries) entry: (potId: null, confidence: 1),
        };
      } else if (_useModel) {
        final pending = await widget.repo.statementEntriesForModel(
          widget.entries,
        );
        if (!mounted) return;
        if (pending.isNotEmpty) {
          _modelPhaseUsed = true;
          _showProgress(_ImportPhase.model, 0, pending.length);
          final classified = await widget.modelApi!.classify(
            pending,
            _pots,
            onProgress: (done, total) =>
                _showProgress(_ImportPhase.model, done, total),
          );
          if (!mounted) return;
          decisions = classified.decisions;
          modelComplete = classified.complete;
        }
      }
      final result = await widget.repo.importConfidentStatementEntries(
        widget.entries,
        modelDecisions: decisions,
        onProgress: (done, total) =>
            _showProgress(_ImportPhase.saving, done, total),
        defaultPot: (
          name: t.financeMainPotName,
          colorValue: 0xFF7C5AD9,
          iconCodepoint: Icons.savings_rounded.codePoint,
        ),
      );
      if (!mounted) return;
      setState(() {
        _started = true;
        _phase = null;
        _modelIncomplete = !modelComplete;
        _saving = false;
        _savedCount = result.savedCount;
        _entries = result.toReview;
        _pots = result.pots;
        _suggestedPotIds = result.suggestedPotIds;
        _defaultExpensePotId = result.defaultExpensePotId;
        if (_entries.isNotEmpty) _prepareCurrent();
      });
      if (_entries.isNotEmpty) await _loadMatches();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _phase = null;
        _modelPhaseUsed = false;
        _error = '$error';
      });
    }
  }

  void _showProgress(_ImportPhase phase, int done, int total) {
    if (!mounted) return;
    setState(() {
      _phase = phase;
      _progressDone = done;
      _progressTotal = total;
    });
  }

  /// One bar for the whole import. Waiting on the model is most of the time,
  /// so it gets most of the bar; until its first batch answers there is
  /// nothing honest to show but motion.
  double? get _progressValue {
    final fraction = _progressTotal == 0 ? 1.0 : _progressDone / _progressTotal;
    return switch (_phase) {
      _ImportPhase.model => _progressDone == 0 ? null : 0.85 * fraction,
      _ImportPhase.saving => _modelPhaseUsed ? 0.85 + 0.15 * fraction : fraction,
      null => null,
    };
  }

  void _prepareCurrent() {
    final entry = _current;
    final fields = statementImportFields(entry, widget.merchants, _categories);
    _potId = _suggestedPotIds.containsKey(entry)
        ? _suggestedPotIds[entry]
        : (entry.isIncome ? null : _defaultExpensePotId);
    _merchant = fields.merchant;
    _categoryId = fields.category?.id;
    _saving = false;
    _matches = [];
    _match = null;
    _error = null;
    _loadingMatches = true;
  }

  Future<void> _loadMatches() async {
    final index = _index;
    try {
      final matches = await widget.repo.findImportMatches(
        kind: _current.kind,
        amountCents: _current.amountCents,
        date: _current.date,
      );
      if (!mounted || index != _index) return;
      setState(() {
        _matches = matches;
        _loadingMatches = false;
      });
    } catch (error) {
      if (!mounted || index != _index) return;
      setState(() {
        _error = '$error';
        _loadingMatches = false;
      });
    }
  }

  Future<void> _saveCurrent() async {
    if (_saving || _loadingMatches) return;
    setState(() => _saving = true);

    try {
      await widget.repo.importTransaction(
        kind: _current.kind,
        amountCents: _current.amountCents,
        date: _current.date,
        note: _current.description,
        potId: _potId,
        merchantId: _merchant?.id,
        categoryId: _categoryId,
        match: _match,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
        _match = null;
        _loadingMatches = true;
      });
      await _loadMatches();
      return;
    }

    // The dialog may have been dismissed while the insert was in flight.
    if (!mounted) return;
    _savedCount++;
    _nextEntry();
  }

  void _skipCurrent() {
    _skippedCount++;
    _nextEntry();
  }

  void _nextEntry() {
    if (!widget.automatic && _index + 1 >= _entries.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _saving = false;
      if (_index < _entries.length) _prepareCurrent();
    });
    if (_index < _entries.length) _loadMatches();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: widget.automatic && (!_started || _index >= _entries.length)
        ? _buildSummary(context)
        : _buildReview(context),
  );

  Widget _buildSummary(BuildContext context) {
    final t = L.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _started ? t.financeImportComplete : t.financeImportTitle,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            _started
                ? t.financeReviewSavedSkipped(_savedCount, _skippedCount)
                : t.financeImportAutomaticHelp(widget.entries.length),
          ),
          if (!_started && _modelAvailable) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _useModel,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _useModel = value == true),
              title: Text(t.financeImportUseDecisionModel),
              subtitle: Text(t.financeImportDecisionModelPrivacy),
            ),
          ],
          if (_saving && _phase != null) ...[
            const SizedBox(height: 16),
            _ImportProgress(
              label: _phase == _ImportPhase.model
                  ? t.financeImportProgressModel(_progressDone, _progressTotal)
                  : t.financeImportProgressSaving(
                      _progressDone,
                      _progressTotal,
                    ),
              value: _progressValue,
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!)],
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: [
              if (!_started)
                LumaGhostButton(
                  label: t.commonCancel,
                  onTap: _saving ? null : () => Navigator.of(context).pop(),
                ),
              LumaPrimaryButton(
                label: _started ? t.commonDone : t.financeImportStart,
                loading: _saving,
                onTap: _saving
                    ? null
                    : _started
                    ? () => Navigator.of(context).pop()
                    : _startImport,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReview(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final entry = _current;
    final total = _entries.length;
    final progress = '${_index + 1} / $total';

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: Text(
                  t.financeReviewEntryTitle,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: luma.accentSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  progress,
                  style: TextStyle(
                    color: luma.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t.financeReviewSavedSkipped(_savedCount, _skippedCount),
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
          if (_modelIncomplete)
            Text(
              t.financeImportDecisionModelUnavailable,
              style: TextStyle(color: luma.textSecondary, fontSize: 12),
            ),
          const SizedBox(height: 20),
          // Scrollable content area
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Entry card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: luma.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: luma.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            LumaIconBadge(
                              icon: entry.isIncome
                                  ? Icons.south_west_rounded
                                  : Icons.north_east_rounded,
                              color: entry.isIncome
                                  ? luma.success
                                  : luma.danger,
                              size: 34,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.typeLabel,
                                    style: TextStyle(
                                      color: entry.isIncome
                                          ? luma.success
                                          : luma.danger,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatCents(entry.amountCents),
                                    style: TextStyle(
                                      color: luma.textPrimary,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _DetailRow(
                          label: t.commonDate,
                          value: _formatDate(entry.date),
                        ),
                        if (entry.merchantName != null)
                          _DetailRow(
                            label: t.financeReviewMerchant,
                            value: entry.merchantName!,
                          ),
                        _DetailRow(
                          label: t.commonDescription,
                          value: entry.description,
                        ),
                        if (entry.iban != null)
                          _DetailRow(label: 'IBAN', value: entry.iban!),
                        if (entry.bic != null)
                          _DetailRow(label: 'BIC', value: entry.bic!),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_loadingMatches) const LinearProgressIndicator(),
                  if (_error != null) Text(_error!),
                  if (_matches.isNotEmpty) ...[
                    Text(
                      t.financeReviewPossibleMatches,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(t.financeReviewMatchHelp),
                    for (final match in _matches)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: identical(_match, match),
                        title: Text(match.name),
                        subtitle: Text(
                          t.financeReviewMatchSubtitle(
                            _formatDate(match.date),
                            match.transaction != null
                                ? t.financeReviewAlreadyRecorded
                                : t.financeReviewRecurringPayment,
                          ),
                        ),
                        onChanged: _saving
                            ? null
                            : (selected) => setState(() {
                                _match = selected == true ? match : null;
                              }),
                      ),
                    const SizedBox(height: 14),
                  ],
                  // Assignment fields
                  if (widget.automatic
                      ? _pots.isNotEmpty
                      : !entry.isIncome) ...[
                    _FieldLabel(t.financeReviewPot),
                    if (widget.automatic)
                      FinancePotPicker(
                        pots: _pots,
                        value: _potId,
                        emptyLabel: entry.isIncome
                            ? t.financeToMainBalance
                            : t.financeFromMainBalance,
                        onChanged: (v) => setState(() => _potId = v),
                      )
                    else
                      _PotDropdown(
                        pots: _pots,
                        value: _potId,
                        onChanged: (v) => setState(() => _potId = v),
                      ),
                    const SizedBox(height: 14),
                  ],
                  _FieldLabel(t.commonCategory),
                  FinanceCategoryPicker(
                    categories: _categories,
                    value: _categoryId,
                    repo: widget.repo,
                    onCreated: (c) => setState(
                      () => _categories = [..._categories, c]
                        ..sort(
                          (a, b) => a.name.toLowerCase().compareTo(
                            b.name.toLowerCase(),
                          ),
                        ),
                    ),
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                  const SizedBox(height: 14),
                  _FieldLabel(t.financeReviewCompany),
                  _MerchantPicker(
                    merchants: widget.merchants,
                    selected: _merchant,
                    onPicked: (m) => setState(() {
                      _merchant = m;
                      if (m?.defaultCategoryId != null) {
                        _categoryId = m!.defaultCategoryId;
                      }
                    }),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          // Buttons pinned at bottom
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              LumaGhostButton(
                label: t.financeReviewSkip,
                onTap: _saving ? null : _skipCurrent,
              ),
              LumaGhostButton(
                label: widget.automatic ? t.commonClose : t.commonCancel,
                onTap: _saving ? null : () => Navigator.of(context).pop(),
              ),
              LumaPrimaryButton(
                label: _match == null
                    ? t.financeReviewAddNext
                    : t.financeReviewMatchNext,
                icon: Icons.check_rounded,
                loading: _saving,
                onTap: _saving || _loadingMatches ? null : _saveCurrent,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  }
}

enum _ImportPhase { model, saving }

class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.label, required this.value});
  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    Widget bar(double? v) => LinearProgressIndicator(
      value: v,
      minHeight: 6,
      color: luma.accent,
      backgroundColor: luma.accentSubtle,
    );
    final value = this.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(color: luma.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: value == null
              ? bar(null)
              : TweenAnimationBuilder<double>(
                  tween: Tween(end: value),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  builder: (context, v, _) => bar(v),
                ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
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

class _PotDropdown extends StatelessWidget {
  const _PotDropdown({
    required this.pots,
    required this.value,
    required this.onChanged,
  });
  final List<Pot> pots;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    // Every expense must be assigned to a pot; if nothing has been picked
    // yet, fall back to the first pot the user has.
    final effectiveValue = (value != null && pots.any((p) => p.id == value))
        ? value
        : (pots.isNotEmpty ? pots.first.id : null);
    return FinancePotPicker(
      pots: pots,
      value: effectiveValue,
      emptyLabel: L.of(context).financeReviewPot,
      allowEmpty: false,
      onChanged: onChanged,
    );
  }
}

class _MerchantPicker extends StatelessWidget {
  const _MerchantPicker({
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
                selected?.name ?? t.financeReviewPickCompany,
                style: TextStyle(
                  color: selected == null ? luma.textMuted : luma.textPrimary,
                ),
              ),
            ),
            if (selected != null)
              GestureDetector(
                onTap: () => onPicked(null),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: luma.textMuted,
                ),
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
                decoration: InputDecoration(
                  isDense: true,
                  hintText: t.financeReviewSearchCompanies,
                  hintStyle: TextStyle(color: luma.textMuted),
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
                      title: Text(
                        m.name,
                        style: TextStyle(color: luma.textPrimary),
                      ),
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
