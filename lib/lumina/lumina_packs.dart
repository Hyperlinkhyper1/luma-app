import 'package:flutter/material.dart';

import '../account/plan.dart';
import '../account/purchase_packs.dart';
import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'lumina_coin.dart';
import 'lumina_scope.dart';

String _notOpen(BuildContext context, LuminaPack pack) => L
    .of(context)
    .luminaPacksNotOpen(luminaNumber(context, pack.amount), pack.priceLabel);

/// Lumina to buy on its own, next to what a plan adds every month. No payment
/// provider is wired in yet, so the buttons say so; the operator hands paid
/// packs over from the admin dashboard's Products tab.
class LuminaPacks extends StatefulWidget {
  const LuminaPacks({super.key});

  @override
  State<LuminaPacks> createState() => _LuminaPacksState();
}

class _LuminaPacksState extends State<LuminaPacks> {
  LuminaPack? _asked;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _LuminaPackGrid(onBuy: (pack) => setState(() => _asked = pack)),
      if (_asked case final LuminaPack pack)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 12),
          child: Text(
            _notOpen(context, pack),
            style: TextStyle(color: context.luma.warning, fontSize: 13),
          ),
        ),
    ],
  );
}

class _LuminaPackGrid extends StatelessWidget {
  const _LuminaPackGrid({required this.onBuy, this.columns});

  final ValueChanged<LuminaPack> onBuy;
  final int? columns;

  @override
  Widget build(BuildContext context) => PurchasePackGrid(
    columns: columns,
    coin: (size) => LuminaCoin(size: size),
    packs: [
      for (final pack in kLuminaPacks)
        PurchasePack(
          label: L.of(context).luminaAmount(luminaNumber(context, pack.amount)),
          amount: pack.amount,
          priceCents: pack.priceCents,
          priceLabel: pack.priceLabel,
          onBuy: () => onBuy(pack),
        ),
    ],
  );
}

/// The plan page's part about Lumina.
class LuminaSection extends StatefulWidget {
  const LuminaSection({super.key, this.columns});

  /// See [PurchasePackGrid.columns].
  final int? columns;

  @override
  State<LuminaSection> createState() => _LuminaSectionState();
}

class _LuminaSectionState extends State<LuminaSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) LuminaScope.read(context)?.refresh();
    });
  }

  void _buy(LuminaPack pack) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(_notOpen(context, pack))));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final wallet = LuminaScope.maybeOf(context)?.wallet;
    return PurchaseSection(
      badge: const LuminaCoin(size: 44),
      title: kLuminaName,
      body: t.luminaPacksBody,
      balance: wallet == null
          ? null
          : t.luminaAmount(luminaNumber(context, wallet.balance)),
      grid: _LuminaPackGrid(columns: widget.columns, onBuy: _buy),
    );
  }
}
