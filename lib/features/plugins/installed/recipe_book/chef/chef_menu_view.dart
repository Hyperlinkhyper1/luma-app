import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/web_link.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../recipe_models.dart';
import '../recipe_widgets.dart';
import 'chef_planner.dart';
import 'chef_recipes.dart';
import 'meal_chef_models.dart';

/// The menu the chef made: a card with a photo for every day, and below them
/// the whole recipe of the day that is selected. A single meal is only that
/// recipe.
class ChefMenuView extends StatelessWidget {
  const ChefMenuView({
    super.key,
    required this.planner,
    required this.selected,
    required this.onSelect,
    required this.onSwap,
    required this.onRetry,
    required this.onPickStart,
  });

  final ChefPlanner planner;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onSwap;
  final ValueChanged<int> onRetry;
  final VoidCallback onPickStart;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final menu = planner.menu;
    if (menu.isEmpty) return const SizedBox.shrink();
    final index = selected.clamp(0, menu.length - 1);
    final day = menu[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (menu.length > 1) ...[
          _header(context, t),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, box) {
            const gap = 12.0;
            final columns = box.maxWidth >= 860
                ? 4
                : box.maxWidth >= 560
                    ? 3
                    : 2;
            final width = (box.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, d) in menu.indexed)
                  SizedBox(
                    width: width,
                    child: _DayTile(
                      day: d,
                      date: planner.dateOf(i),
                      selected: i == index,
                      canSwap: !planner.busy,
                      onTap: () => onSelect(i),
                      onSwap: () => onSwap(i),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: 18),
        ],
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          layoutBuilder: (child, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?child],
          ),
          child: ChefMealCard(
            key: ValueKey((index, day, day.state)),
            day: day,
            date: menu.length > 1 ? planner.dateOf(index) : null,
            onRetry: planner.busy ? null : () => onRetry(index),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, L t) {
    final luma = context.luma;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text(t.mealChefYourMenu,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800)),
        Material(
          color: luma.surface,
          shape: StadiumBorder(side: BorderSide(color: luma.border)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onPickStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.event_rounded, size: 16, color: luma.accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                        t.mealChefStartsOn(DateFormat('EEE d MMM', t.localeName)
                            .format(planner.start)),
                        style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.date,
    required this.selected,
    required this.canSwap,
    required this.onTap,
    required this.onSwap,
  });

  final ChefDay day;
  final DateTime date;
  final bool selected;
  final bool canSwap;
  final VoidCallback onTap;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final failed = day.state == ChefDayState.failed;
    final cooking = day.state == ChefDayState.cooking;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: luma.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: selected ? luma.accent : luma.border,
              width: selected ? 2 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 128,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ChefPhoto(
                        url: day.recipe?.imageUrl, category: day.category),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: _onPhoto(
                          DateFormat('EEE d', t.localeName).format(date)),
                    ),
                    if (canSwap)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: IconButton(
                          tooltip: t.mealChefSwapDish,
                          onPressed: onSwap,
                          iconSize: 17,
                          constraints: const BoxConstraints.tightFor(
                              width: 34, height: 34),
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.55),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.shuffle_rounded),
                        ),
                      ),
                    if (cooking)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          color: luma.accent,
                          backgroundColor: Colors.transparent,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 38,
                      child: Text(day.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14,
                              height: 1.3,
                              fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                            failed
                                ? Icons.error_outline_rounded
                                : Icons.schedule_rounded,
                            size: 13,
                            color: failed ? luma.danger : luma.textMuted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                              failed
                                  ? t.mealChefDayFailed
                                  : [
                                      if (day.minutes > 0)
                                        formatRecipeTime(day.minutes, t),
                                      if (day.recipe case final r?)
                                        kMealChefStores[r.store]!,
                                    ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color:
                                      failed ? luma.danger : luma.textMuted,
                                  fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _onPhoto(String text, {IconData? icon}) => DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
            if (icon != null) ...[
              const SizedBox(width: 5),
              Icon(icon, size: 13, color: Colors.white),
            ],
          ],
        ),
      ),
    );

/// A supermarket's photo of a recipe, or the category's own colours while it
/// loads and when there is none.
class ChefPhoto extends StatelessWidget {
  const ChefPhoto({super.key, required this.url, required this.category});

  final String? url;
  final String category;

  @override
  Widget build(BuildContext context) {
    final placeholder = RecipePlaceholder(category: category);
    final address = url;
    if (address == null) return placeholder;
    return Image.network(
      address,
      fit: BoxFit.cover,
      cacheWidth: 1100,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (_, child, frame, sync) => sync
          ? child
          : AnimatedCrossFade(
              duration: const Duration(milliseconds: 250),
              crossFadeState: frame == null
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: placeholder,
              secondChild: child,
              layoutBuilder: (top, _, bottom, _) => Stack(
                fit: StackFit.expand,
                children: [bottom, top],
              ),
            ),
    );
  }
}

/// One day's whole recipe.
class ChefMealCard extends StatelessWidget {
  const ChefMealCard({super.key, required this.day, this.date, this.onRetry});

  final ChefDay day;
  final DateTime? date;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final meal = day.meal;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hero(context, t),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: meal != null
                ? _recipe(luma, t, meal)
                : _waiting(luma, t),
          ),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context, L t) {
    final photo = day.recipe?.imageUrl;
    final source = day.recipe;
    final servings = day.meal?.servings;
    final title = day.title;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: photo == null ? 150 : 300),
      child: Stack(
        alignment: Alignment.bottomLeft,
        children: [
          Positioned.fill(child: ChefPhoto(url: photo, category: day.category)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.15, 0.65, 1],
                  colors: [
                    Colors.black.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.6),
                    Colors.black.withValues(alpha: 0.86),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (date case final d?)
                  Text(DateFormat('EEEE d MMMM', t.localeName).format(d),
                      style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                if (title.isNotEmpty)
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          height: 1.2,
                          fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _onPhoto(localizedRecipeCategory(t, day.category)),
                    if (day.minutes > 0)
                      _onPhoto(formatRecipeTime(day.minutes, t)),
                    if (servings != null)
                      _onPhoto(t.recipeServingsCount(servings)),
                  ],
                ),
              ],
            ),
          ),
          if (source != null)
            Positioned(
              top: 14,
              right: 14,
              child: source.isComplete
                  ? Semantics(
                      link: true,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => openWebLink(source.url),
                          child: _onPhoto(_sourceLabel(t, source),
                              icon: Icons.open_in_new_rounded),
                        ),
                      ),
                    )
                  : _onPhoto(_sourceLabel(t, source)),
            ),
        ],
      ),
    );
  }

  static String _sourceLabel(L t, StoreRecipe source) {
    final store = kMealChefStores[source.store]!;
    return source.isComplete
        ? t.mealChefRecipeFrom(store)
        : t.mealChefInspiredBy(store);
  }

  Widget _waiting(LumaPalette luma, L t) {
    final failed = day.state == ChefDayState.failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (day.dish.description.isNotEmpty) ...[
          Text(day.dish.description,
              style: TextStyle(
                  color: luma.textSecondary, fontSize: 14, height: 1.45)),
          const SizedBox(height: 16),
        ],
        Builder(
          builder: (context) {
            final status = Row(
              children: [
                if (failed)
                  Icon(Icons.error_outline_rounded,
                      size: 18, color: luma.danger)
                else
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: luma.accent),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      failed
                          ? day.error ?? t.mealChefDayFailed
                          : t.mealChefWritingRecipe,
                      style: TextStyle(
                          color: failed ? luma.danger : luma.textSecondary,
                          fontSize: 13.5)),
                ),
              ],
            );
            if (!failed) return status;
            return LumaResponsiveRow(
              breakpoint: 380,
              primary: status,
              trailing: TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(t.mealChefRetry),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _recipe(LumaPalette luma, L t, ChefMeal meal) {
    final ingredients = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(luma, t.mealChefIngredients),
        const SizedBox(height: 6),
        for (final (i, item) in meal.ingredients.indexed)
          DecoratedBox(
            decoration: BoxDecoration(
              border: i == meal.ingredients.length - 1
                  ? null
                  : Border(bottom: BorderSide(color: luma.border)),
            ),
            child: _ingredientRow(luma, t, item),
          ),
      ],
    );
    final steps = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(luma, t.mealChefSteps),
        const SizedBox(height: 12),
        for (final (i, step) in meal.steps.indexed) _step(luma, i + 1, step),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (meal.description.isNotEmpty)
          Text(meal.description,
              style: TextStyle(
                  color: luma.textSecondary, fontSize: 14, height: 1.5)),
        if (meal.allergyNote.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: luma.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.health_and_safety_outlined,
                    size: 18, color: luma.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(meal.allergyNote,
                      style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13,
                          height: 1.4)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 680) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [ingredients, const SizedBox(height: 24), steps],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: ingredients),
              const SizedBox(width: 32),
              Expanded(flex: 3, child: steps),
            ],
          );
        }),
      ],
    );
  }

  Widget _heading(LumaPalette luma, String text) => Text(text,
      style: TextStyle(
          color: luma.textPrimary, fontSize: 16, fontWeight: FontWeight.w800));

  Widget _step(LumaPalette luma, int number, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 28,
              child: Text('$number',
                  style: TextStyle(
                      color: luma.accent,
                      fontSize: 18,
                      height: 1.2,
                      fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: luma.textPrimary, fontSize: 14, height: 1.5)),
            ),
          ],
        ),
      );

  Widget _ingredientRow(LumaPalette luma, L t, ChefIngredient i) {
    final unit = i.unit.isEmpty ? '' : localizedRecipeUnit(t, i.unit);
    final quantity = [
      i.amount,
      if (i.unit != 'piece') unit,
    ].where((s) => s.isNotEmpty).join(' ');
    final badge = i.fromDeal
        ? _tag(luma, t.mealChefOnSale, luma.success)
        : (i.pantry ? _tag(luma, t.mealChefPantry, luma.textMuted) : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 360;
          if (narrow && badge != null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        i.name,
                        style: TextStyle(
                          color:
                              i.pantry ? luma.textSecondary : luma.textPrimary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (quantity.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Text(
                        quantity,
                        style: TextStyle(
                          color:
                              i.pantry ? luma.textSecondary : luma.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                _tag(
                  luma,
                  i.fromDeal ? t.mealChefOnSale : t.mealChefPantry,
                  i.fromDeal ? luma.success : luma.textMuted,
                  leftMargin: 0,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(i.name,
                    style: TextStyle(
                        color: i.pantry ? luma.textSecondary : luma.textPrimary,
                        fontSize: 14)),
              ),
              if (badge != null) badge,
              if (quantity.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(quantity,
                    style: TextStyle(
                        color: i.pantry ? luma.textSecondary : luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _tag(LumaPalette luma, String text, Color color,
          {double leftMargin = 6}) =>
      Container(
        margin: EdgeInsets.only(left: leftMargin),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}
