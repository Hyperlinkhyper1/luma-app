import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../office/assistant_workbench.dart';
import 'assistant_file_panel.dart';

/// The preview panel for picture mode: the picture being drawn or changed,
/// worked on in place beside the chat the way a document fills in, then
/// revealed over what was there before. Below it every version of the
/// chat's picture, and a before/after comparison for edits.
class AssistantPicturePanel extends StatefulWidget {
  const AssistantPicturePanel({
    super.key,
    required this.workbench,
    required this.studio,
    required this.onClose,
  });
  final AssistantWorkbench workbench;
  final PictureStudio studio;
  final VoidCallback onClose;

  @override
  State<AssistantPicturePanel> createState() => _AssistantPicturePanelState();
}

class _AssistantPicturePanelState extends State<AssistantPicturePanel> {
  bool _compare = false;

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final luma = context.luma;
    final before = studio.beforeOf(studio.selected);
    final canCompare =
        studio.drawing == null && before != null && studio.selectedPath != null;
    final compare = _compare && canCompare;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PictureHeader(
          studio: studio,
          compare: compare,
          onCompare: canCompare
              ? () => setState(() => _compare = !_compare)
              : null,
          onClose: widget.onClose,
        ),
        Divider(height: 1, color: luma.border),
        Expanded(
          child: _PictureStage(
            workbench: widget.workbench,
            studio: studio,
            compare: compare,
          ),
        ),
        if (studio.versions.length + (studio.drawing == null ? 0 : 1) > 1) ...[
          Divider(height: 1, color: luma.border),
          _VersionStrip(workbench: widget.workbench, studio: studio),
        ],
      ],
    );
  }
}

class _PictureHeader extends StatelessWidget {
  const _PictureHeader({
    required this.studio,
    required this.compare,
    required this.onCompare,
    required this.onClose,
  });
  final PictureStudio studio;
  final bool compare;
  final VoidCallback? onCompare;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final textTheme = Theme.of(context).textTheme;
    final drawing = studio.drawing;
    final path = studio.selectedPath;
    final statusStyle = textTheme.bodySmall?.copyWith(
      color: drawing == null && studio.error != null
          ? luma.warning
          : luma.textSecondary,
    );
    final Widget? status = drawing != null
        ? _Elapsed(
            startedAt: drawing.startedAt,
            builder: (elapsed) {
              final model = drawing.pro ? 'Luma Picture Pro' : 'Luma Picture';
              return Text(
                drawing.editing
                    ? t.assistantPictureEditingWith(model, elapsed)
                    : t.assistantPictureDrawingWith(model, elapsed),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: statusStyle,
              );
            },
          )
        : studio.error != null
        ? Text(
            t.assistantPictureFailedStatus,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: statusStyle,
          )
        : studio.versions.length > 1
        ? Text(
            t.assistantPictureVersionOf(
              studio.selected + 1,
              studio.versions.length,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: statusStyle,
          )
        : null;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
      child: Row(
        children: [
          Icon(Icons.image_outlined, size: 18, color: luma.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.assistantPicturePanelTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        if (drawing != null) ...[
                          AssistantPulseDot(color: luma.accent),
                          const SizedBox(width: 6),
                        ],
                        Flexible(child: status),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (onCompare != null)
            IconButton(
              tooltip: t.assistantPictureCompare,
              isSelected: compare,
              icon: Icon(
                Icons.compare_rounded,
                size: 18,
                color: compare ? luma.accent : luma.textSecondary,
              ),
              onPressed: onCompare,
            ),
          if (path != null) ...[
            IconButton(
              tooltip: t.assistantPreviewOpenExternally,
              icon: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: luma.textSecondary,
              ),
              onPressed: () => openAssistantFileExternally(context, path),
            ),
            if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
              IconButton(
                tooltip: t.assistantPreviewShowInFolder,
                icon: Icon(
                  Icons.folder_open_outlined,
                  size: 18,
                  color: luma.textSecondary,
                ),
                onPressed: () => showAssistantFileInFolder(path),
              ),
          ],
          IconButton(
            tooltip: t.assistantPreviewClose,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: luma.textSecondary,
            ),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// Rebuilds once a second with the time since [startedAt], as m:ss.
class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.startedAt, required this.builder});
  final DateTime startedAt;
  final Widget Function(String elapsed) builder;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = DateTime.now()
        .difference(widget.startedAt)
        .inSeconds
        .clamp(0, 5999);
    return widget.builder(
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
    );
  }
}

/// The picture itself: worked on while it is drawn, revealed when it
/// arrives, then zoomable or compared with what it was made from.
class _PictureStage extends StatefulWidget {
  const _PictureStage({
    required this.workbench,
    required this.studio,
    required this.compare,
  });
  final AssistantWorkbench workbench;
  final PictureStudio studio;
  final bool compare;

  @override
  State<_PictureStage> createState() => _PictureStageState();
}

class _PictureStageState extends State<_PictureStage>
    with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );
  String? _revealing;
  ImageProvider? _revealFrom;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    _sync();
  }

  @override
  void didUpdateWidget(covariant _PictureStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final studio = widget.studio;
    if (studio.drawing != null && !_reduceMotion) {
      if (!_loop.isAnimating) _loop.repeat();
    } else if (_loop.isAnimating) {
      _loop.stop();
    }
    final drawn = studio.justDrawn;
    if (drawn != null && drawn != _revealing) {
      _revealing = drawn;
      _revealFrom = studio.beforeOf(studio.versions.indexOf(drawn));
      widget.workbench.pictureRevealed();
      if (_reduceMotion) {
        _reveal.value = 1;
      } else {
        _reveal.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final luma = context.luma;
    final drawing = studio.drawing;
    final path = studio.selectedPath;
    final Widget content;
    if (drawing != null) {
      final reference = drawing.reference;
      final ImageProvider? base = reference != null
          ? MemoryImage(reference)
          : studio.versions.isEmpty
          ? null
          : FileImage(File(studio.versions.last));
      content = Column(
        children: [
          Expanded(
            child: Center(
              child: base == null
                  ? _Developing(loop: _loop)
                  : _WorkingOn(image: base, loop: _loop),
            ),
          ),
          const SizedBox(height: 14),
          _PromptChip(prompt: drawing.prompt, editing: drawing.editing),
        ],
      );
    } else if (path == null) {
      content = Center(
        child: studio.error == null
            ? Icon(Icons.image_outlined, size: 40, color: luma.textMuted)
            : _ErrorNote(message: studio.error!),
      );
    } else {
      final after = FileImage(File(path));
      final before = studio.beforeOf(studio.selected);
      Widget picture;
      if (widget.compare && before != null) {
        picture = _CompareSlider(
          key: ValueKey('compare $path'),
          before: before,
          after: after,
        );
      } else if (_revealing == path && _reveal.value < 1) {
        picture = AnimatedBuilder(
          animation: _reveal,
          builder: (context, _) => _Reveal(
            from: _revealFrom,
            to: after,
            t: Curves.easeInOutCubic.transform(_reveal.value),
            loop: _loop,
          ),
        );
      } else {
        picture = InteractiveViewer(
          key: ValueKey(path),
          maxScale: 6,
          child: Center(child: _PictureImage(image: after)),
        );
      }
      content = Column(
        children: [
          if (studio.error != null) ...[
            _ErrorNote(message: studio.error!),
            const SizedBox(height: 12),
          ],
          Expanded(child: picture),
        ],
      );
    }
    return ColoredBox(
      color: luma.background,
      child: Padding(padding: const EdgeInsets.all(20), child: content),
    );
  }
}

class _PictureImage extends StatelessWidget {
  const _PictureImage({required this.image});
  final ImageProvider image;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image(
      image: image,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (context, _, _) => Icon(
        Icons.hide_image_outlined,
        size: 40,
        color: context.luma.textMuted,
      ),
    ),
  );
}

/// The picture being changed, softly blurred and swept by a band of the
/// accent colour while the model works on it.
class _WorkingOn extends StatelessWidget {
  const _WorkingOn({required this.image, required this.loop});
  final ImageProvider image;
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    final accent = context.luma.accent;
    return AnimatedBuilder(
      animation: loop,
      builder: (context, child) {
        final wave = (math.sin(loop.value * math.pi * 2) + 1) / 2;
        final sigma = 2.0 + wave * 3.5;
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    accent.withValues(alpha: 0.10 + wave * 0.08),
                    BlendMode.srcATop,
                  ),
                  child: child,
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _ScanPainter(progress: loop.value, color: accent),
                ),
              ),
            ],
          ),
        );
      },
      child: Image(image: image, fit: BoxFit.contain, gaplessPlayback: true),
    );
  }
}

/// A band of light that sweeps down the picture, with a few sparks along
/// its leading edge.
class _ScanPainter extends CustomPainter {
  _ScanPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final band = size.height * 0.28;
    final y = -band + (size.height + band * 2) * progress;
    final rect = Rect.fromLTWH(0, y - band, size.width, band * 2);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0.35),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.48, 0.5, 1],
        ).createShader(rect),
    );
    final spark = Paint()..color = Colors.white.withValues(alpha: 0.8);
    for (var i = 0; i < 9; i++) {
      final seed = (i * 0.6180339887) % 1;
      final x = size.width * seed;
      final jitter = math.sin((progress * 6 + i) * math.pi) * band * 0.25;
      final r = 1.2 + (i % 3) * 0.7;
      canvas.drawCircle(Offset(x, y + jitter), r, spark);
    }
  }

  @override
  bool shouldRepaint(covariant _ScanPainter old) =>
      old.progress != progress || old.color != color;
}

/// A blank canvas the new picture develops on: soft colour fields drifting
/// over a faint grid, until the real picture is revealed over it.
class _Developing extends StatelessWidget {
  const _Developing({required this.loop});
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AnimatedBuilder(
          animation: loop,
          builder: (context, _) => CustomPaint(
            painter: _DevelopingPainter(
              progress: loop.value,
              base: luma.surface,
              grid: luma.border,
              colors: [luma.accent, luma.accentHover, luma.success],
            ),
          ),
        ),
      ),
    );
  }
}

class _DevelopingPainter extends CustomPainter {
  _DevelopingPainter({
    required this.progress,
    required this.base,
    required this.grid,
    required this.colors,
  });
  final double progress;
  final Color base;
  final Color grid;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    final step = size.width / 12;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final turn = progress * math.pi * 2;
    for (var i = 0; i < colors.length; i++) {
      final phase = turn + i * math.pi * 2 / colors.length;
      final center = Offset(
        size.width * (0.5 + 0.28 * math.cos(phase)),
        size.height * (0.5 + 0.22 * math.sin(phase * 1.3 + i)),
      );
      final radius = size.shortestSide * (0.38 + 0.06 * math.sin(phase * 2));
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colors[i].withValues(alpha: 0.45),
              colors[i].withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DevelopingPainter old) =>
      old.progress != progress || old.base != base;
}

/// The new picture wiping down over what was there, sharpening as it
/// lands.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.from,
    required this.to,
    required this.t,
    required this.loop,
  });
  final ImageProvider? from;
  final ImageProvider to;
  final double t;
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    final sigma = (1 - t) * 14;
    const feather = 0.18;
    final edge = -feather + t * (1 + feather * 2);
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (from != null)
            Opacity(
              opacity: (1 - t).clamp(0.0, 1.0),
              child: _PictureImage(image: from!),
            )
          else
            Opacity(
              opacity: (1 - t).clamp(0.0, 1.0),
              child: _Developing(loop: loop),
            ),
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.white, Colors.white, Colors.transparent],
              stops: [
                0,
                (edge - feather).clamp(0.0, 1.0),
                edge.clamp(0.0, 1.0),
              ],
            ).createShader(rect),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: _PictureImage(image: to),
            ),
          ),
        ],
      ),
    );
  }
}

/// Before and after on top of each other, split by a handle the user
/// drags.
class _CompareSlider extends StatefulWidget {
  const _CompareSlider({super.key, required this.before, required this.after});
  final ImageProvider before;
  final ImageProvider after;

  @override
  State<_CompareSlider> createState() => _CompareSliderState();
}

class _CompareSliderState extends State<_CompareSlider> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    Widget label(String text, AlignmentGeometry alignment) => Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 11),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        void move(Offset local) => setState(
          () => _split = (local.dx / constraints.maxWidth).clamp(0.0, 1.0),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => move(d.localPosition),
          onHorizontalDragUpdate: (d) => move(d.localPosition),
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: _PictureImage(image: widget.before)),
                ClipRect(
                  clipper: _SplitClipper(_split),
                  child: Center(child: _PictureImage(image: widget.after)),
                ),
                label(t.assistantPictureBefore, Alignment.topLeft),
                label(t.assistantPictureAfter, Alignment.topRight),
                Positioned(
                  left: constraints.maxWidth * _split - 1,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2, color: Colors.white),
                ),
                Positioned(
                  left: constraints.maxWidth * _split - 14,
                  top: constraints.maxHeight / 2 - 14,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: luma.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      Icons.unfold_more_rounded,
                      size: 16,
                      color: luma.onAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shows the "after" picture right of the split.
class _SplitClipper extends CustomClipper<Rect> {
  const _SplitClipper(this.split);
  final double split;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width * split, 0, size.width, size.height);

  @override
  bool shouldReclip(covariant _SplitClipper old) => old.split != split;
}

class _PromptChip extends StatelessWidget {
  const _PromptChip({required this.prompt, required this.editing});
  final String prompt;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            editing ? Icons.edit_outlined : Icons.brush_outlined,
            size: 16,
            color: luma.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              prompt,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: luma.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: luma.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: luma.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: luma.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every version of the chat's picture, oldest first, with a placeholder
/// for the one being drawn.
class _VersionStrip extends StatelessWidget {
  const _VersionStrip({required this.workbench, required this.studio});
  final AssistantWorkbench workbench;
  final PictureStudio studio;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final count = studio.versions.length + (studio.drawing == null ? 0 : 1);
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, reversed) {
          final index = count - 1 - reversed;
          final pending = index >= studio.versions.length;
          final selected = !pending && index == studio.selected;
          final tile = Container(
            width: 60,
            height: 60,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected || pending ? luma.accent : luma.border,
                width: selected ? 2 : 1,
              ),
            ),
            child: pending
                ? Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: luma.accent,
                      ),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(
                        File(studio.versions[index]),
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        gaplessPlayback: true,
                        errorBuilder: (context, _, _) => Icon(
                          Icons.hide_image_outlined,
                          size: 18,
                          color: luma.textMuted,
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          margin: const EdgeInsets.all(3),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          );
          if (pending) return tile;
          return Tooltip(
            message: t.assistantPictureVersionOf(
              index + 1,
              studio.versions.length,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: studio.drawing != null
                  ? null
                  : () => workbench.selectPictureVersion(index),
              child: tile,
            ),
          );
        },
      ),
    );
  }
}
