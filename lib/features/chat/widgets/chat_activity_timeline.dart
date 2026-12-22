import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../chat_turn_activity.dart';
import 'chat_markdown.dart';
import 'chat_moon.dart';

/// A turn's work log: the model's short updates as text, with the tool calls
/// between two updates folded into one line ("Searched notes, edited 2
/// files") that opens into a card listing every call.
class ChatActivityTimeline extends StatelessWidget {
  const ChatActivityTimeline({super.key, required this.entries});

  final List<ChatTurnActivity> entries;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    var i = 0;
    while (i < entries.length) {
      final entry = entries[i];
      if (entry is ChatCommentary) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: ChatMarkdown(source: entry.text),
          ),
        );
        i++;
        continue;
      }
      final start = i;
      final tools = <ChatToolActivity>[];
      while (i < entries.length && entries[i] is ChatToolActivity) {
        tools.add(entries[i] as ChatToolActivity);
        i++;
      }
      children.add(
        tools.length == 1
            ? _ToolRow(key: ValueKey('tool-$start'), tool: tools.single)
            : _ToolGroup(key: ValueKey('group-$start'), tools: tools),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class ChatThinkingRow extends StatelessWidget {
  const ChatThinkingRow({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 19,
            child: ChatMoon(
              size: 19,
              animating: !MediaQuery.disableAnimationsOf(context),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              L.of(context).assistantActivityThinking,
              style: TextStyle(color: context.luma.textSecondary, fontSize: 13),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The pulsing dot cluster shown beside a tool call that is still running.
class ChatWorkingDots extends StatefulWidget {
  const ChatWorkingDots({super.key, this.size = 14});

  final double size;

  @override
  State<ChatWorkingDots> createState() => _ChatWorkingDotsState();
}

class _ChatWorkingDotsState extends State<ChatWorkingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0.25;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: _DotsPainter(_pulse, context.luma.accent),
    ),
  );
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  static const _offsets = [
    Offset(0.3, 0.22),
    Offset(0.74, 0.4),
    Offset(0.62, 0.8),
    Offset(0.22, 0.66),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide * 0.12;
    for (var i = 0; i < _offsets.length; i++) {
      final phase = (progress.value - i / _offsets.length) * 2 * math.pi;
      final strength = 0.5 + 0.5 * math.cos(phase);
      canvas.drawCircle(
        Offset(_offsets[i].dx * size.width, _offsets[i].dy * size.height),
        radius * (0.8 + 0.25 * strength),
        Paint()..color = color.withValues(alpha: 0.3 + 0.7 * strength),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color;
}

class _ToolGroup extends StatefulWidget {
  const _ToolGroup({super.key, required this.tools});

  final List<ChatToolActivity> tools;

  @override
  State<_ToolGroup> createState() => _ToolGroupState();
}

class _ToolGroupState extends State<_ToolGroup> {
  bool _expanded = false;
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final tools = widget.tools;
    final running = tools.lastWhereOrNull(
      (tool) => tool.state == ChatToolState.running,
    );
    final startedAt = tools
        .map((tool) => tool.startedAt)
        .whereType<DateTime>()
        .fold<DateTime?>(
          null,
          (first, time) => first == null || time.isBefore(first) ? time : first,
        );
    final failed = tools.any((tool) => tool.state == ChatToolState.failed);
    final unfinished = tools.any(
      (tool) =>
          tool.state == ChatToolState.needsInfo ||
          tool.state == ChatToolState.unavailable,
    );
    final headline = running == null
        ? _summary(t, tools)
        : _ToolRow.labelOf(running, t).$1;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final header = Semantics(
      button: true,
      expanded: _expanded,
      liveRegion: running != null,
      hint: _expanded ? t.assistantToolHideSteps : t.assistantToolShowSteps,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (running != null) ...[
                  const SizedBox(
                    width: 19,
                    child: Center(child: ChatWorkingDots()),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _hovering ? luma.textPrimary : luma.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (running?.detail case final detail?) ...[
                  const SizedBox(width: 6),
                  Flexible(child: _Detail(detail)),
                ],
                if (running != null && startedAt != null) ...[
                  const SizedBox(width: 8),
                  _Elapsed(since: startedAt),
                ],
                if (running == null && (failed || unfinished)) ...[
                  const SizedBox(width: 6),
                  Icon(
                    failed ? Icons.error_outline : Icons.info_outline,
                    size: 14,
                    color: failed ? luma.danger : luma.textMuted,
                  ),
                ],
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: _expanded ? 0.25 : 0,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: _hovering ? luma.textSecondary : luma.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        AnimatedSize(
          alignment: Alignment.topLeft,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 2, bottom: 6),
                  decoration: BoxDecoration(
                    border: Border.all(color: luma.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < tools.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: luma.border),
                        _ToolRow(tool: tools[i], inCard: true),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  static String _summary(L t, List<ChatToolActivity> tools) {
    final done = tools
        .where((tool) => tool.state == ChatToolState.completed)
        .toList();
    if (done.isEmpty) {
      return _capitalize(t.assistantToolUsedTools(tools.length));
    }
    final targets = <_ToolKind, Set<Object>>{};
    for (final tool in done) {
      targets
          .putIfAbsent(_ToolKind.of(tool.name), () => {})
          .add(tool.detail ?? Object());
    }
    final parts = [
      for (final MapEntry(key: kind, value: set) in targets.entries)
        kind.phrase(t, set.length),
    ];
    return _capitalize(parts.join(t.assistantToolListSeparator));
  }

  static String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

enum _ToolKind {
  web,
  notes,
  luma,
  mail,
  read,
  note,
  create,
  edit,
  convert,
  memory,
  plugin,
  qr,
  other;

  static _ToolKind of(String name) => switch (name) {
    'web_search' => web,
    'search_notes' => notes,
    'search_luma' || 'list_luma' || 'read_luma' => luma,
    'search_mail' || 'read_mail' => mail,
    'read_office_file' || 'review_powerpoint_deck' => read,
    'create_note' => note,
    'create_artifact' || 'create_office_file' => create,
    'edit_office_file' || 'edit_powerpoint_slides' => edit,
    'convert_file' => convert,
    'remember' => memory,
    'install_plugin' => plugin,
    'generate_qr_code' => qr,
    _ => other,
  };

  String phrase(L t, int count) => switch (this) {
    web => t.assistantToolSearchedWeb,
    notes => t.assistantToolSearchedNotes,
    luma => t.assistantToolSearchedLuma,
    mail => t.assistantToolSearchedMail,
    read => t.assistantToolReadFiles(count),
    note => t.assistantToolWroteNotes(count),
    create => t.assistantToolCreatedFiles(count),
    edit => t.assistantToolEditedFiles(count),
    convert => t.assistantToolConvertedFiles(count),
    memory => t.assistantToolSavedMemories(count),
    plugin => t.assistantToolInstalledPlugins(count),
    qr => t.assistantToolMadeQrCodes(count),
    other => t.assistantToolUsedTools(count),
  };
}

/// What a tool call is doing, in a few words for the user.
String chatToolLabel(ChatToolActivity tool, L t) => _ToolRow.labelOf(tool, t).$1;

class _ToolRow extends StatelessWidget {
  const _ToolRow({super.key, required this.tool, this.inCard = false});

  final ChatToolActivity tool;
  final bool inCard;

  static (String, IconData) labelOf(
    ChatToolActivity tool,
    L t,
  ) => switch (tool.name) {
    'web_search' => (t.assistantActivitySearchWeb, Icons.language_rounded),
    'search_notes' => (t.assistantActivitySearchNotes, Icons.search_rounded),
    'search_luma' || 'list_luma' || 'read_luma' => (
      t.assistantActivitySearchLuma,
      Icons.search_rounded,
    ),
    'search_mail' || 'read_mail' => (
      t.assistantActivitySearchMail,
      Icons.mail_outline_rounded,
    ),
    'create_note' => (t.assistantActivityWriteNote, Icons.edit_note_rounded),
    'remember' when tool.memoryScope == 'global' => (
      '${t.assistantProjectMemorySaved} · ${tool.memoryTitle}',
      Icons.psychology_outlined,
    ),
    'remember' when tool.memoryScope == 'project' => (
      '${t.assistantProjectMemory} · ${tool.memoryTitle}',
      Icons.psychology_outlined,
    ),
    'get_to_know' => (t.companionHeading, Icons.chat_bubble_outline_rounded),
    'create_artifact' || 'create_office_file' => (
      t.assistantActivityCreateFile,
      Icons.note_add_outlined,
    ),
    'edit_office_file' || 'edit_powerpoint_slides' => (
      t.assistantActivityEditFile,
      Icons.edit_outlined,
    ),
    'read_office_file' || 'review_powerpoint_deck' => (
      t.assistantActivityReadFile,
      Icons.description_outlined,
    ),
    'generate_qr_code' => (t.assistantSuggestQr, Icons.qr_code_rounded),
    'convert_file' => (
      t.assistantActivityConvertFile,
      Icons.swap_horiz_rounded,
    ),
    'install_plugin' => (
      t.assistantActivityInstallPlugin,
      Icons.extension_outlined,
    ),
    final name => (_toolLabel(name, t), Icons.build_outlined),
  };

  static final _toolName = RegExp(r'^[a-z][a-z0-9_]{0,79}$');

  static String _toolLabel(String name, L t) => _toolName.hasMatch(name)
      ? name[0].toUpperCase() + name.substring(1).replaceAll('_', ' ')
      : t.assistantActivityTool;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final (label, icon) = labelOf(tool, t);
    final (status, statusIcon, color) = switch (tool.state) {
      ChatToolState.running ||
      ChatToolState.completed => (null, null, luma.textMuted),
      ChatToolState.needsInfo => (
        t.assistantActivityNeedsInfo,
        Icons.info_outline,
        luma.textMuted,
      ),
      ChatToolState.unavailable => (
        t.assistantActivityUnavailable,
        Icons.block_rounded,
        luma.textMuted,
      ),
      ChatToolState.failed => (t.commonError, Icons.error_outline, luma.danger),
    };
    final running = tool.state == ChatToolState.running;
    final detail = tool.name == 'remember' && tool.memoryTitle != null
        ? null
        : tool.detail;
    return Semantics(
      container: true,
      liveRegion: running,
      child: Padding(
        padding: inCard
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
            : const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: inCard ? MainAxisSize.max : MainAxisSize.min,
          children: [
            SizedBox(
              width: 19,
              child: running
                  ? const Center(child: ChatWorkingDots())
                  : Icon(icon, size: 16, color: luma.textMuted),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                status == null ? label : '$label · $status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
            ),
            if (detail != null) ...[
              const SizedBox(width: 6),
              Flexible(child: _Detail(detail)),
            ],
            if (running && tool.startedAt != null) ...[
              const SizedBox(width: 8),
              _Elapsed(since: tool.startedAt!),
            ],
            if (statusIcon != null) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: status!,
                child: Icon(statusIcon, size: 15, color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: context.luma.textPrimary,
      fontSize: 13,
      fontWeight: FontWeight.w500,
    ),
  );
}

/// How long a running call has taken so far, ticking once a second.
class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.since});

  final DateTime since;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final elapsed = DateTime.now().difference(widget.since);
    final seconds = math.max(0, elapsed.inSeconds);
    return Text(
      seconds < 60
          ? t.assistantToolElapsedSeconds(seconds)
          : t.assistantToolElapsedMinutes(seconds ~/ 60, seconds % 60),
      style: TextStyle(
        color: context.luma.textMuted,
        fontSize: 12.5,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}
