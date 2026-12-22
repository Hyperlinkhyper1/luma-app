import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../chat_scope.dart';
import '../memory/assistant_memory_repository.dart';
import '../memory/assistant_memory_scope.dart';
import '../widgets/chat_markdown.dart';
import 'assistant_api_view.dart';
import 'assistant_data_controls.dart';
import 'assistant_memory_editor.dart';
import 'assistant_memory_map.dart';
import 'assistant_panels.dart';

enum _Section { chat, memory, user, api, data }

class AssistantSettingsView extends StatefulWidget {
  const AssistantSettingsView({
    super.key,
    this.openApi = false,
    this.openMemory = false,
    this.onOpenChat,
  });

  /// Opens on the API section instead of Chat.
  final bool openApi;

  /// Opens on the Memory section instead of Chat.
  final bool openMemory;
  final ValueChanged<int>? onOpenChat;

  @override
  State<AssistantSettingsView> createState() => _AssistantSettingsViewState();
}

class _AssistantSettingsViewState extends State<AssistantSettingsView> {
  final _search = TextEditingController();
  late _Section _section = widget.openApi
      ? _Section.api
      : widget.openMemory
      ? _Section.memory
      : _Section.chat;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AssistantMemoryScope.of(context);
    final sections = [
      (
        _Section.chat,
        Icons.chat_bubble_outline_rounded,
        t.assistantSettingsChat,
        [
          t.assistantSettingsLanguage,
          t.assistantSettingsFont,
          t.assistantSettingsTextSize,
        ],
      ),
      (
        _Section.memory,
        Icons.psychology_outlined,
        t.assistantSettingsMemory,
        [t.assistantMemoryUse, t.assistantMemoryAdd, t.assistantMemoryClear],
      ),
      (
        _Section.user,
        Icons.person_outline_rounded,
        t.assistantSettingsUser,
        [
          t.assistantProfileCallMe,
          t.assistantProfileOccupation,
          t.assistantProfileSummary,
          t.assistantProfileInstructions,
        ],
      ),
      (
        _Section.api,
        Icons.key_rounded,
        t.assistantSettingsApi,
        [t.assistantApiManage, t.assistantApiAddKey, t.assistantApiAddModel],
      ),
      (
        _Section.data,
        Icons.inventory_2_outlined,
        t.assistantSettingsDataControls,
        [
          t.assistantArchivedChats,
          t.assistantArchiveAllChats,
          t.assistantHistoryImport,
          t.assistantHistoryExport,
        ],
      ),
    ];
    final query = _search.text.trim().toLowerCase();
    final visible = sections.where((section) {
      final labels = [section.$3, ...section.$4];
      return labels.any((label) => label.toLowerCase().contains(query));
    }).toList();
    final section = visible.any((entry) => entry.$1 == _section)
        ? _section
        : visible.firstOrNull?.$1;
    final Widget content = switch (section) {
      _Section.chat => _ChatSection(repo: repo),
      _Section.memory => _MemorySection(repo: repo),
      _Section.user => _UserSection(repo: repo),
      _Section.api => _SectionScaffold(
        title: t.assistantSettingsApi,
        children: const [AssistantApiKeys()],
      ),
      _Section.data => AssistantDataControls(
        repository: ChatScope.of(context),
        onOpenChat: widget.onOpenChat,
      ),
      null => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            t.assistantSettingsNoResults,
            style: TextStyle(color: luma.textMuted),
          ),
        ),
      ),
    };
    final search = _SettingsSearch(
      controller: _search,
      onChanged: () => setState(() {}),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 56, 12),
                child: AssistantPanelTitle(t.assistantMenuSettings),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: search,
              ),
              if (visible.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: LumaSegmentedTabs(
                    tabs: [for (final entry in visible) entry.$3],
                    selectedIndex: visible.indexWhere(
                      (entry) => entry.$1 == section,
                    ),
                    onSelect: (i) => setState(() => _section = visible[i].$1),
                  ),
                ),
              Expanded(child: content),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 220,
              decoration: BoxDecoration(
                color: luma.rail,
                border: Border(right: BorderSide(color: luma.border)),
              ),
              padding: const EdgeInsets.fromLTRB(10, 22, 10, 12),
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Text(
                      t.assistantMenuSettings,
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                    child: search,
                  ),
                  for (final (id, icon, label, _) in visible)
                    _NavItem(
                      icon: icon,
                      label: label,
                      selected: id == section,
                      onTap: () => setState(() => _section = id),
                    ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        );
      },
    );
  }
}

class _SettingsSearch extends StatelessWidget {
  const _SettingsSearch({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      key: const ValueKey('assistant-settings-search'),
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: (_) => onChanged(),
      style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: luma.background,
        hintText: t.assistantSettingsSearch,
        hintStyle: TextStyle(color: luma.textSecondary, fontSize: 13.5),
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 18,
          color: luma.textSecondary,
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 36),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        enabledBorder: border(luma.border),
        focusedBorder: border(luma.accent),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: t.commonClear,
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 34,
          minHeight: 34,
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: selected ? luma.textPrimary : luma.textSecondary,
            backgroundColor: selected ? luma.surfaceHover : Colors.transparent,
            overlayColor: luma.accent,
            minimumSize: const Size(0, 38),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scrolling column every section sits in, with a heading.
class _SectionScaffold extends StatelessWidget {
  const _SectionScaffold({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 32),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 36),
          child: AssistantPanelTitle(title),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }
}

/// A setting: its name and explanation on the left, the control on the
/// right — or below, when there isn't room.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.description,
    required this.control,
  });

  final String title;
  final String description;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: TextStyle(color: luma.textMuted, fontSize: 13, height: 1.4),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 520
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [text, const SizedBox(height: 12), control],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 24),
                  control,
                ],
              ),
      ),
    );
  }
}

/// A row of connected choice buttons, like the Claude app's font picker.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.values,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.border),
      ),
      child: Wrap(
        children: [
          for (var i = 0; i < values.length; i++)
            GestureDetector(
              onTap: () => onSelect(values[i]),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: values[i] == selected
                        ? luma.surfaceHover
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: values[i] == selected
                          ? luma.textPrimary
                          : luma.textSecondary,
                      fontSize: 13,
                      fontWeight: values[i] == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChatSection extends StatelessWidget {
  const _ChatSection({required this.repo});

  final AssistantMemoryRepository repo;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return _SectionScaffold(
      title: t.assistantSettingsChat,
      children: [
        _SettingRow(
          title: t.assistantSettingsLanguage,
          description: t.assistantSettingsLanguageHint,
          control: Container(
            width: 260,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: luma.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: repo.languageCode,
                dropdownColor: luma.surface,
                borderRadius: BorderRadius.circular(10),
                style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
                items: [
                  for (final language in kAssistantLanguages)
                    DropdownMenuItem(
                      value: language.code,
                      child: Text(
                        language.code == 'auto'
                            ? t.assistantSettingsLanguageAuto
                            : language.nativeName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (code) {
                  if (code != null) repo.setLanguageCode(code);
                },
              ),
            ),
          ),
        ),
        _SettingRow(
          title: t.assistantSettingsFont,
          description: t.assistantSettingsFontHint,
          control: _Choice<ChatFont>(
            values: ChatFont.values,
            labels: [
              t.assistantFontSerif,
              t.assistantFontSans,
              t.assistantFontMono,
            ],
            selected: repo.font,
            onSelect: repo.setFont,
          ),
        ),
        _SettingRow(
          title: t.assistantSettingsTextSize,
          description: t.assistantSettingsTextSizeHint,
          control: _Choice<ChatTextSize>(
            values: ChatTextSize.values,
            labels: [
              t.assistantTextSmall,
              t.assistantTextMedium,
              t.assistantTextLarge,
            ],
            selected: repo.textSize,
            onSelect: repo.setTextSize,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          t.assistantSettingsPreview,
          style: TextStyle(color: luma.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: luma.surface.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: ChatMarkdown(source: t.assistantSettingsPreviewText),
        ),
      ],
    );
  }
}

class _MemorySection extends StatelessWidget {
  const _MemorySection({required this.repo});

  final AssistantMemoryRepository repo;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final groups = [
      (MemorySection.you, t.assistantMemoryYou),
      (MemorySection.topics, t.assistantMemoryTopics),
      (MemorySection.areas, t.assistantMemoryAreas),
    ];
    return _SectionScaffold(
      title: t.assistantSettingsMemory,
      children: [
        _SettingRow(
          title: t.assistantMemoryUse,
          description: t.assistantMemoryUseHint,
          control: Switch(
            value: repo.memoryEnabled,
            onChanged: repo.setMemoryEnabled,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final note = Row(
                children: [
                  Icon(Icons.cloud_outlined, size: 16, color: luma.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.assistantMemorySyncNote(
                        formatStorageBytes(repo.approximateBytes),
                      ),
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ),
                ],
              );
              final buttons = [
                if (repo.entries.isNotEmpty)
                  LumaGhostButton(
                    label: t.assistantMemoryAdvanced,
                    icon: Icons.account_tree_outlined,
                    onTap: () => showAssistantMemoryMap(context, repo: repo),
                  ),
                LumaGhostButton(
                  label: t.assistantMemoryAdd,
                  icon: Icons.add_rounded,
                  onTap: () => showAssistantMemoryEditor(context, repo: repo),
                ),
              ];
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    note,
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: buttons),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: note),
                  for (final button in buttons) ...[
                    const SizedBox(width: 8),
                    button,
                  ],
                ],
              );
            },
          ),
        ),
        if (repo.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: LumaEmptyState(
              icon: Icons.psychology_outlined,
              title: repo.locked
                  ? t.assistantMemoryLockedTitle
                  : t.assistantMemoryEmpty,
              subtitle: repo.locked
                  ? t.assistantMemoryLocked
                  : t.assistantMemoryEmptyHint,
            ),
          )
        else ...[
          for (final (section, label) in groups)
            if (repo.entriesIn(section).isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                child: Text(
                  label,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Divider(height: 1, color: luma.border),
              for (final entry in repo.entriesIn(section))
                _MemoryRow(
                  entry: entry,
                  onTap: () => showAssistantMemoryEditor(
                    context,
                    repo: repo,
                    entry: entry,
                  ),
                ),
            ],
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _confirmClear(context),
              style: TextButton.styleFrom(foregroundColor: luma.danger),
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: Text(t.assistantMemoryClear),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final luma = context.luma;
    final t = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: luma.border),
        ),
        title: Text(
          t.assistantMemoryClearTitle,
          style: TextStyle(color: luma.textPrimary),
        ),
        content: Text(
          t.assistantMemoryClearBody,
          style: TextStyle(color: luma.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
              style: TextStyle(color: luma.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              t.assistantMemoryClear,
              style: TextStyle(color: luma.danger),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await repo.clearMemory();
  }
}

/// One memory page, laid out like the Claude app's list: title, summary,
/// "Updated Aug 24".
class _MemoryRow extends StatefulWidget {
  const _MemoryRow({required this.entry, required this.onTap});

  final AssistantMemoryEntry entry;
  final VoidCallback onTap;

  @override
  State<_MemoryRow> createState() => _MemoryRowState();
}

class _MemoryRowState extends State<_MemoryRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final entry = widget.entry;
    final updated = t.assistantMemoryUpdated(
      DateFormat.MMMd(locale).format(entry.updatedAt),
    );
    final description = entry.description.isNotEmpty
        ? entry.description
        : entry.body.split('\n').first;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
          decoration: BoxDecoration(
            color: _hovering
                ? luma.surfaceHover.withValues(alpha: 0.4)
                : Colors.transparent,
            border: Border(bottom: BorderSide(color: luma.border)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final title = Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textPrimary, fontSize: 14),
              );
              final summary = Text(
                description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textSecondary, fontSize: 13.5),
              );
              final date = Text(
                updated,
                style: TextStyle(color: luma.textMuted, fontSize: 13),
              );
              if (constraints.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: title),
                        date,
                      ],
                    ),
                    const SizedBox(height: 3),
                    summary,
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 170, child: title),
                  const SizedBox(width: 16),
                  Expanded(child: summary),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 130,
                    child: Align(alignment: Alignment.centerLeft, child: date),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _UserSection extends StatefulWidget {
  const _UserSection({required this.repo});

  final AssistantMemoryRepository repo;

  @override
  State<_UserSection> createState() => _UserSectionState();
}

class _UserSectionState extends State<_UserSection> {
  late final _callMe = TextEditingController(text: widget.repo.profile.callMe);
  late final _occupation = TextEditingController(
    text: widget.repo.profile.occupation,
  );
  late final _summary = TextEditingController(
    text: widget.repo.profile.summary,
  );
  late final _instructions = TextEditingController(
    text: widget.repo.profile.instructions,
  );
  bool _saved = false;

  List<TextEditingController> get _all => [
    _callMe,
    _occupation,
    _summary,
    _instructions,
  ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty {
    final p = widget.repo.profile;
    return _callMe.text != p.callMe ||
        _occupation.text != p.occupation ||
        _summary.text != p.summary ||
        _instructions.text != p.instructions;
  }

  Future<void> _save() async {
    await widget.repo.setProfile(
      AssistantUserProfile(
        callMe: _callMe.text.trim(),
        occupation: _occupation.text.trim(),
        summary: _summary.text.trim(),
        instructions: _instructions.text.trim(),
      ),
    );
    if (mounted) setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return _SectionScaffold(
      title: t.assistantSettingsUser,
      children: [
        const SizedBox(height: 8),
        _Field(
          label: t.assistantProfileCallMe,
          hint: t.assistantProfileCallMeHint,
          controller: _callMe,
          onChanged: () => setState(() => _saved = false),
        ),
        _Field(
          label: t.assistantProfileOccupation,
          hint: t.assistantProfileOccupationHint,
          controller: _occupation,
          onChanged: () => setState(() => _saved = false),
        ),
        _Field(
          label: t.assistantProfileSummary,
          hint: t.assistantProfileSummaryHint,
          controller: _summary,
          lines: 4,
          onChanged: () => setState(() => _saved = false),
        ),
        _Field(
          label: t.assistantProfileInstructions,
          hint: t.assistantProfileInstructionsHint,
          controller: _instructions,
          lines: 4,
          onChanged: () => setState(() => _saved = false),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Opacity(
              opacity: _dirty ? 1 : 0.5,
              child: LumaPrimaryButton(
                label: t.assistantProfileSave,
                icon: Icons.check_rounded,
                onTap: () {
                  if (_dirty) _save();
                },
              ),
            ),
            if (_saved && !_dirty) ...[
              const SizedBox(width: 12),
              Text(
                t.assistantProfileSaved,
                style: TextStyle(color: context.luma.success, fontSize: 13),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    required this.onChanged,
    this.lines = 1,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 4,
            onChanged: (_) => onChanged(),
            style: TextStyle(color: luma.textPrimary, fontSize: 14),
            cursorColor: luma.accent,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: luma.textMuted, fontSize: 14),
              filled: true,
              fillColor: luma.surface,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: border(luma.border),
              enabledBorder: border(luma.border),
              focusedBorder: border(luma.accent),
            ),
          ),
        ],
      ),
    );
  }
}
