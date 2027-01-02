import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import '../../../game_tools/minecraft/ui/mc_skin_painter.dart';
import '../launcher_kit.dart';

/// Why the account's own skin could not be loaded, and what helps.
class SkinProfileProblem extends StatelessWidget {
  const SkinProfileProblem({
    super.key,
    required this.message,
    required this.action,
  });
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      child: LumaResponsiveRow(
        primary: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: luma.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: TextStyle(color: luma.textSecondary)),
            ),
          ],
        ),
        trailing: action,
      ),
    );
  }
}

typedef SkinTileAction = ({IconData icon, String label, VoidCallback run});

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.menu = const [],
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final List<SkinTileAction> menu;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return SizedBox(
      width: 128,
      height: 188,
      child: Material(
        color: selected
            ? Color.alphaBlend(brand.fill.withValues(alpha: 0.1), luma.surface)
            : luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? brand.fill : luma.border.withValues(alpha: 0.6),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                  child: Column(
                    children: [
                      Expanded(child: Center(child: child)),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (menu.isNotEmpty)
                Positioned(
                  top: 0,
                  right: 0,
                  child: PopupMenuButton<int>(
                    tooltip: L.of(context).commonMore,
                    color: luma.surface,
                    iconSize: 18,
                    icon: Icon(Icons.more_vert_rounded, color: luma.textMuted),
                    onSelected: (i) => menu[i].run(),
                    itemBuilder: (context) => [
                      for (var i = 0; i < menu.length; i++)
                        PopupMenuItem(
                          value: i,
                          child: LauncherMenuRow(
                            icon: menu[i].icon,
                            label: menu[i].label,
                          ),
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

class SkinTile extends StatelessWidget {
  const SkinTile({
    super.key,
    required this.skin,
    required this.slim,
    required this.label,
    required this.selected,
    required this.onTap,
    this.menu = const [],
  });
  final McSkin skin;
  final bool slim;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final List<SkinTileAction> menu;

  @override
  Widget build(BuildContext context) => _Tile(
    label: label,
    selected: selected,
    onTap: onTap,
    menu: menu,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: McSkinModelPainter(
          skin: skin,
          revision: 0,
          slim: slim,
          overlay: true,
          yaw: 0.45,
          pitch: 0.12,
        ),
      ),
    ),
  );
}

class CapeTile extends StatelessWidget {
  const CapeTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.image,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ui.Image? image;

  @override
  Widget build(BuildContext context) {
    final cape = image;
    return _Tile(
      label: label,
      selected: selected,
      onTap: onTap,
      child: cape == null
          ? Icon(Icons.block_rounded, size: 34, color: context.luma.textMuted)
          : AspectRatio(
              aspectRatio: 10 / 16,
              child: CustomPaint(painter: _CapePainter(cape)),
            ),
    );
  }
}

/// The outside of a cape: a 10 × 16 patch of its 64 × 32 sheet.
class _CapePainter extends CustomPainter {
  const _CapePainter(this.image);
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = image.width / 64;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(scale, scale, 10 * scale, 16 * scale),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(_CapePainter oldDelegate) => oldDelegate.image != image;
}
