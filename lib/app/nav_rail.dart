import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/plan.dart';
import '../features/plugins/plugin_icons.dart';
import '../features/plugins/plugin_l10n.dart';
import '../features/plugins/plugin_repository.dart';
import '../l10n/app_localizations.dart';
import '../settings/ai_features.dart';
import '../settings/settings_scope.dart';
import '../theme/luma_theme.dart';
import 'account_avatar.dart';
import 'smooth_scroll.dart';

/// A single destination shown in the [NavRail].
class NavDestination {
  const NavDestination({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Internal model for one reorderable rail entry.
class _NavItem {
  const _NavItem({
    required this.id,
    required this.destination,
    required this.selected,
    required this.onTap,
  });
  final String id;
  final NavDestination destination;
  final bool selected;
  final VoidCallback onTap;
}

/// The fixed left icon sidebar, modeled on the Modrinth app.
///
/// The top section (built-in destinations + installed plugins) is
/// drag-to-reorder: long-press (touch) or click-drag (mouse) an icon to
/// move it up or down. The order is persisted via [SettingsController].
class NavRail extends StatefulWidget {
  const NavRail({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    this.installedPlugins = const [],
    this.selectedPluginId,
    required this.onSelectPlugin,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  /// Downloaded plugins, each rendered as its own icon between the fixed
  /// destinations and the pinned Plugins/Settings group.
  final List<InstalledPluginRecord> installedPlugins;
  final String? selectedPluginId;
  final ValueChanged<String> onSelectPlugin;

  /// Top destinations, in index order. [settingsIndex] is pinned separately at
  /// the bottom of the rail.
  static List<NavDestination> _destinations(L t) => [
        NavDestination(icon: Icons.dashboard_rounded, label: t.navHome),
        NavDestination(
            icon: Icons.swap_horiz_rounded, label: t.navFileConverter),
        NavDestination(
            icon: Icons.account_balance_wallet_rounded, label: t.navFinance),
        NavDestination(
            icon: Icons.lock_rounded, label: t.navPasswordManager),
        NavDestination(icon: Icons.sticky_note_2_rounded, label: t.navNotes),
        NavDestination(icon: Icons.smart_toy_rounded, label: t.navAssistant),
      ];

  static NavDestination _pluginsDestination(L t) =>
      NavDestination(icon: Icons.extension_rounded, label: t.navPlugins);

  static NavDestination _settingsDestination(L t) =>
      NavDestination(icon: Icons.settings_rounded, label: t.navSettings);

  static NavDestination _accountDestination(L t) =>
      NavDestination(icon: Icons.badge_rounded, label: t.navAccount);

  /// Index of the Plugins destination (pinned above Settings).
  static const int pluginsIndex = 6;

  /// Index of the Settings destination (pinned to the bottom-left).
  static const int settingsIndex = 7;

  /// Index of the Account destination (pinned directly below Settings).
  static const int accountIndex = 8;

  @override
  State<NavRail> createState() => _NavRailState();
}

class _NavRailState extends State<NavRail> {
  final _scroll = SmoothScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final settings = SettingsScope.of(context);
    final plan = planById(settings.selectedPlanId);
    final destinations = NavRail._destinations(t);

    final effectiveOrder =
        _reconcileOrder(
      settings.navOrder,
      destinations.length,
      hideAssistant: settings.noAi,
    );
    final items = [
      for (final id in effectiveOrder)
        _itemForId(id, destinations, widget.installedPlugins),
    ];

    return Container(
      width: decor.style == LumaDecor.coffee.style
          ? 80
          : decor.notched
          ? 76
          : 72,
      decoration: BoxDecoration(
        color: luma.rail,
        border: Border(right: BorderSide(color: luma.border)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Expanded(
            child: ReorderableListView.builder(
              scrollController: _scroll,
              buildDefaultDragHandles: false,
              padding: EdgeInsets.zero,
              itemCount: items.length,
              onReorderStart: (_) => HapticFeedback.mediumImpact(),
              onReorderItem: (oldIndex, newIndex) {
                final order = List<String>.from(effectiveOrder);
                final moved = order.removeAt(oldIndex);
                order.insert(newIndex, moved);
                settings.setNavOrder(order);
              },
              proxyDecorator: (child, index, animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: 1 + 0.08 * animation.value,
                      child: Material(
                        type: MaterialType.transparency,
                        child: child,
                      ),
                    );
                  },
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final item = items[index];
                return Padding(
                  key: ValueKey(item.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Center(
                    child: _HoldWobbleWatcher(
                      child: _HoldToDragListener(
                        index: index,
                        child: _RailButton(
                          destination: item.destination,
                          selected: item.selected,
                          onTap: item.onTap,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _RailButton(
            destination: NavRail._pluginsDestination(t),
            selected: widget.selectedIndex == NavRail.pluginsIndex,
            onTap: () => widget.onSelect(NavRail.pluginsIndex),
          ),
          const SizedBox(height: 8),
          _RailButton(
            destination: NavRail._settingsDestination(t),
            selected: widget.selectedIndex == NavRail.settingsIndex,
            onTap: () => widget.onSelect(NavRail.settingsIndex),
          ),
          const SizedBox(height: 8),
          _RailButton(
            destination: NavRail._accountDestination(t),
            selected: widget.selectedIndex == NavRail.accountIndex,
            onTap: () => widget.onSelect(NavRail.accountIndex),
            leading: AccountAvatar(path: settings.avatarPath),
          ),
          const SizedBox(height: 8),
          _PlanBadge(plan: plan, onTap: () => widget.onSelect(NavRail.accountIndex)),
          const SizedBox(height: 14),
        ],
      ),
    );
  }

  /// Reconciles the persisted [saved] order with the currently available
  /// items: drops IDs for uninstalled plugins / out-of-range fixed indices
  /// and appends any new items at the end in their default order.
  List<String> _reconcileOrder(
    List<String> saved,
    int fixedCount, {
    bool hideAssistant = false,
  }) {
    final fixedIds = [
      for (var i = 0; i < fixedCount; i++)
        if (!hideAssistant || i != kAssistantSectionIndex) 'fixed:$i',
    ];
    final pluginIds = [
      for (final p in widget.installedPlugins) 'plugin:${p.pluginId}',
    ];
    final allIds = [...fixedIds, ...pluginIds];
    final allIdSet = allIds.toSet();

    final result = <String>[];
    for (final id in saved) {
      if (allIdSet.contains(id) && !result.contains(id)) {
        result.add(id);
      }
    }
    for (final id in allIds) {
      if (!result.contains(id)) {
        result.add(id);
      }
    }
    return result;
  }

  _NavItem _itemForId(
    String id,
    List<NavDestination> destinations,
    List<InstalledPluginRecord> installed,
  ) {
    if (id.startsWith('fixed:')) {
      final i = int.parse(id.substring(6));
      return _NavItem(
        id: id,
        destination: destinations[i],
        selected: i == widget.selectedIndex,
        onTap: () => widget.onSelect(i),
      );
    }
    final pluginId = id.substring(7);
    final plugin = installed.firstWhere((p) => p.pluginId == pluginId);
    return _NavItem(
      id: id,
      destination: NavDestination(
        icon: pluginIconFor(plugin.icon),
        label: pluginDisplayName(L.of(context), plugin.pluginId, plugin.name),
      ),
      selected: widget.selectedPluginId == pluginId,
      onTap: () => widget.onSelectPlugin(pluginId),
    );
  }
}

/// A small pinned pill at the very bottom of the rail showing which plan is
/// currently selected — purely cosmetic (see `account/plan.dart`), updates
/// live and taps straight through to the Account tab's Plan section.
class _PlanBadge extends StatelessWidget {
  const _PlanBadge({required this.plan, required this.onTap});
  final Plan plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Tooltip(
      message: t.planSuffix(plan.name),
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: luma.accentSubtle,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: luma.accent.withValues(alpha: 0.4)),
            ),
            alignment: Alignment.center,
            child: Text(
              plan.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.accent,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Starts a reorder only after the pointer has been held still on an icon
/// for [holdDelay], on mouse as well as touch, so a click that wobbles a
/// little never moves an icon by accident.
class _HoldToDragListener extends ReorderableDragStartListener {
  const _HoldToDragListener({required super.index, required super.child});

  static const holdDelay = Duration(milliseconds: 500);

  @override
  MultiDragGestureRecognizer createRecognizer() {
    return DelayedMultiDragGestureRecognizer(
      debugOwner: this,
      delay: holdDelay,
    );
  }
}

/// Watches a held rail icon and, when the pointer moves past the drag
/// recognizer's slop before [_HoldToDragListener.holdDelay] is up (which
/// cancels the reorder), shows a hint in the bottom-right corner to hold
/// still. A press shorter than [minHold] is a click or a scroll, not a
/// hold, so it never shows the hint.
class _HoldWobbleWatcher extends StatefulWidget {
  const _HoldWobbleWatcher({required this.child});

  final Widget child;

  static const minHold = Duration(milliseconds: 200);

  @override
  State<_HoldWobbleWatcher> createState() => _HoldWobbleWatcherState();
}

class _HoldWobbleWatcherState extends State<_HoldWobbleWatcher> {
  int? _pointer;
  Offset _origin = Offset.zero;
  PointerDeviceKind _kind = PointerDeviceKind.touch;
  bool _holding = false;
  Timer? _holdTimer;
  Timer? _liftTimer;

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _origin = e.position;
    _kind = e.kind;
    _holding = false;
    _holdTimer = Timer(_HoldWobbleWatcher.minHold, () => _holding = true);
    _liftTimer = Timer(_HoldToDragListener.holdDelay, _end);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final slop = computeHitSlop(
      _kind,
      MediaQuery.maybeGestureSettingsOf(context),
    );
    if ((e.position - _origin).distance <= slop) return;
    final wasHolding = _holding;
    _end();
    if (wasHolding) {
      _HoldStillHint.show(context, L.of(context).navHoldStillToMove);
    }
  }

  void _end() {
    _pointer = null;
    _holding = false;
    _holdTimer?.cancel();
    _liftTimer?.cancel();
  }

  @override
  void dispose() {
    _end();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: (_) => _end(),
      onPointerCancel: (_) => _end(),
      child: widget.child,
    );
  }
}

/// A short-lived message pinned to the bottom-right of the window. Only one
/// is up at a time; showing it again restarts its timer.
class _HoldStillHint {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(BuildContext context, String message) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final luma = context.luma;
    _timer?.cancel();
    _entry?.remove();
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        right: 20,
        bottom: 20,
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            builder: (context, v, child) => Opacity(
              opacity: v,
              child: Transform.translate(
                offset: Offset(0, 8 * (1 - v)),
                child: child,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 320),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: luma.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: luma.warning),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.pan_tool_outlined, size: 18, color: luma.warning),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        message,
                        style: TextStyle(color: luma.textPrimary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(const Duration(milliseconds: 2800), () {
      if (_entry == entry) {
        entry.remove();
        _entry = null;
      }
    });
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    required this.destination,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final NavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  /// Shown in place of the destination's icon when set.
  final Widget? leading;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton>
    with SingleTickerProviderStateMixin {
  bool _hovering = false;
  late final AnimationController _scaleCtrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _scale = Tween<double>(begin: 1.0, end: 1.18).animate(
      CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final selected = widget.selected;
    final coffee = decor.style == LumaDecor.coffee.style;
    // Coffee and the notched styles frame the selected item instead of
    // flagging it with a side bar.
    final framed = coffee || decor.notched;

    final Color bg = selected
        ? luma.accentSubtle
        : (_hovering ? luma.surfaceHover : Colors.transparent);
    final Color fg = selected ? luma.accent : luma.textSecondary;

    return Tooltip(
      message: widget.destination.label,
      preferBelow: false,
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (selected && !framed && widget.leading == null)
              Positioned(
                left: 0,
                child: Container(
                  width: 3,
                  height: 24,
                  decoration: BoxDecoration(
                    color: luma.accent,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(3),
                    ),
                  ),
                ),
              ),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) {
                setState(() => _hovering = true);
                _scaleCtrl.forward();
              },
              onExit: (_) {
                setState(() => _hovering = false);
                _scaleCtrl.reverse();
              },
              child: GestureDetector(
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 44,
                  height: 44,
                  decoration: decor.notched
                      ? ShapeDecoration(
                          color: bg,
                          shape: decor.buttonShape(
                            side: selected
                                ? BorderSide(
                                    color: luma.accent,
                                    width: decor.borderWidth,
                                  )
                                : BorderSide.none,
                          ),
                        )
                      : BoxDecoration(
                          color: bg,
                          borderRadius: coffee
                              ? BorderRadius.circular(16)
                              : decor.buttonBorderRadius,
                          border: selected && coffee
                              ? Border.all(
                                  color: luma.accent.withValues(alpha: 0.35),
                                )
                              : null,
                        ),
                  child: ScaleTransition(
                    scale: _scale,
                    child: widget.leading ??
                        Icon(widget.destination.icon, color: fg, size: 24),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
