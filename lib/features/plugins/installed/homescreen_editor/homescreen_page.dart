import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'desktop/homescreen_feed.dart';
import 'homescreen_live.dart';
import 'homescreen_models.dart';
import 'homescreen_repository.dart';
import 'homescreen_scope.dart';
import 'logic/snapping.dart';
import 'logic/templates.dart';
import 'ui/fields.dart';
import 'ui/homescreen_canvas.dart';
import 'ui/item_panel.dart';
import 'ui/names.dart';
import 'ui/target_picker.dart';
import 'ui/taskbar_panel.dart';
import 'view/homescreen_view.dart';

class HomescreenPage extends StatefulWidget {
  const HomescreenPage({super.key});

  @override
  State<HomescreenPage> createState() => _HomescreenPageState();
}

class _HomescreenPageState extends State<HomescreenPage> {
  HomescreenFeed? _feed;
  Size _screen = const Size(1536, 864);
  String? _selected;
  int _tab = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final native = HomescreenScope.of(context).native;
    if (native == null || _feed != null) return;
    _screen = native.screenSize();
    final feed = _feed = HomescreenScope.feedOf(context);
    // Both notify, which may not happen while this frame is being built.
    final repository = HomescreenScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(repository.load());
    });
    if (TickerMode.valuesOf(context).enabled) feed.start(this);
  }

  @override
  void dispose() {
    _feed?.stop(this);
    super.dispose();
  }

  void _addShortcuts(
    HomescreenRepository repository,
    List<HomeShortcut> shortcuts, [
    Offset? place,
  ]) {
    if (shortcuts.isEmpty) return;
    const size = Size(64, 64);
    final items = [...repository.layout.items];
    for (final (i, shortcut) in shortcuts.indexed) {
      final at = place == null
          ? freePlace(size, items.map((item) => item.bounds), _screen)
          : place - const Offset(32, 32) + Offset(i * 84, 0);
      items.add(
        HomeItem(
          id: HomescreenRepository.newId(),
          rect: fitOnScreen(at & size, _screen),
          shortcut: shortcut,
        ),
      );
    }
    repository.edit((layout) => layout.copyWith(items: items));
    setState(() => _selected = items.last.id);
  }

  void _addWidget(HomescreenRepository repository, HomeWidgetType type) {
    final size = Size(type.width, type.height);
    final item = HomeItem(
      id: HomescreenRepository.newId(),
      rect:
          freePlace(
            size,
            repository.layout.items.map((item) => item.bounds),
            _screen,
          ) &
          size,
      widget: HomeWidgetData(type: type),
    );
    repository.edit(
      (layout) => layout.copyWith(items: [...layout.items, item]),
    );
    setState(() => _selected = item.id);
  }

  void _useTemplate(HomescreenRepository repository, HomeTemplate template) {
    final t = L.of(context);
    final weather = repository.layout.items
        .map((item) => item.widget)
        .where((widget) => widget?.type == HomeWidgetType.weather)
        .firstOrNull;
    setState(() => _selected = null);
    repository.edit(
      (_) => buildTemplate(
        template,
        _screen,
        nameOf: (symbol) => templateShortcutName(t, symbol),
        weather: weather,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final repository = HomescreenScope.of(context);
    final feed = _feed;
    if (repository.native == null || feed == null) {
      return LumaEmptyState(
        icon: Icons.desktop_windows_rounded,
        title: t.homescreenWindowsOnlyTitle,
        subtitle: t.homescreenWindowsOnlyBody,
      );
    }
    if (!repository.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 820;
        final canvas = Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Stack(
            children: [
              HomescreenCanvas(
                repository: repository,
                feed: feed,
                screen: _screen,
                selected: _selected,
                onSelect: (id) => setState(() => _selected = id),
                onTaskbar: () => setState(() {
                  _selected = null;
                  _tab = 2;
                }),
                onDrop: (paths, place) async {
                  final added = await shortcutsToPaths(repository, paths);
                  if (mounted) _addShortcuts(repository, added, place);
                },
              ),
              if (repository.layout.items.isEmpty &&
                  !repository.layout.taskbar.enabled)
                Center(child: _templates(t, repository)),
            ],
          ),
        );
        final panel = Material(
          color: context.luma.surface,
          child: _panel(t, repository, feed),
        );
        return Column(
          children: [
            _header(t, repository),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: canvas),
                        SizedBox(width: 330, child: panel),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 2, child: canvas),
                        Expanded(flex: 3, child: panel),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _header(L t, HomescreenRepository repository) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
    child: Row(
      children: [
        IconButton(
          tooltip: t.homescreenUndo,
          onPressed: repository.canUndo ? repository.undo : null,
          icon: const Icon(Icons.undo_rounded),
        ),
        IconButton(
          tooltip: t.homescreenRedo,
          onPressed: repository.canRedo ? repository.redo : null,
          icon: const Icon(Icons.redo_rounded),
        ),
        const SizedBox(width: 4),
        PopupMenuButton<HomeTemplate>(
          tooltip: t.homescreenTemplates,
          icon: const Icon(Icons.auto_awesome_mosaic_rounded),
          onSelected: (template) => _useTemplate(repository, template),
          itemBuilder: (_) => [
            for (final template in HomeTemplate.values)
              PopupMenuItem(
                value: template,
                child: Text(templateName(t, template)),
              ),
          ],
        ),
        Expanded(
          child: Text(
            t.homescreenShowOnDesktop,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.luma.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          label: t.homescreenShowOnDesktop,
          child: Switch(
            value: repository.enabled,
            onChanged: (on) => repository.enabled = on,
          ),
        ),
      ],
    ),
  );

  Widget _templates(L t, HomescreenRepository repository) => LumaCard(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t.homescreenStartFrom,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: context.luma.textPrimary,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final template in HomeTemplate.values)
              SmallButton(
                icon: Icons.auto_awesome_mosaic_rounded,
                label: templateName(t, template),
                onTap: () => _useTemplate(repository, template),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _panel(L t, HomescreenRepository repository, HomescreenFeed feed) {
    final item = repository.layout.item(_selected);
    return SingleChildScrollView(
      key: ValueKey(item?.id ?? _tab),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: item != null
          ? ItemPanel(
              repository: repository,
              item: item,
              onClose: () => setState(() => _selected = null),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LumaSegmentedTabs(
                  tabs: [
                    t.homescreenShortcuts,
                    t.homescreenWidgets,
                    t.homescreenTaskbar,
                    t.homescreenDesktop,
                  ],
                  selectedIndex: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                ),
                const SizedBox(height: 8),
                ...switch (_tab) {
                  0 => _shortcuts(t, repository),
                  1 => _widgets(t, repository),
                  2 => [
                    TaskbarPanel(
                      repository: repository,
                      live: feed.value,
                      addMenu: (onAdded) => _addButtons(t, repository, onAdded),
                    ),
                  ],
                  _ => _desktop(t, repository),
                },
              ],
            ),
    );
  }

  Widget _addButtons(
    L t,
    HomescreenRepository repository,
    ValueChanged<List<HomeShortcut>> onAdded,
  ) {
    Widget button(
      IconData icon,
      String name,
      Future<List<HomeShortcut>> Function() pick,
    ) => SmallButton(
      icon: icon,
      label: name,
      onTap: () async {
        final added = await pick();
        if (mounted && added.isNotEmpty) onAdded(added);
      },
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        button(
          Icons.apps_rounded,
          t.homescreenAddApp,
          () async => [?await pickApp(context, repository)],
        ),
        button(
          Icons.insert_drive_file_rounded,
          t.homescreenAddFile,
          () => pickFiles(repository),
        ),
        button(
          Icons.folder_rounded,
          t.homescreenAddFolder,
          () => pickFolder(repository),
        ),
        button(
          Icons.language_rounded,
          t.homescreenAddWebsite,
          () async => [?await pickWebsite(context, repository)],
        ),
      ],
    );
  }

  List<Widget> _shortcuts(L t, HomescreenRepository repository) => [
    FieldTitle(t.homescreenAddShortcut),
    _addButtons(t, repository, (added) => _addShortcuts(repository, added)),
    const SizedBox(height: 16),
    Text(
      t.homescreenDropHint,
      style: TextStyle(fontSize: 12.5, color: context.luma.textMuted),
    ),
  ];

  List<Widget> _widgets(L t, HomescreenRepository repository) => [
    FieldTitle(t.homescreenAddWidget),
    for (final type in HomeWidgetType.values)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _WidgetCard(
          type: type,
          onTap: () => _addWidget(repository, type),
        ),
      ),
  ];

  List<Widget> _desktop(L t, HomescreenRepository repository) => [
    SwitchField(
      label: t.homescreenHideIcons,
      hint: t.homescreenHideIconsHint,
      value: repository.hideDesktopIcons,
      onChanged: (on) => repository.hideDesktopIcons = on,
    ),
    if (!repository.layout.taskbar.enabled ||
        !repository.layout.taskbar.replacesWindows)
      SwitchField(
        label: t.homescreenHideTaskbar,
        hint: t.homescreenHideTaskbarHint,
        value: repository.hideTaskbar,
        onChanged: (on) => repository.hideTaskbar = on,
      ),
    const SizedBox(height: 12),
    Text(
      t.homescreenKeepRunning,
      style: TextStyle(fontSize: 12.5, color: context.luma.textMuted),
    ),
  ];
}

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({required this.type, required this.onTap});

  final HomeWidgetType type;
  final VoidCallback onTap;

  static const _live = HomeLive(cpu: 0.32, memory: 0.58, battery: 0.8);

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: luma.surfaceHover,
          border: Border.all(color: luma.border),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 130,
              height: 60,
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: FittedBox(
                    child: SizedBox(
                      width: type.width,
                      height: type.height,
                      child: HomeItemView(
                        live: _live,
                        item: HomeItem(
                          id: type.name,
                          rect: Rect.fromLTWH(0, 0, type.width, type.height),
                          widget: HomeWidgetData(type: type),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widgetName(L.of(context), type),
                style: TextStyle(fontSize: 13, color: luma.textPrimary),
              ),
            ),
            Icon(Icons.add_rounded, size: 18, color: luma.textMuted),
          ],
        ),
      ),
    );
  }
}
