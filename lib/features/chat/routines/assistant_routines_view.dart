import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../widgets/chat_markdown.dart';
import 'assistant_routines_api.dart';

class AssistantRoutinesView extends StatefulWidget {
  const AssistantRoutinesView({
    super.key,
    required this.api,
    required this.serverReady,
  });

  final AssistantRoutinesApi api;
  final bool serverReady;

  @override
  State<AssistantRoutinesView> createState() => _AssistantRoutinesViewState();
}

class _AssistantRoutinesViewState extends State<AssistantRoutinesView> {
  Future<AssistantRoutinesSnapshot>? _snapshot;
  bool _changing = false;

  @override
  void initState() {
    super.initState();
    if (widget.serverReady) _snapshot = widget.api.list();
  }

  @override
  void didUpdateWidget(AssistantRoutinesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.serverReady != oldWidget.serverReady ||
        widget.api != oldWidget.api) {
      _changing = false;
      _snapshot = widget.serverReady ? widget.api.list() : null;
    }
  }

  void _refresh() {
    if (mounted && widget.serverReady) {
      final snapshot = widget.api.list();
      setState(() {
        _snapshot = snapshot;
      });
    }
  }

  Future<void> _openEditor(
    AssistantRoutinesSnapshot snapshot, {
    AssistantRoutine? routine,
    String? newsLocation,
  }) async {
    final api = widget.api;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _RoutineEditor(
        api: api,
        snapshot: snapshot,
        routine: routine,
        newsLocation: newsLocation,
      ),
    );
    if (saved == true && mounted && widget.api == api) _refresh();
  }

  Future<void> _startNews(AssistantRoutinesSnapshot snapshot) async {
    final api = widget.api;
    final location = await showDialog<String>(
      context: context,
      builder: (context) => const _NewsLocationDialog(),
    );
    if (location != null &&
        mounted &&
        widget.serverReady &&
        widget.api == api) {
      await _openEditor(snapshot, newsLocation: location);
    }
  }

  Future<void> _setEnabled(AssistantRoutine routine) async {
    final api = widget.api;
    setState(() => _changing = true);
    try {
      await api.save(
        id: routine.id,
        title: routine.title,
        prompt: routine.prompt,
        hour: routine.hour,
        minute: routine.minute,
        timeZone: routine.timeZone,
        weekday: routine.weekday,
        enabled: !routine.enabled,
        searchQuery: routine.searchQuery,
        searchPastDay: routine.searchPastDay,
      );
      if (mounted && widget.api == api) _refresh();
    } catch (error) {
      if (mounted && widget.api == api) {
        _showError(_saveError(L.of(context), error));
      }
    } finally {
      if (mounted && widget.api == api) setState(() => _changing = false);
    }
  }

  Future<void> _delete(AssistantRoutine routine) async {
    final api = widget.api;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final t = L.of(context);
        return AlertDialog(
          title: Text(t.assistantRoutinesDeleteTitle),
          content: Text(t.assistantRoutinesDeleteConfirm(routine.title)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: context.luma.danger,
              ),
              child: Text(t.commonDelete),
            ),
          ],
        );
      },
    );
    if (confirmed != true ||
        !mounted ||
        !widget.serverReady ||
        widget.api != api) {
      return;
    }
    setState(() => _changing = true);
    try {
      await api.delete(routine.id);
      if (mounted && widget.api == api) _refresh();
    } catch (_) {
      if (mounted && widget.api == api) {
        _showError(L.of(context).assistantRoutinesDeleteFailed);
      }
    } finally {
      if (mounted && widget.api == api) setState(() => _changing = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (!widget.serverReady) {
      return LumaEmptyState(
        icon: Icons.schedule_rounded,
        title: t.assistantRoutinesTitle,
        subtitle: t.assistantRoutinesSignIn,
      );
    }
    return FutureBuilder<AssistantRoutinesSnapshot>(
      key: ObjectKey(widget.api),
      future: _snapshot,
      builder: (context, state) {
        final snapshot = state.data;
        final loading = state.connectionState == ConnectionState.waiting;
        final editable = !loading && !_changing;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                context.isPhoneWidth ? 16 : 24,
                24,
                context.isPhoneWidth ? 16 : 24,
                32,
              ),
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 12,
                  spacing: 16,
                  children: [
                    Text(
                      t.assistantRoutinesTitle,
                      style: TextStyle(
                        color: context.luma.textPrimary,
                        fontSize: 27,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: t.commonRefresh,
                          onPressed: loading || _changing ? null : _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                        FilledButton.icon(
                          onPressed: snapshot != null && editable
                              ? () => _openEditor(snapshot)
                              : null,
                          icon: const Icon(Icons.add_rounded),
                          label: Text(t.assistantRoutinesNew),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  t.assistantRoutinesSubtitle,
                  style: TextStyle(color: context.luma.textSecondary),
                ),
                const SizedBox(height: 20),
                if (loading || _changing) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                ],
                if (state.hasError)
                  LumaEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: t.assistantRoutinesLoadFailed,
                    action: TextButton(
                      onPressed: _refresh,
                      child: Text(t.commonRetry),
                    ),
                  ),
                if (snapshot != null) ...[
                  LumaCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.assistantRoutinesNews,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          snapshot.webSearchAvailable
                              ? t.assistantRoutinesNewsHint
                              : t.assistantRoutinesSearchUnavailable,
                          style: TextStyle(color: context.luma.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: editable && snapshot.webSearchAvailable
                              ? () => _startNews(snapshot)
                              : null,
                          icon: const Icon(Icons.newspaper_rounded, size: 18),
                          label: Text(t.commonAdd),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (snapshot.routines.isEmpty)
                    LumaEmptyState(
                      icon: Icons.schedule_rounded,
                      title: t.assistantRoutinesEmpty,
                    ),
                  for (final routine in snapshot.routines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _RoutineCard(
                        routine: routine,
                        onEdit: editable
                            ? () => _openEditor(snapshot, routine: routine)
                            : null,
                        onToggle: editable ? () => _setEnabled(routine) : null,
                        onDelete: editable ? () => _delete(routine) : null,
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _RoutineAction { edit, toggle, delete }

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.routine,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final AssistantRoutine routine;
  final VoidCallback? onEdit;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final weekday = routine.weekday;
    final nextRun = routine.nextRunAt;
    final latestRun = routine.runs.firstOrNull;
    final captionStyle = TextStyle(color: luma.textSecondary, fontSize: 13);
    final schedule = [
      weekday == null
          ? t.assistantRoutinesDaily
          : _weekdayLabel(context, weekday),
      TimeOfDay(hour: routine.hour, minute: routine.minute).format(context),
      routine.timeZone,
    ].join(' · ');
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  routine.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              PopupMenuButton<_RoutineAction>(
                tooltip: t.commonMore,
                enabled: onEdit != null,
                onSelected: (action) {
                  switch (action) {
                    case _RoutineAction.edit:
                      onEdit?.call();
                    case _RoutineAction.toggle:
                      onToggle?.call();
                    case _RoutineAction.delete:
                      onDelete?.call();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _RoutineAction.edit,
                    child: Text(t.commonEdit),
                  ),
                  PopupMenuItem(
                    value: _RoutineAction.toggle,
                    child: Text(
                      routine.enabled ? t.commonPause : t.commonResume,
                    ),
                  ),
                  PopupMenuItem(
                    value: _RoutineAction.delete,
                    child: Text(t.commonDelete),
                  ),
                ],
              ),
            ],
          ),
          Text(schedule, style: captionStyle),
          const SizedBox(height: 8),
          Text(routine.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 10),
          if (!routine.enabled)
            Text(t.assistantRoutinesPaused, style: captionStyle)
          else if (nextRun != null)
            Text(
              t.assistantRoutinesNextRun(_formatInstant(context, nextRun)),
              style: captionStyle,
            ),
          if (latestRun == null)
            Text(t.assistantRoutinesNoRuns, style: captionStyle)
          else ...[
            Text(
              t.assistantRoutinesLastRun(
                _formatInstant(context, latestRun.completedAt),
              ),
              style: captionStyle,
            ),
            if (latestRun.error case final error?)
              Text(_runError(t, error), style: TextStyle(color: luma.danger)),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => _RoutineHistory(routine: routine),
              ),
              icon: const Icon(Icons.history_rounded, size: 18),
              label: Text(t.assistantRoutinesHistory),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoutineHistory extends StatelessWidget {
  const _RoutineHistory({required this.routine});

  final AssistantRoutine routine;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(routine.title),
      scrollable: true,
      content: SizedBox(
        width: 650,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.assistantRoutinesResult,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _run(context, routine.runs.first),
            for (final run in routine.runs.skip(1))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Text(_formatInstant(context, run.completedAt)),
                leading: run.error == null
                    ? null
                    : Icon(Icons.error_outline, color: context.luma.danger),
                children: [_run(context, run)],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonClose),
        ),
      ],
    );
  }

  Widget _run(BuildContext context, AssistantRoutineRun run) {
    final t = L.of(context);
    final text = run.text;
    final error = run.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.assistantRoutinesScheduledFor(
            _formatInstant(context, run.scheduledAt),
          ),
          style: TextStyle(color: context.luma.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        if (error != null)
          Text(
            _runError(t, error),
            style: TextStyle(color: context.luma.danger),
          )
        else if (text != null)
          ChatMarkdown(source: text),
      ],
    );
  }
}

class _RoutineEditor extends StatefulWidget {
  const _RoutineEditor({
    required this.api,
    required this.snapshot,
    this.routine,
    this.newsLocation,
  });

  final AssistantRoutinesApi api;
  final AssistantRoutinesSnapshot snapshot;
  final AssistantRoutine? routine;
  final String? newsLocation;

  @override
  State<_RoutineEditor> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends State<_RoutineEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _prompt = TextEditingController();
  final _search = TextEditingController();
  late TimeOfDay _time;
  late int _weekday;
  late bool _weekly;
  late bool _searchPastDay;
  String? _timeZone;
  String? _error;
  bool _saving = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final routine = widget.routine;
    final location = widget.newsLocation;
    final t = L.of(context);
    if (routine != null) {
      _title.text = routine.title;
      _prompt.text = routine.prompt;
      _search.text = routine.searchQuery ?? '';
    } else if (location != null) {
      _title.text = t.assistantRoutinesNews;
      _prompt.text = t.assistantRoutinesNewsPrompt(location);
      _search.text = t.assistantRoutinesNewsQuery(location);
    }
    final now = DateTime.now();
    _time = TimeOfDay(hour: routine?.hour ?? 8, minute: routine?.minute ?? 0);
    _weekday = routine?.weekday ?? now.weekday;
    _weekly = routine?.weekday != null;
    _timeZone =
        routine?.timeZone ??
        widget.snapshot.timeZones
            .where((zone) => zone == now.timeZoneName)
            .firstOrNull;
    _searchPastDay = routine?.searchPastDay ?? (location != null);
  }

  @override
  void dispose() {
    _title.dispose();
    _prompt.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final query = _search.text.trim();
    try {
      await widget.api.save(
        id: widget.routine?.id,
        title: _title.text.trim(),
        prompt: _prompt.text.trim(),
        hour: _time.hour,
        minute: _time.minute,
        timeZone: _timeZone!,
        weekday: _weekly ? _weekday : null,
        enabled: widget.routine?.enabled ?? true,
        searchQuery: query.isEmpty ? null : query,
        searchPastDay: query.isNotEmpty && _searchPastDay,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _saveError(L.of(context), error);
          _saving = false;
        });
      }
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _time);
    if (time != null && mounted) setState(() => _time = time);
  }

  Future<void> _pickZone(FormFieldState<String> field) async {
    final zone = await showDialog<String>(
      context: context,
      builder: (context) => _TimeZonePicker(
        timeZones: widget.snapshot.timeZones,
        selected: _timeZone,
      ),
    );
    if (zone != null && mounted) {
      setState(() => _timeZone = zone);
      field.didChange(zone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final searchEnabled =
        widget.snapshot.webSearchAvailable ||
        widget.routine?.searchQuery != null;
    final weekdays = List.generate(
      7,
      (i) =>
          (i + MaterialLocalizations.of(context).firstDayOfWeekIndex + 6) % 7 +
          1,
    );
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(
          widget.routine == null
              ? t.assistantRoutinesNew
              : t.assistantRoutinesEdit,
        ),
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: InputDecoration(labelText: t.commonName),
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  maxLength: 100,
                  validator: (value) => _requiredText(t, value),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _prompt,
                  decoration: InputDecoration(
                    labelText: t.assistantRoutinesPrompt,
                  ),
                  enabled: !_saving,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 4000,
                  validator: (value) => _requiredText(t, value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<bool>(
                  initialValue: _weekly,
                  decoration: InputDecoration(
                    labelText: t.assistantRoutinesRepeat,
                  ),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _weekly = value!),
                  items: [
                    DropdownMenuItem(
                      value: false,
                      child: Text(t.assistantRoutinesDaily),
                    ),
                    DropdownMenuItem(
                      value: true,
                      child: Text(t.assistantRoutinesWeekly),
                    ),
                  ],
                ),
                if (_weekly) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _weekday,
                    decoration: InputDecoration(
                      labelText: t.assistantRoutinesDay,
                    ),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _weekday = value!),
                    items: [
                      for (final day in weekdays)
                        DropdownMenuItem(
                          value: day,
                          child: Text(_weekdayLabel(context, day)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                _PickerField(
                  label: t.commonTime,
                  value: _time.format(context),
                  icon: Icons.schedule_rounded,
                  onPressed: _saving ? null : _pickTime,
                ),
                const SizedBox(height: 12),
                FormField<String>(
                  initialValue: _timeZone,
                  validator: (zone) => _requiredText(t, zone),
                  builder: (field) => _PickerField(
                    label: t.assistantRoutinesTimeZone,
                    value: field.value,
                    icon: Icons.public_rounded,
                    error: field.errorText,
                    onPressed: _saving ? null : () => _pickZone(field),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: t.assistantRoutinesWebSearch,
                    helperText: widget.snapshot.webSearchAvailable
                        ? t.assistantRoutinesSearchAllowance
                        : t.assistantRoutinesSearchUnavailable,
                    helperMaxLines: 2,
                  ),
                  enabled: !_saving && searchEnabled,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                ),
                if (_search.text.trim().isNotEmpty)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _searchPastDay,
                    onChanged: _saving || !searchEnabled
                        ? null
                        : (value) => setState(() => _searchPastDay = value!),
                    title: Text(t.assistantRoutinesSearchPastDay),
                  ),
                if (_error case final error?)
                  Text(error, style: TextStyle(color: context.luma.danger)),
                if (_saving) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(t.commonSave),
          ),
        ],
      ),
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onPressed,
    this.error,
  });

  final String label;
  final String? value;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          enabled: onPressed != null,
          errorText: error,
          suffixIcon: Icon(icon),
        ),
        child: Text(value ?? '', overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _NewsLocationDialog extends StatefulWidget {
  const _NewsLocationDialog();

  @override
  State<_NewsLocationDialog> createState() => _NewsLocationDialogState();
}

class _NewsLocationDialogState extends State<_NewsLocationDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _continue() {
    final location = _controller.text.trim();
    if (location.isNotEmpty) Navigator.pop(context, location);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.assistantRoutinesNews),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(labelText: t.assistantRoutinesLocation),
        onSubmitted: (_) => _continue(),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty ? null : _continue,
          child: Text(t.commonContinue),
        ),
      ],
    );
  }
}

class _TimeZonePicker extends StatefulWidget {
  const _TimeZonePicker({required this.timeZones, required this.selected});

  final List<String> timeZones;
  final String? selected;

  @override
  State<_TimeZonePicker> createState() => _TimeZonePickerState();
}

class _TimeZonePickerState extends State<_TimeZonePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final matches = [
      for (final zone in widget.timeZones)
        if (zone.toLowerCase().replaceAll('_', ' ').contains(_query)) zone,
    ];
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        labelText: t.assistantRoutinesFindZone,
                      ),
                      onChanged: (value) => setState(
                        () => _query = value.trim().toLowerCase().replaceAll(
                          '_',
                          ' ',
                        ),
                      ),
                      onSubmitted: (_) {
                        if (matches.length == 1) {
                          Navigator.pop(context, matches.single);
                        }
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: t.commonClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: matches.isEmpty
                    ? Center(child: Text(t.commonNoResults))
                    : ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final zone = matches[index];
                          return ListTile(
                            title: Text(zone.replaceAll('_', ' ')),
                            selected: zone == widget.selected,
                            onTap: () => Navigator.pop(context, zone),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? _requiredText(L t, String? value) =>
    value == null || value.trim().isEmpty ? t.commonRequired : null;

String _weekdayLabel(BuildContext context, int weekday) => DateFormat.EEEE(
  Localizations.localeOf(context).toLanguageTag(),
).dateSymbols.WEEKDAYS[weekday % 7];

String _formatInstant(BuildContext context, DateTime value) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final local = value.toLocal();
  return '${DateFormat.yMMMd(locale).add_jm().format(local)} ${local.timeZoneName}';
}

String _saveError(L t, Object error) => switch (error) {
  AssistantRoutinesException(code: 'routine_limit') => t.assistantRoutinesLimit,
  AssistantRoutinesException(code: 'web_search_unavailable') =>
    t.assistantRoutinesSearchUnavailable,
  _ => t.assistantRoutinesSaveFailed,
};

String _runError(L t, String error) => switch (error) {
  'usage_limit' => t.assistantRoutinesUsageLimit,
  'web_search_unavailable' => t.assistantRoutinesSearchUnavailable,
  'assistant_unavailable' => t.assistantRoutinesAssistantUnavailable,
  'interrupted' => t.assistantRoutinesInterrupted,
  'empty_response' => t.assistantRoutinesEmptyResponse,
  _ => t.assistantRoutinesRunFailed,
};
