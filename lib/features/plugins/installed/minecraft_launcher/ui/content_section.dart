import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/content_folder.dart';
import '../logic/mod_icon_extractor.dart';
import '../logic/mod_installer.dart';
import '../minecraft_launcher_repository.dart';
import 'browse_content_tab.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';
import 'mod_updates_dialog.dart';
import 'modrinth_ui.dart';

/// An instance's mods, resource packs and shaders: searchable, filtered by
/// kind, switched on and off one by one or all at once. Files can be dropped
/// onto it, and ones already put in the folders by hand are picked up.
class ContentSection extends StatefulWidget {
  const ContentSection({
    super.key,
    required this.instance,
    required this.repository,
    this.fixedKind,
    this.canAdd = true,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final String? fixedKind;

  /// Off for content that luma lists but doesn't put there itself.
  final bool canAdd;

  @override
  State<ContentSection> createState() => _ContentSectionState();
}

class _ContentSectionState extends State<ContentSection> {
  late final Stream<List<McInstalledMod>> _content = widget.repository
      .watchInstalledContent(widget.instance.id);
  final _search = TextEditingController();
  String? _kind;
  bool _dragging = false;
  bool _busy = false;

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

  static String _title(McInstalledMod item) =>
      item.projectName ?? item.fileName;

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
                _title(item).toLowerCase().contains(needle) ||
                item.fileName.toLowerCase().contains(needle)))
          item,
    ]..sort((a, b) => _title(a).toLowerCase().compareTo(_title(b).toLowerCase()));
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
    if (content.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerRight, child: buttons),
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
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: LumaEmptyState(
              icon: Icons.search_off_rounded,
              title: t.mcContentNoMatch,
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: luma.border.withValues(alpha: 0.6)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < visible.length; i++)
                  _ContentRow(
                    key: ValueKey(visible[i].id),
                    instance: widget.instance,
                    repository: widget.repository,
                    item: visible[i],
                    first: i == 0,
                  ),
              ],
            ),
          ),
      ],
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
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final McInstalledMod item;
  final bool first;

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
                  item.projectName ?? item.fileName,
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
