import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/auto_categories.dart';
import '../logic/content_categories.dart';
import '../logic/content_folder.dart';
import '../logic/mod_icon_extractor.dart';
import '../logic/mod_installer.dart';
import '../logic/optimization_recommendations.dart';
import '../minecraft_launcher_repository.dart';
import 'browse_content_tab.dart';
import 'content_category_dialog.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';
import 'mod_updates_dialog.dart';
import 'modrinth_ui.dart';
import 'optimization_recommendations_card.dart';

/// An instance's mods, resource packs and shaders: searchable, filtered by
/// kind, grouped in the user's own categories, switched on and off one by one
/// or all at once. Files can be dropped onto it, and ones already put in the
/// folders by hand are picked up.
class ContentSection extends StatefulWidget {
  const ContentSection({
    super.key,
    required this.instance,
    required this.repository,
    this.fixedKind,
    this.canAdd = true,
    this.recommender,
    this.categorySource = const AutoCategorySource(),
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final String? fixedKind;

  /// Off for content that luma lists but doesn't put there itself.
  final bool canAdd;
  final OptimizationModRecommender? recommender;
  final AutoCategorySource categorySource;

  @override
  State<ContentSection> createState() => _ContentSectionState();
}

class _ContentSectionState extends State<ContentSection> {
  late final Stream<List<McInstalledMod>> _content = widget.repository
      .watchInstalledContent(widget.instance.id);
  final _search = TextEditingController();
  final _recommendationsKey = GlobalKey();

  /// The folded categories of every list, so they are still folded after a
  /// look at another tab.
  static final _folded = <(String, String?, String?)>{};
  String? _kind;
  bool _dragging = false;
  bool _busy = false;
  bool _sorting = false;

  @override
  void initState() {
    super.initState();
    _pickUpNewFiles();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickUpNewFiles() async {
    try {
      await ContentFolder.pickUpNewFiles(
        repository: widget.repository,
        instance: widget.instance,
      );
    } catch (_) {
      // Files luma can't read yet are tried again next time the tab opens.
    }
  }

  Future<void> _addFiles(List<File> files) async {
    if (files.isEmpty || _busy) return;
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final result = await ContentFolder.addFiles(
        repository: widget.repository,
        instance: widget.instance,
        files: files,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              if (result.added > 0) t.mcContentFilesAdded(result.added),
              if (result.rejected.isNotEmpty)
                t.mcContentFilesRejected(result.rejected.join(', ')),
            ].join(' '),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jar', 'zip'],
      allowMultiple: true,
    );
    if (result == null || !mounted) return;
    await _addFiles([for (final path in result.paths.nonNulls) File(path)]);
  }

  Future<void> _setAll(List<McInstalledMod> items, bool enabled) async {
    setState(() => _busy = true);
    try {
      for (final item in items) {
        if (item.enabled == enabled) continue;
        await ModInstaller.setEnabled(
          repository: widget.repository,
          instanceId: widget.instance.id,
          content: item,
          enabled: enabled,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _browse() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(
        arguments: LauncherRouteInfo(
          title: L.of(context).mcLauncherAddContent,
        ),
      ),
      builder: (_) => BrowseContentPage(
        instance: widget.instance,
        repository: widget.repository,
        initialKind: widget.fixedKind ?? 'mod',
      ),
    ),
  );

  void _fold(String? category) => setState(() {
    final key = (widget.instance.id, widget.fixedKind, category);
    if (!_folded.remove(key)) _folded.add(key);
  });

  Future<void> _removeCategory(
    String category,
    List<McInstalledMod> content,
  ) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = widget.repository;
    final ids = [
      for (final item in content)
        if (item.category == category) item.id,
    ];
    await repository.setContentCategory(ids, null);
    messenger.showSnackBar(
      SnackBar(
        content: Text(t.mcCategoryRemoved(category)),
        action: SnackBarAction(
          label: t.commonUndo,
          onPressed: () => repository.setContentCategory(ids, category),
        ),
      ),
    );
  }

  Future<void> _autoCategorize() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = widget.repository;
    void say(String text, [SnackBarAction? action]) => messenger.showSnackBar(
      SnackBar(content: Text(text), action: action),
    );
    setState(() => _sorting = true);
    try {
      final found = await suggestCategories(
        await repository.installedContent(widget.instance.id),
        source: widget.categorySource,
      );
      // Looking them up takes a moment, in which the user may have moved some.
      final now = await repository.installedContent(widget.instance.id);
      final open = [
        for (final item in now)
          if (item.kind == 'mod' && item.category == null) item,
      ];
      var existing = contentCategories(now);
      final moved = <int>[];
      for (final category in AutoCategory.values) {
        final ids = [
          for (final item in open)
            if (found[item.id] == category) item.id,
        ];
        if (ids.isEmpty) continue;
        final name = categoryNameFor(
          _autoCategoryName(t, category),
          existing,
        )!;
        existing = [...existing, name];
        await repository.setContentCategory(ids, name);
        moved.addAll(ids);
      }
      final left = open.length - moved.length;
      if (moved.isEmpty) {
        say(t.mcCategoryAutoNone);
      } else {
        say(
          [
            t.mcCategoryAutoDone(moved.length),
            if (left > 0) t.mcCategoryAutoLeft(left),
          ].join(' '),
          SnackBarAction(
            label: t.commonUndo,
            onPressed: () => repository.setContentCategory(moved, null),
          ),
        );
      }
    } catch (e) {
      say('$e');
    } finally {
      if (mounted) setState(() => _sorting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    // Pages below a pushed one, and other tabs of the app, stay mounted and
    // would otherwise take the drop as well.
    final onScreen =
        Visibility.of(context) && (ModalRoute.of(context)?.isCurrent ?? true);
    return DropTarget(
      enable: widget.canAdd && onScreen && !_busy,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        _addFiles([
          for (final item in details.files)
            if (item.path.isNotEmpty && item is! DropItemDirectory)
              File(item.path),
        ]);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        foregroundDecoration: BoxDecoration(
          color: _dragging
              ? launcherBrand(luma).fill.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _dragging ? launcherBrand(luma).fill : Colors.transparent,
            width: 2,
          ),
        ),
        child: StreamData<List<McInstalledMod>>(
          stream: _content,
          builder: (context, content) => _body(context, luma, t, content),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    LumaPalette luma,
    L t,
    List<McInstalledMod> allContent,
  ) {
    final fixed = widget.fixedKind;
    final content = fixed == null
        ? allContent
        : [
            for (final item in allContent)
              if (item.kind == fixed) item,
          ];
    final kinds = {for (final item in content) item.kind}.toList()..sort();
    final kind = fixed ?? (kinds.contains(_kind) ? _kind : null);
    final needle = _search.text.trim().toLowerCase();
    final visible = [
      for (final item in content)
        if ((kind == null || item.kind == kind) &&
            (needle.isEmpty ||
                contentTitle(item).toLowerCase().contains(needle) ||
                item.fileName.toLowerCase().contains(needle) ||
                (item.category?.toLowerCase().contains(needle) ?? false)))
          item,
    ]..sort(
      (a, b) => contentTitle(
        a,
      ).toLowerCase().compareTo(contentTitle(b).toLowerCase()),
    );
    final categories = contentCategories(content);
    final buttons = McButtonWrap(
      children: [
        LumaGhostButton(
          label: t.mcLauncherCheckUpdates,
          icon: Icons.system_update_alt_rounded,
          onTap: () => showModUpdatesDialog(
            context,
            instance: widget.instance,
            repository: widget.repository,
          ),
        ),
        if (widget.canAdd) ...[
          LumaGhostButton(
            label: t.mcContentFromFile,
            icon: Icons.upload_file_rounded,
            onTap: _busy ? null : _pickFiles,
          ),
          McBrandButton(
            label: t.mcLauncherAddContent,
            icon: Icons.add_rounded,
            onTap: _browse,
          ),
        ],
      ],
    );
    final showOptimization =
        fixed == 'mod' &&
        widget.canAdd &&
        widget.instance.loader.toLowerCase() != 'vanilla';
    if (content.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerRight, child: buttons),
          if (showOptimization)
            OptimizationRecommendationsCard(
              key: _recommendationsKey,
              instance: widget.instance,
              repository: widget.repository,
              installed: allContent,
              recommender: widget.recommender,
              margin: const EdgeInsets.only(top: 14),
            ),
          const SizedBox(height: 40),
          LumaEmptyState(
            icon: Icons.extension_off_rounded,
            title: t.mcLauncherNothingInstalled,
            subtitle: t.mcContentEmptyHint,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final field = TextField(
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                hintText: t.mcContentSearch(content.length),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
              ),
              onChanged: (_) => setState(() {}),
            );
            if (constraints.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [field, const SizedBox(height: 10), buttons],
              );
            }
            return Row(
              children: [
                Expanded(child: field),
                const SizedBox(width: 10),
                buttons,
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (kinds.length > 1) ...[
                    McChip(
                      label: t.commonAll,
                      selected: kind == null,
                      onTap: () => setState(() => _kind = null),
                    ),
                    for (final k in kinds)
                      McChip(
                        label:
                            '${contentKindLabel(t, k)} '
                            '${content.where((c) => c.kind == k).length}',
                        selected: kind == k,
                        onTap: () => setState(() => _kind = k),
                      ),
                  ],
                  IntrinsicWidth(
                    child: LumaGhostButton(
                      label: t.mcCategoryNew,
                      icon: Icons.create_new_folder_outlined,
                      onTap: () => editContentCategory(
                        context,
                        repository: widget.repository,
                        items: content,
                      ),
                    ),
                  ),
                  if (content.any(
                    (item) => item.kind == 'mod' && item.category == null,
                  ))
                    IntrinsicWidth(
                      child: LumaGhostButton(
                        label: t.mcCategoryAuto,
                        icon: Icons.auto_awesome_outlined,
                        onTap: _sorting ? null : _autoCategorize,
                      ),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: t.commonMore,
              enabled: !_busy && visible.isNotEmpty,
              color: luma.surface,
              position: PopupMenuPosition.under,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.more_horiz_rounded, color: luma.textSecondary),
              onSelected: (value) => switch (value) {
                'on' => _setAll(visible, true),
                'off' => _setAll(visible, false),
                _ => _pickUpNewFiles(),
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'on',
                  child: LauncherMenuRow(
                    icon: Icons.toggle_on_outlined,
                    label: t.mcContentEnableShown(visible.length),
                  ),
                ),
                PopupMenuItem(
                  value: 'off',
                  child: LauncherMenuRow(
                    icon: Icons.toggle_off_outlined,
                    label: t.mcContentDisableShown(visible.length),
                  ),
                ),
                PopupMenuItem(
                  value: 'scan',
                  child: LauncherMenuRow(
                    icon: Icons.refresh_rounded,
                    label: t.mcContentRescan,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (showOptimization && needle.isEmpty)
          OptimizationRecommendationsCard(
            key: _recommendationsKey,
            instance: widget.instance,
            repository: widget.repository,
            installed: allContent,
            recommender: widget.recommender,
            margin: const EdgeInsets.only(bottom: 10),
          ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: LumaEmptyState(
              icon: Icons.search_off_rounded,
              title: t.mcContentNoMatch,
            ),
          )
        else
          for (final (:category, :items) in groupByCategory(visible))
            Padding(
              key: ValueKey('category:${category ?? ''}'),
              padding: const EdgeInsets.only(bottom: 10),
              child: _group(
                luma,
                category: category,
                items: items,
                content: content,
                categories: categories,
                searching: needle.isNotEmpty,
              ),
            ),
      ],
    );
  }

  /// One category's items under its header. Without any category there is
  /// nothing to tell apart, and the list has no header at all.
  Widget _group(
    LumaPalette luma, {
    required String? category,
    required List<McInstalledMod> items,
    required List<McInstalledMod> content,
    required List<String> categories,
    required bool searching,
  }) {
    final headed = categories.isNotEmpty;
    // A search shows what it found, also in a folded category.
    final folded =
        headed &&
        !searching &&
        _folded.contains((widget.instance.id, widget.fixedKind, category));
    return Container(
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: luma.border.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (headed)
            _CategoryHeader(
              category: category,
              items: items,
              folded: folded,
              onFold: searching ? null : () => _fold(category),
              onEnabled: _busy ? null : (v) => _setAll(items, v),
              onEdit: category == null
                  ? null
                  : () => editContentCategory(
                      context,
                      repository: widget.repository,
                      items: content,
                      category: category,
                    ),
              onRemove: category == null
                  ? null
                  : () => _removeCategory(category, content),
            ),
          if (!folded)
            for (var i = 0; i < items.length; i++)
              _ContentRow(
                key: ValueKey(items[i].id),
                instance: widget.instance,
                repository: widget.repository,
                item: items[i],
                first: i == 0 && !headed,
                categories: categories,
                onNewCategory: () => editContentCategory(
                  context,
                  repository: widget.repository,
                  items: content,
                  initial: items[i],
                ),
              ),
        ],
      ),
    );
  }
}

String _autoCategoryName(L t, AutoCategory category) => switch (category) {
  AutoCategory.performance => t.mcCategoryPerformance,
  AutoCategory.libraries => t.mcCategoryLibraries,
  AutoCategory.world => t.mcCategoryWorld,
  AutoCategory.mobs => t.mcCategoryMobs,
  AutoCategory.magic => t.mcCategoryMagic,
  AutoCategory.food => t.mcCategoryFood,
  AutoCategory.storage => t.mcCategoryStorage,
  AutoCategory.technology => t.mcCategoryTechnology,
  AutoCategory.adventure => t.mcCategoryAdventure,
  AutoCategory.decoration => t.mcCategoryDecoration,
  AutoCategory.utility => t.mcCategoryUtility,
  AutoCategory.gameplay => t.mcCategoryGameplay,
};

/// A category's name and size, which folds it, with a switch for everything
/// in it. [onEdit] and [onRemove] are null for what has no category.
class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader({
    required this.category,
    required this.items,
    required this.folded,
    required this.onFold,
    required this.onEnabled,
    required this.onEdit,
    required this.onRemove,
  });

  final String? category;
  final List<McInstalledMod> items;
  final bool folded;
  final VoidCallback? onFold;
  final ValueChanged<bool>? onEnabled;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return Material(
      color: luma.surfaceHover.withValues(alpha: 0.6),
      child: InkWell(
        onTap: onFold,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
          child: Row(
            children: [
              Icon(
                folded
                    ? Icons.chevron_right_rounded
                    : Icons.expand_more_rounded,
                size: 22,
                color: luma.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        category ?? t.mcCategoryNone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: category == null
                              ? luma.textSecondary
                              : luma.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${items.length}',
                      style: TextStyle(color: luma.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Switch(
                activeTrackColor: brand.fill,
                activeThumbColor: brand.onFill,
                value: items.every((item) => item.enabled),
                onChanged: onEnabled,
              ),
              if (onEdit == null)
                const SizedBox(width: 48)
              else
                PopupMenuButton<VoidCallback?>(
                  tooltip: t.commonMore,
                  color: luma.surface,
                  position: PopupMenuPosition.under,
                  icon: Icon(Icons.more_horiz_rounded, color: luma.textMuted),
                  onSelected: (action) => action?.call(),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: onEdit,
                      child: LauncherMenuRow(
                        icon: Icons.edit_outlined,
                        label: t.mcCategoryEdit,
                      ),
                    ),
                    PopupMenuItem(
                      value: onRemove,
                      child: LauncherMenuRow(
                        icon: Icons.folder_off_outlined,
                        label: t.mcCategoryRemove,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContentRow extends StatelessWidget {
  const _ContentRow({
    super.key,
    required this.instance,
    required this.repository,
    required this.item,
    required this.first,
    required this.categories,
    required this.onNewCategory,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final McInstalledMod item;
  final bool first;
  final List<String> categories;
  final VoidCallback onNewCategory;

  Future<void> _change(
    BuildContext context,
    Future<void> Function() change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await change();
    } catch (e) {
      // Windows keeps a running game's mods locked.
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(
                top: BorderSide(color: luma.border.withValues(alpha: 0.6)),
              ),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: item.enabled ? 1 : 0.45,
            child: _ContentIcon(instance: instance, item: item, luma: luma),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  contentTitle(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: item.enabled ? luma.textPrimary : luma.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  item.projectName == null
                      ? contentKindLabel(t, item.kind)
                      : '${contentKindLabel(t, item.kind)}  •  ${item.fileName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: t.mcCategoryMoveTo,
            color: luma.surface,
            position: PopupMenuPosition.under,
            icon: Icon(
              Icons.drive_file_move_outline,
              size: 20,
              color: luma.textMuted,
            ),
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              for (final category in categories)
                PopupMenuItem(
                  value: () =>
                      repository.setContentCategory([item.id], category),
                  child: LauncherMenuRow(
                    icon: category == item.category
                        ? Icons.check_rounded
                        : Icons.folder_outlined,
                    label: category,
                  ),
                ),
              if (item.category != null)
                PopupMenuItem(
                  value: () => repository.setContentCategory([item.id], null),
                  child: LauncherMenuRow(
                    icon: Icons.folder_off_outlined,
                    label: t.mcCategoryNone,
                  ),
                ),
              PopupMenuItem(
                value: onNewCategory,
                child: LauncherMenuRow(
                  icon: Icons.create_new_folder_outlined,
                  label: t.mcCategoryNew,
                ),
              ),
            ],
          ),
          Switch(
            activeTrackColor: brand.fill,
            activeThumbColor: brand.onFill,
            value: item.enabled,
            onChanged: (v) => _change(
              context,
              () => ModInstaller.setEnabled(
                repository: repository,
                instanceId: instance.id,
                content: item,
                enabled: v,
              ),
            ),
          ),
          IconButton(
            tooltip: t.commonDelete,
            icon: Icon(Icons.delete_outline_rounded, color: luma.textMuted),
            onPressed: () => _change(
              context,
              () => ModInstaller.deleteInstalled(
                repository: repository,
                instanceId: instance.id,
                content: item,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the project's icon from Modrinth when it's known (anything
/// installed through the in-app browser); otherwise tries to pull the real
/// icon out of the jar itself (see [ModIconExtractor] — covers manually
/// dropped files and modpack imports, which never get a `projectIconUrl`),
/// falling back to the generic puzzle badge only if neither source has one.
class _ContentIcon extends StatefulWidget {
  const _ContentIcon({
    required this.instance,
    required this.item,
    required this.luma,
  });
  final McInstance instance;
  final McInstalledMod item;
  final LumaPalette luma;

  @override
  State<_ContentIcon> createState() => _ContentIconState();
}

class _ContentIconState extends State<_ContentIcon> {
  late final Future<File?> _fromJar = ModIconExtractor.iconFor(
    instanceId: widget.instance.id,
    kind: widget.item.kind,
    fileName: widget.item.fileName,
  );

  Widget _fallback() => LumaIconBadge(
    icon: Icons.extension_rounded,
    color: widget.luma.accent,
    size: 36,
  );

  @override
  Widget build(BuildContext context) {
    final url = widget.item.projectIconUrl;
    if (url != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _fallback(),
        ),
      );
    }
    return FutureBuilder<File?>(
      future: _fromJar,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return _fallback();
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            file,
            width: 36,
            height: 36,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => _fallback(),
          ),
        );
      },
    );
  }
}
