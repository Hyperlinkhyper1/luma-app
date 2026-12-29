import 'package:flutter/material.dart';

import '../homescreen_live.dart';
import '../homescreen_models.dart';
import 'home_widget_view.dart';
import 'icon_view.dart';
import 'player_parts.dart';

/// A shortcut or widget, without its place. As big as [HomeItem.bounds].
class HomeItemView extends StatelessWidget {
  const HomeItemView({
    super.key,
    required this.item,
    required this.live,
    this.actions,
  });

  final HomeItem item;
  final HomeLive live;
  final HomeActions? actions;

  @override
  Widget build(BuildContext context) {
    final widget = item.widget;
    if (widget != null) {
      return RepaintBoundary(
        child: HomeWidgetView(data: widget, live: live, actions: actions),
      );
    }
    final shortcut = item.shortcut!;
    final icon = IconView(design: shortcut.icon, size: item.rect.width);
    return Pressable(
      tooltip: shortcut.name,
      onTap: actions == null ? null : () => actions!.open(shortcut.target),
      child: !shortcut.showLabel
          ? icon
          : Column(
              children: [
                icon,
                SizedBox(
                  height: kLabelHeight,
                  child: Center(
                    child: Text(
                      shortcut.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                        shadows: [
                          Shadow(color: Color(0xCC000000), blurRadius: 4),
                          Shadow(color: Color(0x99000000), blurRadius: 1),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
