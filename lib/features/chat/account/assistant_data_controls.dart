import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../data/chat_repository.dart';
import 'assistant_panels.dart';

class AssistantDataControls extends StatefulWidget {
  const AssistantDataControls({
    super.key,
    required this.repository,
    this.onOpenChat,
  });

  final ChatRepository repository;
  final ValueChanged<int>? onOpenChat;

  @override
  State<AssistantDataControls> createState() => _AssistantDataControlsState();
}

class _AssistantDataControlsState extends State<AssistantDataControls> {
  bool _busy = false;
  String? _status;
  bool _failed = false;

  Future<void> _perform(Future<String?> Function() action) async {
    if (_busy) return;
    final t = L.of(context);
    setState(() {
      _busy = true;
      _status = null;
      _failed = false;
    });
    String? status;
    var failed = false;
    try {
      status = await action();
    } on FormatException {
      failed = true;
      status = t.assistantHistoryInvalidFile;
    } catch (_) {
      failed = true;
      status = t.assistantHistoryActionFailed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = status;
      _failed = failed;
    });
  }

  Future<void> _showArchived() async {
    final id = await showDialog<int>(
      context: context,
      builder: (context) => _ArchivedChatsDialog(
        repository: widget.repository,
        canOpenChat: widget.onOpenChat != null,
      ),
    );
    if (mounted && id != null) widget.onOpenChat?.call(id);
  }

  Future<String?> _archiveAll() async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.assistantArchiveAllChatsConfirm),
        content: Text(t.assistantArchiveAllChatsDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.assistantArchiveAllChats),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return null;
    await widget.repository.archiveAllConversations();
    return t.assistantChatsArchived;
  }

  Future<String?> _import() async {
    final t = L.of(context);
    final history = AssistantHistoryPortability(widget.repository);
    final result = await FilePicker.pickFiles(
      dialogTitle: t.assistantHistoryImport,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (result == null || !mounted) return null;
    final file = result.files.single;
    final path = file.path;
    final bytes = path == null ? file.bytes : await File(path).readAsBytes();
    if (bytes == null) throw const FormatException('Missing file data');
    final count = await history.importJson(bytes);
    return t.assistantHistoryImported(count);
  }

  Future<String?> _export() async {
    final t = L.of(context);
    final bytes = await AssistantHistoryPortability(
      widget.repository,
    ).exportJson();
    if (!mounted) return null;
    final mobile = Platform.isAndroid || Platform.isIOS;
    final path = await FilePicker.saveFile(
      dialogTitle: t.assistantHistoryExport,
      fileName: 'luma-chat-history.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: mobile ? bytes : null,
    );
    if (path == null) return null;
    if (!mobile) await File(path).writeAsBytes(bytes, flush: true);
    return t.assistantHistoryExported;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 32),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 36, bottom: 8),
          child: AssistantPanelTitle(t.assistantSettingsDataControls),
        ),
        _DataAction(
          icon: Icons.archive_outlined,
          title: t.assistantArchivedChats,
          onTap: _busy ? null : _showArchived,
        ),
        _DataAction(
          icon: Icons.inventory_2_outlined,
          title: t.assistantArchiveAllChats,
          description: t.assistantArchiveAllChatsDescription,
          onTap: _busy ? null : () => _perform(_archiveAll),
        ),
        const SizedBox(height: 12),
        _DataAction(
          icon: Icons.file_upload_outlined,
          title: t.assistantHistoryImport,
          description: t.assistantHistoryImportDescription,
          onTap: _busy ? null : () => _perform(_import),
        ),
        _DataAction(
          icon: Icons.file_download_outlined,
          title: t.assistantHistoryExport,
          description: t.assistantHistoryExportDescription,
          onTap: _busy ? null : () => _perform(_export),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: LinearProgressIndicator(),
          ),
        if (_status case final status?)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Semantics(
              liveRegion: true,
              child: Text(
                status,
                style: TextStyle(
                  color: _failed ? luma.danger : luma.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DataAction extends StatelessWidget {
  const _DataAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.description,
  });

  final IconData icon;
  final String title;
  final String? description;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: ListTile(
        enabled: onTap != null,
        contentPadding: const EdgeInsets.symmetric(vertical: 7),
        leading: Icon(icon, size: 20),
        title: Text(title),
        subtitle: description == null ? null : Text(description!),
        trailing: const Icon(Icons.chevron_right_rounded, size: 18),
        titleTextStyle: textTheme.titleMedium?.copyWith(
          color: onTap == null ? luma.textMuted : luma.textPrimary,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: luma.textSecondary,
          fontSize: 13,
          height: 1.4,
        ),
        iconColor: luma.textSecondary,
        onTap: onTap,
      ),
    );
  }
}

class _ArchivedChatsDialog extends StatefulWidget {
  const _ArchivedChatsDialog({
    required this.repository,
    required this.canOpenChat,
  });

  final ChatRepository repository;
  final bool canOpenChat;

  @override
  State<_ArchivedChatsDialog> createState() => _ArchivedChatsDialogState();
}

class _ArchivedChatsDialogState extends State<_ArchivedChatsDialog> {
  late final _chats = widget.repository.watchConversations(archived: true);
  int? _restoring;
  String? _status;
  bool _failed = false;

  Future<void> _restore(int id) async {
    final t = L.of(context);
    setState(() {
      _restoring = id;
      _status = null;
    });
    var failed = false;
    try {
      await widget.repository.setArchived(id, false);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _restoring = null;
      _failed = failed;
      _status = failed
          ? t.assistantHistoryActionFailed
          : t.assistantChatRestored;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final material = MaterialLocalizations.of(context);
    final height = (MediaQuery.sizeOf(context).height * 0.45).clamp(
      140.0,
      360.0,
    );
    return AlertDialog(
      scrollable: true,
      title: Text(t.assistantArchivedChats),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height),
              child: StreamBuilder<List<ChatConversationRecord>>(
                stream: _chats,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(t.assistantHistoryActionFailed);
                  }
                  final chats = snapshot.data;
                  if (chats == null) return const LinearProgressIndicator();
                  if (chats.isEmpty) return Text(t.assistantArchivedChatsEmpty);
                  return ListView.builder(
                    primary: false,
                    shrinkWrap: true,
                    itemCount: chats.length,
                    itemBuilder: (context, index) {
                      final chat = chats[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          chat.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          material.formatMediumDate(chat.updatedAt.toLocal()),
                        ),
                        onTap: widget.canOpenChat && _restoring == null
                            ? () => Navigator.pop(context, chat.id)
                            : null,
                        trailing: _restoring == chat.id
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : IconButton(
                                tooltip: t.assistantRestoreChat,
                                icon: const Icon(Icons.unarchive_outlined),
                                onPressed: _restoring == null
                                    ? () => _restore(chat.id)
                                    : null,
                              ),
                      );
                    },
                  );
                },
              ),
            ),
            if (_status case final status?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    status,
                    style: TextStyle(
                      color: _failed ? luma.danger : luma.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.closeButtonLabel),
        ),
      ],
    );
  }
}
