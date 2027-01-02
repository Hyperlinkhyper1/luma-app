import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../minecraft_launcher_repository.dart';
import 'key_art_view.dart';
import 'launcher_kit.dart';
import 'playing_as_panel.dart';

String launcherSectionLabel(L t, LauncherSection section) => switch (section) {
  LauncherSection.home => t.mcLauncherHome,
  LauncherSection.versions => t.mcLauncherVersions,
  LauncherSection.discover => t.commonBrowse,
  LauncherSection.skins => t.mcLauncherWardrobe,
  LauncherSection.accounts => t.minecraftLauncherTabAccounts,
  LauncherSection.servers => t.minecraftLauncherTabServers,
  LauncherSection.settings => t.minecraftLauncherTabSettings,
};

IconData _sectionIcon(LauncherSection section) => switch (section) {
  LauncherSection.home => Icons.home_outlined,
  LauncherSection.versions => Icons.grid_view_rounded,
  LauncherSection.discover => Icons.explore_outlined,
  LauncherSection.skins => Icons.checkroom_rounded,
  LauncherSection.accounts => Icons.person_outline_rounded,
  LauncherSection.servers => Icons.dns_outlined,
  LauncherSection.settings => Icons.settings_outlined,
};

/// The launcher's one bar: its name (or Back and where you are) on the left,
/// the tabs in the middle, and search, servers, the account and settings on
/// the right. Over Home's art it is see-through and white.
class LauncherTopBar extends StatelessWidget {
  const LauncherTopBar({
    super.key,
    required this.section,
    required this.trail,
    required this.canPop,
    required this.onArt,
    required this.instances,
    required this.repository,
    required this.onSection,
    required this.onBack,
    required this.onSearch,
  });

  static const height = 64.0;

  final LauncherSection section;

  /// The titles of the pages opened on top of [section].
  final List<String> trail;
  final bool canPop;
  final bool onArt;
  final Stream<List<McInstance>> instances;
  final MinecraftLauncherRepository repository;
  final void Function(LauncherSection) onSection;
  final VoidCallback onBack;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final strong = onArt ? kOnArt : luma.textPrimary;
    final soft = onArt ? kOnArtMuted : luma.textSecondary;

    Widget iconButton(LauncherSection s) => _BarButton(
      icon: _sectionIcon(s),
      tooltip: launcherSectionLabel(t, s),
      color: section == s ? strong : soft,
      onTap: () => onSection(s),
    );

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final labels = width >= 860;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: width < 700 ? 12 : 24),
            child: Row(
              children: [
                Expanded(child: _left(context, strong, soft, width >= 860)),
                for (final s in LauncherSection.tabs)
                  _Tab(
                    label: launcherSectionLabel(t, s),
                    icon: labels ? null : _sectionIcon(s),
                    selected: section == s,
                    onArt: onArt,
                    onTap: () => onSection(s),
                  ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _RunningPill(
                            instances: instances,
                            showName: width >= 1200,
                          ),
                          _BarButton(
                            icon: Icons.search_rounded,
                            tooltip: t.commonSearch,
                            color: soft,
                            onTap: onSearch,
                          ),
                          iconButton(LauncherSection.servers),
                          AccountSwitcher(
                            repository: repository,
                            compactColor: section == LauncherSection.accounts
                                ? strong
                                : soft,
                          ),
                          iconButton(LauncherSection.settings),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _left(BuildContext context, Color strong, Color soft, bool wide) {
    if (canPop) {
      return Row(
        children: [
          _BarButton(
            icon: Icons.arrow_back_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            color: strong,
            onTap: onBack,
          ),
          if (wide && trail.isNotEmpty) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                trail.last,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: strong,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ],
      );
    }
    if (!wide) return const SizedBox.shrink();
    return Row(
      children: [
        _LauncherMark(size: 24, color: strong),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            L.of(context).pluginNameMinecraftLauncher,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: TextStyle(
              color: strong,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}

/// A monochrome, modern version of luma's moon-and-stars mark.
class _LauncherMark extends StatelessWidget {
  const _LauncherMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _LauncherMarkPainter(color),
    ),
  );
}

class _LauncherMarkPainter extends CustomPainter {
  const _LauncherMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide / 24;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;

    // Crescent matches luma's logo (see minecraft_client/.../Textures.java).
    final moonCenter = Offset(11 * u, 13 * u);
    final moonRadius = 9 * u;
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: moonCenter, radius: moonRadius)),
      Path()..addOval(
        Rect.fromCircle(
          center: moonCenter + Offset(moonRadius * 0.44, -moonRadius * 0.34),
          radius: moonRadius * 0.83,
        ),
      ),
    );
    canvas.drawPath(moon, paint);

    _drawSparkle(canvas, Offset(17.2 * u, 6.2 * u), 3.3 * u, 0.16, paint);
    _drawSparkle(canvas, Offset(20.6 * u, 10.6 * u), 1.9 * u, 0.18, paint);
  }

  static void _drawSparkle(
    Canvas canvas,
    Offset center,
    double radius,
    double curve,
    Paint paint,
  ) {
    final k = radius * curve;
    final star = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx + k,
        center.dy - k,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + k,
        center.dy + k,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx - k,
        center.dy + k,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - k,
        center.dy - k,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(star, paint);
  }

  @override
  bool shouldRepaint(_LauncherMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Tab extends StatefulWidget {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onArt,
    required this.onTap,
  });

  final String label;

  /// Shown instead of the label when the bar is too narrow for words.
  final IconData? icon;
  final bool selected;
  final bool onArt;
  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final onArt = widget.onArt;
    final color = widget.selected || _hovering
        ? (onArt ? kOnArt : luma.textPrimary)
        : (onArt ? kOnArtMuted : luma.textSecondary);
    final fill = onArt ? const Color(0x1FFFFFFF) : luma.surface;
    final line = onArt ? const Color(0x33FFFFFF) : luma.border;
    final icon = widget.icon;
    final tab = Semantics(
      selected: widget.selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: widget.selected ? fill : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: widget.selected ? line : Colors.transparent,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (hovering) => setState(() => _hovering = hovering),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: icon == null ? 14 : 9,
                vertical: 7,
              ),
              child: icon == null
                  ? Text(
                      widget.label,
                      style: TextStyle(
                        color: color,
                        fontSize: 15,
                        fontWeight: widget.selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    )
                  : Icon(icon, size: 20, color: color),
            ),
          ),
        ),
      ),
    );
    return icon == null ? tab : Tooltip(message: widget.label, child: tab);
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    color: color,
    iconSize: 21,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    padding: EdgeInsets.zero,
    icon: Icon(icon),
  );
}

/// What is running, with a menu to stop it. Gone when nothing is.
class _RunningPill extends StatelessWidget {
  const _RunningPill({required this.instances, required this.showName});
  final Stream<List<McInstance>> instances;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return StreamBuilder<List<McInstance>>(
      stream: instances,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: ActiveLaunchRegistry.instance,
        builder: (context, _) {
          final byId = {
            for (final instance in snapshot.data ?? const <McInstance>[])
              instance.id: instance,
          };
          final running = ActiveLaunchRegistry.instance.runningIds.toList();
          if (running.isEmpty) return const SizedBox.shrink();
          final only = running.length == 1 ? byId[running.first] : null;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: luma.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: luma.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: PopupMenuButton<String>(
                tooltip: t.mcLauncherInstancesRunning(running.length),
                color: luma.surface,
                position: PopupMenuPosition.under,
                onSelected: stopInstance,
                itemBuilder: (context) => [
                  for (final id in running)
                    PopupMenuItem(
                      value: id,
                      child: LauncherMenuRow(
                        icon: Icons.stop_rounded,
                        label: t.mcLauncherStopInstance(byId[id]?.name ?? id),
                        color: luma.danger,
                      ),
                    ),
                ],
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: brand.fill,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          showName && only != null
                              ? only.name
                              : '${running.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
