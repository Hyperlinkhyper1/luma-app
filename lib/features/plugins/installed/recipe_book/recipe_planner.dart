import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/widgets.dart';
import '../../../../account/plan.dart';
import '../../../../settings/ai_features.dart';
import '../../../../settings/settings_scope.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'chef/meal_chef_page.dart';
import 'recipe_book_controller.dart';
import 'recipe_models.dart';
import 'recipe_widgets.dart';

/// 2024-01-01 is a Monday, so day N of January 2024 has ISO weekday N.
DateTime _dayOfWeek(int weekday) => DateTime(2024, 1, weekday);

String _weekdayName(int weekday, String locale) => DateFormat.EEEE(locale).format(_dayOfWeek(weekday));

String _weekdayShort(int weekday, String locale) => DateFormat.E(locale).format(_dayOfWeek(weekday));

String _formatDate(DateTime d, String locale) => DateFormat('d MMM', locale).format(d);

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Opens the meal planner as its own full screen (more room than a popup).
Future<void> showRecipePlanner(
    BuildContext context, RecipeBookController controller) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _RecipePlannerScreen(controller: controller),
    ),
  );
}

class _RecipePlannerScreen extends StatelessWidget {
  const _RecipePlannerScreen({required this.controller});
  final RecipeBookController controller;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        iconTheme: IconThemeData(color: luma.textSecondary),
        title: Text(t.recipePlannerTitle,
            style: TextStyle(
                color: luma.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        actions: [
          _WeekStartMenu(controller: controller),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: RecipePlannerView(controller: controller),
            ),
          ),
        ),
      ),
    );
  }
}

/// The week-start setting, tucked into the app bar: it is set once, so it
/// doesn't need a row of its own above the days.
class _WeekStartMenu extends StatelessWidget {
  const _WeekStartMenu({required this.controller});
  final RecipeBookController controller;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final current = controller.weekStartsOn;
        return PopupMenuButton<int>(
          tooltip: t.recipeWeekStartsOn,
          initialValue: current,
          color: luma.surface,
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: luma.border),
          ),
          onSelected: (v) => controller.setWeekStartsOn(v),
          itemBuilder: (_) => [
            PopupMenuItem<int>(
              enabled: false,
              height: 32,
              child: Text(t.recipeWeekStartsOn.toUpperCase(),
                  style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800)),
            ),
            for (var d = 1; d <= 7; d++)
              PopupMenuItem<int>(
                value: d,
                height: 40,
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: d == current
                          ? Icon(Icons.check_rounded,
                              size: 16, color: luma.accent)
                          : null,
                    ),
                    Text(_weekdayName(d, t.localeName),
                        style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13,
                            fontWeight: d == current
                                ? FontWeight.w700
                                : FontWeight.w500)),
                  ],
                ),
              ),
          ],
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: luma.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.first_page_rounded,
                    size: 16, color: luma.textSecondary),
                const SizedBox(width: 6),
                Text(_weekdayShort(current, t.localeName),
                    style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(width: 2),
                Icon(Icons.expand_more_rounded,
                    size: 16, color: luma.textMuted),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The meal planner body: a navigable week (prev/next) whose days each hold
/// their own plan, with a strip that shows which days are filled in. Kept
/// separate so it can be embedded anywhere; [showRecipePlanner] wraps it in a
/// full screen and adds the week-start menu.
class RecipePlannerView extends StatefulWidget {
  const RecipePlannerView({super.key, required this.controller});
  final RecipeBookController controller;

  @override
  State<RecipePlannerView> createState() => _RecipePlannerViewState();
}

class _RecipePlannerViewState extends State<RecipePlannerView> {
  late DateTime _weekStart;
  late int _startsOn;
  final _dayKeys = List.generate(7, (_) => GlobalKey());

  RecipeBookController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _startsOn = _controller.weekStartsOn;
    _weekStart = _weekStartContaining(DateTime.now(), _startsOn);
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(RecipePlannerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _onControllerChanged();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  /// The week start can change from the app bar menu or from a sync; keep
  /// the shown week anchored on the same days when it does.
  void _onControllerChanged() {
    final startsOn = _controller.weekStartsOn;
    if (startsOn == _startsOn) return;
    setState(() {
      _startsOn = startsOn;
      _weekStart = _weekStartContaining(_weekStart, startsOn);
    });
  }

  /// The start date of the week that contains [day], for a given start weekday.
  static DateTime _weekStartContaining(DateTime day, int startsOn) {
    final d = DateTime(day.year, day.month, day.day);
    final offset = (d.weekday - startsOn + 7) % 7;
    return DateTime(d.year, d.month, d.day - offset);
  }

  void _shiftWeek(int weeks) {
    setState(() => _weekStart = DateTime(
        _weekStart.year, _weekStart.month, _weekStart.day + weeks * 7));
  }

  void _goToThisWeek() {
    setState(() =>
        _weekStart = _weekStartContaining(DateTime.now(), _startsOn));
  }

  void _scrollToDay(int index) {
    final target = _dayKeys[index].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: 0.15);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final days = [
          for (var i = 0; i < 7; i++)
            DateTime(_weekStart.year, _weekStart.month, _weekStart.day + i),
        ];
        final planned = [
          for (final d in days) _controller.plannedForDate(d).isNotEmpty,
        ];
        final ai = aiFeaturesEnabled(context);
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (ai) ...[
              _MealChefBanner(controller: _controller),
              const SizedBox(height: 12),
            ],
            _weekHeader(context, days, planned, today),
            const SizedBox(height: 16),
            for (var i = 0; i < 7; i++)
              _DayCard(
                key: _dayKeys[i],
                controller: _controller,
                date: days[i],
                isToday: _isSameDay(days[i], today),
                isPast: days[i].isBefore(today),
                aiEnabled: ai,
              ),
          ],
        );
      },
    );
  }

  Widget _weekHeader(BuildContext context, List<DateTime> days,
      List<bool> planned, DateTime today) {
    final luma = context.luma;
    final t = L.of(context);
    final showsToday = days.any((d) => _isSameDay(d, today));
    final plannedCount = planned.where((p) => p).length;
    final muted = TextStyle(color: luma.textMuted, fontSize: 12);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _navArrow(luma, Icons.chevron_left_rounded, () => _shiftWeek(-1)),
              Expanded(
                child: Column(
                  children: [
                    Text(_rangeLabel(days.first, days.last, t.localeName),
                        style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (showsToday)
                          Text(t.recipeThisWeek, style: muted)
                        else
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: _goToThisWeek,
                              child: Text(t.recipeJumpToThisWeek,
                                  style: TextStyle(
                                      color: luma.accent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ),
                        Text('  ·  ', style: muted),
                        Text(t.recipePlannedCount(plannedCount, days.length),
                            style: muted),
                      ],
                    ),
                  ],
                ),
              ),
              _navArrow(luma, Icons.chevron_right_rounded, () => _shiftWeek(1)),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: _stripDay(luma, t, days[i], planned[i],
                        _isSameDay(days[i], today), () => _scrollToDay(i)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stripDay(LumaPalette luma, L t, DateTime day, bool planned,
      bool isToday, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_weekdayShort(day.weekday, t.localeName),
                    maxLines: 1,
                    style: TextStyle(
                        color: isToday ? luma.accent : luma.textMuted,
                        fontSize: 11,
                        fontWeight:
                            isToday ? FontWeight.w800 : FontWeight.w600)),
              ),
              const SizedBox(height: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 6,
                decoration: BoxDecoration(
                  color: planned ? luma.accent : luma.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navArrow(LumaPalette luma, IconData icon, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: luma.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: Icon(icon, size: 22, color: luma.textSecondary),
        ),
      ),
    );
  }
}

/// Opens the meal chef. Shown to every plan; free plans see the upgrade
/// prompt once inside.
class _MealChefBanner extends StatefulWidget {
  const _MealChefBanner({required this.controller});
  final RecipeBookController controller;

  @override
  State<_MealChefBanner> createState() => _MealChefBannerState();
}

class _MealChefBannerState extends State<_MealChefBanner> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final paid = planAtLeast(SettingsScope.of(context).selectedPlanId, 'orbit');
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => showMealChef(context, widget.controller),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                luma.accent.withValues(alpha: _hover ? 0.30 : 0.22),
                luma.accent.withValues(alpha: _hover ? 0.12 : 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: luma.accent.withValues(alpha: _hover ? 0.6 : 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: luma.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.auto_awesome_rounded,
                    size: 22, color: luma.onAccent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.mealChefOpen,
                        style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(paid ? t.mealChefSubtitle : t.mealChefPaidOnly,
                        style: TextStyle(
                            color: luma.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              AnimatedSlide(
                duration: const Duration(milliseconds: 160),
                offset: Offset(_hover ? 0.15 : 0, 0),
                child: Icon(Icons.arrow_forward_rounded,
                    size: 20, color: luma.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _rangeLabel(DateTime start, DateTime end, String locale) {
  if (start.month == end.month) {
    return '${start.day} – ${_formatDate(end, locale)}';
  }
  return '${_formatDate(start, locale)} – ${_formatDate(end, locale)}';
}

/// One day of the week. An empty day is a single compact row that opens the
/// recipe picker anywhere you tap it; a planned day lists its meals below.
class _DayCard extends StatefulWidget {
  const _DayCard({
    super.key,
    required this.controller,
    required this.date,
    required this.isToday,
    required this.isPast,
    required this.aiEnabled,
  });
  final RecipeBookController controller;
  final DateTime date;
  final bool isToday;
  final bool isPast;
  final bool aiEnabled;

  @override
  State<_DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<_DayCard> {
  bool _hover = false;

  RecipeBookController get controller => widget.controller;
  DateTime get date => widget.date;

  Future<void> _pick() async {
    final pick = await _showRecipePicker(context, controller);
    if (pick == null) return;
    if (pick.local != null) {
      await controller.addLocalToPlan(date, pick.local!);
    } else if (pick.public != null) {
      await controller.addPublicToPlan(date, pick.public!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final meals = controller.plannedForDate(date);
    final empty = meals.isEmpty;
    final isToday = widget.isToday;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.fromLTRB(12, 12, 12, empty ? 12 : 4),
      decoration: BoxDecoration(
        color: _hover && empty ? luma.surfaceHover : luma.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isToday
              ? luma.accent.withValues(alpha: 0.75)
              : (_hover ? luma.accent.withValues(alpha: 0.35) : luma.border),
          width: isToday ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _DateBadge(date: date, highlighted: isToday),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(_weekdayName(date.weekday, t.localeName),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: luma.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700)),
                        ),
                        if (isToday) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: luma.accentSubtle,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(t.commonToday,
                                style: TextStyle(
                                    color: luma.accent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                        empty
                            ? t.recipeNothingPlanned
                            : t.recipeMealsCount(meals.length),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: luma.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              if (widget.aiEnabled) ...[
                _iconAction(
                  luma,
                  icon: Icons.auto_awesome_rounded,
                  tooltip: t.recipePlanDayWithAi,
                  onTap: () => showMealChef(context, controller, day: date),
                ),
                const SizedBox(width: 6),
              ],
              _addButton(luma, t),
            ],
          ),
          if (!empty) ...[
            const SizedBox(height: 10),
            for (final m in meals)
              _MealRow(
                controller: controller,
                meal: m,
                onRemove: () => controller.removeFromPlan(date, m.id),
              ),
          ],
        ],
      ),
    );

    return MouseRegion(
      cursor: empty ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: empty ? _pick : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: widget.isPast && !_hover ? 0.6 : 1,
          child: card,
        ),
      ),
    );
  }

  Widget _iconAction(LumaPalette luma,
      {required IconData icon,
      required String tooltip,
      required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: luma.background,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: luma.border),
            ),
            child: Icon(icon, size: 16, color: luma.accent),
          ),
        ),
      ),
    );
  }

  Widget _addButton(LumaPalette luma, L t) {
    final compact = context.isPhoneWidth;
    return Tooltip(
      message: t.commonAdd,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _pick,
          child: Container(
            height: 34,
            width: compact ? 34 : null,
            padding: compact ? null : const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: luma.accentSubtle,
              borderRadius: BorderRadius.circular(9),
            ),
            child: compact
                ? Icon(Icons.add_rounded, size: 18, color: luma.accent)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: luma.accent),
                      const SizedBox(width: 4),
                      Text(t.commonAdd,
                          style: TextStyle(
                              color: luma.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// A tear-off calendar tile: month on top, day number below. Filled with the
/// accent for today.
class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date, required this.highlighted});
  final DateTime date;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      width: 44,
      height: 48,
      decoration: BoxDecoration(
        color: highlighted ? luma.accent : luma.accentSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
                DateFormat.MMM(t.localeName).format(date).toUpperCase(),
                maxLines: 1,
                style: TextStyle(
                    color: highlighted
                        ? luma.onAccent.withValues(alpha: 0.85)
                        : luma.accent,
                    fontSize: 9.5,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w800)),
          ),
          Text('${date.day}',
              style: TextStyle(
                  color: highlighted ? luma.onAccent : luma.textPrimary,
                  fontSize: 18,
                  height: 1.15,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow({
    required this.controller,
    required this.meal,
    required this.onRemove,
  });
  final RecipeBookController controller;
  final PlannedMeal meal;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 44,
              height: 44,
              child: meal.isLocal
                  ? LocalRecipeImage(
                      path: meal.localPhotoPath,
                      category: meal.category,
                      iconSize: 18)
                  : RemoteRecipeImage(
                      controller: controller,
                      photoId: meal.photoId,
                      category: meal.category,
                      iconSize: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(meal.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: recipeCategoryColor(meal.category, luma),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                          meal.isLocal
                              ? localizedRecipeCategory(t, meal.category)
                              : t.recipeCategoryPublic(
                                  localizedRecipeCategory(t, meal.category)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: luma.textMuted, fontSize: 11.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Tooltip(
            message: t.commonRemove,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(Icons.close_rounded,
                      size: 16, color: luma.textMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Recipe picker ---------------------------------------------------------

class _PickResult {
  const _PickResult({this.local, this.public});
  final LocalRecipe? local;
  final PublicRecipe? public;
}

Future<_PickResult?> _showRecipePicker(
    BuildContext context, RecipeBookController controller) {
  return showDialog<_PickResult>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (_) => _RecipePickerDialog(controller: controller),
  );
}

class _RecipePickerDialog extends StatefulWidget {
  const _RecipePickerDialog({required this.controller});
  final RecipeBookController controller;

  @override
  State<_RecipePickerDialog> createState() => _RecipePickerDialogState();
}

class _RecipePickerDialogState extends State<_RecipePickerDialog> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  int _tab = 0; // 0 = mine, 1 = public

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matches(String title) =>
      _query.isEmpty || title.toLowerCase().contains(_query);

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final controller = widget.controller;
    final locals =
        controller.privateRecipes.where((r) => _matches(r.title)).toList();
    final publics =
        controller.publicRecipes.where((r) => _matches(r.title)).toList();

    return Dialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: luma.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
              child: Row(
                children: [
                  Text(t.recipeAddARecipe,
                      style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: luma.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
              child: Column(
                children: [
                  _searchBar(t, luma),
                  const SizedBox(height: 10),
                  LumaSegmentedTabs(
                    tabs: [t.recipeTabMyRecipes, t.recipeTabPublic],
                    selectedIndex: _tab,
                    onSelect: (i) => setState(() => _tab = i),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _tab == 0
                  ? _list(
                      luma,
                      locals.length,
                      (i) => _row(
                        title: locals[i].title,
                        category: localizedRecipeCategory(t, locals[i].category),
                        thumb: LocalRecipeImage(
                            path: locals[i].photoPath,
                            category: locals[i].category,
                            iconSize: 18),
                        onTap: () => Navigator.pop(
                            context, _PickResult(local: locals[i])),
                      ),
                      emptyText: controller.privateRecipes.isEmpty
                          ? t.recipeNoRecipesYet
                          : t.recipeNoMatches,
                    )
                  : _list(
                      luma,
                      publics.length,
                      (i) => _row(
                        title: publics[i].title,
                        category: localizedRecipeCategory(t, publics[i].category),
                        thumb: RemoteRecipeImage(
                            controller: controller,
                            photoId: publics[i].photoId,
                            category: publics[i].category,
                            iconSize: 18),
                        onTap: () => Navigator.pop(
                            context, _PickResult(public: publics[i])),
                      ),
                      emptyText: !controller.serverReady
                          ? t.recipeSignInToBrowse
                          : (controller.publicRecipes.isEmpty
                              ? t.recipeNoPublicRecipesYet
                              : t.recipeNoMatches),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchBar(L t, LumaPalette luma) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(Icons.search_rounded, size: 18, color: luma.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              style: TextStyle(color: luma.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: t.recipeSearchHint,
                hintStyle: TextStyle(color: luma.textMuted, fontSize: 14),
                border: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _list(LumaPalette luma, int count, Widget Function(int) builder,
      {required String emptyText}) {
    if (count == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyText,
              textAlign: TextAlign.center,
              style: TextStyle(color: luma.textMuted, fontSize: 13)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      itemCount: count,
      itemBuilder: (context, i) => builder(i),
    );
  }

  Widget _row({
    required String title,
    required String category,
    required Widget thumb,
    required VoidCallback onTap,
  }) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: luma.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: 44, height: 44, child: thumb),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(category,
                        style:
                            TextStyle(color: luma.textMuted, fontSize: 11)),
                  ],
                ),
              ),
              Icon(Icons.add_circle_outline_rounded,
                  size: 20, color: luma.accent),
            ],
          ),
        ),
      ),
    );
  }
}
