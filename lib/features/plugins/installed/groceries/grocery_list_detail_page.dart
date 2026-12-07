import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'groceries_repository.dart';
import 'groceries_scope.dart';
import 'grocery_budget.dart';
import 'grocery_budget_ui.dart';
import 'market_style.dart';

String _euro(double amount) => '€${amount.toStringAsFixed(2)}';

/// One shopping list: items auto-grouped by supermarket, then by
/// category/aisle within each, with per-market and grand totals.
class GroceryListDetailPage extends StatelessWidget {
  const GroceryListDetailPage({
    super.key,
    required this.listId,
    required this.onBack,
    required this.onOpenSearch,
  });

  final int listId;
  final VoidCallback onBack;
  final VoidCallback onOpenSearch;

  static const double _maxWidth = 980;

  @override
  Widget build(BuildContext context) {
    final repo = GroceriesScope.of(context);
    final itemsStream = repo.watchItems(listId);

    return StreamBuilder<String?>(
      stream: repo.watchListName(listId),
      builder: (context, snapshot) => _buildContent(
        context,
        repo,
        itemsStream,
        snapshot.data ?? L.of(context).groceriesListFallbackTitle,
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    GroceriesRepository repo,
    Stream<List<GroceryListItemRecord>> itemsStream,
    String name,
  ) {
    final t = L.of(context);
    final phone = context.isPhoneWidth;
    final side = phone ? 12.0 : 24.0;
    final finance = groceryFinanceOf(context);

    return StreamData<List<GroceryListItemRecord>>(
      stream: itemsStream,
      builder: (context, items) {
        final groups = _groupByMarket(items);
        return LayoutBuilder(
          builder: (context, constraints) {
            final inset = constraints.maxWidth > _maxWidth + side * 2
                ? (constraints.maxWidth - _maxWidth) / 2
                : side;
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    inset - (phone ? 4 : 8),
                    phone ? 6 : 12,
                    inset,
                    8,
                  ),
                  child: _Header(
                    name: name,
                    items: items,
                    storeCount: groups.length,
                    onBack: onBack,
                    onOpenSearch: onOpenSearch,
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: LumaEmptyState(
                            icon: Icons.shopping_basket_outlined,
                            title: t.groceriesNoItemsTitle,
                            subtitle: t.groceriesNoItemsSubtitle,
                            action: LumaPrimaryButton(
                              label: t.groceriesAddProducts,
                              icon: Icons.search_rounded,
                              onTap: onOpenSearch,
                            ),
                          ),
                        )
                      : ListView(
                          padding: EdgeInsets.fromLTRB(inset, 8, inset, 32),
                          children: [
                            _TotalCard(
                              groups: groups,
                              onShare: () =>
                                  _shareOnWhatsApp(context, name, groups),
                            ),
                            if (finance != null) ...[
                              const SizedBox(height: 12),
                              GroceryBudgetCard(
                                listId: listId,
                                listName: name,
                                listCents: euroToCents(
                                  groups.fold<double>(
                                    0,
                                    (sum, g) => sum + g.subtotal,
                                  ),
                                ),
                                repo: repo,
                                finance: finance,
                              ),
                            ],
                            const SizedBox(height: 16),
                            for (final group in groups) ...[
                              _MarketSection(
                                group: group,
                                repo: repo,
                                onShare: () =>
                                    _shareOnWhatsApp(context, name, [group]),
                              ),
                              const SizedBox(height: 14),
                            ],
                          ],
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.items,
    required this.storeCount,
    required this.onBack,
    required this.onOpenSearch,
  });

  final String name;
  final List<GroceryListItemRecord> items;
  final int storeCount;
  final VoidCallback onBack;
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final phone = context.isPhoneWidth;
    final subtitle = [
      t.groceriesItemCount(items.length),
      if (storeCount > 0) t.groceriesStoreCount(storeCount),
    ].join('  ·  ');

    return Row(
      children: [
        IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: luma.textPrimary),
          tooltip: t.groceriesBackToLists,
          onPressed: onBack,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.lumaDecor.applyDisplayFont(
                  TextStyle(
                    color: luma.textPrimary,
                    fontSize: phone ? 18 : 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (phone)
          IconButton.filled(
            tooltip: t.groceriesAddProducts,
            style: IconButton.styleFrom(
              backgroundColor: luma.accent,
              foregroundColor: luma.onAccent,
            ),
            icon: const Icon(Icons.add_shopping_cart_rounded),
            onPressed: onOpenSearch,
          )
        else
          LumaPrimaryButton(
            label: t.groceriesAddProducts,
            icon: Icons.search_rounded,
            onTap: onOpenSearch,
          ),
      ],
    );
  }
}

/// The grand total, a bar showing how it splits across the stores, and the
/// share action for the whole list.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.groups, required this.onShare});

  final List<_MarketGroup> groups;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final decor = context.lumaDecor;
    final grandTotal = groups.fold<double>(0, (sum, g) => sum + g.subtotal);
    final priced = groups.where((g) => g.subtotal > 0).toList();

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    decor.labelText(t.commonTotal),
                    style: decor.labelStyle(
                      TextStyle(
                        color: luma.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _euro(grandTotal),
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LumaGhostButton(
                    label: t.groceriesShareOnWhatsApp,
                    icon: Icons.share_outlined,
                    onTap: onShare,
                  ),
                ],
              ),
            ],
          ),
          if (priced.isNotEmpty) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(decor.notched ? 0 : 5),
              child: SizedBox(
                height: 10,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < priced.length; i++) ...[
                      if (i > 0)
                        SizedBox(
                          width: 2,
                          child: ColoredBox(color: luma.surface),
                        ),
                      Expanded(
                        flex: (priced[i].subtotal * 100).round().clamp(
                          1,
                          1 << 30,
                        ),
                        child: ColoredBox(
                          color: colorForMarket(priced[i].marketSlug, luma),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                for (final g in groups)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: colorForMarket(g.marketSlug, luma),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          g.marketName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _euro(g.subtotal),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MarketGroup {
  _MarketGroup(this.marketSlug, this.marketName, this.items);
  final String marketSlug;
  final String marketName;
  final List<GroceryListItemRecord> items;
  double get subtotal => items.fold(0, (sum, i) => sum + i.lineTotal);
}

List<_MarketGroup> _groupByMarket(List<GroceryListItemRecord> items) {
  final map = <String, _MarketGroup>{};
  for (final item in items) {
    map
        .putIfAbsent(
          item.market,
          () => _MarketGroup(item.market, item.marketName, []),
        )
        .items
        .add(item);
  }
  final groups = map.values.toList()
    ..sort((a, b) => a.marketName.compareTo(b.marketName));
  return groups;
}

Future<void> _shareOnWhatsApp(
  BuildContext context,
  String listName,
  List<_MarketGroup> groups,
) async {
  final t = L.of(context);
  final message = [
    listName,
    for (final group in groups)
      [
        '*${group.marketName}*',
        for (final item in group.items) '- ${item.quantity} × ${item.name}',
      ].join('\n'),
  ].join('\n\n');
  final url = Uri(
    scheme: 'https',
    host: 'wa.me',
    path: '/',
    query: 'text=${Uri.encodeComponent(message)}',
  );
  try {
    if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(t.groceriesWhatsAppOpenFailed),
      action: SnackBarAction(
        label: t.commonCopy,
        onPressed: () => Clipboard.setData(ClipboardData(text: message)),
      ),
    ),
  );
}

Map<String, List<GroceryListItemRecord>> _groupByCategory(
  List<GroceryListItemRecord> items,
  String otherLabel,
) {
  final map = <String, List<GroceryListItemRecord>>{};
  for (final item in items) {
    final key = (item.category != null && item.category!.trim().isNotEmpty)
        ? item.category!.trim()
        : otherLabel;
    map.putIfAbsent(key, () => []).add(item);
  }
  return map;
}

class _MarketSection extends StatelessWidget {
  const _MarketSection({
    required this.group,
    required this.repo,
    required this.onShare,
  });

  final _MarketGroup group;
  final GroceriesRepository repo;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final color = colorForMarket(group.marketSlug, luma);
    final categories = _groupByCategory(group.items, t.commonOther);
    final categoryKeys = categories.keys.toList()..sort();
    final phone = context.isPhoneWidth;

    return LumaCard(
      padding: EdgeInsets.fromLTRB(phone ? 14 : 20, 16, phone ? 6 : 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MarketBadge(
                slug: group.marketSlug,
                name: group.marketName,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.marketName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      t.groceriesItemCount(group.items.length),
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _euro(group.subtotal),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.share_outlined,
                  size: 19,
                  color: luma.textMuted,
                ),
                tooltip: t.groceriesShareMarketOnWhatsApp(group.marketName),
                onPressed: onShare,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 2,
            margin: const EdgeInsetsDirectional.only(end: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color, color.withValues(alpha: 0)],
              ),
            ),
          ),
          for (final category in categoryKeys) ...[
            const SizedBox(height: 14),
            _CategoryLabel(
              label: category,
              count: categories[category]!.length,
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < categories[category]!.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: phone ? 56 : 60,
                    end: 8,
                  ),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: luma.border.withValues(alpha: 0.6),
                  ),
                ),
              _ItemRow(item: categories[category]![i], repo: repo),
            ],
          ],
        ],
      ),
    );
  }
}

class _CategoryLabel extends StatelessWidget {
  const _CategoryLabel({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Flexible(
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: ShapeDecoration(
            color: luma.background,
            shape: context.lumaDecor.pillShape(),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.repo});

  final GroceryListItemRecord item;
  final GroceriesRepository repo;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final phone = context.isPhoneWidth;

    final thumb = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 44,
        height: 44,
        child: item.imageUrl == null
            ? _ImageFallback(market: item.market)
            : Image.network(
                item.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _ImageFallback(market: item.market),
              ),
      ),
    );

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          item.name,
          maxLines: phone ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (item.brand != null)
          Text(
            item.brand!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
      ],
    );

    final price = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          item.price == null ? '—' : _euro(item.lineTotal),
          textAlign: TextAlign.right,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (item.price != null && item.quantity > 1)
          Text(
            t.groceriesUnitPrice(_euro(item.price!)),
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
      ],
    );

    final remove = IconButton(
      icon: Icon(Icons.close_rounded, size: 18, color: luma.textMuted),
      tooltip: t.commonRemove,
      visualDensity: VisualDensity.compact,
      onPressed: () => repo.removeItem(item),
    );

    if (phone) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            thumb,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _QuantityStepper(item: item, repo: repo),
                      const Spacer(),
                      price,
                    ],
                  ),
                ],
              ),
            ),
            remove,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          thumb,
          const SizedBox(width: 14),
          Expanded(child: title),
          const SizedBox(width: 12),
          _QuantityStepper(item: item, repo: repo),
          const SizedBox(width: 16),
          SizedBox(width: 78, child: price),
          const SizedBox(width: 4),
          remove,
        ],
      ),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback({required this.market});
  final String market;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = colorForMarket(market, luma);
    return Container(
      color: Color.alphaBlend(color.withValues(alpha: 0.14), luma.background),
      child: Icon(
        Icons.local_grocery_store_outlined,
        size: 20,
        color: color.withValues(alpha: 0.85),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({required this.item, required this.repo});

  final GroceryListItemRecord item;
  final GroceriesRepository repo;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final last = item.quantity <= 1;
    return Container(
      height: 32,
      decoration: ShapeDecoration(
        color: luma.background,
        shape: context.lumaDecor.pillShape(
          side: BorderSide(color: luma.border),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: last ? Icons.delete_outline_rounded : Icons.remove_rounded,
            tooltip: last ? t.commonRemove : null,
            color: last ? luma.danger : luma.textSecondary,
            onTap: () => repo.setQuantity(item, item.quantity - 1),
          ),
          SizedBox(
            width: 26,
            child: Text(
              '${item.quantity}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _StepperButton(
            icon: Icons.add_rounded,
            color: luma.accent,
            onTap: () => repo.setQuantity(item, item.quantity + 1),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.onTap,
    required this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = InkResponse(
      onTap: onTap,
      radius: 18,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(icon, size: 16, color: color),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}
