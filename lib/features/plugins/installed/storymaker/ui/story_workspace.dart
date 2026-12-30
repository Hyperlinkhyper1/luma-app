import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../storymaker_repository.dart';
import 'book_view.dart';
import 'connections_view.dart';
import 'entry_view.dart';
import 'map_view.dart';
import 'overview_view.dart';
import 'stats_view.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';
import 'storyline_view.dart';
import 'tech_view.dart';
import 'timeline_view.dart';

/// One open story: everything in it on the left, the open page next to it.
/// On a phone the list is a page of its own.
class StoryWorkspace extends StatefulWidget {
  const StoryWorkspace({
    super.key,
    required this.data,
    required this.repository,
    required this.onClose,
  });

  final StoryData data;
  final StorymakerRepository repository;
  final VoidCallback onClose;

  @override
  State<StoryWorkspace> createState() => _StoryWorkspaceState();
}

class _StoryWorkspaceState extends State<StoryWorkspace> {
  static const _maxTabs = 10;

  StoryPlaceRef _at = const StoryPlaceRef(StorySection.overview);
  final _tabs = <StoryPlaceRef>[const StoryPlaceRef(StorySection.overview)];

  /// Whether a phone shows the list instead of the open page.
  bool _listOpen = true;

  void _go(StoryPlaceRef place) => setState(() {
    if (!_tabs.contains(place)) {
      _tabs.insert(_tabs.indexOf(_at) + 1, place);
      if (_tabs.length > _maxTabs) {
        _tabs.removeAt(_tabs.first == place ? 1 : 0);
      }
    }
    _at = place;
    _listOpen = false;
  });

  void _closeTab(StoryPlaceRef place) => setState(() {
    final i = _tabs.indexOf(place);
    _tabs.remove(place);
    if (_tabs.isEmpty) _tabs.add(const StoryPlaceRef(StorySection.overview));
    if (_at == place) _at = _tabs[(i - 1).clamp(0, _tabs.length - 1)];
  });

  bool _exists(StoryPlaceRef place) => switch (place.section) {
    StorySection.entry => widget.data.entry(place.id) != null,
    StorySection.book => widget.data.book(place.id) != null,
    StorySection.map =>
      place.id == null || widget.data.maps.any((m) => m.id == place.id),
    _ => true,
  };

  /// An entry that was just made is opened before the story it is in has
  /// been read again, so its tab only goes once that story no longer has it.
  @override
  void didUpdateWidget(StoryWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    bool gone(StoryPlaceRef p) =>
        !_exists(p) &&
        switch (p.section) {
          StorySection.entry => oldWidget.data.entry(p.id) != null,
          StorySection.book => oldWidget.data.book(p.id) != null,
          _ => oldWidget.data.maps.any((m) => m.id == p.id),
        };
    if (gone(_at)) _listOpen = true;
    _tabs.removeWhere(gone);
    if (_tabs.isEmpty) _tabs.add(const StoryPlaceRef(StorySection.overview));
    if (gone(_at)) _at = _tabs.last;
  }

  Widget _page() {
    final id = _at.id;
    return switch (_at.section) {
      StorySection.overview => const OverviewView(),
      StorySection.storyline => const StorylineView(),
      StorySection.timelines => const TimelineView(),
      StorySection.map => StoryMapView(key: ValueKey(_at), mapId: id),
      StorySection.connections => const ConnectionsView(),
      StorySection.tech => const TechView(),
      StorySection.stats => const StatsView(),
      StorySection.book =>
        widget.data.book(id) == null
            ? const SizedBox.shrink()
            : BookView(key: ValueKey(_at), book: widget.data.book(id)!),
      StorySection.entry =>
        widget.data.entry(id) == null
            ? const SizedBox.shrink()
            : EntryView(key: ValueKey(_at), entry: widget.data.entry(id)!),
    };
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return StoryDesk(
      data: widget.data,
      repository: widget.repository,
      go: _go,
      child: LayoutBuilder(
        builder: (context, box) {
          final list = _StoryList(at: _at, onClose: widget.onClose);
          if (box.maxWidth < 700) {
            if (_listOpen) return list;
            return Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _listOpen = true),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(
                      widget.data.story.title,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Expanded(child: _page()),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: box.maxWidth < 1000 ? 210 : 248, child: list),
              VerticalDivider(width: 1, color: luma.border),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TabStrip(
                      tabs: _tabs.where(_exists).toList(),
                      at: _at,
                      onClose: _closeTab,
                    ),
                    Expanded(child: _page()),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

(IconData, Color?, String) _describe(L t, StoryData data, StoryPlaceRef place) {
  switch (place.section) {
    case StorySection.entry:
      final entry = data.entry(place.id)!;
      return (entry.type.icon, entry.type.color, entry.name);
    case StorySection.book:
      final book = data.book(place.id)!;
      return (Icons.menu_book_rounded, const Color(0xFFD98E4A), book.title);
    case StorySection.map:
      final map = data.maps.where((m) => m.id == place.id).firstOrNull;
      return (Icons.map_rounded, null, map?.name ?? t.storyMaps);
    case StorySection.overview:
      return (Icons.dashboard_rounded, null, t.commonOverview);
    case StorySection.storyline:
      return (Icons.view_kanban_rounded, null, t.storyStoryline);
    case StorySection.timelines:
      return (Icons.timeline_rounded, null, t.storyTimelines);
    case StorySection.connections:
      return (Icons.hub_rounded, null, t.storyConnections);
    case StorySection.tech:
      return (Icons.account_tree_rounded, null, t.storyTechTree);
    case StorySection.stats:
      return (Icons.bar_chart_rounded, null, t.storyStats);
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.tabs,
    required this.at,
    required this.onClose,
  });

  final List<StoryPlaceRef> tabs;
  final StoryPlaceRef at;
  final ValueChanged<StoryPlaceRef> onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final desk = StoryDesk.of(context);
    return Container(
      height: 38,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final tab in tabs)
            () {
              final (icon, color, label) = _describe(t, desk.data, tab);
              final selected = tab == at;
              return Material(
                key: ValueKey(tab),
                color: selected ? luma.surface : Colors.transparent,
                child: InkWell(
                  onTap: () => desk.go(tab),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 4),
                    child: Row(
                      children: [
                        Icon(icon, size: 14, color: color ?? luma.textMuted),
                        const SizedBox(width: 7),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: selected
                                  ? luma.textPrimary
                                  : luma.textSecondary,
                            ),
                          ),
                        ),
                        QuietIcon(
                          icon: Icons.close_rounded,
                          tooltip: t.commonClose,
                          size: 13,
                          onTap: () => onClose(tab),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }
}

class _StoryList extends StatefulWidget {
  const _StoryList({required this.at, required this.onClose});

  final StoryPlaceRef at;
  final VoidCallback onClose;

  @override
  State<_StoryList> createState() => _StoryListState();
}

class _StoryListState extends State<_StoryList> {
  final _query = TextEditingController();
  final _closed = <StoryKind>{};
  bool _booksClosed = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _add(StoryKind kind) async {
    final desk = StoryDesk.read(context);
    final id = await createStoryEntry(context, kind);
    if (id != null) desk.openEntry(id);
  }

  Future<void> _addBook() async {
    final desk = StoryDesk.read(context);
    final id = await createStoryBook(context);
    if (id != null) desk.openBook(id);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final desk = StoryDesk.of(context);
    final data = desk.data;
    final query = _query.text.trim();

    Widget page(StoryPlaceRef place) {
      final (icon, _, label) = _describe(t, data, place);
      return _Line(
        icon: icon,
        label: label,
        selected:
            widget.at == place ||
            (place.section == StorySection.map &&
                widget.at.section == StorySection.map),
        onTap: () => desk.go(place),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 12, 4),
          child: Row(
            children: [
              QuietIcon(
                icon: Icons.arrow_back_rounded,
                tooltip: t.storyBackToShelf,
                onTap: widget.onClose,
              ),
              Expanded(
                child: Text(
                  data.story.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: TextField(
            controller: _query,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              hintText: t.commonSearchHint,
              prefixIcon: const Icon(Icons.search_rounded, size: 17),
              suffixIcon: query.isEmpty
                  ? null
                  : QuietIcon(
                      icon: Icons.close_rounded,
                      tooltip: t.commonClear,
                      onTap: () => setState(_query.clear),
                    ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
            children: [
              if (query.isEmpty) ...[
                for (final section in StorySection.values)
                  if (section != StorySection.entry &&
                      section != StorySection.book)
                    page(StoryPlaceRef(section)),
                const SizedBox(height: 12),
              ],
              ..._books(t, data, query),
              if (query.isEmpty) const SizedBox(height: 8),
              for (final kind in StoryKind.values)
                ..._kind(t, data, kind, query),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _books(L t, StoryData data, String query) {
    final luma = context.luma;
    final q = query.toLowerCase();
    final books = [
      for (final b in data.books)
        if (q.isEmpty ||
            b.title.toLowerCase().contains(q) ||
            b.subtitle.toLowerCase().contains(q))
          b,
    ];
    if (query.isNotEmpty && books.isEmpty) return const [];
    final open = query.isNotEmpty || !_booksClosed;
    return [
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _booksClosed = !_booksClosed),
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            children: [
              const Icon(
                Icons.menu_book_rounded,
                size: 16,
                color: Color(0xFFD98E4A),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  t.storyBooks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (books.isNotEmpty)
                Text(
                  '${books.length}',
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              QuietIcon(
                icon: Icons.add_rounded,
                tooltip: t.storyNewBook,
                size: 17,
                onTap: _addBook,
              ),
            ],
          ),
        ),
      ),
      if (open)
        for (final StoryBook b in books)
          _Line(
            label: b.title,
            trailing: data.bookChapterCount(b.id) > 0
                ? '${data.bookChapterCount(b.id)}'
                : null,
            selected: widget.at == StoryPlaceRef(StorySection.book, b.id),
            onTap: () => StoryDesk.read(context).openBook(b.id),
          ),
    ];
  }

  List<Widget> _kind(L t, StoryData data, StoryKind kind, String query) {
    final luma = context.luma;
    final entries = [
      for (final e in data.ofKind(kind))
        if (data.matches(e, query)) e,
    ];
    if (query.isNotEmpty && entries.isEmpty) return const [];
    final open = query.isNotEmpty || !_closed.contains(kind);
    return [
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () =>
            setState(() => open ? _closed.add(kind) : _closed.remove(kind)),
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            children: [
              Icon(kind.icon, size: 16, color: kind.color),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  storyKindPlural(t, kind),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (entries.isNotEmpty)
                Text(
                  '${entries.length}',
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              QuietIcon(
                icon: Icons.add_rounded,
                tooltip: t.storyNewKind(storyKindLabel(t, kind)),
                size: 17,
                onTap: () => _add(kind),
              ),
            ],
          ),
        ),
      ),
      if (open)
        for (final StoryEntry e in entries)
          _Line(
            label: e.name,
            selected: widget.at == StoryPlaceRef(StorySection.entry, e.id),
            onTap: () => StoryDesk.read(context).openEntry(e.id),
          ),
    ];
  }
}

class _Line extends StatelessWidget {
  const _Line({
    this.icon,
    required this.label,
    this.trailing,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final phone = context.isPhoneWidth;
    return Material(
      color: selected ? luma.accentSubtle : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: phone ? 11 : 6,
          ),
          child: Row(
            children: [
              if (icon != null)
                Icon(
                  icon,
                  size: 16,
                  color: selected ? luma.accent : luma.textSecondary,
                )
              else
                const SizedBox(width: 16),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? luma.textPrimary : luma.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                Text(
                  trailing!,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
