import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/widgets.dart';
import '../../../theme/luma_theme.dart';
import '../assistant_file_policy.dart';
import '../data/chat_repository.dart';
import 'assistant_file_panel.dart';
import 'compose_mode_menu.dart';
import 'package:luma/l10n/app_localizations.dart';

/// Opens a generated file in luma's own preview rather than handing it to
/// whatever app the system has registered, which may be none.
Future<void> openAssistantArtifact(BuildContext context, String path) =>
    openAssistantFile(context, path);

/// Starts a new chat set up to produce a file of [type], with [prompt]
/// waiting in the composer when a template supplied one.
typedef AssistantArtifactCreate = void Function(String type, String? prompt);

enum _ArtifactKind { all, documents, slides, spreadsheets, images, other }

_ArtifactKind _kindOf(ChatArtifactRecord file) {
  if (file.mimeType.startsWith('image/')) return _ArtifactKind.images;
  final dot = file.name.lastIndexOf('.');
  final ext = dot < 0 ? '' : file.name.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'docx' || 'doc' || 'pdf' || 'md' || 'txt' || 'rtf' =>
      _ArtifactKind.documents,
    'pptx' || 'ppt' || 'ppsx' => _ArtifactKind.slides,
    'xlsx' || 'xls' || 'csv' => _ArtifactKind.spreadsheets,
    _ => _ArtifactKind.other,
  };
}

String _extensionOf(ChatArtifactRecord file) {
  final dot = file.name.lastIndexOf('.');
  return dot < 0 ? '' : file.name.substring(dot + 1).toLowerCase();
}

/// Lives for the app session, so closing the template strip once keeps it
/// closed while moving around the Assistant.
bool _templatesDismissed = false;

class AssistantArtifactsView extends StatefulWidget {
  const AssistantArtifactsView({
    super.key,
    required this.repository,
    required this.onOpenChat,
    this.onCreate,
  });
  final ChatRepository repository;
  final ValueChanged<int> onOpenChat;

  /// Null when the plan cannot generate files, which hides Create and the
  /// templates.
  final AssistantArtifactCreate? onCreate;
  @override
  State<AssistantArtifactsView> createState() => _AssistantArtifactsViewState();
}

class _AssistantArtifactsViewState extends State<AssistantArtifactsView> {
  late final Future<void> _indexed = widget.repository.indexExistingArtifacts();
  String _query = '';
  _ArtifactKind _kind = _ArtifactKind.all;
  bool _searching = false;
  bool _grid = false;

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _indexed,
    builder: (context, indexed) => StreamBuilder<List<ChatArtifactRecord>>(
      stream: widget.repository.watchArtifacts(),
      builder: (context, snapshot) {
        final luma = context.luma;
        final t = L.of(context);
        final phone = context.isPhoneWidth;
        final artifacts = snapshot.data ?? const <ChatArtifactRecord>[];
        final files = artifacts
            .where(
              (file) =>
                  file.name.toLowerCase().contains(_query) &&
                  (_kind == _ArtifactKind.all || _kindOf(file) == _kind),
            )
            .toList();
        final onCreate = widget.onCreate;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: phone
                  ? const EdgeInsets.fromLTRB(16, 24, 16, 32)
                  : const EdgeInsets.fromLTRB(32, 40, 32, 40),
              children: [
                _header(context, phone),
                if (_searching && phone)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _searchField(context, autofocus: true),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: LumaSegmentedTabs(
                        scrollable: true,
                        tabs: [
                          t.commonAll,
                          t.assistantArtifactsTabDocuments,
                          t.assistantArtifactsTabSlides,
                          t.assistantArtifactsTabSpreadsheets,
                          t.assistantArtifactsTabImages,
                          t.assistantArtifactsTabOther,
                        ],
                        selectedIndex: _kind.index,
                        onSelect: (index) => setState(
                          () => _kind = _ArtifactKind.values[index],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ViewToggle(
                      grid: _grid,
                      onChanged: (grid) => setState(() => _grid = grid),
                    ),
                  ],
                ),
                if (onCreate != null && !_templatesDismissed) ...[
                  const SizedBox(height: 28),
                  _TemplateStrip(
                    onCreate: onCreate,
                    onDismiss: () =>
                        setState(() => _templatesDismissed = true),
                  ),
                ],
                const SizedBox(height: 28),
                if (snapshot.hasError || indexed.hasError)
                  Text(
                    t.assistantArtifactsLoadFailed,
                    style: TextStyle(color: luma.danger),
                  )
                else if (!snapshot.hasData)
                  const LinearProgressIndicator()
                else if (files.isEmpty)
                  LumaEmptyState(
                    icon: artifacts.isEmpty
                        ? Icons.folder_open_rounded
                        : Icons.search_off_rounded,
                    title: artifacts.isEmpty
                        ? t.assistantArtifactsEmpty
                        : t.commonNoResults,
                  )
                else if (_grid)
                  _gridOf(context, files)
                else
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        Divider(height: 1, color: luma.border),
                        for (final file in files) ...[
                          _row(context, file, showOwner: !phone),
                          Divider(height: 1, color: luma.border),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _header(BuildContext context, bool phone) {
    final luma = context.luma;
    final t = L.of(context);
    final textTheme = Theme.of(context).textTheme;
    final onCreate = widget.onCreate;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              t.assistantArtifactsTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (phone)
          IconButton(
            tooltip: t.commonSearch,
            isSelected: _searching,
            icon: Icon(Icons.search_rounded, color: luma.textSecondary),
            selectedIcon: Icon(Icons.search_rounded, color: luma.accent),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query = '';
            }),
          )
        else
          SizedBox(width: 260, child: _searchField(context)),
        if (onCreate != null) ...[
          const SizedBox(width: 12),
          _CreateButton(onCreate: onCreate),
        ],
      ],
    );
  }

  Widget _searchField(BuildContext context, {bool autofocus = false}) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final border = OutlineInputBorder(
      borderRadius: decor.pillBorderRadius,
      borderSide: BorderSide(color: luma.border, width: decor.borderWidth),
    );
    return SizedBox(
      height: 40,
      child: TextField(
        autofocus: autofocus,
        onChanged: (value) =>
            setState(() => _query = value.toLowerCase().trim()),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: t.assistantArtifactsSearchHint,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18,
            color: luma.textSecondary,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: BorderSide(color: luma.accent, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    ChatArtifactRecord file, {
    required bool showOwner,
  }) {
    final luma = context.luma;
    final textTheme = Theme.of(context).textTheme;
    final t = L.of(context);
    return InkWell(
      hoverColor: luma.surfaceHover,
      onTap: () => openAssistantArtifact(context, file.path),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 12),
        child: Row(
          children: [
            _FileTile(file: file, size: 40),
            const SizedBox(width: 16),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _ago(context, file.createdAt.toLocal()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: luma.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (showOwner)
              Expanded(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: luma.accent,
                      child: Icon(
                        Icons.person_rounded,
                        size: 13,
                        color: luma.onAccent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        t.assistantArtifactsYou,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: luma.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            _menu(context, file),
          ],
        ),
      ),
    );
  }

  Widget _gridOf(BuildContext context, List<ChatArtifactRecord> files) =>
      LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 16.0;
          final columns = (constraints.maxWidth / 220).floor().clamp(2, 6);
          final width =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final file in files)
                SizedBox(width: width, child: _card(context, file)),
            ],
          );
        },
      );

  Widget _card(BuildContext context, ChatArtifactRecord file) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: luma.surface,
      shape: decor.cardShape(
        side: BorderSide(color: luma.border, width: decor.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        hoverColor: luma.surfaceHover,
        onTap: () => openAssistantArtifact(context, file.path),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(
                color: luma.background,
                child: _FilePreview(file: file),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 0, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          _ago(context, file.createdAt.toLocal()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: luma.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _menu(context, file),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, ChatArtifactRecord file) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    return PopupMenuButton<String>(
      tooltip: t.commonMore,
      color: luma.surface,
      surfaceTintColor: Colors.transparent,
      shape: decor.pillShape(side: BorderSide(color: luma.border)),
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 18,
        color: luma.textSecondary,
      ),
      onSelected: (value) {
        if (value == 'open') {
          openAssistantArtifact(context, file.path);
        } else if (value == 'save') {
          _save(context, file);
        } else if (value == 'chat' && file.conversationId != null) {
          widget.onOpenChat(file.conversationId!);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'open', child: Text(t.commonOpen)),
        PopupMenuItem(value: 'save', child: Text(t.assistantArtifactSaveCopy)),
        if (file.conversationId != null)
          PopupMenuItem(value: 'chat', child: Text(t.assistantArtifactViewChat)),
      ],
    );
  }

  String _ago(BuildContext context, DateTime when) {
    final t = L.of(context);
    final diff = DateTime.now().difference(when);
    if (diff.inMinutes < 1) return t.commonJustNow;
    if (diff.inHours < 1) return t.commonMinutesAgo(diff.inMinutes);
    if (diff.inDays < 1) return t.commonHoursAgo(diff.inHours);
    if (diff.inDays < 7) return t.commonDaysAgo(diff.inDays);
    if (diff.inDays < 35) return t.assistantArtifactsWeeksAgo(diff.inDays ~/ 7);
    return DateFormat.yMMMd(
      Localizations.localeOf(context).toString(),
    ).format(when);
  }

  Future<void> _save(BuildContext context, ChatArtifactRecord file) async {
    try {
      final bytes = await File(file.path).readAsBytes();
      final target = await FilePicker.saveFile(
        dialogTitle: 'Save artifact',
        fileName: file.name,
        bytes: Platform.isAndroid || Platform.isIOS ? bytes : null,
      );
      if (target != null && !Platform.isAndroid && !Platform.isIOS) {
        await File(target).writeAsBytes(bytes, flush: true);
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save the file: $error')),
        );
      }
    }
  }
}

/// One row of the newest generated files for the new-chat screen, with a
/// "View all" link to the Artifacts page. Shows [fallback] instead while
/// there are no files yet, so a new user still has something to start from.
class AssistantRecentArtifacts extends StatelessWidget {
  const AssistantRecentArtifacts({
    super.key,
    required this.repository,
    required this.onViewAll,
    this.fallback = const SizedBox.shrink(),
  });

  final ChatRepository repository;
  final VoidCallback onViewAll;
  final Widget fallback;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<ChatArtifactRecord>>(
        stream: repository.watchArtifacts(),
        builder: (context, snapshot) {
          final files = snapshot.data ?? const <ChatArtifactRecord>[];
          // Keep the page still while the first query runs, rather than
          // flashing the fallback and then swapping it out.
          if (!snapshot.hasData) return const SizedBox.shrink();
          if (files.isEmpty) return fallback;
          final luma = context.luma;
          final t = L.of(context);
          return LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final columns = constraints.maxWidth < 420 ? 2 : 3;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.assistantHomeRecentArtifacts,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: onViewAll,
                        style: TextButton.styleFrom(
                          foregroundColor: luma.textSecondary,
                          textStyle: const TextStyle(fontSize: 13.5),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(t.assistantHomeViewAll),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final file in files.take(columns))
                        SizedBox(
                          width: width,
                          child: _RecentArtifactCard(file: file),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      );
}

class _RecentArtifactCard extends StatelessWidget {
  const _RecentArtifactCard({required this.file});
  final ChatArtifactRecord file;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final date = DateFormat.MMMd(
      Localizations.localeOf(context).toString(),
    ).format(file.createdAt.toLocal());
    return Tooltip(
      message: file.name,
      waitDuration: const Duration(milliseconds: 600),
      child: Material(
        color: luma.surface,
        shape: decor.cardShape(
          side: BorderSide(color: luma.border, width: decor.borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: luma.surfaceHover,
          onTap: () => openAssistantArtifact(context, file.path),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: ColoredBox(
                  color: luma.background,
                  child: _FilePreview(file: file),
                ),
              ),
              Divider(height: 1, color: luma.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      date,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The colour each family of file is marked with, from the theme's own
/// palette so every style keeps its look.
Color _kindColor(LumaPalette luma, _ArtifactKind kind, String ext) =>
    switch (kind) {
      _ArtifactKind.slides => luma.warning,
      _ArtifactKind.spreadsheets => luma.success,
      _ArtifactKind.documents when ext == 'pdf' => luma.danger,
      _ => luma.accent,
    };

IconData _kindIcon(ChatArtifactRecord file) {
  final kind = _kindOf(file);
  if (kind == _ArtifactKind.images) return Icons.image_outlined;
  return artifactTypeIcon(_extensionOf(file));
}

class _FileTile extends StatelessWidget {
  const _FileTile({required this.file, required this.size});
  final ChatArtifactRecord file;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final kind = _kindOf(file);
    final shape = decor.shape(
      BorderRadius.circular(size * decor.badgeRadiusFactor),
      side: BorderSide(color: luma.border, width: decor.borderWidth),
    );
    final icon = Icon(
      _kindIcon(file),
      size: size * 0.5,
      color: _kindColor(luma, kind, _extensionOf(file)),
    );
    final canPreview =
        kind == _ArtifactKind.images && file.mimeType != 'image/svg+xml';
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(color: luma.surface, shape: shape),
      alignment: Alignment.center,
      child: canPreview
          ? Image.file(
              File(file.path),
              width: size,
              height: size,
              cacheWidth: (size * 2).round(),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => icon,
            )
          : icon,
    );
  }
}

class _FilePreview extends StatelessWidget {
  const _FilePreview({required this.file});
  final ChatArtifactRecord file;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final kind = _kindOf(file);
    final color = _kindColor(luma, kind, _extensionOf(file));
    final icon = Center(child: Icon(_kindIcon(file), size: 40, color: color));
    if (kind == _ArtifactKind.images && file.mimeType != 'image/svg+xml') {
      return Image.file(
        File(file.path),
        fit: BoxFit.cover,
        cacheWidth: 480,
        errorBuilder: (_, _, _) => icon,
      );
    }
    return icon;
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.grid, required this.onChanged});
  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _toggle(
          context,
          Icons.grid_view_rounded,
          t.assistantArtifactsGridView,
          grid,
          () => onChanged(true),
        ),
        const SizedBox(width: 4),
        _toggle(
          context,
          Icons.view_list_rounded,
          t.assistantArtifactsListView,
          !grid,
          () => onChanged(false),
        ),
      ],
    );
  }

  Widget _toggle(
    BuildContext context,
    IconData icon,
    String tooltip,
    bool selected,
    VoidCallback onTap,
  ) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    return IconButton(
      tooltip: tooltip,
      isSelected: selected,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: selected ? luma.surfaceHover : Colors.transparent,
        shape: decor.pillShape(),
      ),
      icon: Icon(
        icon,
        size: 18,
        color: selected ? luma.textPrimary : luma.textSecondary,
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.onCreate});
  final AssistantArtifactCreate onCreate;

  static const _featured = ['docx', 'pptx', 'xlsx'];

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final rest = assistantArtifactTypes.keys
        .where((type) => !_featured.contains(type))
        .toList();
    MenuItemButton item(String type) => MenuItemButton(
      leadingIcon: Icon(artifactTypeIcon(type), size: 18),
      onPressed: () => onCreate(type, null),
      child: Text(assistantArtifactTypes[type] ?? '.$type'),
    );
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(luma.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          decor.cardShape(side: BorderSide(color: luma.border)),
        ),
      ),
      menuChildren: [
        for (final type in _featured) item(type),
        const Divider(height: 8),
        for (final type in rest) item(type),
      ],
      builder: (context, controller, _) => FilledButton(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        style: FilledButton.styleFrom(
          backgroundColor: luma.textPrimary,
          foregroundColor: luma.background,
          shape: decor.pillShape(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: decor.labelStyle(
            Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600) ??
                const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(decor.labelText(t.commonCreate)),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}

class _Template {
  const _Template(this.type, this.title, this.subtitle, this.prompt);
  final String type;
  final String title;
  final String subtitle;
  final String prompt;
}

class _TemplateStrip extends StatelessWidget {
  const _TemplateStrip({required this.onCreate, required this.onDismiss});
  final AssistantArtifactCreate onCreate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final textTheme = Theme.of(context).textTheme;
    final templates = [
      _Template(
        'docx',
        t.assistantArtifactsTemplateTodo,
        t.assistantArtifactsTemplateForDocument,
        t.assistantArtifactsTemplateTodoPrompt,
      ),
      _Template(
        'pptx',
        t.assistantArtifactsTemplatePitch,
        t.assistantArtifactsTemplateForSlides,
        t.assistantArtifactsTemplatePitchPrompt,
      ),
      _Template(
        'xlsx',
        t.assistantArtifactsTemplateBudget,
        t.assistantArtifactsTemplateForSpreadsheet,
        t.assistantArtifactsTemplateBudgetPrompt,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                t.assistantArtifactsTemplatesTitle,
                style: textTheme.labelLarge?.copyWith(
                  color: luma.textSecondary,
                ),
              ),
            ),
            IconButton(
              tooltip: t.assistantArtifactsHideTemplates,
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: onDismiss,
              icon: Icon(Icons.close_rounded, color: luma.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < templates.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                _TemplateCard(
                  template: templates[i],
                  onTap: () =>
                      onCreate(templates[i].type, templates[i].prompt),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template, required this.onTap});
  final _Template template;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 230,
      child: InkWell(
        onTap: onTap,
        customBorder: decor.cardShape(),
        hoverColor: Colors.transparent,
        child: Column(
          children: [
            Container(
              height: 160,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(
                color: luma.surface,
                shape: decor.cardShape(
                  side: BorderSide(color: luma.border, width: decor.borderWidth),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(36, 22, 36, 0),
              child: _TemplateMock(template: template),
            ),
            const SizedBox(height: 10),
            Text(
              template.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              template.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: luma.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small sketch of what the template makes, drawn rather than shipped as
/// a picture so it follows the theme.
class _TemplateMock extends StatelessWidget {
  const _TemplateMock({required this.template});
  final _Template template;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final line = luma.textMuted.withValues(alpha: 0.45);
    Widget bar(double width, {Color? color, double height = 5}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color ?? line,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final Widget body = switch (template.type) {
      'pptx' => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(70, color: luma.warning, height: 8),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(60),
                    const SizedBox(height: 6),
                    bar(48),
                    const SizedBox(height: 6),
                    bar(54),
                  ],
                ),
              ),
              Container(
                width: 46,
                height: 40,
                decoration: BoxDecoration(
                  color: luma.warning.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ],
      ),
      'xlsx' => Column(
        children: [
          for (var r = 0; r < 6; r++)
            Container(
              height: 14,
              decoration: BoxDecoration(
                color: r == 0 ? luma.success.withValues(alpha: 0.25) : null,
                border: Border(bottom: BorderSide(color: line, width: 0.8)),
              ),
              child: Row(
                children: [
                  for (var c = 0; c < 4; c++)
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          border: c == 0
                              ? null
                              : Border(
                                  left: BorderSide(color: line, width: 0.8),
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            template.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          for (final width in const [70.0, 56.0, 64.0]) ...[
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: line, width: 1.2),
                  ),
                ),
                const SizedBox(width: 6),
                bar(width),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        border: Border.all(color: luma.border),
      ),
      child: ClipRect(child: body),
    );
  }
}
