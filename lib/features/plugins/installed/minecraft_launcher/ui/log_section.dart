import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../settings/ai_features.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/ai_crash_analyzer.dart';
import '../logic/crash_diagnosis.dart';
import '../logic/game_log.dart';
import '../minecraft_launcher_repository.dart';
import 'activity_page.dart';
import 'instance_actions.dart';

const mcLogFont = 'Consolas';

/// The Logs tab: the running game's output as it comes in, or any earlier
/// session's log, searchable and filtered by level.
class LogsSection extends StatelessWidget {
  const LogsSection({
    super.key,
    required this.instance,
    required this.repository,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ActiveLaunchRegistry.instance,
    builder: (context, _) {
      final registry = ActiveLaunchRegistry.instance;
      final live = registry.logFor(instance.id);
      if (live == null) {
        return _PastLogs(instance: instance, repository: repository);
      }
      final path = registry.handleFor(instance.id)?.logFilePath;
      return ListenableBuilder(
        listenable: live,
        builder: (context, _) => McLogView(
          lines: live.lines,
          follow: true,
          file: path == null ? null : File(path),
        ),
      );
    },
  );
}

class _PastLogs extends StatefulWidget {
  const _PastLogs({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<_PastLogs> createState() => _PastLogsState();
}

class _PastLogsState extends State<_PastLogs> {
  static const _shownSessions = 30;

  List<McLaunchHistoryData>? _sessions;
  McLaunchHistoryData? _selected;
  List<LogLine> _lines = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final history = await widget.repository
        .watchLaunchHistory(widget.instance.id)
        .first;
    final sessions = <McLaunchHistoryData>[];
    for (final row in history) {
      final path = row.logFilePath;
      if (path == null || !await File(path).exists()) continue;
      sessions.add(row);
      if (sessions.length == _shownSessions) break;
    }
    if (!mounted) return;
    setState(() => _sessions = sessions);
    if (sessions.isNotEmpty) await _open(sessions.first);
  }

  Future<void> _open(McLaunchHistoryData session) async {
    var text = '';
    try {
      text = await readLogTail(File(session.logFilePath!));
    } on FileSystemException catch (e) {
      text = e.message;
    }
    if (!mounted) return;
    setState(() {
      _selected = session;
      _lines = parseLog(text.trimRight().split(RegExp(r'\r?\n')));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final sessions = _sessions;
    if (sessions == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    if (sessions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: LumaEmptyState(
          icon: Icons.terminal_rounded,
          title: t.mcLauncherNotRunning,
          subtitle: t.mcLauncherNotRunningSubtitle,
        ),
      );
    }
    final selected = _selected;
    return McLogView(
      key: ValueKey(selected?.id),
      lines: _lines,
      file: selected == null ? null : File(selected.logFilePath!),
      leading: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: selected?.id,
          isDense: true,
          borderRadius: BorderRadius.circular(12),
          items: [
            for (final session in sessions)
              DropdownMenuItem(
                value: session.id,
                child: Text(sessionLabel(context, session)),
              ),
          ],
          onChanged: (id) =>
              _open(sessions.firstWhere((session) => session.id == id)),
        ),
      ),
    );
  }
}

/// A log with its tools: search, level filter, copy, open and Ask AI.
class McLogView extends StatefulWidget {
  const McLogView({
    super.key,
    required this.lines,
    this.follow = false,
    this.file,
    this.leading,
  });

  final List<LogLine> lines;

  /// Stay at the newest line while the reader is at the bottom.
  final bool follow;
  final File? file;
  final Widget? leading;

  @override
  State<McLogView> createState() => _McLogViewState();
}

class _McLogViewState extends State<McLogView> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  LogLevel _minimum = LogLevel.info;
  bool _atEnd = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _atEnd = _scroll.position.extentAfter < 40);
    _toEnd();
  }

  @override
  void didUpdateWidget(McLogView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.follow && _atEnd) _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (widget.follow && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  });

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _copy(List<LogLine> lines) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = L.of(context).commonCopied;
    await Clipboard.setData(
      ClipboardData(text: lines.map((l) => l.text).join('\n')),
    );
    messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final visible = filterLog(
      widget.lines,
      query: _search.text,
      minimum: _minimum,
    );
    final tail = widget.lines.skip(
      widget.lines.length > 200 ? widget.lines.length - 200 : 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ?widget.leading,
            for (final (level, label) in [
              (LogLevel.info, t.commonAll),
              (LogLevel.warning, t.mcLogWarnings),
              (LogLevel.error, t.mcLogErrors),
            ])
              McChip(
                label: label,
                selected: _minimum == level,
                onTap: () => setState(() => _minimum = level),
              ),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: t.mcLogSearch,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            IconButton(
              tooltip: t.commonCopy,
              icon: const Icon(Icons.copy_rounded, size: 19),
              onPressed: visible.isEmpty ? null : () => _copy(visible),
            ),
            if (widget.file case final File file)
              IconButton(
                tooltip: t.mcLauncherRevealInFolder,
                icon: const Icon(Icons.folder_open_rounded, size: 19),
                onPressed: () =>
                    Process.run('explorer', ['/select,', file.path]),
              ),
            IntrinsicWidth(
              child: AnalyzeWithAiButton(
                logTail: tail.map((l) => l.text).join('\n'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 460,
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    widget.lines.isEmpty
                        ? t.mcLauncherWaitingForOutput
                        : t.mcLogNoMatch,
                    style: TextStyle(color: luma.textMuted),
                  ),
                )
              : SelectionArea(
                  child: Scrollbar(
                    controller: _scroll,
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(12),
                      itemCount: visible.length,
                      itemBuilder: (context, i) => Text(
                        visible[i].text,
                        style: TextStyle(
                          color: switch (visible[i].level) {
                            LogLevel.error => luma.danger,
                            LogLevel.warning => luma.warning,
                            LogLevel.info => luma.textSecondary,
                          },
                          fontSize: 12,
                          height: 1.35,
                          fontFamily: mcLogFont,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Sends the last ~200 lines to [analyzeCrashLog] and shows the answer in a
/// dialog. Shared by the Logs tab and the crash dialog.
class AnalyzeWithAiButton extends StatefulWidget {
  const AnalyzeWithAiButton({super.key, required this.logTail});
  final String logTail;

  @override
  State<AnalyzeWithAiButton> createState() => _AnalyzeWithAiButtonState();
}

class _AnalyzeWithAiButtonState extends State<AnalyzeWithAiButton> {
  bool _loading = false;

  Future<void> _analyze() async {
    setState(() => _loading = true);
    try {
      final answer = await analyzeCrashLog(context, widget.logTail);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(L.of(context).mcLauncherAiAnalysis),
          content: SizedBox(
            width: lumaDialogWidth(context, 420),
            child: SingleChildScrollView(child: Text(answer)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(L.of(context).commonClose),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!aiFeaturesEnabled(context)) return const SizedBox.shrink();
    final t = L.of(context);
    return LumaGhostButton(
      label: _loading ? t.mcLauncherAnalyzing : t.mcLauncherAnalyzeWithAi,
      icon: Icons.auto_awesome_rounded,
      onTap: widget.logTail.trim().isEmpty || _loading ? null : _analyze,
    );
  }
}
