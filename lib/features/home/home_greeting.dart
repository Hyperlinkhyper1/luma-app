import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../finance/data/database.dart';
import '../../finance/finance_scope.dart';
import '../../finance/logic/finance_logic.dart';
import '../../finance/logic/holding_value.dart';
import '../../finance/logic/money.dart';
import '../../l10n/app_localizations.dart';
import '../plugins/installed/steam_tools/cs2_market_scope.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import 'home_layout.dart';

class HomeGreeting extends StatefulWidget {
  const HomeGreeting({super.key, required this.layout, this.onEdit});
  final HomeLayout layout;
  final VoidCallback? onEdit;

  @override
  State<HomeGreeting> createState() => _HomeGreetingState();
}

class _HomeGreetingState extends State<HomeGreeting> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context
        .dependOnInheritedWidgetOfExactType<FinanceScope>()
        ?.repository;
    final layout = widget.layout;
    if (layout.heroMetric == 'custom') {
      return _card(layout.heroLabel, layout.heroText);
    }
    if (repo == null) return _card(_label(context, layout.heroMetric), '—');
    return StreamBuilder<List<FinanceTransaction>>(
      stream: repo.watchTransactions(),
      builder: (context, transactions) => StreamBuilder<List<Holding>>(
        stream: repo.watchHoldings(),
        builder: (context, holdings) => StreamBuilder<int>(
          stream:
              Cs2MarketScope.maybeOf(context)?.watchTrackedPortfolioCents() ??
              Stream<int>.value(0),
          builder: (context, cs2Value) {
            final metric = layout.heroMetric;
            final needsTransactions = metric != 'investments';
            final needsHoldings =
                metric == 'investments' || metric == 'netWorth';
            if ((needsTransactions && transactions.hasError) ||
                (needsHoldings && holdings.hasError)) {
              return _card(
                _label(context, metric),
                L.of(context).homeUnavailable,
              );
            }
            if ((needsTransactions && !transactions.hasData) ||
                (needsHoldings && !holdings.hasData)) {
              return _card(_label(context, metric), '—');
            }
            final txns = transactions.data ?? const <FinanceTransaction>[];
            final balances = computeBalances(txns);
            final portfolio = portfolioEurCents(
              holdings.data ?? const <Holding>[],
            );
            final investmentTotal =
                portfolio +
                ((context
                            .dependOnInheritedWidgetOfExactType<SettingsScope>()
                            ?.notifier
                            ?.includeCs2InInvestments ??
                        true)
                    ? (cs2Value.data ?? 0)
                    : 0);
            final now = DateTime.now();
            final monthly = txns.where(
              (t) => t.date.year == now.year && t.date.month == now.month,
            );
            final value = switch (metric) {
              'cash' => balances.totalCents,
              'investments' => investmentTotal,
              'income' =>
                monthly
                    .where((t) => t.kind == TxnKind.income)
                    .fold<int>(0, (sum, t) => sum + t.amountCents),
              'spending' =>
                monthly
                    .where((t) => t.kind == TxnKind.expense)
                    .fold<int>(0, (sum, t) => sum + t.amountCents),
              _ => balances.totalCents + investmentTotal,
            };
            final hide =
                context
                    .dependOnInheritedWidgetOfExactType<SettingsScope>()
                    ?.notifier
                    ?.hideAmounts ??
                false;
            return _card(
              _label(context, metric),
              hide ? '••••••' : formatCents(value),
            );
          },
        ),
      ),
    );
  }

  Widget _card(String label, String value) {
    final palette = context.luma;
    final t = L.of(context);
    final now = DateTime.now();
    final greeting = now.hour < 12
        ? t.homeGreetingMorning
        : now.hour < 18
        ? t.homeGreetingAfternoon
        : t.homeGreetingEvening;
    return Container(
      key: const ValueKey('home-greeting'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: context.lumaDecor.cardBorderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              palette.accent.withValues(alpha: .22),
              palette.background,
            ),
            Color.alphaBlend(
              palette.accent.withValues(alpha: .06),
              palette.background,
            ),
          ],
        ),
        border: Border.all(color: palette.accent.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            greeting,
            style: context.lumaDecor.applyDisplayFont(
              TextStyle(
                color: palette.textPrimary,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -.8,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            DateFormat(
              'EEEE, d MMM yyyy',
              Localizations.localeOf(context).toString(),
            ).format(now),
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 24),
          Text(
            label.isEmpty ? t.homeInspiration : label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: context.lumaDecor.applyDisplayFont(
              TextStyle(
                color: palette.textPrimary,
                fontSize: widget.layout.heroMetric == 'custom' ? 26 : 34,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),
          ),
          if (widget.onEdit != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                onPressed: widget.onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(t.homeEditSummary),
              ),
            ),
        ],
      ),
    );
  }
}

String _label(BuildContext context, String metric) {
  final t = L.of(context);
  return switch (metric) {
    'cash' => t.homeCashBalance,
    'investments' => t.homeInvestments,
    'income' => t.homeIncomeMonth,
    'spending' => t.homeSpentMonth,
    'custom' => t.homeCustomText,
    _ => t.homeNetWorth,
  };
}

Future<HomeLayout?> editHomeSummary(BuildContext context, HomeLayout layout) =>
    showDialog<HomeLayout>(
      context: context,
      builder: (_) => _SummaryDialog(layout: layout),
    );

class _SummaryDialog extends StatefulWidget {
  const _SummaryDialog({required this.layout});
  final HomeLayout layout;
  @override
  State<_SummaryDialog> createState() => _SummaryDialogState();
}

class _SummaryDialogState extends State<_SummaryDialog> {
  late String metric = widget.layout.heroMetric;
  late final label = TextEditingController(text: widget.layout.heroLabel);
  late final text = TextEditingController(text: widget.layout.heroText);
  @override
  void dispose() {
    label.dispose();
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(L.of(context).homeSummaryTitle),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L.of(context).homeSummaryDescription),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: metric,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: L.of(context).homeShowInGreeting,
              ),
              items: [
                for (final item in HomeLayout.heroMetrics)
                  DropdownMenuItem(
                    value: item,
                    child: Text(_label(context, item)),
                  ),
              ],
              onChanged: (value) => setState(() => metric = value!),
            ),
            if (metric == 'custom') ...[
              const SizedBox(height: 16),
              TextField(
                controller: label,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: L.of(context).homeSummaryLabel,
                  hintText: L.of(context).homeSummaryLabelHint,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: text,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: L.of(context).homeSummaryText,
                  hintText: L.of(context).homeSummaryTextHint,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(L.of(context).commonCancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          widget.layout.copyWith(
            heroMetric: metric,
            heroLabel: label.text.trim(),
            heroText: text.text.trim(),
          ),
        ),
        child: Text(L.of(context).homeApply),
      ),
    ],
  );
}
