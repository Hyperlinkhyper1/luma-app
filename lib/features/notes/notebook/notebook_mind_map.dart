import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/luma_theme.dart';
import '../note_colors.dart';
import 'notebook_passages.dart';

class NotebookMindMapNode {
  NotebookMindMapNode(this.label);

  final String label;
  final List<NotebookMindMapNode> children = [];

  static final _bullet = RegExp(r'^(\s*)(?:[-*+•]|\d+[.)])\s+(.+)$');
  static final _heading = RegExp(r'^(#{2,6})\s+(.+)$');

  /// The nested bullets of [markdown] under a root called [title]. Headings
  /// count as branches too: some models write the first level that way.
  static NotebookMindMapNode parse(String title, String markdown) {
    final root = NotebookMindMapNode(title);
    final path = <(int, NotebookMindMapNode)>[(-1, root)];
    var under = 0;
    for (final line in markdown.split('\n')) {
      final int depth;
      final String label;
      if (_heading.firstMatch(line) case final m?) {
        depth = m[1]!.length - 2;
        under = depth + 1;
        label = m[2]!;
      } else if (_bullet.firstMatch(line.replaceAll('\t', '  '))
          case final m?) {
        depth = under * 100 + m[1]!.length;
        label = m[2]!;
      } else {
        continue;
      }
      final node = NotebookMindMapNode(
        NotebookReferences.strip(label).replaceAll(RegExp(r'[*_`]'), '').trim(),
      );
      while (path.last.$1 >= depth) {
        path.removeLast();
      }
      path.last.$2.children.add(node);
      path.add((depth, node));
    }
    return root;
  }
}

class _Placed {
  _Placed(this.node, this.rect, this.depth, this.parent);
  final NotebookMindMapNode node;
  Rect rect;
  final int depth;
  final _Placed? parent;
}

/// A tree growing to the right from its subject. A branch folds away with a
/// click, and the whole map can be dragged and zoomed.
class NotebookMindMapView extends StatefulWidget {
  const NotebookMindMapView({
    super.key,
    required this.title,
    required this.markdown,
    required this.color,
  });

  final String title;
  final String markdown;

  /// A key of `kNoteColors`.
  final String color;

  @override
  State<NotebookMindMapView> createState() => _NotebookMindMapViewState();
}

class _NotebookMindMapViewState extends State<NotebookMindMapView> {
  late final _root = NotebookMindMapNode.parse(widget.title, widget.markdown);
  final _folded = <NotebookMindMapNode>{};
  final _view = TransformationController();

  /// The pane size the map was last placed in. Dragging and zooming keep
  /// until the pane itself changes.
  Size? _fitted;

  static const _maxLabel = 190.0;
  static const _pad = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  static const _columnGap = 44.0;
  static const _rowGap = 10.0;
  static const _margin = 28.0;
  static const _foldMark = 18.0;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  TextStyle _style(int depth) => TextStyle(
    fontSize: depth == 0 ? 14.5 : 13,
    height: 1.25,
    fontWeight: depth < 2 ? FontWeight.w600 : FontWeight.w400,
  );

  Size _measure(BuildContext context, NotebookMindMapNode node, int depth) {
    final painter = TextPainter(
      text: TextSpan(
        text: node.label,
        style: DefaultTextStyle.of(context).style.merge(_style(depth)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: _maxLabel);
    final size = Size(
      painter.width.ceilToDouble() +
          1 +
          _pad.horizontal +
          (depth > 0 && node.children.isNotEmpty ? _foldMark : 0),
      painter.height.ceilToDouble() + _pad.vertical,
    );
    painter.dispose();
    return size;
  }

  /// Children stacked in a column, their parent level with the middle.
  (List<_Placed>, Size) _layout(BuildContext context) {
    final placed = <_Placed>[];
    final sizes = <NotebookMindMapNode, Size>{};
    final widths = <int, double>{};
    void measure(NotebookMindMapNode node, int depth) {
      final size = sizes[node] = _measure(context, node, depth);
      widths[depth] = math.max(widths[depth] ?? 0, size.width);
      if (_folded.contains(node)) return;
      for (final child in node.children) {
        measure(child, depth + 1);
      }
    }

    measure(_root, 0);
    double left(int depth) {
      var x = _margin;
      for (var d = 0; d < depth; d++) {
        x += widths[d]! + _columnGap;
      }
      return x;
    }

    var bottom = _margin;
    _Placed place(NotebookMindMapNode node, int depth, _Placed? parent) {
      final size = sizes[node]!;
      final item = _Placed(node, Rect.zero, depth, parent);
      placed.add(item);
      final top = bottom;
      final children = _folded.contains(node)
          ? const <_Placed>[]
          : [for (final c in node.children) place(c, depth + 1, item)];
      double y;
      if (children.isEmpty) {
        y = top;
      } else {
        y =
            (children.first.rect.center.dy + children.last.rect.center.dy) / 2 -
            size.height / 2;
        // A tall label beside one short child would reach over its neighbour.
        if (y < top) {
          final by = top - y;
          for (final p in placed.skip(placed.indexOf(item) + 1)) {
            p.rect = p.rect.shift(Offset(0, by));
          }
          bottom += by;
          y = top;
        }
      }
      item.rect = Offset(left(depth), y) & size;
      bottom = math.max(bottom, item.rect.bottom + _rowGap);
      return item;
    }

    place(_root, 0, null);
    final right = placed.fold(0.0, (m, p) => math.max(m, p.rect.right));
    return (placed, Size(right + _margin, bottom + _margin - _rowGap));
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final (placed, size) = _layout(context);
    final hues = [for (final hue in kNoteColors.values) noteInk(luma, hue)];
    Color inkOf(_Placed p) {
      var branch = p;
      while (branch.depth > 1) {
        branch = branch.parent!;
      }
      return branch.depth == 0
          ? luma.accent
          : hues[(_root.children.indexOf(branch.node) * 3) % hues.length];
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (_fitted != constraints.biggest) {
          _fitted = constraints.biggest;
          // Below this the words are too small to read; the rest of a big
          // map is a drag away.
          final scale = math
              .min(
                constraints.maxWidth / size.width,
                constraints.maxHeight / size.height,
              )
              .clamp(0.8, 1.15);
          _view.value = Matrix4.identity()
            ..translateByDouble(
              math.max(0, (constraints.maxWidth - size.width * scale) / 2),
              (constraints.maxHeight - size.height * scale) / 2,
              0,
              1,
            )
            ..scaleByDouble(scale, scale, 1, 1);
        }
        return InteractiveViewer(
          transformationController: _view,
          constrained: false,
          minScale: 0.3,
          maxScale: 2.5,
          boundaryMargin: const EdgeInsets.all(600),
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: CustomPaint(
              painter: _BranchPainter([
                for (final p in placed)
                  if (p.parent != null)
                    (p.parent!.rect.centerRight, p.rect.centerLeft, inkOf(p)),
              ]),
              child: Stack(
                children: [
                  for (final p in placed)
                    Positioned.fromRect(
                      rect: p.rect,
                      child: _label(luma, decor, p, inkOf(p)),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _label(LumaPalette luma, LumaDecor decor, _Placed p, Color ink) {
    final foldable = p.depth > 0 && p.node.children.isNotEmpty;
    final folded = _folded.contains(p.node);
    return Material(
      color: p.depth == 0
          ? luma.accent
          : Color.lerp(luma.surface, ink, p.depth == 1 ? 0.2 : 0.07),
      shape: decor.buttonShape(
        side: p.depth < 2
            ? BorderSide.none
            : BorderSide(color: Color.lerp(luma.border, ink, 0.35)!),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: foldable
            ? () => setState(
                () => folded ? _folded.remove(p.node) : _folded.add(p.node),
              )
            : null,
        child: Padding(
          padding: _pad,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  p.node.label,
                  style: _style(p.depth).copyWith(
                    color: p.depth == 0 ? luma.onAccent : luma.textPrimary,
                  ),
                ),
              ),
              if (foldable)
                SizedBox(
                  width: _foldMark,
                  child: Icon(
                    folded
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                    size: 16,
                    color: ink,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BranchPainter extends CustomPainter {
  _BranchPainter(this.branches);

  final List<(Offset, Offset, Color)> branches;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (from, to, color) in branches) {
      final middle = (from.dx + to.dx) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(middle, from.dy, middle, to.dy, to.dx, to.dy),
        Paint()
          ..color = color.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(_BranchPainter old) => old.branches != branches;
}
