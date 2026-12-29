import 'package:flutter/material.dart';

import '../homescreen_live.dart';

/// What pressing things on the homescreen does. In the editor it is null.
abstract class HomeActions {
  void open(String target);
  void startMenu();

  /// Windows' calendar with its notifications.
  void notifications();

  /// Windows' panel for Wi-Fi, sound and battery.
  void quickSettings();
  void toggleWindow(RunningWindow window);

  /// `toggle`, `next`, `previous`, `shuffle`, `repeat`, `seek` or `volume`.
  void media(String action, [double amount = 0]);
}

String formatLength(Duration length) {
  final seconds = (length.inSeconds % 60).toString().padLeft(2, '0');
  final minutes = length.inMinutes % 60;
  return length.inHours > 0
      ? '${length.inHours}:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.tooltip,
    this.grow = 1.08,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? tooltip;
  final double grow;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _over = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedScale(
            scale: _down
                ? 0.94
                : _over
                ? widget.grow
                : 1,
            duration: still ? Duration.zero : const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A thin bar that shows how far something is, and can be pressed or dragged.
class SlimBar extends StatelessWidget {
  const SlimBar({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    this.height = 3,
    this.onChanged,
  });

  final double value;
  final Color color;
  final Color track;
  final double height;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final bar = SizedBox(
      height: 14,
      child: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: track),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: value.isFinite ? value.clamp(0, 1) : 0,
                  child: ColoredBox(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final onChanged = this.onChanged;
    if (onChanged == null) return bar;
    return LayoutBuilder(
      builder: (context, box) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) =>
              onChanged((details.localPosition.dx / box.maxWidth).clamp(0, 1)),
          child: bar,
        ),
      ),
    );
  }
}

class CoverArt extends StatelessWidget {
  const CoverArt({super.key, required this.media, required this.size});

  final MediaNow? media;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cover = media?.cover;
    if (cover == null) {
      return Container(
        width: size,
        height: size,
        color: const Color(0xFF33333A),
        child: Icon(
          Icons.music_note_rounded,
          size: size * 0.45,
          color: const Color(0xFF9A9AA6),
        ),
      );
    }
    return Image.memory(
      cover,
      width: size,
      height: size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      cacheWidth: 256,
    );
  }
}

/// The background of a player: its own colour with the cover's glowing in it.
class CoverGlow extends StatelessWidget {
  const CoverGlow({super.key, required this.tint});

  final int? tint;

  @override
  Widget build(BuildContext context) {
    final color = tint == null ? null : Color(tint!);
    if (color == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.42),
            color.withValues(alpha: 0.16),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 0.85],
        ),
      ),
    );
  }
}
