part of 'team_discord_page.dart';

// ---- Automod's ready-made filters -------------------------------------------

String _presetLabel(L t, TeamPresetKind kind) => switch (kind) {
  TeamPresetKind.slurs => t.teamDiscordPresetSlurs,
  TeamPresetKind.swears => t.teamDiscordPresetSwears,
};

String _presetHint(L t, TeamAutomodPreset preset) => switch (preset.kind) {
  TeamPresetKind.slurs => t.teamDiscordPresetSlursHint,
  TeamPresetKind.swears when preset.model.isNotEmpty =>
    t.teamDiscordPresetSwearsModelHint(preset.model),
  TeamPresetKind.swears => t.teamDiscordPresetSwearsHint,
};

/// The filters that bring their own word list: one switch each, and the
/// warning, timeout and decision model behind a tap.
class _PresetsCard extends StatelessWidget {
  const _PresetsCard({
    required this.state,
    required this.busy,
    required this.onSave,
    required this.loadModels,
  });

  final TeamDiscordState state;
  final bool busy;
  final ValueChanged<TeamAutomodPreset> onSave;
  final Future<List<TeamDecisionModel>> Function() loadModels;

  Future<void> _edit(BuildContext context, TeamAutomodPreset preset) async {
    final edited = await showDialog<TeamAutomodPreset>(
      context: context,
      builder: (context) =>
          _PresetEditor(state: state, preset: preset, loadModels: loadModels),
    );
    if (edited != null) onSave(edited);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final lead = state.canManage;
    return LumaCard(
      key: const ValueKey('team-discord-presets'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            icon: Icons.auto_awesome_rounded,
            title: t.teamDiscordPresets,
          ),
          const SizedBox(height: 12),
          for (final (i, preset) in state.presets.indexed) ...[
            if (i > 0) Divider(height: 1, color: luma.border),
            InkWell(
              key: ValueKey('team-discord-preset-${preset.kind.name}'),
              onTap: lead && !busy ? () => _edit(context, preset) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _presetLabel(t, preset.kind),
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              _presetHint(t, preset),
                              if (preset.warn.isNotEmpty) t.teamDiscordWarns,
                              if (preset.timeoutMinutes > 0)
                                t.teamDiscordTimeoutShort(
                                  _durationLabel(t, preset.timeoutMinutes),
                                ),
                            ].join(' · '),
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (lead) ...[
                      IconButton(
                        tooltip: t.teamDiscordManage,
                        onPressed: busy ? null : () => _edit(context, preset),
                        icon: const Icon(Icons.tune_rounded, size: 20),
                        color: luma.textSecondary,
                      ),
                      Switch(
                        key: ValueKey(
                          'team-discord-preset-${preset.kind.name}-on',
                        ),
                        value: preset.enabled,
                        onChanged: busy
                            ? null
                            : (on) => onSave(preset.copyWith(enabled: on)),
                      ),
                    ] else
                      TeamPill(
                        label: preset.enabled
                            ? t.teamDiscordEnabled
                            : t.teamDiscordPluginOff,
                        color: preset.enabled ? luma.success : luma.textMuted,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PresetEditor extends StatefulWidget {
  const _PresetEditor({
    required this.state,
    required this.preset,
    required this.loadModels,
  });

  final TeamDiscordState state;
  final TeamAutomodPreset preset;
  final Future<List<TeamDecisionModel>> Function() loadModels;

  @override
  State<_PresetEditor> createState() => _PresetEditorState();
}

class _PresetEditorState extends State<_PresetEditor> {
  late final _warn = TextEditingController(text: widget.preset.warn);
  late int _timeout = widget.preset.timeoutMinutes;
  late String _model = widget.preset.model;
  List<TeamDecisionModel>? _models;
  String? _error;

  bool get _swears => widget.preset.kind == TeamPresetKind.swears;
  bool get _picksModel => _swears && widget.state.canPickModel;

  @override
  void initState() {
    super.initState();
    if (_picksModel) _load();
  }

  @override
  void dispose() {
    _warn.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final models = await widget.loadModels();
      if (mounted) setState(() => _models = models);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _save() => Navigator.of(context).pop(
    widget.preset.copyWith(
      warn: _warn.text.trim(),
      timeoutMinutes: _timeout,
      model: _model,
    ),
  );

  /// The model picker for a lead; what is picked for everyone else.
  List<Widget> _modelField(BuildContext context, L t) {
    final luma = context.luma;
    final note = TextStyle(color: luma.textMuted, fontSize: 12.5);
    if (!_picksModel) {
      return [
        _FieldLabel(
          t.teamDiscordModelLabel,
          hint: _model.isEmpty ? t.teamDiscordModelNone : _model,
        ),
        Text(t.teamDiscordModelLeadOnly, style: note),
      ];
    }
    final models = _models ?? const <TeamDecisionModel>[];
    return [
      DropdownButtonFormField<String>(
        key: const ValueKey('team-discord-model'),
        isExpanded: true,
        initialValue: _model,
        decoration: InputDecoration(
          isDense: true,
          labelText: t.teamDiscordModelLabel,
          errorText: _error,
        ),
        items: [
          DropdownMenuItem(value: '', child: Text(t.teamDiscordModelNone)),
          if (_model.isNotEmpty && !models.any((m) => m.id == _model))
            DropdownMenuItem(value: _model, child: Text(_model)),
          for (final m in models)
            DropdownMenuItem(
              value: m.id,
              child: Text(
                m.inputPerM == null
                    ? m.name
                    : '${m.name} · ${t.teamDiscordModelPrice(NumberFormat.simpleCurrency(locale: Localizations.localeOf(context).toString(), name: 'USD', decimalDigits: 2).format(m.inputPerM))}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (id) => setState(() => _model = id ?? ''),
      ),
      if (_models == null && _error == null) ...[
        const SizedBox(height: 4),
        const LinearProgressIndicator(minHeight: 2),
      ],
      const SizedBox(height: 8),
      Text(t.teamDiscordModelHint, style: note),
      if (_model.isNotEmpty && !widget.state.modelReady) ...[
        const SizedBox(height: 6),
        Text(
          t.teamDiscordModelNoKey,
          style: TextStyle(color: luma.warning, fontSize: 12.5),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return _EditorShell(
      title: _presetLabel(t, widget.preset.kind),
      onSave: _save,
      children: [
        if (_swears) ...[
          ..._modelField(context, t),
          const SizedBox(height: 18),
        ],
        TextField(
          key: const ValueKey('team-discord-preset-warn'),
          controller: _warn,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: t.teamDiscordWarnLabel,
            hintText: t.teamDiscordAutomodWarnHint,
          ),
        ),
        const SizedBox(height: 8),
        _TimeoutField(
          value: _timeout,
          onChanged: (m) => setState(() => _timeout = m),
        ),
      ],
    );
  }
}

/// How long the author sits out after a removal.
class _TimeoutField extends StatelessWidget {
  const _TimeoutField({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(
        isDense: true,
        labelText: t.teamDiscordTimeoutLabel,
      ),
      items: [
        for (final m in {..._timeoutChoices, value}.toList()..sort())
          DropdownMenuItem(
            value: m,
            child: Text(
              m == 0 ? t.teamDiscordTimeoutNone : _durationLabel(t, m),
            ),
          ),
      ],
      onChanged: (m) => onChanged(m ?? 0),
    );
  }
}
