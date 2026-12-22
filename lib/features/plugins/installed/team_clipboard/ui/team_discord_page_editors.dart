part of 'team_discord_page.dart';

// ---- Spam filter, honeypot, board updates and schedule editors -------------

Future<TeamSpamRule?> _editSpam(BuildContext context, TeamSpamRule? existing) =>
    showDialog<TeamSpamRule>(
      context: context,
      builder: (context) => _SpamEditor(existing: existing),
    );

Future<TeamHoneypot?> _editHoneypot(
  BuildContext context,
  TeamDiscordState state,
  TeamHoneypot? existing,
) => showDialog<TeamHoneypot>(
  context: context,
  builder: (context) => _HoneypotEditor(state: state, existing: existing),
);

Future<TeamAnnouncer?> _editAnnouncer(
  BuildContext context,
  TeamDiscordState state,
  TeamAnnouncer? existing,
) => showDialog<TeamAnnouncer>(
  context: context,
  builder: (context) => _AnnouncerEditor(state: state, existing: existing),
);

Future<TeamSchedule?> _editSchedule(
  BuildContext context,
  TeamDiscordState state,
  TeamSchedule? existing,
) => showDialog<TeamSchedule>(
  context: context,
  builder: (context) => _ScheduleEditor(state: state, existing: existing),
);

/// The filled, outlined field the roomier editors use.
InputDecoration _roomyDecoration(BuildContext context, String? label) {
  final luma = context.luma;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: luma.border),
  );
  return InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: luma.background,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: luma.accent, width: 2),
    ),
  );
}

/// A bold label over a muted line, above a group of chips.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label, {this.hint, this.error});

  final String label;
  final String? hint;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: 2),
          Text(hint!, style: TextStyle(color: luma.textMuted, fontSize: 12.5)),
        ],
        if (error != null) ...[
          const SizedBox(height: 2),
          Text(error!, style: TextStyle(color: luma.danger, fontSize: 12.5)),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Picks one of the bot's text channels, keeping a saved one it can't see
/// right now (offline, say) so editing never loses it.
class _ChannelField extends StatelessWidget {
  const _ChannelField({
    required this.state,
    required this.value,
    required this.savedName,
    required this.missing,
    required this.onChanged,
  });

  final TeamDiscordState state;
  final String? value;
  final String savedName;
  final bool missing;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final channels = [
      ...state.channels,
      if (value case final id? when !state.channels.any((c) => c.id == id))
        TeamDiscordChannel(id: id, name: savedName),
    ];
    if (channels.isEmpty) {
      return Text(
        t.teamDiscordNoChannelsSeen,
        style: TextStyle(color: context.luma.warning, fontSize: 13),
      );
    }
    return DropdownButtonFormField<String>(
      key: const ValueKey('team-discord-channel'),
      isExpanded: true,
      initialValue: value,
      decoration: _roomyDecoration(
        context,
        t.teamDiscordChannelLabel,
      ).copyWith(errorText: missing ? t.teamDiscordChannelRequired : null),
      items: [
        for (final c in channels)
          DropdownMenuItem(
            value: c.id,
            child: Text(
              c.guild.isEmpty ? '#${c.name}' : '#${c.name} · ${c.guild}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _SpamEditor extends StatefulWidget {
  const _SpamEditor({this.existing});

  final TeamSpamRule? existing;

  @override
  State<_SpamEditor> createState() => _SpamEditorState();
}

class _SpamEditorState extends State<_SpamEditor> {
  late TeamSpamCheck _check = widget.existing?.check ?? TeamSpamCheck.invites;
  late int _limit = widget.existing?.limit ?? _check.limits?.$1 ?? 0;
  late final _allow = TextEditingController(
    text: widget.existing?.allow.join('\n'),
  );
  late final _warn = TextEditingController(text: widget.existing?.warn);
  late int _timeout = widget.existing?.timeoutMinutes ?? 0;

  @override
  void dispose() {
    _allow.dispose();
    _warn.dispose();
    super.dispose();
  }

  void _save() {
    final limits = _check.limits;
    Navigator.of(context).pop(
      TeamSpamRule(
        id: widget.existing?.id,
        check: _check,
        limit: limits == null ? 0 : _limit.clamp(limits.$2, limits.$3),
        allow: _check == TeamSpamCheck.links
            ? splitTeamDomains(_allow.text).take(50).toList()
            : const [],
        warn: _warn.text.trim(),
        timeoutMinutes: _timeout,
        enabled: widget.existing?.enabled ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final limits = _check.limits;
    final choices = {..._timeoutChoices, _timeout}.toList()..sort();
    return _EditorShell(
      title: widget.existing == null
          ? t.teamDiscordNewSpam
          : t.teamDiscordEditSpam,
      onSave: _save,
      children: [
        DropdownButtonFormField<TeamSpamCheck>(
          key: const ValueKey('team-discord-spam-check'),
          initialValue: _check,
          isExpanded: true,
          decoration: InputDecoration(
            isDense: true,
            labelText: t.teamDiscordSpamCheckLabel,
          ),
          items: [
            for (final c in TeamSpamCheck.values)
              DropdownMenuItem(
                value: c,
                child: Text(
                  _spamCheckLabel(t, c),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (c) => setState(() {
            if (c == null || c == _check) return;
            _check = c;
            _limit = c.limits?.$1 ?? 0;
          }),
        ),
        const SizedBox(height: 8),
        Text(
          _spamCheckHint(t, _check, _limit),
          style: TextStyle(color: luma.textMuted, fontSize: 12.5),
        ),
        if (limits != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  t.teamDiscordSpamLimitLabel,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _check == TeamSpamCheck.caps ? '$_limit%' : '$_limit',
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Slider(
            key: const ValueKey('team-discord-spam-limit'),
            value: _limit.clamp(limits.$2, limits.$3).toDouble(),
            min: limits.$2.toDouble(),
            max: limits.$3.toDouble(),
            divisions: _check == TeamSpamCheck.caps
                ? (limits.$3 - limits.$2) ~/ 5
                : limits.$3 - limits.$2,
            onChanged: (v) => setState(() => _limit = v.round()),
          ),
        ],
        if (_check == TeamSpamCheck.links) ...[
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('team-discord-allow'),
            controller: _allow,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: t.teamDiscordAllowLabel,
              hintText: t.teamDiscordAllowHint,
              alignLabelWithHint: true,
            ),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _warn,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: t.teamDiscordWarnLabel,
            hintText: t.teamDiscordWarnHint,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: _timeout,
          decoration: InputDecoration(
            isDense: true,
            labelText: t.teamDiscordTimeoutLabel,
          ),
          items: [
            for (final m in choices)
              DropdownMenuItem(
                value: m,
                child: Text(
                  m == 0 ? t.teamDiscordTimeoutNone : _durationLabel(t, m),
                ),
              ),
          ],
          onChanged: (m) => setState(() => _timeout = m ?? 0),
        ),
      ],
    );
  }
}

/// Picks the channel to trap and what happens to whoever posts there.
class _HoneypotEditor extends StatefulWidget {
  const _HoneypotEditor({required this.state, this.existing});

  final TeamDiscordState state;
  final TeamHoneypot? existing;

  @override
  State<_HoneypotEditor> createState() => _HoneypotEditorState();
}

class _HoneypotEditorState extends State<_HoneypotEditor> {
  static const _clearChoices = [0, 1, 6, 24, 72, 168];

  late String? _channelId = widget.existing?.channelId;
  late TeamHoneypotAction _action =
      widget.existing?.action ?? TeamHoneypotAction.kick;
  late int _timeout = widget.existing?.timeoutMinutes ?? 1440;
  late int _clear = widget.existing?.clearHours ?? 1;
  bool _channelMissing = false;

  void _save() {
    final id = _channelId;
    if (id == null) {
      setState(() => _channelMissing = true);
      return;
    }
    Navigator.of(context).pop(
      TeamHoneypot(
        id: widget.existing?.id,
        channelId: id,
        channelName: _channelName(
          widget.state,
          id,
          widget.existing?.channelName ?? '',
        ),
        action: _action,
        timeoutMinutes: _timeout,
        clearHours: _clear,
        enabled: widget.existing?.enabled ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final timeouts = {
      for (final m in _timeoutChoices)
        if (m > 0) m,
      _timeout,
    }.toList()..sort();
    final clears = {..._clearChoices, _clear}.toList()..sort();
    return _EditorShell(
      title: widget.existing == null
          ? t.teamDiscordNewHoneypot
          : t.teamDiscordEditHoneypot,
      spacious: true,
      onSave: _save,
      children: [
        _ChannelField(
          state: widget.state,
          value: _channelId,
          savedName: widget.existing?.channelName ?? '',
          missing: _channelMissing,
          onChanged: (id) => setState(() {
            _channelId = id;
            _channelMissing = false;
          }),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, size: 18, color: luma.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.teamDiscordHoneypotWarning,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _FieldLabel(t.teamDiscordHoneypotActionLabel),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final a in TeamHoneypotAction.values)
              ChoiceChip(
                key: ValueKey('team-discord-honeypot-${a.name}'),
                label: Text(_honeypotActionLabel(t, a)),
                showCheckmark: false,
                selected: _action == a,
                onSelected: (_) => setState(() => _action = a),
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (_action == TeamHoneypotAction.timeout)
          DropdownButtonFormField<int>(
            key: const ValueKey('team-discord-honeypot-duration'),
            initialValue: _timeout,
            isExpanded: true,
            decoration: _roomyDecoration(context, t.teamDiscordTimeoutLabel),
            items: [
              for (final m in timeouts)
                DropdownMenuItem(value: m, child: Text(_durationLabel(t, m))),
            ],
            onChanged: (m) => setState(() => _timeout = m ?? _timeout),
          )
        else ...[
          DropdownButtonFormField<int>(
            key: const ValueKey('team-discord-honeypot-clear'),
            initialValue: _clear,
            isExpanded: true,
            decoration: _roomyDecoration(
              context,
              t.teamDiscordHoneypotClearLabel,
            ),
            items: [
              for (final h in clears)
                DropdownMenuItem(
                  value: h,
                  child: Text(
                    h == 0
                        ? t.teamDiscordHoneypotClearNone
                        : t.teamDiscordHoneypotClearLast(
                            _durationLabel(t, h * 60),
                          ),
                  ),
                ),
            ],
            onChanged: (h) => setState(() => _clear = h ?? _clear),
          ),
          const SizedBox(height: 12),
          Text(
            t.teamDiscordHoneypotPermission,
            style: TextStyle(color: luma.textMuted, fontSize: 12.5),
          ),
        ],
      ],
    );
  }
}

/// Picks a channel, the events it hears about and the kinds of entry.
class _AnnouncerEditor extends StatefulWidget {
  const _AnnouncerEditor({required this.state, this.existing});

  final TeamDiscordState state;
  final TeamAnnouncer? existing;

  @override
  State<_AnnouncerEditor> createState() => _AnnouncerEditorState();
}

class _AnnouncerEditorState extends State<_AnnouncerEditor> {
  late String? _channelId = widget.existing?.channelId;
  late final Set<TeamBoardEvent> _events = {
    ...widget.existing?.events ??
        const {TeamBoardEvent.created, TeamBoardEvent.added},
  };
  late final Set<TeamEntryKind> _kinds = {...?widget.existing?.kinds};
  bool _channelMissing = false;
  bool _eventsMissing = false;

  void _save() {
    final id = _channelId;
    if (id == null || _events.isEmpty) {
      setState(() {
        _channelMissing = id == null;
        _eventsMissing = _events.isEmpty;
      });
      return;
    }
    Navigator.of(context).pop(
      TeamAnnouncer(
        id: widget.existing?.id,
        channelId: id,
        channelName: _channelName(
          widget.state,
          id,
          widget.existing?.channelName ?? '',
        ),
        events: _events,
        kinds: _kinds.length == TeamEntryKind.values.length ? {} : _kinds,
        enabled: widget.existing?.enabled ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return _EditorShell(
      title: widget.existing == null
          ? t.teamDiscordNewAnnouncer
          : t.teamDiscordEditAnnouncer,
      spacious: true,
      onSave: _save,
      children: [
        _ChannelField(
          state: widget.state,
          value: _channelId,
          savedName: widget.existing?.channelName ?? '',
          missing: _channelMissing,
          onChanged: (id) => setState(() {
            _channelId = id;
            _channelMissing = false;
          }),
        ),
        const SizedBox(height: 24),
        _FieldLabel(
          t.teamDiscordEventsLabel,
          error: _eventsMissing ? t.teamDiscordEventsRequired : null,
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in TeamBoardEvent.values)
              FilterChip(
                key: ValueKey('team-discord-event-${e.name}'),
                label: Text(_boardEventLabel(t, e)),
                selected: _events.contains(e),
                onSelected: (on) => setState(() {
                  on ? _events.add(e) : _events.remove(e);
                  _eventsMissing = false;
                }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _FieldLabel(t.teamDiscordKindsLabel, hint: t.teamDiscordKindsHint),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in TeamEntryKind.values)
              FilterChip(
                avatar: Icon(
                  teamKindIcon(k),
                  size: 16,
                  color: teamKindColor(k, luma),
                ),
                label: Text(teamKindLabel(t, k)),
                selected: _kinds.contains(k),
                onSelected: (on) =>
                    setState(() => on ? _kinds.add(k) : _kinds.remove(k)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Picks a channel, the days, a time on this device's clock and the
/// message.
class _ScheduleEditor extends StatefulWidget {
  const _ScheduleEditor({required this.state, this.existing});

  final TeamDiscordState state;
  final TeamSchedule? existing;

  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  static int get _offset => DateTime.now().timeZoneOffset.inMinutes;

  late String? _channelId = widget.existing?.channelId;
  late final Set<int> _days = {
    ...widget.existing?.days ?? const {1, 2, 3, 4, 5},
  };
  late int _minute = widget.existing?.minuteOn(_offset) ?? 20 * 60;
  late final _message = TextEditingController(text: widget.existing?.message);
  bool _channelMissing = false;
  bool _daysMissing = false;
  bool _messageMissing = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
    );
    if (picked != null && mounted) {
      setState(() => _minute = picked.hour * 60 + picked.minute);
    }
  }

  void _save() {
    final id = _channelId;
    final message = _message.text.trim();
    if (id == null || _days.isEmpty || message.isEmpty) {
      setState(() {
        _channelMissing = id == null;
        _daysMissing = _days.isEmpty;
        _messageMissing = message.isEmpty;
      });
      return;
    }
    Navigator.of(context).pop(
      TeamSchedule(
        id: widget.existing?.id,
        channelId: id,
        channelName: _channelName(
          widget.state,
          id,
          widget.existing?.channelName ?? '',
        ),
        message: message,
        days: _days,
        minuteOfDay: _minute,
        utcOffsetMinutes: _offset,
        enabled: widget.existing?.enabled ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return _EditorShell(
      title: widget.existing == null
          ? t.teamDiscordNewSchedule
          : t.teamDiscordEditSchedule,
      spacious: true,
      onSave: _save,
      children: [
        _ChannelField(
          state: widget.state,
          value: _channelId,
          savedName: widget.existing?.channelName ?? '',
          missing: _channelMissing,
          onChanged: (id) => setState(() {
            _channelId = id;
            _channelMissing = false;
          }),
        ),
        const SizedBox(height: 24),
        _FieldLabel(
          t.teamDiscordDaysLabel,
          error: _daysMissing ? t.teamDiscordDaysRequired : null,
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                key: ValueKey('team-discord-day-$d'),
                label: Text(_weekdayShort(context, d)),
                showCheckmark: false,
                selected: _days.contains(d),
                onSelected: (on) => setState(() {
                  on ? _days.add(d) : _days.remove(d);
                  _daysMissing = false;
                }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _FieldLabel(t.teamDiscordTimeLabel, hint: t.teamDiscordTimeHint),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('team-discord-schedule-time'),
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text(time),
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          key: const ValueKey('team-discord-schedule-message'),
          controller: _message,
          minLines: 3,
          maxLines: 8,
          maxLength: 2000,
          style: const TextStyle(fontSize: 14, height: 1.5),
          onChanged: (_) {
            if (_messageMissing) setState(() => _messageMissing = false);
          },
          decoration: _roomyDecoration(context, t.teamDiscordMessageLabel)
              .copyWith(
                errorText: _messageMissing
                    ? t.teamDiscordMessageRequired
                    : null,
              ),
        ),
      ],
    );
  }
}
