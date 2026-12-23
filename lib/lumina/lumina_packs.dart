import 'package:flutter/material.dart';

import '../account/plan.dart';
import '../app/widgets.dart';
import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'lumina_coin.dart';
import 'lumina_scope.dart';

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
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final pack in kLuminaPacks)
              SizedBox(
                width: 220,
                child: LumaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: LuminaAmount(pack.amount, size: 17),
                      ),
                      const SizedBox(height: 12),
                      LumaPrimaryButton(
                        label: t.planCreditsBuy(pack.priceLabel),
                        icon: Icons.nightlight_round,
                        onTap: () => setState(() => _asked = pack),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (_asked case final LuminaPack pack)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 12),
            child: Text(
              t.luminaPacksNotOpen(
                luminaNumber(context, pack.amount),
                pack.priceLabel,
              ),
              style: TextStyle(color: luma.warning, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

/// The plan page's part about Lumina.
class LuminaSection extends StatefulWidget {
  const LuminaSection({super.key});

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

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final wallet = LuminaScope.maybeOf(context)?.wallet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            t.luminaPacksHeader,
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 14),
          child: Text(
            wallet == null
                ? t.luminaPacksBody
                : t.luminaPacksBodyWithBalance(
                    luminaNumber(context, wallet.balance),
                  ),
            style: TextStyle(color: luma.textMuted, fontSize: 12.5),
          ),
        ),
        const LuminaPacks(),
      ],
    );
  }
}
