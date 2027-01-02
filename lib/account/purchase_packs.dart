import 'package:flutter/material.dart';

import '../app/widgets.dart';
import '../l10n/app_localizations.dart';
import '../lumina/lumina_packs.dart';
import '../theme/luma_theme.dart';
import 'ai_credits_section.dart';

/// One pack as [PurchasePackGrid] shows it.
class PurchasePack {
  const PurchasePack({
    required this.label,
    required this.amount,
    required this.priceCents,
    required this.priceLabel,
    required this.onBuy,
  });

  final String label;
  final int amount;
  final int priceCents;
  final String priceLabel;
  final VoidCallback onBuy;

  /// How much less the same amount costs here than in [smallest], in whole
  /// percents.
  int savingOver(PurchasePack smallest) {
    final regular = smallest.priceCents * amount / smallest.amount;
    return ((1 - priceCents / regular) * 100).round();
  }
}

/// Everything that is bought once, on top of a plan: AI credits and Lumina,
/// next to each other when there is room.
class OneTimePurchases extends StatelessWidget {
  const OneTimePurchases({super.key});

  static const _gap = 16.0;
  static const _sideBySide = 920.0;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.planOneTimeTitle,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          t.planOneTimeSubtitle,
          style: TextStyle(color: luma.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < _sideBySide) {
              return const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AiCreditsSection(),
                  SizedBox(height: _gap),
                  LuminaSection(),
                ],
              );
            }
            // IntrinsicHeight can't measure a LayoutBuilder, so the grids are
            // told how many columns fit.
            final each = (constraints.maxWidth - _gap) / 2;
            final columns = PurchasePackGrid.columnsFor(each - 44);
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: AiCreditsSection(columns: columns)),
                  const SizedBox(width: _gap),
                  Expanded(child: LuminaSection(columns: columns)),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// A card for one kind of thing to buy: what it is, how much the account has
/// left of it, and the packs.
class PurchaseSection extends StatelessWidget {
  const PurchaseSection({
    super.key,
    required this.badge,
    required this.title,
    required this.body,
    required this.grid,
    this.balance,
  });

  final Widget badge;
  final String title;
  final String body;

  /// Left out while it isn't known.
  final String? balance;
  final Widget grid;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              badge,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: TextStyle(
                        color: luma.textMuted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    if (balance case final String balance) ...[
                      const SizedBox(height: 6),
                      Text(
                        t.planBalance(balance),
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(top: 18), child: grid),
        ],
      ),
    );
  }
}

/// The packs of one kind, smallest first, each with a bigger pile of [coin].
class PurchasePackGrid extends StatelessWidget {
  const PurchasePackGrid({
    super.key,
    required this.packs,
    required this.coin,
    this.columns,
  });

  final List<PurchasePack> packs;
  final Widget Function(double size) coin;

  /// As many as fit when null.
  final int? columns;

  static const _gap = 12.0;

  static int columnsFor(double width) =>
      width >= 600 ? 4 : (width >= 240 ? 2 : 1);

  @override
  Widget build(BuildContext context) {
    if (columns case final int columns) return _rows(columns);
    return LayoutBuilder(
      builder: (context, constraints) =>
          _rows(columnsFor(constraints.maxWidth)),
    );
  }

  Widget _rows(int columns) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var start = 0; start < packs.length; start += columns) ...[
        if (start > 0) const SizedBox(height: _gap),
        Row(
          children: [
            for (var i = start; i < start + columns; i++) ...[
              if (i > start) const SizedBox(width: _gap),
              Expanded(
                child: i < packs.length
                    ? _PackTile(
                        pack: packs[i],
                        saving: packs[i].savingOver(packs.first),
                        pile: _Pile(tier: i, coin: coin),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ],
    ],
  );
}

class _PackTile extends StatefulWidget {
  const _PackTile({
    required this.pack,
    required this.saving,
    required this.pile,
  });

  final PurchasePack pack;
  final int saving;
  final Widget pile;

  @override
  State<_PackTile> createState() => _PackTileState();
}

class _PackTileState extends State<_PackTile> {
  bool _hovering = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final lit = _hovering || _focused;
    final shape = decor.cardShape(
      side: BorderSide(
        color: lit ? luma.accent : luma.border,
        width: decor.borderWidth,
      ),
    );
    return Material(
      color: luma.background,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.pack.onBuy,
        onHover: (on) => setState(() => _hovering = on),
        onFocusChange: (on) => setState(() => _focused = on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: widget.pile),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.pack.label,
                  maxLines: 1,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.saving > 0 ? t.planPackSave(widget.saving) : '',
                  maxLines: 1,
                  style: TextStyle(
                    color: luma.success,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                decoration: ShapeDecoration(
                  color: lit ? luma.accent : luma.accentSubtle,
                  shape: decor.buttonShape(),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    t.planCreditsBuy(widget.pack.priceLabel),
                    maxLines: 1,
                    style: TextStyle(
                      color: lit ? luma.onAccent : luma.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pile of coins that grows with the pack.
class _Pile extends StatelessWidget {
  const _Pile({required this.tier, required this.coin});

  final int tier;
  final Widget Function(double size) coin;

  static const _size = Size(96, 54);

  /// Each coin's middle and size, back to front.
  static const _piles = <List<(double, double, double)>>[
    [(48, 30, 38)],
    [(36, 26, 34), (60, 32, 38)],
    [(48, 18, 32), (30, 34, 34), (65, 34, 36)],
    [(35, 17, 30), (61, 17, 30), (19, 36, 32), (77, 36, 32), (48, 34, 38)],
  ];

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: _size,
    child: Stack(
      children: [
        for (final (x, y, size) in _piles[tier.clamp(0, _piles.length - 1)])
          Positioned(left: x - size / 2, top: y - size / 2, child: coin(size)),
      ],
    ),
  );
}
