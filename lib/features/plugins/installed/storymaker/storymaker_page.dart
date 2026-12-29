import 'package:flutter/material.dart';

import '../../../../app/dot_backdrop.dart';
import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'data/storymaker_database.dart';
import 'model/story_data.dart';
import 'model/story_kind.dart';
import 'storymaker_repository.dart';
import 'storymaker_scope.dart';
import 'ui/story_labels.dart';
import 'ui/story_parts.dart';
import 'ui/story_workspace.dart';

/// The plugin's entry point: a shelf of stories that each open in a
/// workspace of their own.
class StorymakerPage extends StatefulWidget {
  const StorymakerPage({super.key});

  @override
  State<StorymakerPage> createState() => _StorymakerPageState();
}

class _StorymakerPageState extends State<StorymakerPage> {
  int? _openId;
  Stream<StoryData?>? _story;

  void _open(int id) {
    final repository = StorymakerScope.of(context);
    setState(() {
      _openId = id;
      _story = repository.watchStory(id);
    });
  }

  @override
  Widget build(BuildContext context) =>
      DotBackdrop(child: SizedBox.expand(child: _content(context)));

  Widget _content(BuildContext context) {
    final id = _openId;
    if (id == null) return _Shelf(onOpen: _open);
    return StreamBuilder(
      key: ValueKey(id),
      stream: _story,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data != null) {
          return StoryWorkspace(
            data: data,
            repository: StorymakerScope.of(context),
            onClose: () => setState(() => _openId = null),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }
        // Deleted from another device while it was open.
        return _Shelf(onOpen: _open);
      },
    );
  }
}

class _Shelf extends StatefulWidget {
  const _Shelf({required this.onOpen});
  final ValueChanged<int> onOpen;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  late final _stories = StorymakerScope.of(context).watchStories();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stories;
  }

  Future<void> _create() async {
    final t = L.of(context);
    final repository = StorymakerScope.of(context);
    final title = await askStoryName(context, title: t.storyNewStory);
    if (title == null) return;
    final id = await repository.createStory(
      title,
      plotName: t.storyMainPlot,
      timelineName: t.storyMainTimeline,
    );
    if (mounted) widget.onOpen(id);
  }

  Future<void> _rename(Story story) async {
    final t = L.of(context);
    final repository = StorymakerScope.of(context);
    final title = await askStoryName(
      context,
      title: t.storyRenameStory,
      initial: story.title,
      action: t.commonRename,
    );
    if (title != null) await repository.updateStory(story.id, title: title);
  }

  Future<void> _delete(StorySummary summary) async {
    final t = L.of(context);
    final repository = StorymakerScope.of(context);
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(summary.story.title),
      message: t.storyDeleteStoryMessage(summary.total),
    );
    if (sure) await repository.deleteStory(summary.story.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final side = context.isPhoneWidth ? 12.0 : 24.0;
    return StreamData<List<StorySummary>>(
      stream: _stories,
      builder: (context, stories) {
        if (stories.isEmpty) {
          return LumaEmptyState(
            icon: Icons.history_edu_rounded,
            title: t.storyShelfEmpty,
            subtitle: t.storyShelfEmptyHint,
            action: IntrinsicWidth(
              child: LumaPrimaryButton(
                label: t.storyNewStory,
                icon: Icons.add_rounded,
                onTap: _create,
              ),
            ),
          );
        }
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 8, side, 16),
              sliver: SliverToBoxAdapter(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IntrinsicWidth(
                    child: LumaPrimaryButton(
                      label: t.storyNewStory,
                      icon: Icons.add_rounded,
                      onTap: _create,
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 24),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 380,
                  mainAxisExtent: 168,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: stories.length,
                itemBuilder: (context, i) => _StoryCard(
                  summary: stories[i],
                  onOpen: () => widget.onOpen(stories[i].story.id),
                  onRename: () => _rename(stories[i].story),
                  onDelete: () => _delete(stories[i]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard({
    required this.summary,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final StorySummary summary;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final story = summary.story;
    return LumaCard(
      padding: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      story.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  PopupMenuButton<VoidCallback>(
                    tooltip: t.commonMore,
                    iconColor: luma.textMuted,
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: onRename,
                        child: Text(t.commonRename),
                      ),
                      PopupMenuItem(
                        value: onDelete,
                        child: Text(t.commonDelete),
                      ),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: Text(
                  story.summary.isEmpty ? t.storyNoSummary : story.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: story.summary.isEmpty
                        ? luma.textMuted
                        : luma.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
              ClipRect(
                child: SizedBox(
                  height: 20,
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 10,
                    children: [
                      for (final kind in StoryKind.values)
                        if (summary.counts[kind] case final count?)
                          Tooltip(
                            message: storyKindPlural(t, kind),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(kind.icon, size: 15, color: kind.color),
                                const SizedBox(width: 5),
                                Text(
                                  '$count',
                                  style: TextStyle(
                                    color: luma.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
