import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../assistant_auto_router.dart';
import '../assistant_effort.dart';
import 'assistant_effort_menu.dart';
import '../assistant_compose_mode.dart';
import '../assistant_files.dart';
import '../chat_usage.dart';
import '../chat_turn_activity.dart';
import '../memory/assistant_memory_repository.dart';
import '../memory/assistant_memory_scope.dart';
import '../data/chat_repository.dart';
import 'chat_markdown.dart';
import 'chat_activity_timeline.dart';
import 'compose_mode_menu.dart';
import 'assistant_artifacts_view.dart';
import 'assistant_file_panel.dart' show openAssistantFile;

/// Renders a user's prompt in a right-aligned bubble, an assistant's reply
/// as unboxed prose, or an error as a quiet inline notice.
/// An inline QR image is added when the message carries
/// `metadataJson: {"qrUrl": "..."}` from a `generate_qr_code` tool call.
class ChatBubble extends StatefulWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.onOpenQrPlugin,
    this.isLast = false,
    this.onBranch,
    this.onEdit,
  });

  final ChatMessageRecord message;
  final VoidCallback onOpenQrPlugin;
  final VoidCallback? onBranch;
  final VoidCallback? onEdit;

  /// The newest assistant reply keeps its actions visible.
  final bool isLast;

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble> {
  bool _hovering = false;
  bool _actionsFocused = false;
  bool _copied = false;
  bool _promptExpanded = false;

  @override
  void didUpdateWidget(ChatBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.content != widget.message.content) {
      _promptExpanded = false;
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.message.content));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.message.role;
    final Widget body = switch (role) {
      'user' => _userBubble(context),
      'error' => _errorNotice(context),
      _ => _assistantReply(context),
    };
    final activity = role == 'user'
        ? const <ChatTurnActivity>[]
        : ChatTurnActivity.fromMetadata(widget.message.metadataJson);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Padding(
        padding: EdgeInsets.only(
          top: role == 'user' ? 18 : 10,
          bottom: role == 'user' ? 10 : 6,
        ),
        child: activity.isEmpty
            ? body
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ChatActivityTimeline(entries: activity),
                  const SizedBox(height: 8),
                  body,
                ],
              ),
      ),
    );
  }

  Widget _userBubble(BuildContext context) {
    final luma = context.luma;
    final message = widget.message;
    final attachments = chatAttachmentsOf(message.metadataJson);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final attachment in attachments)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Chip(
              avatar: Icon(
                attachment.isImage
                    ? Icons.image_outlined
                    : Icons.attach_file_rounded,
                size: 16,
              ),
              label: Text(attachment.name),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: LayoutBuilder(
            builder: (context, constraints) => ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    constraints.maxWidth *
                    (constraints.maxWidth < 500 ? 0.9 : 0.82),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: luma.surface,
                  border: Border.all(color: luma.border),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(15),
                    topRight: Radius.circular(15),
                    bottomLeft: Radius.circular(15),
                    bottomRight: Radius.circular(5),
                  ),
                ),
                child: _userPrompt(context),
              ),
            ),
          ),
        ),
        _actions(
          context,
          visible: _hovering,
          alignEnd: true,
          onEdit: attachments.isEmpty && message.content.trim().isNotEmpty
              ? widget.onEdit
              : null,
        ),
      ],
    );
  }

  Widget _userPrompt(BuildContext context) {
    const previewLines = 8;
    final luma = context.luma;
    final t = L.of(context);
    final touch = _isTouch(context);
    final content = widget.message.content;
    final style = DefaultTextStyle.of(context).style.copyWith(
      color: luma.textPrimary,
      fontSize:
          15 * (AssistantMemoryScope.maybeOf(context)?.textSize.scale ?? 1),
      height: 1.5,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: content, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: previewLines,
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;
        painter.dispose();
        if (!canExpand) return SelectableText(content, style: style);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_promptExpanded)
              SelectableText(content, style: style)
            else
              Text(
                content,
                style: style,
                maxLines: previewLines,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 5),
            Semantics(
              expanded: _promptExpanded,
              child: TextButton.icon(
                onPressed: () =>
                    setState(() => _promptExpanded = !_promptExpanded),
                style: TextButton.styleFrom(
                  foregroundColor: luma.accent,
                  minimumSize: Size(0, touch ? 40 : 26),
                  tapTargetSize: touch
                      ? MaterialTapTargetSize.padded
                      : MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                ),
                icon: Icon(
                  _promptExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 17,
                ),
                label: Text(
                  _promptExpanded ? t.commonShowLess : t.commonShowMore,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _assistantReply(BuildContext context) {
    final luma = context.luma;
    final qrUrl = _qrUrlFrom(widget.message.metadataJson);
    final composeMode = chatComposeModeOf(widget.message.metadataJson);
    final imagePath = chatImagePathOf(widget.message.metadataJson);
    final autoRoute = chatAutoRouteOf(widget.message.metadataJson);
    final effortTag = chatEffortOf(widget.message.metadataJson);
    final effortText = switch (effortTag) {
      (checks: final int checks, effort: _) =>
        L.of(context).assistantUltraBadge(checks),
      (checks: null, effort: final AssistantEffort effort) =>
        L
            .of(context)
            .assistantEffortBadge(assistantEffortLabel(L.of(context), effort)),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (effortText != null) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                effortTag?.checks != null
                    ? Icons.all_inclusive_rounded
                    : Icons.speed_rounded,
                size: 13,
                color: luma.textMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  effortText,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
        if (autoRoute != null) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_mode_rounded, size: 13, color: luma.textMuted),
              const SizedBox(width: 6),
              Text(
                'Auto · ${autoRouteModelLabel(autoRoute)}',
                style: TextStyle(color: luma.textMuted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
        if (composeMode != null &&
            composeMode != AssistantComposeMode.picture) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                composeModeIcon(composeMode),
                size: 14,
                color: luma.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                composeModeLabel(L.of(context), composeMode),
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (imagePath != null) ...[
          _ChatPicture(path: imagePath),
          if (widget.message.content.trim().isNotEmpty)
            const SizedBox(height: 10),
        ],
        if (widget.message.content.trim().isNotEmpty || imagePath == null)
          ChatMarkdown(source: widget.message.content),
        ..._artifactLinks(context),
        if (qrUrl != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: luma.border),
            ),
            child: QrImageView(
              data: qrUrl,
              version: QrVersions.auto,
              size: 150,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: widget.onOpenQrPlugin,
            style: TextButton.styleFrom(
              foregroundColor: luma.accent,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: Text(L.of(context).chatBubbleOpenInQrGenerator),
          ),
        ],
        _actions(context, visible: widget.isLast || _hovering),
      ],
    );
  }

  List<Widget> _artifactLinks(BuildContext context) {
    try {
      final decoded = jsonDecode(widget.message.metadataJson ?? '{}');
      final artifacts = decoded is Map ? decoded['artifacts'] : null;
      return [
        for (final artifact in artifacts is List ? artifacts : const [])
          if (artifact is Map && artifact['path'] is String)
            TextButton.icon(
              onPressed: () =>
                  openAssistantArtifact(context, artifact['path'] as String),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: Text(artifact['name']?.toString() ?? 'Open file'),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Widget _errorNotice(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: luma.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.error_outline_rounded,
              size: 17,
              color: luma.danger,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              widget.message.content,
              style: TextStyle(color: luma.danger, fontSize: 14, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  /// The small icon row under a message. It always takes up its space so
  /// making the actions visible doesn't shift the transcript.
  Widget _actions(
    BuildContext context, {
    required bool visible,
    bool alignEnd = false,
    VoidCallback? onEdit,
  }) {
    final luma = context.luma;
    final t = L.of(context);
    final touch = _isTouch(context);
    final style = IconButton.styleFrom(
      minimumSize: Size.square(touch ? 44 : 26),
      padding: EdgeInsets.zero,
      tapTargetSize: touch
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
    Widget action(String label, IconData icon, VoidCallback run) => IconButton(
      tooltip: label,
      onPressed: run,
      iconSize: 16,
      color: luma.textSecondary,
      style: style,
      icon: Icon(icon),
    );
    final branch = widget.onBranch;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) => setState(() => _actionsFocused = focused),
      child: AnimatedOpacity(
        opacity: visible || touch || _copied || _actionsFocused ? 1 : 0,
        duration: const Duration(milliseconds: 120),
        alwaysIncludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.only(top: touch ? 4 : 2),
          child: Row(
            mainAxisAlignment: alignEnd
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              action(
                _copied ? t.assistantCopied : t.assistantCopy,
                _copied ? Icons.check_rounded : Icons.content_copy_rounded,
                _copy,
              ),
              if (onEdit != null)
                action(t.assistantEditInNewChat, Icons.edit_outlined, onEdit),
              if (branch != null)
                action(t.assistantBranchChat, Icons.fork_right_rounded, branch),
            ],
          ),
        ),
      ),
    );
  }

  bool _isTouch(BuildContext context) => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  static String? _qrUrlFrom(String? metadataJson) {
    if (metadataJson == null) return null;
    try {
      final decoded = jsonDecode(metadataJson) as Map<String, dynamic>;
      return decoded['qrUrl'] as String?;
    } catch (_) {
      return null;
    }
  }
}

/// A picture mode reply's picture, read from where the controller saved it
/// on this device. Chats synced from another device only carry the path,
/// so a missing file gets a quiet notice instead.
class _ChatPicture extends StatelessWidget {
  const _ChatPicture({required this.path});

  final String path;

  Future<void> _download(BuildContext context) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bytes = await File(path).readAsBytes();
      final mobile = Platform.isAndroid || Platform.isIOS;
      final name = path.split(RegExp(r'[\\/]')).last;
      final target = await FilePicker.saveFile(
        dialogTitle: t.assistantPictureDownload,
        fileName: 'luma-$name',
        type: FileType.image,
        bytes: mobile ? bytes : null,
      );
      if (target == null) return;
      if (!mobile) await File(target).writeAsBytes(bytes, flush: true);
      messenger?.showSnackBar(SnackBar(content: Text(t.assistantPictureSaved)));
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text(t.assistantPictureSaveFailed('$error'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final picture = _picture(context);
    if (!File(path).existsSync()) return picture;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => openAssistantFile(context, path),
            child: picture,
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () => _download(context),
          style: OutlinedButton.styleFrom(
            foregroundColor: luma.textPrimary,
            side: BorderSide(color: luma.border),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: const Icon(Icons.download_rounded, size: 16),
          label: Text(L.of(context).assistantPictureDownload),
        ),
      ],
    );
  }

  Widget _picture(BuildContext context) {
    final luma = context.luma;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.file(
          File(path),
          fit: BoxFit.contain,
          errorBuilder: (context, _, _) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: luma.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.hide_image_outlined,
                  size: 18,
                  color: luma.textMuted,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    L.of(context).assistantPictureMissing,
                    style: TextStyle(color: luma.textMuted, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
