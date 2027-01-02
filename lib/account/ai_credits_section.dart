import 'package:flutter/material.dart';

import '../app/widgets.dart';
import '../l10n/app_localizations.dart';
import '../sync/sync_scope.dart';
import '../theme/luma_theme.dart';
import 'plan.dart';
import 'purchase_packs.dart';

/// One-time packs of extra AI tokens, spent only after the plan's own budget
/// is used up. No payment provider is wired in yet, so the buttons say so
/// rather than pretending to charge; the operator records paid packs from the
/// admin dashboard's Products tab.
class AiCreditsSection extends StatefulWidget {
  const AiCreditsSection({super.key, this.columns});

  /// See [PurchasePackGrid.columns].
  final int? columns;

  @override
  State<AiCreditsSection> createState() => _AiCreditsSectionState();
}

class _AiCreditsSectionState extends State<AiCreditsSection> {
  int? _balance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final sync = SyncScope.maybeOf(context);
      if (sync == null || !sync.serverReady) return;
      final status = await sync.aiStatus();
      if (mounted && status != null) {
        setState(() => _balance = status.creditBalance);
      }
    });
  }

  void _buy(AiCreditPack pack) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            L.of(context).planCreditsNotOpen(pack.tokensLabel, pack.priceLabel),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final balance = _balance;
    return PurchaseSection(
      badge: LumaIconBadge(
        icon: Icons.bolt_rounded,
        color: context.luma.accent,
        size: 44,
      ),
      title: t.planCreditsHeader,
      body: t.planCreditsBody,
      balance: balance == null ? null : _tokens(t, balance),
      grid: PurchasePackGrid(
        columns: widget.columns,
        coin: (size) => _TokenCoin(size: size),
        packs: [
          for (final pack in kAiCreditPacks)
            PurchasePack(
              label: t.planCreditsPackTokens(pack.tokensLabel),
              amount: pack.tokens,
              priceCents: pack.priceCents,
              priceLabel: pack.priceLabel,
              onBuy: () => _buy(pack),
            ),
        ],
      ),
    );
  }

  static String _tokens(L t, int n) => n >= 1000000
      ? t.planTokenAmountMillions(
          (n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 2),
        )
      : t.planTokenAmountThousands('${(n / 1000).round()}');
}

/// An AI token in the theme's accent, the counterpart of the Lumina coin.
class _TokenCoin extends StatelessWidget {
  const _TokenCoin({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(luma.accent, Colors.white, 0.35)!,
            Color.lerp(luma.accent, Colors.black, 0.3)!,
          ],
        ),
      ),
      padding: EdgeInsets.all(size * 0.09),
      child: DecoratedBox(
        decoration: BoxDecoration(color: luma.accent, shape: BoxShape.circle),
        child: Icon(Icons.bolt_rounded, size: size * 0.6, color: luma.onAccent),
      ),
    );
  }
}
