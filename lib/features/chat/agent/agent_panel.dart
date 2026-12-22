import 'package:flutter/material.dart';

import '../../../app/widgets.dart';
import '../../../app/window_controls.dart';
import '../../../l10n/app_localizations.dart';
import '../../../settings/settings_scope.dart';
import '../../../theme/luma_theme.dart';
import '../account/assistant_panels.dart';
import '../assistant_file_policy.dart';
import '../companion/companion_section.dart';
import '../providers/ai_providers.dart';
import 'agent_config.dart';
import 'agent_status.dart';
import 'assistant_agent.dart';
import 'connections/connections_section.dart';
import 'start_with_windows.dart';

/// What the always-on agent is up to, above the moon. Opens its settings.
class AgentStatusButton extends StatelessWidget {
  const AgentStatusButton({super.key, required this.agent});

  final AssistantAgent agent;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: agent,
    builder: (context, _) {
      final luma = context.luma;
      final t = L.of(context);
      final paused = agent.watching && agent.pause != AgentPause.none;
      final light = !agent.running
          ? luma.textMuted
          : paused || agent.problem != null
          ? luma.warning
          : luma.success;
      return TextButton(
        onPressed: () => showAgentPanel(context, agent),
        style: TextButton.styleFrom(
          foregroundColor: luma.textSecondary,
          backgroundColor: luma.surface,
          shape: context.lumaDecor.buttonShape(
            side: BorderSide(color: luma.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: light, shape: BoxShape.circle),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                agent.running ? agentStatusLine(agent, t) : t.agentTurnOn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.tune_rounded, size: 16, color: luma.textMuted),
          ],
        ),
      );
    },
  );
}

/// Above the moon: what the agent is up to, and the last thing it wanted to
/// say for as long as nobody has answered it or waved it away.
class AgentHeader extends StatelessWidget {
  const AgentHeader({super.key, required this.agent});

  final AssistantAgent agent;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AgentStatusButton(agent: agent),
      ListenableBuilder(
        listenable: agent,
        builder: (context, _) {
          final notice = agent.notice;
          if (notice == null) return const SizedBox.shrink();
          final checkIn = notice.kind == AgentUpdateKind.checkIn;
          // Before a conversation starts, the question is already on screen.
          final question = agent.conversationId == null ? null : agent.opener;
          if (checkIn && question == null) return const SizedBox.shrink();
          final luma = context.luma;
          return Container(
            constraints: const BoxConstraints(maxWidth: 680),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 10),
            decoration: BoxDecoration(
              color: luma.surface,
              border: Border.all(color: luma.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        checkIn
                            ? question!.text(L.of(context))
                            : [?notice.title, notice.text].join('\n'),
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: L.of(context).commonClose,
                  onPressed: agent.dismissNotice,
                  color: luma.textMuted,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          );
        },
      ),
    ],
  );
}

Future<void> showAgentPanel(BuildContext context, AssistantAgent agent) =>
    showDialog<void>(
      context: context,
      builder: (context) {
        final luma = context.luma;
        final body = Stack(
          children: [
            Positioned.fill(child: AgentPanel(agent: agent)),
            Positioned(
              top: 10,
              right: 10,
              child: IconButton(
                tooltip: L.of(context).commonClose,
                onPressed: () => Navigator.of(context).pop(),
                color: luma.textSecondary,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ),
          ],
        );
        if (MediaQuery.sizeOf(context).width < 720) {
          return Dialog.fullscreen(
            backgroundColor: luma.background,
            child: SafeArea(child: body),
          );
        }
        return Dialog(
          backgroundColor: luma.background,
          insetPadding: const EdgeInsets.all(32),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border),
          ),
          child: SizedBox(width: 660, height: 760, child: body),
        );
      },
    );

class AgentPanel extends StatefulWidget {
  const AgentPanel({super.key, required this.agent});

  final AssistantAgent agent;

  @override
  State<AgentPanel> createState() => _AgentPanelState();
}

class _AgentPanelState extends State<AgentPanel> {
  final _task = TextEditingController();
  late final _hidden = TextEditingController(
    text: widget.agent.config.hiddenWords.join(', '),
  );
  final _hiddenFocus = FocusNode();
  int _every = 60;
  late bool _startsWithWindows = StartWithWindows.enabled;

  AssistantAgent get _agent => widget.agent;

  @override
  void initState() {
    super.initState();
    _hiddenFocus.addListener(() {
      if (!_hiddenFocus.hasFocus) _saveHidden();
    });
  }

  @override
  void dispose() {
    _saveHidden();
    _task.dispose();
    _hidden.dispose();
    _hiddenFocus.dispose();
    super.dispose();
  }

  void _saveHidden() {
    final words = _hidden.text.split(',').map((word) => word.trim()).toList();
    if (words.join(',') == _agent.config.hiddenWords.join(',')) return;
    _agent.setHiddenWords(words);
  }

  void _addTask() {
    if (_task.text.trim().isEmpty) return;
    _agent.addTask(_task.text, _every);
    _task.clear();
  }

  Future<void> _setWatching(bool on) async {
    if (on && !_agent.config.watchExplained) {
      final agreed = await _explain(context);
      if (agreed != true) return;
      _agent.explainWatching();
    }
    _agent.setWatching(on);
  }

  /// Said before the first picture ever leaves the computer.
  Future<bool?> _explain(BuildContext context) {
    final provider = aiProviderById(
      SettingsScope.of(context).aiProviderId,
    ).displayName;
    return showDialog<bool>(
      context: context,
      builder: (context) {
        final luma = context.luma;
        final t = L.of(context);
        return AlertDialog(
          backgroundColor: luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border),
          ),
          title: Text(
            t.agentWatchConfirmTitle,
            style: TextStyle(color: luma.textPrimary),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              t.agentWatchConfirmBody(provider),
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                t.commonCancel,
                style: TextStyle(color: luma.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                t.agentWatchConfirmAction,
                style: TextStyle(color: luma.accent),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_agent, _agent.settings]),
    builder: (context, _) {
      final t = L.of(context);
      final config = _agent.config;
      return ListView(
        padding: const EdgeInsets.fromLTRB(28, 26, 28, 32),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 32),
            child: AssistantPanelTitle(t.agentTitle),
          ),
          const SizedBox(height: 18),
          _Option(
            title: t.agentAlwaysOn,
            detail: hasCustomTitleBar
                ? t.agentAlwaysOnDetail
                : t.agentWhileOpenDetail,
            value: config.enabled,
            onChanged: _agent.setEnabled,
          ),
          if (StartWithWindows.supported)
            _Option(
              title: t.agentStartWithWindows,
              detail: t.agentStartWithWindowsDetail,
              value: _startsWithWindows,
              onChanged: (on) {
                if (StartWithWindows.set(on)) {
                  setState(() => _startsWithWindows = on);
                }
              },
            ),
          if (_agent.companion != null) ...[
            _Heading(t.companionHeading),
            CompanionSection(agent: _agent),
          ],
          _Heading(t.connectHeading),
          AgentConnectionsSection(agent: _agent),
          if (config.enabled) ...[
            if (_agent.screen != null) ..._screenSection(context, config),
            ..._taskSection(context, config),
            ..._limitSection(context, config),
            if (config.updates.isNotEmpty) ..._updateSection(context, config),
          ],
        ],
      );
    },
  );

  List<Widget> _screenSection(BuildContext context, AgentConfig config) {
    final luma = context.luma;
    final t = L.of(context);
    final allowed = assistantFilesAllowed(_agent.settings.selectedPlanId);
    return [
      _Heading(t.agentScreenHeading),
      _Option(
        title: t.agentIsland,
        detail: t.agentIslandDetail,
        value: config.island,
        onChanged: _agent.setIsland,
      ),
      _Option(
        title: t.agentWatch,
        detail: allowed ? t.agentWatchDetail : t.agentScreenNeedsPlan,
        value: config.watching,
        onChanged: allowed || config.watching ? _setWatching : null,
      ),
      if (config.watching) ...[
        _Choice(
          label: t.agentLookEvery,
          options: [
            for (final minutes in AgentConfig.lookIntervals)
              t.agentMinutes(minutes),
          ],
          selected: AgentConfig.lookIntervals.indexOf(config.lookEveryMinutes),
          onSelect: (i) => _agent.setLookEvery(AgentConfig.lookIntervals[i]),
        ),
        _Choice(
          label: t.agentSees,
          options: [t.agentSeesWindow, t.agentSeesScreen],
          selected: config.wholeScreen ? 1 : 0,
          onSelect: (i) => _agent.setWholeScreen(i == 1),
        ),
      ],
      const SizedBox(height: 10),
      Text(
        t.agentHiddenWords,
        style: TextStyle(color: luma.textPrimary, fontSize: 14),
      ),
      const SizedBox(height: 4),
      Text(
        t.agentHiddenWordsDetail,
        style: TextStyle(color: luma.textSecondary, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _hidden,
        focusNode: _hiddenFocus,
        minLines: 1,
        maxLines: 4,
        style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
        decoration: _fieldDecoration(luma),
      ),
    ];
  }

  List<Widget> _taskSection(BuildContext context, AgentConfig config) {
    final luma = context.luma;
    final t = L.of(context);
    return [
      _Heading(t.agentTasksHeading),
      Text(
        t.agentTasksDetail,
        style: TextStyle(color: luma.textSecondary, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 10),
      for (final task in config.tasks)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: task.active ? luma.textPrimary : luma.textMuted,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        _interval(t, task.everyMinutes),
                        if (task.lastRun case final last?)
                          t.agentLastChecked(_when(context, last)),
                      ].join(' · '),
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _Toggle(
                value: task.active,
                onChanged: (on) => _agent.setTaskActive(task.id, on),
              ),
              IconButton(
                tooltip: t.commonRemove,
                onPressed: () => _agent.removeTask(task.id),
                color: luma.textMuted,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
        ),
      if (config.tasks.length < AgentConfig.maxTasks) ...[
        const SizedBox(height: 4),
        TextField(
          controller: _task,
          onSubmitted: (_) => _addTask(),
          maxLength: 400,
          buildCounter:
              (
                _, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) => null,
          style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
          decoration: _fieldDecoration(luma, hint: t.agentTaskHint),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _every,
                dropdownColor: luma.surface,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
                items: [
                  for (final minutes in AgentConfig.taskIntervals)
                    DropdownMenuItem(
                      value: minutes,
                      child: Text(_interval(t, minutes)),
                    ),
                ],
                onChanged: (value) => setState(() => _every = value ?? _every),
              ),
            ),
            const SizedBox(width: 12),
            LumaPrimaryButton(label: t.commonAdd, onTap: _addTask),
          ],
        ),
      ],
      const SizedBox(height: 6),
      _Option(
        title: t.agentCalendarAlerts,
        detail: t.agentCalendarAlertsDetail,
        value: config.calendarAlerts,
        onChanged: _agent.setCalendarAlerts,
      ),
    ];
  }

  List<Widget> _limitSection(BuildContext context, AgentConfig config) {
    final luma = context.luma;
    final t = L.of(context);
    return [
      _Heading(t.agentLimitHeading),
      Text(
        t.agentLimitDetail,
        style: TextStyle(color: luma.textSecondary, fontSize: 13, height: 1.4),
      ),
      _Choice(
        label: t.agentChecksToday(_agent.checksToday, config.checksPerDay),
        options: [for (final limit in AgentConfig.dailyLimits) '$limit'],
        selected: AgentConfig.dailyLimits.indexOf(config.checksPerDay),
        onSelect: (i) => _agent.setChecksPerDay(AgentConfig.dailyLimits[i]),
      ),
      if (_agent.problem case final problem?)
        Text(problem, style: TextStyle(color: luma.warning, fontSize: 13)),
    ];
  }

  List<Widget> _updateSection(BuildContext context, AgentConfig config) {
    final luma = context.luma;
    final t = L.of(context);
    return [
      Row(
        children: [
          Expanded(child: _Heading(t.agentUpdatesHeading)),
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: TextButton(
              onPressed: _agent.clearUpdates,
              child: Text(
                t.commonClear,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      for (final update in config.updates)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                switch (update.kind) {
                  AgentUpdateKind.screen => Icons.visibility_outlined,
                  AgentUpdateKind.task => Icons.track_changes_rounded,
                  AgentUpdateKind.calendar => Icons.event_outlined,
                  AgentUpdateKind.checkIn => Icons.chat_bubble_outline_rounded,
                },
                size: 17,
                color: luma.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [?update.title, _when(context, update.at)].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      update.text,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];
  }

  static String _interval(L t, int minutes) => switch (minutes) {
    1440 => t.agentEveryDay,
    60 => t.agentEveryHour,
    > 60 => t.agentEveryHours(minutes ~/ 60),
    _ => t.agentEveryMinutes(minutes),
  };

  static String _when(BuildContext context, DateTime at) {
    final words = MaterialLocalizations.of(context);
    final time = words.formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return DateUtils.isSameDay(at, DateTime.now())
        ? time
        : '${words.formatShortMonthDay(at)}, $time';
  }

  static InputDecoration _fieldDecoration(LumaPalette luma, {String? hint}) =>
      InputDecoration(
        isDense: true,
        filled: true,
        fillColor: luma.surface,
        hintText: hint,
        hintStyle: TextStyle(color: luma.textMuted, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: luma.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: luma.accent),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        color: context.luma.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.detail,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: luma.textPrimary, fontSize: 14),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            _Toggle(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: luma.onAccent,
      activeTrackColor: luma.accent,
      inactiveThumbColor: luma.textSecondary,
      inactiveTrackColor: luma.surfaceHover,
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 8,
      children: [
        Text(
          label,
          style: TextStyle(color: context.luma.textPrimary, fontSize: 14),
        ),
        LumaSegmentedTabs(
          tabs: options,
          selectedIndex: selected,
          onSelect: onSelect,
        ),
      ],
    ),
  );
}
