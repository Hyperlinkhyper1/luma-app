import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';

/// Lets files dragged in from Explorer (or a file manager) be dropped onto
/// the chat. While a drag hovers, the chat is covered by a "drop to attach"
/// panel; dropping hands the files to [onFiles], which decides what can be
/// attached. Folders are skipped.
class AssistantDropZone extends StatefulWidget {
  const AssistantDropZone({
    super.key,
    required this.enabled,
    required this.onFiles,
    required this.child,
    this.title,
    this.hint,
  });

  /// Off where nothing can be attached: another view, or a plan without file
  /// uploads.
  final bool enabled;
  final ValueChanged<List<File>> onFiles;
  final Widget child;

  /// What the panel says, where it is not the Assistant's chat.
  final String? title;
  final String? hint;

  @override
  State<AssistantDropZone> createState() => _AssistantDropZoneState();
}

class _AssistantDropZoneState extends State<AssistantDropZone> {
  bool _dragging = false;

  @override
  void didUpdateWidget(AssistantDropZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _dragging = false;
  }

  void _setDragging(bool value) {
    if (mounted && _dragging != value) setState(() => _dragging = value);
  }

  void _drop(DropDoneDetails details) {
    _setDragging(false);
    final files = [
      for (final item in details.files)
        if (item.path.isNotEmpty && item is! DropItemDirectory) File(item.path),
    ];
    if (files.isNotEmpty) widget.onFiles(files);
  }

  @override
  Widget build(BuildContext context) {
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (_) => _setDragging(true),
      onDragExited: (_) => _setDragging(false),
      onDragDone: _drop,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (_dragging && widget.enabled)
            Positioned.fill(
              child: _DropOverlay(title: widget.title, hint: widget.hint),
            ),
        ],
      ),
    );
  }
}

class _DropOverlay extends StatelessWidget {
  const _DropOverlay({this.title, this.hint});

  final String? title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: luma.background.withValues(alpha: 0.88),
            shape: decor.cardShape(
              side: BorderSide(color: luma.accent, width: 2),
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.file_upload_outlined, size: 40, color: luma.accent),
                const SizedBox(height: 12),
                Text(
                  title ?? t.assistantDropFilesTitle,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: luma.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  hint ?? t.assistantDropFilesHint,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: luma.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
