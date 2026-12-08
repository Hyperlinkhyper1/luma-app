import 'package:flutter/material.dart';

import '../../../../account/plan.dart';
import '../../../../account/plan_selection_page.dart';
import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../settings/settings_scope.dart';
import '../../../../theme/luma_theme.dart';
import 'grocery_budget_ui.dart';
import 'grocery_list_detail_page.dart';
import 'groceries_repository.dart';
import 'groceries_scope.dart';
import 'market_style.dart';
import 'product_search_page.dart';

/// Entry point for the Groceries List plugin — an Orbit-and-up feature.
/// Shows an upgrade prompt for other plans, otherwise the list overview.
class GroceriesPage extends StatefulWidget {
  const GroceriesPage({super.key});

  @override
  State<GroceriesPage> createState() => _GroceriesPageState();
}

class _GroceriesPageState extends State<GroceriesPage> {
  int? _activeListId;
  bool _showSearch = false;

  void _openList(int id) => setState(() {
    _activeListId = id;
    _showSearch = false;
  });

  void _backToLists() => setState(() {
    _activeListId = null;
    _showSearch = false;
  });

  void _openSearch() => setState(() => _showSearch = true);

  void _backToDetail() => setState(() => _showSearch = false);

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final t = L.of(context);

    if (!planAtLeast(settings.selectedPlanId, 'orbit')) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: LumaEmptyState(
          icon: Icons.auto_awesome_rounded,
          title: t.groceriesGateTitle,
          subtitle: t.groceriesGateSubtitle,
          action: LumaPrimaryButton(
            label: t.groceriesUpgradeTo(planById('orbit').name),
            icon: Icons.auto_awesome_rounded,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PlanSelectionPage()),
            ),
          ),
        ),
      );
    }

    if (_showSearch && _activeListId != null) {
      return ProductSearchPage(listId: _activeListId!, onBack: _backToDetail);
    }

    if (_activeListId != null) {
      return GroceryListDetailPage(
        listId: _activeListId!,
        onBack: _backToLists,
        onOpenSearch: _openSearch,
      );
    }

    return _GroceriesOverview(onOpenList: _openList);
  }
}

String _euro(double amount) => '€${amount.toStringAsFixed(2)}';

class _GroceriesOverview extends StatelessWidget {
  const _GroceriesOverview({required this.onOpenList});

  final ValueChanged<int> onOpenList;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = GroceriesScope.of(context);
    final phone = context.isPhoneWidth;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(phone ? 16 : 24, 20, phone ? 16 : 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (!phone) ...[
                    LumaIconBadge(
                      icon: Icons.shopping_cart_rounded,
                      color: luma.accent,
                      size: 48,
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.groceriesTitle,
                          style: context.lumaDecor.applyDisplayFont(
                            TextStyle(
                              color: luma.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.groceriesOverviewSubtitle,
                          style: TextStyle(
                            color: luma.textMuted,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              StreamData<List<GroceryListRecord>>(
                stream: repo.watchLists(),
                builder: (context, lists) {
                  if (lists.isEmpty) {
                    return LumaCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: LumaEmptyState(
                          icon: Icons.local_grocery_store_rounded,
                          title: t.groceriesNoListsTitle,
                          subtitle: t.groceriesNoListsSubtitle,
                          action: LumaPrimaryButton(
                            label: t.groceriesCreateFirstList,
                            icon: Icons.add_rounded,
                            onTap: () => _createList(context, repo),
                          ),
                        ),
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OverviewSummary(lists: lists),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 760
                              ? 3
                              : (constraints.maxWidth >= 480 ? 2 : 1);
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: lists.length + 1,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: 14,
                                  crossAxisSpacing: 14,
                                  mainAxisExtent: 172,
                                ),
                            itemBuilder: (context, i) => i == lists.length
                                ? _NewListTile(
                                    onTap: () => _createList(context, repo),
                                  )
                                : _ListCard(
                                    list: lists[i],
                                    repo: repo,
                                    onOpenList: onOpenList,
                                  ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _createList(
    BuildContext context,
    GroceriesRepository repo,
  ) async {
    final name = await _promptForName(
      context,
      title: L.of(context).groceriesNewList,
    );
    if (name == null || name.trim().isEmpty) return;
    final id = await repo.createList(name.trim());
    if (!context.mounted) return;
    onOpenList(id);
  }
}

/// The strip above the grid: what every list adds up to, and how many
/// lists, items and stores that covers.
class _OverviewSummary extends StatelessWidget {
  const _OverviewSummary({required this.lists});

  final List<GroceryListRecord> lists;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final total = lists.fold<double>(0, (sum, l) => sum + l.total);
    final items = lists.fold<int>(0, (sum, l) => sum + l.itemCount);
    final stores = {for (final l in lists) ...l.markets}.toList()..sort();

    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.lumaDecor.labelText(t.commonTotal),
          style: context.lumaDecor.labelStyle(
            TextStyle(
              color: luma.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _euro(total),
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );

    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _StatChip(
          icon: Icons.format_list_bulleted_rounded,
          label: t.groceriesListCount(lists.length),
        ),
        _StatChip(
          icon: Icons.shopping_basket_outlined,
          label: t.groceriesItemCount(items),
        ),
        if (stores.isNotEmpty)
          _StatChip(
            leading: _MarketStack(markets: stores, size: 18),
            label: t.groceriesStoreCount(stores.length),
          ),
      ],
    );

    return LumaCard(
      child: context.isPhoneWidth
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [amount, const SizedBox(height: 12), chips],
            )
          : Row(
              children: [
                amount,
                const SizedBox(width: 24),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: chips,
                  ),
                ),
              ],
            ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, this.icon, this.leading});

  final String label;
  final IconData? icon;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: ShapeDecoration(
        color: luma.background,
        shape: context.lumaDecor.pillShape(
          side: BorderSide(color: luma.border),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?leading,
          if (icon != null) Icon(icon, size: 15, color: luma.textSecondary),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Overlapping store monograms, as on a shared-avatars row.
class _MarketStack extends StatelessWidget {
  const _MarketStack({required this.markets, this.size = 24});

  final List<String> markets;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ring = context.luma.surface;
    final step = size * 0.86;
    final ringed = size + 4;
    return SizedBox(
      width: ringed + step * (markets.length - 1),
      height: ringed,
      child: Stack(
        children: [
          for (var i = markets.length - 1; i >= 0; i--)
            Positioned(
              left: step * i,
              child: MarketBadge(slug: markets[i], size: ringed, ring: ring),
            ),
        ],
      ),
    );
  }
}

/// Lifts its child slightly while hovered, so cards read as clickable.
class _HoverLift extends StatefulWidget {
  const _HoverLift({required this.child, required this.onTap, this.label});

  final Widget child;
  final VoidCallback onTap;
  final String? label;

  @override
  State<_HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<_HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.list,
    required this.repo,
    required this.onOpenList,
  });

  final GroceryListRecord list;
  final GroceriesRepository repo;
  final ValueChanged<int> onOpenList;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final empty = list.itemCount == 0;
    final finance = groceryFinanceOf(context);
    final tint = list.markets.length == 1
        ? colorForMarket(list.markets.single, luma)
        : luma.accent;

    return _HoverLift(
      label: t.groceriesOpenList,
      onTap: () => onOpenList(list.id),
      child: LumaCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LumaIconBadge(
                  icon: empty
                      ? Icons.playlist_add_rounded
                      : Icons.shopping_basket_rounded,
                  color: empty ? luma.textMuted : tint,
                  size: 38,
                ),
                const Spacer(),
                if (list.budget != null)
                  GroceryBudgetBadge(budget: list.budget!, finance: finance),
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: luma.textMuted,
                  ),
                  color: luma.surface,
                  onSelected: (v) {
                    switch (v) {
                      case 'rename':
                        _rename(context);
                      case 'budget':
                        if (finance != null) {
                          showGroceryBudgetDialog(
                            context,
                            listId: list.id,
                            repo: repo,
                            finance: finance,
                            current: list.budget,
                          );
                        }
                      case 'delete':
                        _confirmDelete(context);
                    }
                  },
                  itemBuilder: (context) => [
                    _menuItem(
                      'rename',
                      Icons.edit_rounded,
                      t.commonRename,
                      luma,
                    ),
                    if (finance != null)
                      _menuItem(
                        'budget',
                        Icons.savings_outlined,
                        t.groceriesBudgetDialogTitle,
                        luma,
                      ),
                    _menuItem(
                      'delete',
                      Icons.delete_outline_rounded,
                      t.commonDelete,
                      luma,
                      danger: true,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Text(
                list.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              empty
                  ? t.groceriesEmptyListHint
                  : t.groceriesItemCount(list.itemCount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (list.markets.isNotEmpty)
                    _MarketStack(markets: list.markets, size: 22),
                  const Spacer(),
                  Text(
                    _euro(list.total),
                    style: TextStyle(
                      color: empty ? luma.textMuted : luma.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final name = await _promptForName(
      context,
      title: L.of(context).groceriesRenameList,
      initial: list.name,
    );
    if (name == null || name.trim().isEmpty) return;
    await repo.renameList(list.id, name.trim());
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final luma = context.luma;
    final t = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: luma.surface,
        title: Text(
          t.groceriesDeleteListTitle(list.name),
          style: TextStyle(color: luma.textPrimary),
        ),
        content: Text(
          t.groceriesDeleteListBody,
          style: TextStyle(color: luma.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              t.commonCancel,
              style: TextStyle(color: luma.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.commonDelete, style: TextStyle(color: luma.danger)),
          ),
        ],
      ),
    );
    if (ok == true) await repo.deleteList(list.id);
  }
}

/// The last cell of the grid: an outlined "new list" slot.
class _NewListTile extends StatelessWidget {
  const _NewListTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return _HoverLift(
      onTap: onTap,
      child: Container(
        decoration: ShapeDecoration(
          color: luma.accent.withValues(alpha: 0.05),
          shape: context.lumaDecor.cardShape(
            side: BorderSide(
              color: luma.accent.withValues(alpha: 0.28),
              width: 1.2,
            ),
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: luma.accent.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.add_rounded, color: luma.accent, size: 22),
              ),
              const SizedBox(height: 10),
              Text(
                t.groceriesNewList,
                style: TextStyle(
                  color: luma.accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

PopupMenuItem<String> _menuItem(
  String value,
  IconData icon,
  String label,
  LumaPalette luma, {
  bool danger = false,
}) {
  return PopupMenuItem<String>(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 18, color: danger ? luma.danger : luma.textSecondary),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(color: luma.textPrimary)),
      ],
    ),
  );
}

Future<String?> _promptForName(
  BuildContext context, {
  required String title,
  String? initial,
}) {
  final controller = TextEditingController(text: initial);
  final luma = context.luma;
  final t = L.of(context);
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: luma.surface,
      title: Text(title, style: TextStyle(color: luma.textPrimary)),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: TextStyle(color: luma.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          hintText: t.groceriesListNameHint,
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
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(t.commonSave, style: TextStyle(color: luma.accent)),
        ),
      ],
    ),
  );
}
