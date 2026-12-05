import 'package:flutter/material.dart';

import '../app/widgets.dart';
import '../l10n/app_localizations.dart';
import '../sync/sync_scope.dart';
import '../theme/luma_theme.dart';
import 'plan.dart';

/// One-time packs of extra AI tokens, spent only after the plan's own budget
/// is used up. No payment provider is wired in yet, so the buttons say so
/// rather than pretending to charge; the operator records paid packs from the
/// admin dashboard's Products tab.
class AiCreditsSection extends StatefulWidget {
  const AiCreditsSection({super.key});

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          L.of(context).planCreditsNotOpen(pack.tokensLabel, pack.priceLabel),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final balance = _balance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            t.planCreditsHeader,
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
            balance != null && balance > 0
                ? t.planCreditsBodyWithBalance(_tokens(t, balance))
                : t.planCreditsBody,
            style: TextStyle(color: luma.textMuted, fontSize: 12.5),
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final pack in kAiCreditPacks)
              SizedBox(
                width: 220,
                child: LumaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        t.planCreditsPackTokens(pack.tokensLabel),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      LumaPrimaryButton(
                        label: t.planCreditsBuy(pack.priceLabel),
                        icon: Icons.bolt_rounded,
                        onTap: () => _buy(pack),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  static String _tokens(L t, int n) => n >= 1000000
      ? t.planTokenAmountMillions(
          (n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 2),
        )
      : t.planTokenAmountThousands('${(n / 1000).round()}');
}
