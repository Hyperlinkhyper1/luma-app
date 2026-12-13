import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../theme/luma_theme.dart';
import 'code_harness_manager.dart';
import 'code_models.dart';
import 'code_setup_dialog.dart';
import 'code_store.dart';

/// Sidebar content when the Assistant tab is in Code mode:
/// lists project folders, per-project sessions, and a backend shortcut.
class CodeSidebar extends StatelessWidget {
  const CodeSidebar({
    super.key,
    required this.store,
    required this.harnessManager,
    this.onAfterSelect,
  });

  final CodeStore store;
  final CodeHarnessManager harnessManager;
  final VoidCallback? onAfterSelect;

  Future<void> _pickFolder(BuildContext context) async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select coding project folder',
    );
    if (path == null || path.trim().isEmpty) return;
    await store.addProject(path);
    onAfterSelect?.call();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final projects = store.projects;
        final activeProjectId = store.activeProjectId;
        final activeSessionId = store.activeSessionId;
        final settings = store.settings;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: FilledButton.tonalIcon(
                onPressed: CodeHarnessManager.isDesktopSupported
                    ? () => _pickFolder(context)
                    : null,
                icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                label: const Text('Add folder'),
                style: FilledButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
            Expanded(
              child: projects.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      child: Text(
                        'No project folders yet.\nAdd a folder to start editing files with a coding agent.',
                        style: TextStyle(
                          color: luma.textMuted,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                      children: [
                        for (final project in projects)
                          _ProjectTile(
                            project: project,
                            selected: project.id == activeProjectId,
                            sessions: store.sessionsForProject(project.id),
                            activeSessionId: activeSessionId,
                            onSelectProject: () {
                              store.selectProject(project.id);
                              onAfterSelect?.call();
                            },
                            onNewSession: () async {
                              await store.createSession(project.id);
                              onAfterSelect?.call();
                            },
                            onRemoveProject: () =>
                                store.removeProject(project.id),
                            onSelectSession: (id) {
                              store.selectSession(id);
                              onAfterSelect?.call();
                            },
                            onDeleteSession: store.deleteSession,
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Material(
                color: luma.background.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showCodeSetupDialog(
                    context,
                    store: store,
                    harnessManager: harnessManager,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: luma.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.terminal_rounded,
                          size: 16,
                          color: luma.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                settings.backend.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: luma.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                settings.backend == CodeBackendKind.apiKey
                                    ? '${settings.apiProvider.displayName} · ${settings.activeModelLabel}'
                                    : settings.activeModelLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.tune_rounded,
                          size: 15,
                          color: luma.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({
    required this.project,
    required this.selected,
    required this.sessions,
    required this.activeSessionId,
    required this.onSelectProject,
    required this.onNewSession,
    required this.onRemoveProject,
    required this.onSelectSession,
    required this.onDeleteSession,
  });

  final CodeProject project;
  final bool selected;
  final List<CodeSession> sessions;
  final String? activeSessionId;
  final VoidCallback onSelectProject;
  final VoidCallback onNewSession;
  final VoidCallback onRemoveProject;
  final ValueChanged<String> onSelectSession;
  final ValueChanged<String> onDeleteSession;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tooltip(
          message: project.path,
          waitDuration: const Duration(milliseconds: 500),
          child: Material(
            color: selected ? luma.surfaceHover : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onSelectProject,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.folder_open_rounded
                          : Icons.folder_outlined,
                      size: 16,
                      color: selected ? luma.accent : luma.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected
                              ? luma.textPrimary
                              : luma.textSecondary,
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'New session',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 26,
                        height: 26,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onNewSession,
                      icon: Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: luma.textMuted,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove folder',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 26,
                        height: 26,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onRemoveProject,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: luma.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (selected && sessions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 18, top: 2, bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final session in sessions)
                  _SessionRow(
                    session: session,
                    selected: session.id == activeSessionId,
                    onTap: () => onSelectSession(session.id),
                    onDelete: () => onDeleteSession(session.id),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final CodeSession session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: selected ? luma.accentSubtle : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
          child: Row(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 13,
                color: selected ? luma.accent : luma.textMuted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  session.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? luma.textPrimary : luma.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete session',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 22,
                  height: 22,
                ),
                padding: EdgeInsets.zero,
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 13,
                  color: luma.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
