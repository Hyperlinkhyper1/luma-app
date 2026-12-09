import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../settings/pricing_currency.dart';
import '../../../../../settings/settings_scope.dart';
import '../../../../../theme/luma_theme.dart';
import '../steam_price_history.dart' show formatSteamPrice;

/// The CS2 Market tool's Sell view: estimates a seller's Steam Wallet
/// proceeds from the buyer-facing price. Steam calculates the two fees
/// separately and each has a one-cent minimum.
class Cs2SellingCalculatorTab extends StatefulWidget {
  const Cs2SellingCalculatorTab({super.key});

  @override
  State<Cs2SellingCalculatorTab> createState() =>
      _Cs2SellingCalculatorTabState();
}

class _Cs2SellingCalculatorTabState extends State<Cs2SellingCalculatorTab> {
  final _controller = TextEditingController();
  String? _currencyOverride;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final currency =
        _currencyOverride ??
        SettingsScope.maybeOf(context)?.pricingCurrency?.code ??
        'USD';
    final buyerPays = _parseCents(_controller.text);
    final result = buyerPays == null || buyerPays <= 0
        ? null
        : estimateCs2MarketPayout(buyerPays);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.cs2CalcSubtitle,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _controller,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(color: luma.textPrimary, fontSize: 15),
                      decoration: InputDecoration(
                        labelText: t.cs2CalcBuyerPays,
                        hintText: '0.00',
                        prefixText: '$currency ',
                        filled: true,
                        fillColor: luma.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: luma.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(currency),
                      initialValue: currency,
                      decoration: InputDecoration(
                        labelText: t.cs2CalcCurrency,
                        filled: true,
                        fillColor: luma.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: [
                        for (final option in PricingCurrency.values)
                          DropdownMenuItem(
                            value: option.code,
                            child: Text(option.code),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _currencyOverride = value),
                    ),
                  ),
                ],
              ),
              if (result case final payout?) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: luma.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: luma.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.cs2CalcYouReceive,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatSteamPrice(payout.sellerReceivesCents, currency),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _FeeRow(
                        label: L.of(context).cs2CalcSteamFee,
                        value: payout.steamFeeCents,
                        currency: currency,
                      ),
                      const SizedBox(height: 7),
                      _FeeRow(
                        label: L.of(context).cs2CalcGameFee,
                        value: payout.gameFeeCents,
                        currency: currency,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                t.cs2CalcDisclaimer,
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class Cs2MarketPayout {
  const Cs2MarketPayout({
    required this.sellerReceivesCents,
    required this.steamFeeCents,
    required this.gameFeeCents,
  });

  final int sellerReceivesCents;
  final int steamFeeCents;
  final int gameFeeCents;
}

/// Reverse-calculates the greatest cent-valued seller amount whose total
/// (seller amount plus both fees) does not exceed [buyerPaysCents].
Cs2MarketPayout estimateCs2MarketPayout(int buyerPaysCents) {
  var seller = (buyerPaysCents / 1.15).floor();
  while (seller > 0) {
    final steamFee = _fee(seller, 5);
    final gameFee = _fee(seller, 10);
    if (seller + steamFee + gameFee <= buyerPaysCents) {
      return Cs2MarketPayout(
        sellerReceivesCents: seller,
        steamFeeCents: steamFee,
        gameFeeCents: gameFee,
      );
    }
    seller--;
  }
  return const Cs2MarketPayout(
    sellerReceivesCents: 0,
    steamFeeCents: 0,
    gameFeeCents: 0,
  );
}

int _fee(int sellerCents, int percent) {
  final fee = sellerCents * percent ~/ 100;
  return fee < 1 ? 1 : fee;
}

int? _parseCents(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  final amount = double.tryParse(normalized);
  if (amount == null || !amount.isFinite || amount <= 0) return null;
  return (amount * 100).round();
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({
    required this.label,
    required this.value,
    required this.currency,
  });

  final String label;
  final int value;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
        ),
        Text(
          formatSteamPrice(value, currency),
          style: TextStyle(color: luma.textPrimary, fontSize: 12),
        ),
      ],
    );
  }
}
