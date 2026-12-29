import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_kind.dart';
import 'overview_view.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// Every plotline with its scenes: as a board to plan on, or as one text to
/// read from start to end.
class StorylineView extends StatefulWidget {
  const StorylineView({super.key});

  @override
  State<StorylineView> createState() => _StorylineViewState();
}

class _StorylineViewState extends State<StorylineView> {
  bool _reading = false;

  Future<void> _addPlot() async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final name = await askStoryName(context, title: t.storyNewPlotline);
    if (name == null) return;
    await desk.repository.createGroup(
      desk.data.story.id,
      StoryGroupKind.plot,
      name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final plots = data.groupsOf(StoryGroupKind.plot);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            spacing: 8,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(value: false, label: Text(t.storyBoard)),
                  ButtonSegment(value: true, label: Text(t.storyRead)),
                ],
                selected: {_reading},
                onSelectionChanged: (s) => setState(() => _reading = s.single),
              ),
              if (!_reading)
                TextButton.icon(
                  onPressed: _addPlot,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t.storyNewPlotline),
                ),
            ],
          ),
        ),
        Expanded(
          child: _reading
              ? _Manuscript(plots: plots)
              : LayoutBuilder(
                  builder: (context, box) => ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    children: [
                      for (final plot in plots)
                        SizedBox(
                          key: ValueKey(plot.id),
                          width: box.maxWidth < 400 ? box.maxWidth - 40 : 290,
                          child: _Plotline(
                            plot: plot,
                            scenes: data.scenesOf(plot),
                            only: plots.length == 1,
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _Manuscript extends StatelessWidget {
  const _Manuscript({required this.plots});
  final List<StoryGroup> plots;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final parts = <Widget>[
      for (final plot in plots)
        if (desk.data.scenesOf(plot) case final scenes
            when scenes.isNotEmpty) ...[
          if (plots.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 14),
              child: Text(
                plot.name,
                style: TextStyle(
                  color: luma.accent,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          for (final scene in scenes) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: InkWell(
                onTap: () => desk.openEntry(scene.id),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    scene.name,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            if (scene.body.trim().isNotEmpty)
              StoryTextView(scene.body, fontSize: 15.5)
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  scene.tagline.isEmpty ? t.storyNotWritten : scene.tagline,
                  style: TextStyle(
                    color: luma.textMuted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            const SizedBox(height: 14),
          ],
        ],
    ];
    if (parts.isEmpty) {
      return LumaEmptyState(
        icon: StoryKind.scene.icon,
        title: t.storyNoScenes,
        subtitle: t.storyNoScenesHint,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 40),
      itemCount: parts.length,
      itemBuilder: (context, i) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SizedBox(width: double.infinity, child: parts[i]),
        ),
      ),
    );
  }
}

class _Plotline extends StatelessWidget {
  const _Plotline({
    required this.plot,
    required this.scenes,
    required this.only,
  });

  final StoryGroup plot;
  final List<StoryEntry> scenes;
  final bool only;

  /// Moves [scene] in front of place [at] in this plotline.
  void _drop(BuildContext context, StoryEntry scene, int at) {
    final desk = StoryDesk.read(context);
    final ids = [for (final s in scenes) s.id];
    final from = ids.indexOf(scene.id);
    if (from >= 0) ids.removeAt(from);
    ids.insert(from >= 0 && from < at ? at - 1 : at, scene.id);
    unawaited(desk.repository.arrangeScenes(desk.data.story.id, plot.id, ids));
  }

  Future<void> _add(BuildContext context) async {
    final desk = StoryDesk.read(context);
    final id = await createStoryEntry(
      context,
      StoryKind.scene,
      groupId: plot.id,
    );
    if (id == null) return;
    // Scenes that were never moved share one position range with every
    // other entry, so the order is written out once a scene joins.
    await desk.repository.arrangeScenes(desk.data.story.id, plot.id, [
      for (final s in scenes) s.id,
      id,
    ]);
  }

  Future<void> _rename(BuildContext context) async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final name = await askStoryName(
      context,
      title: t.storyPlotline,
      initial: plot.name,
      action: t.commonRename,
    );
    if (name != null) await desk.repository.updateGroup(plot, name: name);
  }

  Future<void> _delete(BuildContext context) async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(plot.name),
      message: t.storyDeletePlotMessage,
    );
    if (sure) await desk.repository.deleteGroup(plot);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  plot.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: t.commonMore,
                iconColor: luma.textMuted,
                iconSize: 18,
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _rename(context),
                    child: Text(t.commonRename),
                  ),
                  if (!only)
                    PopupMenuItem(
                      value: () => _delete(context),
                      child: Text(t.commonDelete),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            children: [
              for (final (i, scene) in scenes.indexed)
                _DropSpot(
                  onDrop: (s) => _drop(context, s, i),
                  child: _SceneCard(number: i + 1, scene: scene),
                ),
              _DropSpot(
                onDrop: (s) => _drop(context, s, scenes.length),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TextButton.icon(
                    onPressed: () => _add(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(t.storyNewKind(t.storyKindScene)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Takes a scene that is dropped on [child], and shows a line above it.
class _DropSpot extends StatelessWidget {
  const _DropSpot({required this.onDrop, required this.child});

  final ValueChanged<StoryEntry> onDrop;
  final Widget child;

  @override
  Widget build(BuildContext context) => DragTarget<StoryEntry>(
    onAcceptWithDetails: (d) => onDrop(d.data),
    builder: (context, over, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: over.isEmpty ? 4 : 8,
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: over.isEmpty ? Colors.transparent : context.luma.accent,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        child,
      ],
    ),
  );
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({required this.number, required this.scene});

  final int number;
  final StoryEntry scene;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final progress = scene.progress.clamp(0, 2);
    final place = desk.data.entry(scene.placeId);
    final cast = [for (final c in desk.data.connectionsOf(scene.id)) c.other];

    Widget card({bool lifted = false}) => Material(
      color: lifted ? luma.surfaceHover : luma.surface,
      elevation: lifted ? 8 : 0,
      shape: context.lumaDecor.shape(
        BorderRadius.circular(10),
        side: BorderSide(color: lifted ? luma.accent : luma.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => desk.openEntry(scene.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '$number. ${scene.name}',
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: t.storyChangeProgress,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => desk.repository.updateEntry(
                        scene,
                        StoryEntriesCompanion(
                          progress: Value((progress + 1) % 3),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: storyProgressColor(luma, progress),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              storyProgressLabel(t, progress),
                              style: TextStyle(
                                color: luma.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (scene.tagline.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  scene.tagline,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
              if (place != null || cast.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    if (place != null) EntryChip(entry: place),
                    for (final e in cast.take(4)) EntryChip(entry: e),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );

    // Touch scrolls the board, so there a scene is lifted by holding it.
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final feedback = SizedBox(width: 270, child: card(lifted: true));
    final gone = Opacity(opacity: .35, child: card());
    return touch
        ? LongPressDraggable<StoryEntry>(
            data: scene,
            feedback: feedback,
            childWhenDragging: gone,
            child: card(),
          )
        : Draggable<StoryEntry>(
            data: scene,
            feedback: feedback,
            childWhenDragging: gone,
            child: card(),
          );
  }
}
