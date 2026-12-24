import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/world_level.dart';
import '../logic/world_reader.dart';
import 'launcher_kit.dart';
import 'world_actions.dart';

/// The settings of a world, what is known about it, and what can be done with
/// it as a whole.
class WorldManageSection extends StatelessWidget {
  const WorldManageSection({
    super.key,
    required this.world,
    required this.level,
    required this.onChange,
    required this.onAction,
  });

  final McWorldInfo world;

  /// Null while it is being read, or when it can't be.
  final WorldLevel? level;

  /// Null while another change is still being written.
  final void Function(Future<void> Function(WorldLevelFile file) change)?
  onChange;
  final void Function(WorldAction action) onAction;

  Future<void> _rename(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: world.name),
    );
    if (name == null || name.isEmpty || name == world.name) return;
    onChange?.call((file) => file.rename(name));
  }

  static String _size(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : bytes >= 1 << 20
      ? '${(bytes / (1 << 20)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).toStringAsFixed(0)} KB';

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final level = this.level;
    final change = onChange;
    final played = world.lastPlayed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaCard(
          child: Column(
            children: [
              _Row(
                title: t.commonName,
                detail: world.name,
                trailing: LumaGhostButton(
                  label: t.commonRename,
                  icon: Icons.edit_rounded,
                  onTap: level == null || change == null
                      ? null
                      : () => _rename(context),
                ),
              ),
              if (level?.gameType case final int mode)
                _Row(
                  title: t.mcWorldGameMode,
                  detail: t.mcWorldGameModeHint,
                  trailing: _Choice(
                    value: mode,
                    names: [
                      t.mcWorldModeSurvival,
                      t.mcWorldModeCreative,
                      t.mcWorldModeAdventure,
                      t.mcWorldModeSpectator,
                    ],
                    onChanged: change == null
                        ? null
                        : (v) => change((file) => file.setGameMode(v)),
                  ),
                ),
              if (level?.difficulty case final int difficulty)
                _Row(
                  title: t.mcWorldDifficulty,
                  detail: level!.hardcore
                      ? t.mcWorldHardcore
                      : level.difficultyLocked
                      ? t.mcWorldDifficultyLocked
                      : null,
                  trailing: _Choice(
                    value: difficulty,
                    names: [
                      t.mcWorldDifficultyPeaceful,
                      t.mcWorldDifficultyEasy,
                      t.mcWorldDifficultyNormal,
                      t.mcWorldDifficultyHard,
                    ],
                    onChanged:
                        change == null ||
                            level.hardcore ||
                            level.difficultyLocked
                        ? null
                        : (v) => change((file) => file.setDifficulty(v)),
                  ),
                ),
              if (level?.commands case final bool commands)
                _Row(
                  title: t.mcWorldCommands,
                  detail: t.mcWorldCommandsHint,
                  trailing: Switch(
                    value: commands,
                    onChanged: change == null
                        ? null
                        : (v) => change((file) => file.setCommands(v)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        McSectionTitle(t.mcWorldAbout),
        const SizedBox(height: 12),
        LumaCard(
          child: Column(
            children: [
              if (world.seed != null)
                _Row(
                  title: t.mcWorldSeedLabel,
                  detail: '${world.seed}',
                  trailing: IconButton(
                    tooltip: t.commonCopy,
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: luma.textSecondary,
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(
                        ClipboardData(text: '${world.seed}'),
                      );
                      messenger.showSnackBar(
                        SnackBar(content: Text(t.commonCopiedToClipboard)),
                      );
                    },
                  ),
                ),
              if (world.versionName case final version?)
                _Row(title: t.mcWorldVersion, detail: 'Minecraft $version'),
              if (played != null)
                _Row(
                  title: t.mcWorldLastPlayed,
                  detail: DateFormat.yMMMd(
                    Localizations.localeOf(context).toString(),
                  ).add_Hm().format(played),
                ),
              if (world.sizeBytes > 0)
                _Row(title: t.mcWorldSize, detail: _size(world.sizeBytes)),
              _Row(title: t.mcWorldFolder, detail: world.folderName),
            ],
          ),
        ),
        const SizedBox(height: 16),
        McButtonWrap(
          children: [
            for (final action in WorldAction.values)
              LumaGhostButton(
                label: action.label(t),
                icon: action.icon,
                onTap: () => onAction(action),
              ),
          ],
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.detail, this.trailing});
  final String title;
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail case final detail?) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 12),
            trailing,
          ],
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.value,
    required this.names,
    required this.onChanged,
  });
  final int value;
  final List<String> names;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return DropdownButton<int>(
      value: value >= 0 && value < names.length ? value : null,
      dropdownColor: luma.surface,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(12),
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: luma.textPrimary, fontSize: 14),
      items: [
        for (final (i, name) in names.indexed)
          DropdownMenuItem(value: i, child: Text(name)),
      ],
      onChanged: onChanged == null
          ? null
          : (v) {
              if (v != null && v != value) onChanged!(v);
            },
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});
  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.commonRename),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 200,
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        TextButton(onPressed: _done, child: Text(t.commonSave)),
      ],
    );
  }
}
