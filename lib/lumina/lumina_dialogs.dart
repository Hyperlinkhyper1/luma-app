import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'lumina_bundles.dart';
import 'lumina_coin.dart';
import 'lumina_packs.dart';
import 'lumina_prices.dart';
import 'lumina_rarity.dart';
import 'lumina_repository.dart';
import 'lumina_scope.dart';

/// The balance as a button; a tap tells where Lumina comes from and sells
/// more.
class LuminaBalanceButton extends StatelessWidget {
  const LuminaBalanceButton({super.key});

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final wallet = lumina?.wallet;
    final radius = BorderRadius.circular(12);
    return Tooltip(
      message: t.luminaGetMore,
      child: Material(
        color: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: luma.border.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showLuminaDialog(context),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (wallet != null)
                    LuminaAmount(wallet.balance)
                  else ...[
                    const LuminaCoin(),
                    const SizedBox(width: 6),
                    Text(
                      kLuminaName,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Icon(Icons.add_circle_rounded, size: 16, color: luma.accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showLuminaDialog(BuildContext context) {
  LuminaScope.read(context)?.refresh();
  return showDialog<void>(
    context: context,
    builder: (_) => const _LuminaDialog(),
  );
}

class _LuminaDialog extends StatelessWidget {
  const _LuminaDialog();

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final wallet = LuminaScope.maybeOf(context)?.wallet;
    return AlertDialog(
      title: Row(
        children: [
          const LuminaCoin(size: 26),
          const SizedBox(width: 10),
          const Expanded(child: Text(kLuminaName)),
          if (wallet != null) LuminaAmount(wallet.balance, size: 18),
        ],
      ),
      content: SizedBox(
        width: 452,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LuminaStatusText(prefix: t.luminaAbout),
              const SizedBox(height: 18),
              const LuminaPacks(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonClose),
        ),
      ],
    );
  }
}

/// What the plan adds every month, or why nothing is known.
class LuminaStatusText extends StatelessWidget {
  const LuminaStatusText({super.key, this.prefix});
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final wallet = lumina?.wallet;
    final status = lumina == null || !lumina.signedIn
        ? t.luminaSignIn
        : wallet != null
        ? t.luminaMonthly(
            luminaNumber(context, wallet.monthly),
            DateFormat.MMMMd(
              Localizations.localeOf(context).toLanguageTag(),
            ).format(wallet.next),
          )
        : lumina.loading
        ? null
        : t.luminaUnavailable;
    return Text(
      [?prefix, ?status].join(' '),
      style: TextStyle(
        color: context.luma.textSecondary,
        fontSize: 13.5,
        height: 1.45,
      ),
    );
  }
}

/// Asks before buying [bundle] (or the unowned items remaining in it). True
/// once every item in the bundle is owned.
Future<bool> showLuminaBundlePurchase(
  BuildContext context, {
  required LuminaBundle bundle,
  required String name,
  required Widget picture,
  required List<String> itemNames,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _BundlePurchaseDialog(
        bundle: bundle,
        name: name,
        picture: picture,
        itemNames: itemNames,
      ),
    ) ??
    false;

class _BundlePurchaseDialog extends StatefulWidget {
  const _BundlePurchaseDialog({
    required this.bundle,
    required this.name,
    required this.picture,
    required this.itemNames,
  });
  final LuminaBundle bundle;
  final String name;
  final Widget picture;
  final List<String> itemNames;

  @override
  State<_BundlePurchaseDialog> createState() => _BundlePurchaseDialogState();
}

class _BundlePurchaseDialogState extends State<_BundlePurchaseDialog> {
  bool _buying = false;
  LuminaPurchase? _outcome;

  Future<void> _buy(LuminaRepository lumina, int price) async {
    setState(() {
      _buying = true;
      _outcome = null;
    });
    final outcome = await lumina.buyBundle(widget.bundle, price);
    if (!mounted) return;
    if (outcome == LuminaPurchase.bought) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _buying = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final wallet = lumina?.wallet;
    final pricing =
        lumina?.bundlePricing(widget.bundle) ??
        luminaBundlePricing(widget.bundle, const <String>{});
    final price = pricing.bundlePrice;
    final accent = Color(widget.bundle.accentHex);
    final short = wallet == null ? 0 : price - wallet.balance;
    final note = switch (_outcome) {
      LuminaPurchase.failed => t.luminaBuyFailed,
      LuminaPurchase.priceChanged => t.luminaPriceChanged,
      _ when short > 0 => t.luminaShort(luminaNumber(context, short)),
      _ => null,
    };
    return AlertDialog(
      title: Text(t.luminaBuyTitle(widget.name)),
      content: SizedBox(
        width: 472,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 128,
                    height: 156,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: luma.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.45)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          luma.background,
                          Color.alphaBlend(
                            accent.withValues(alpha: 0.22),
                            luma.background,
                          ),
                        ],
                      ),
                    ),
                    child: widget.picture,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            LuminaAmount(price, size: 22),
                            if (pricing.savings > 0) ...[
                              Text(
                                luminaNumber(
                                  context,
                                  pricing.remainingOriginalPrice,
                                ),
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 15,
                                  decoration: TextDecoration.lineThrough,
                                  decorationColor: luma.textMuted,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: accent.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  t.mcBundleSave(
                                    luminaNumber(context, pricing.savings),
                                  ),
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.mcBundleBuyWhat,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final itemName in widget.itemNames)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: luma.surfaceHover,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  itemName,
                                  style: TextStyle(
                                    color: luma.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (wallet == null)
                          const LuminaStatusText()
                        else
                          Text(
                            short > 0
                                ? t.luminaHave(
                                    luminaNumber(context, wallet.balance),
                                  )
                                : t.luminaAfter(
                                    luminaNumber(context, wallet.balance),
                                    luminaNumber(context, -short),
                                  ),
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (note != null) ...[
                const SizedBox(height: 16),
                Text(
                  note,
                  style: TextStyle(color: luma.warning, fontSize: 13.5),
                ),
              ],
              if (short > 0) ...[
                const SizedBox(height: 14),
                const LuminaPacks(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _buying ? null : () => Navigator.pop(context, false),
          child: Text(t.commonCancel),
        ),
        if (lumina != null && wallet != null && !pricing.allOwned && short <= 0)
          FilledButton(
            onPressed: _buying ? null : () => _buy(lumina, price),
            child: Text(t.luminaBuyAction(luminaNumber(context, price))),
          ),
      ],
    );
  }
}

/// Asks before buying [item]. True once it is owned.
Future<bool> showLuminaPurchase(
  BuildContext context, {
  required String item,
  required String name,
  required String what,
  required Widget picture,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) =>
          _PurchaseDialog(item: item, name: name, what: what, picture: picture),
    ) ??
    false;

class _PurchaseDialog extends StatefulWidget {
  const _PurchaseDialog({
    required this.item,
    required this.name,
    required this.what,
    required this.picture,
  });
  final String item;
  final String name;
  final String what;
  final Widget picture;

  @override
  State<_PurchaseDialog> createState() => _PurchaseDialogState();
}

class _PurchaseDialogState extends State<_PurchaseDialog> {
  bool _buying = false;
  LuminaPurchase? _outcome;

  Future<void> _buy(LuminaRepository lumina, int price) async {
    setState(() {
      _buying = true;
      _outcome = null;
    });
    final outcome = await lumina.buy(widget.item, price);
    if (!mounted) return;
    if (outcome == LuminaPurchase.bought) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _buying = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final wallet = lumina?.wallet;
    final price = lumina?.priceOf(widget.item);
    final rarity = luminaRarityOf(widget.item, price: price);
    final rarityColor = rarity == null ? null : luminaRarityColor(luma, rarity);
    final short = wallet == null || price == null ? 0 : price - wallet.balance;
    final note = switch (_outcome) {
      LuminaPurchase.failed => t.luminaBuyFailed,
      LuminaPurchase.priceChanged => t.luminaPriceChanged,
      _ when short > 0 => t.luminaShort(luminaNumber(context, short)),
      _ => null,
    };
    return AlertDialog(
      title: Text(t.luminaBuyTitle(widget.name)),
      content: SizedBox(
        width: 452,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 120,
                    height: 130,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: luma.background,
                      borderRadius: BorderRadius.circular(12),
                      border: rarityColor == null
                          ? null
                          : Border.all(
                              color: rarityColor.withValues(alpha: 0.35),
                            ),
                      gradient: rarityColor == null || rarity == null
                          ? null
                          : LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                luma.background,
                                Color.alphaBlend(
                                  rarityColor.withValues(
                                    alpha: luminaRarityGlowAlpha(rarity),
                                  ),
                                  luma.background,
                                ),
                              ],
                            ),
                    ),
                    child: widget.picture,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (price != null) LuminaAmount(price, size: 22),
                            if (rarity != null) LuminaRarityBadge(rarity),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.what,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (wallet == null)
                          const LuminaStatusText()
                        else
                          Text(
                            short > 0
                                ? t.luminaHave(
                                    luminaNumber(context, wallet.balance),
                                  )
                                : t.luminaAfter(
                                    luminaNumber(context, wallet.balance),
                                    luminaNumber(context, -short),
                                  ),
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (note != null) ...[
                const SizedBox(height: 16),
                Text(
                  note,
                  style: TextStyle(color: luma.warning, fontSize: 13.5),
                ),
              ],
              if (short > 0) ...[
                const SizedBox(height: 14),
                const LuminaPacks(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _buying ? null : () => Navigator.pop(context, false),
          child: Text(t.commonCancel),
        ),
        if (lumina != null && wallet != null && price != null && short <= 0)
          FilledButton(
            onPressed: _buying ? null : () => _buy(lumina, price),
            child: Text(t.luminaBuyAction(luminaNumber(context, price))),
          ),
      ],
    );
  }
}
