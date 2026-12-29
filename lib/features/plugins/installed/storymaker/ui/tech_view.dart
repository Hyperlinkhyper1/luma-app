import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_kind.dart';
import '../model/story_layout.dart';
import 'story_desk.dart';
import 'story_parts.dart';

/// The techs of the world, left to right in the order they build on each
/// other.
class TechView extends StatelessWidget {
  const TechView({super.key});

  static const _card = Size(216, 84);
  static const _step = Size(290, 104);
  static const _margin = 24.0;

  Future<void> _add(BuildContext context) async {
    final desk = StoryDesk.read(context);
    final id = await createStoryEntry(context, StoryKind.tech);
    if (id != null) desk.openEntry(id);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final techs = data.ofKind(StoryKind.tech);
    if (techs.isEmpty) {
      return LumaEmptyState(
        icon: StoryKind.tech.icon,
        title: t.storyNoTech,
        subtitle: t.storyNoTechHint,
        action: IntrinsicWidth(
          child: LumaPrimaryButton(
            label: t.storyNewKind(t.storyKindTech),
            icon: Icons.add_rounded,
            onTap: () => _add(context),
          ),
        ),
      );
    }
    final needs = {for (final e in techs) e.id: data.requirementsOf(e.id)};
    final tree = StoryLayout.techTree(needs);
    final tallest = tree.fold(0, (n, column) => math.max(n, column.length));
    final at = <int, Offset>{
      for (final (c, ids) in tree.indexed)
        for (final (r, id) in ids.indexed)
          id: Offset(
            _margin + c * _step.width,
            _margin + (r + (tallest - ids.length) / 2) * _step.height,
          ),
    };
    final size = Size(
      _margin * 2 + (tree.length - 1) * _step.width + _card.width,
      _margin * 2 + tallest * _step.height,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _add(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(t.storyNewKind(t.storyKindTech)),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: SizedBox.fromSize(
                size: size,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _TechLines(
                          lines: [
                            for (final MapEntry(:key, :value) in needs.entries)
                              for (final need in value)
                                if (at[need] case final from?)
                                  (
                                    from +
                                        Offset(_card.width, _card.height / 2),
                                    at[key]! + Offset(0, _card.height / 2),
                                  ),
                          ],
                          color: StoryKind.tech.color,
                        ),
                      ),
                    ),
                    for (final e in techs)
                      Positioned.fromRect(
                        rect: at[e.id]! & _card,
                        child: _TechCard(tech: e),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TechCard extends StatelessWidget {
  const _TechCard({required this.tech});

  final StoryEntry tech;

  Future<void> _require(BuildContext context) async {
    final desk = StoryDesk.read(context);
    final known = desk.data.requirementsOf(tech.id);
    final id = await pickEntry(
      context,
      kinds: const [StoryKind.tech],
      where: (e) => e.id != tech.id && !known.contains(e.id),
    );
    if (id == null) return;
    await desk.repository.connect(
      desk.data.story.id,
      tech.id,
      id,
      StoryRelation.requires.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Material(
      color: luma.surface,
      shape: context.lumaDecor.shape(
        BorderRadius.circular(10),
        side: BorderSide(color: luma.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => StoryDesk.read(context).openEntry(tech.id),
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              EntryPortrait(entry: tech, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tech.name,
                      maxLines: tech.tagline.isEmpty ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (tech.tagline.isNotEmpty)
                      Text(
                        tech.tagline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              QuietIcon(
                icon: Icons.add_link_rounded,
                tooltip: t.storyAddRequirement,
                size: 16,
                onTap: () => _require(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TechLines extends CustomPainter {
  const _TechLines({required this.lines, required this.color});

  final List<(Offset, Offset)> lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    for (final (from, to) in lines) {
      final bend = math.max((to.dx - from.dx).abs() / 2, 30);
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(from.dx + bend, from.dy, to.dx - bend, to.dy, to.dx, to.dy),
        paint,
      );
      canvas.drawCircle(to, 3.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_TechLines old) =>
      old.lines.length != lines.length ||
      old.color != color ||
      Iterable<int>.generate(lines.length).any((i) => old.lines[i] != lines[i]);
}
