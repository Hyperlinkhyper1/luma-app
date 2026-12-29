import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../model/story_layout.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// Who belongs to whom: every connected entry on one canvas.
class ConnectionsView extends StatefulWidget {
  const ConnectionsView({super.key});

  @override
  State<ConnectionsView> createState() => _ConnectionsViewState();
}

class _ConnectionsViewState extends State<ConnectionsView> {
  static const _node = Size(130, 74);

  /// Where the middle of a node's picture is within the node.
  static const _face = Offset(65, 24);

  final _hidden = <StoryKind>{};
  int? _start;

  /// How many connections away from [_start] still show; null is all.
  int? _reach;

  final _view = TransformationController();
  Map<int, Offset> _at = {};
  String _laidOut = '';
  double _side = 3000;
  int? _dragging;
  int? _hovered;
  Size _window = Size.zero;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  List<StoryEntry> _shown(StoryData data) {
    final near = <int, Set<int>>{};
    for (final link in data.links) {
      near.putIfAbsent(link.fromId, () => {}).add(link.toId);
      near.putIfAbsent(link.toId, () => {}).add(link.fromId);
    }
    Set<int> ids;
    if (data.entry(_start) != null) {
      ids = {_start!};
      var edge = {_start!};
      for (var i = 0; edge.isNotEmpty && i < (_reach ?? 1 << 30); i++) {
        edge = {for (final id in edge) ...?near[id]}.difference(ids);
        ids.addAll(edge);
      }
    } else {
      ids = near.keys.toSet();
    }
    return [
      for (final e in data.entries)
        if (ids.contains(e.id) && !_hidden.contains(e.type)) e,
    ];
  }

  void _layOut(List<StoryEntry> shown, List<StoryLink> links) {
    if (_dragging != null) return;
    final fixed = {
      for (final e in shown)
        if (e.graphX != null && e.graphY != null)
          e.id: Offset(e.graphX!, e.graphY!),
    };
    final key = [
      [for (final e in shown) e.id],
      [for (final l in links) (l.fromId, l.toId)],
      fixed,
    ].toString();
    if (key == _laidOut) return;
    final first = _laidOut.isEmpty || _at.isEmpty;
    _laidOut = key;
    _at = StoryLayout.connections(
      [for (final e in shown) e.id],
      [for (final l in links) (l.fromId, l.toId)],
      fixed: fixed,
    );
    final furthest = _at.values.fold(
      0.0,
      (d, p) => math.max(d, math.max(p.dx.abs(), p.dy.abs())),
    );
    final side = math.max(3000.0, furthest * 2 + 1400);
    // The canvas grows around its middle, so the view has to shift along.
    if (first || side != _side) {
      _side = side;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    }
  }

  void _fit() {
    if (!mounted || _at.isEmpty || _window.isEmpty) return;
    var box = _at.values.first & Size.zero;
    for (final p in _at.values) {
      box = box.expandToInclude(p & Size.zero);
    }
    box = box.inflate(90);
    final scale = math
        .min(_window.width / box.width, _window.height / box.height)
        .clamp(.15, 1.1);
    final middle = box.center + Offset(_side / 2, _side / 2);
    _view.value = Matrix4.identity()
      ..translateByDouble(
        _window.width / 2 - middle.dx * scale,
        _window.height / 2 - middle.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final data = desk.data;
    if (data.links.isEmpty) {
      return LumaEmptyState(
        icon: Icons.hub_rounded,
        title: t.storyNoConnections,
        subtitle: t.storyNoConnectionsHint,
        action: IntrinsicWidth(
          child: LumaPrimaryButton(
            label: t.storyConnect,
            icon: Icons.add_link_rounded,
            onTap: () => connectEntries(context),
          ),
        ),
      );
    }
    final shown = _shown(data);
    final ids = {for (final e in shown) e.id};
    final links = [
      for (final l in data.links)
        if (ids.contains(l.fromId) && ids.contains(l.toId)) l,
    ];
    _layOut(shown, links);
    final kinds = {
      for (final l in data.links) ...[
        ?data.entry(l.fromId)?.type,
        ?data.entry(l.toId)?.type,
      ],
    };
    final start = data.entry(_start);
    final hovered = ids.contains(_hovered) ? _hovered : null;
    final near = hovered == null
        ? null
        : {
            hovered,
            for (final l in links)
              if (l.fromId == hovered)
                l.toId
              else if (l.toId == hovered)
                l.fromId,
          };
    final middle = Offset(_side / 2, _side / 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => connectEntries(context),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: Text(t.storyConnect),
              ),
              if (start == null)
                TextButton.icon(
                  onPressed: () async {
                    final id = await pickEntry(
                      context,
                      where: (e) => data.connectionsOf(e.id).isNotEmpty,
                    );
                    if (id != null && mounted) setState(() => _start = id);
                  },
                  icon: const Icon(Icons.center_focus_strong_rounded, size: 17),
                  label: Text(t.storyStartAt),
                )
              else ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: EntryChip(
                    entry: start,
                    prefix: t.storyStartAt,
                    onRemove: () => setState(() => _start = null),
                  ),
                ),
                DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    value: _reach,
                    isDense: true,
                    borderRadius: BorderRadius.circular(10),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: luma.textPrimary,
                      fontSize: 13,
                    ),
                    items: [
                      DropdownMenuItem(child: Text(t.storyReachAll)),
                      for (final n in const [1, 2, 3])
                        DropdownMenuItem(
                          value: n,
                          child: Text(t.storyReachSteps(n)),
                        ),
                    ],
                    onChanged: (n) => setState(() => _reach = n),
                  ),
                ),
              ],
              for (final kind in StoryKind.values)
                if (kinds.contains(kind))
                  FilterChip(
                    label: Text(
                      storyKindPlural(t, kind),
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    avatar: Icon(kind.icon, size: 14, color: kind.color),
                    selected: !_hidden.contains(kind),
                    onSelected: (on) => setState(
                      () => on ? _hidden.remove(kind) : _hidden.add(kind),
                    ),
                  ),
              QuietIcon(
                icon: Icons.fit_screen_rounded,
                tooltip: t.storyFit,
                onTap: _fit,
              ),
              if (data.entries.any((e) => e.graphX != null))
                TextButton(
                  onPressed: () => desk.repository.resetGraph(data.story.id),
                  child: Text(t.storyArrangeAgain),
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              _window = box.biggest;
              return InteractiveViewer(
                transformationController: _view,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(double.infinity),
                minScale: .1,
                maxScale: 2.5,
                child: SizedBox.square(
                  dimension: _side,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _Lines(
                            lines: [
                              for (final l in links)
                                (
                                  from: _at[l.fromId]! + middle,
                                  to: _at[l.toId]! + middle,
                                  label: storyRelationLabel(t, l.relation),
                                  oneWay:
                                      StoryRelation.parse(l.relation) == null ||
                                      StoryRelation.parse(l.relation)! !=
                                          StoryRelation.parse(
                                            l.relation,
                                          )!.inverse,
                                  strong:
                                      hovered != null &&
                                      (l.fromId == hovered ||
                                          l.toId == hovered),
                                  faint:
                                      hovered != null &&
                                      l.fromId != hovered &&
                                      l.toId != hovered,
                                ),
                            ],
                            line: luma.textMuted,
                            strong: luma.accent,
                            text: DefaultTextStyle.of(context).style.copyWith(
                              color: luma.textSecondary,
                              fontSize: 11,
                            ),
                            ground: luma.background,
                          ),
                        ),
                      ),
                      for (final e in shown)
                        Positioned.fromRect(
                          key: ValueKey(e.id),
                          rect: (_at[e.id]! + middle - _face) & _node,
                          child: _nodeOf(
                            desk,
                            e,
                            faint: near != null && !near.contains(e.id),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _nodeOf(StoryDesk desk, StoryEntry e, {required bool faint}) {
    final luma = context.luma;
    return Opacity(
      opacity: faint ? .3 : 1,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = e.id),
        onExit: (_) => setState(() => _hovered = null),
        child: GestureDetector(
          onTap: () => desk.openEntry(e.id),
          onPanStart: (_) => _dragging = e.id,
          onPanUpdate: (d) =>
              setState(() => _at = {..._at, e.id: _at[e.id]! + d.delta}),
          onPanCancel: () => _dragging = null,
          onPanEnd: (_) {
            _dragging = null;
            unawaited(desk.repository.placeOnGraph(e.id, _at[e.id]));
          },
          child: Column(
            children: [
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(48 * .2),
                  border: Border.all(
                    color: e.id == _start ? luma.accent : e.type.color,
                    width: e.id == _start ? 3 : 1.5,
                  ),
                ),
                child: ColoredBox(
                  color: luma.background,
                  child: EntryPortrait(entry: e, size: 48),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                e.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  backgroundColor: luma.background.withValues(alpha: .7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _Line = ({
  Offset from,
  Offset to,
  String label,
  bool oneWay,
  bool strong,
  bool faint,
});

class _Lines extends CustomPainter {
  const _Lines({
    required this.lines,
    required this.line,
    required this.strong,
    required this.text,
    required this.ground,
  });

  final List<_Line> lines;
  final Color line;
  final Color strong;
  final TextStyle text;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    // Two people can be more than one thing to each other: every next label
    // between the same two goes a line lower.
    final labels = <String, int>{};
    for (final l in lines) {
      final color = l.strong
          ? strong
          : line.withValues(alpha: l.faint ? .15 : .7);
      final paint = Paint()
        ..color = color
        ..strokeWidth = l.strong ? 2 : 1.4;
      canvas.drawLine(l.from, l.to, paint);
      final way = l.to - l.from;
      if (l.oneWay && way.distance > 80) {
        final unit = way / way.distance;
        final tip = l.to - unit * 34;
        final side = Offset(-unit.dy, unit.dx) * 5;
        canvas.drawPath(
          Path()..addPolygon([
            tip,
            tip - unit * 10 + side,
            tip - unit * 10 - side,
          ], true),
          Paint()..color = color,
        );
      }
      if (l.faint) continue;
      final middle = (l.from + l.to) / 2;
      final row = labels.update(
        '${middle.dx.round()},${middle.dy.round()}',
        (n) => n + 1,
        ifAbsent: () => 0,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: l.label,
          style: l.strong ? text.copyWith(color: strong) : text,
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final at =
          middle - Offset(painter.width / 2, painter.height / 2 - row * 15.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (at & painter.size).inflate(3),
          const Radius.circular(4),
        ),
        Paint()..color = ground,
      );
      painter.paint(canvas, at);
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_Lines old) {
    if (old.lines.length != lines.length ||
        old.ground != ground ||
        old.line != line ||
        old.strong != strong) {
      return true;
    }
    for (var i = 0; i < lines.length; i++) {
      if (old.lines[i] != lines[i]) return true;
    }
    return false;
  }
}
