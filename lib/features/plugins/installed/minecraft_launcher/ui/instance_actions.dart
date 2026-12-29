import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/instance_duplicator.dart';
import '../logic/jump_in.dart';
import '../logic/launcher_storage.dart';
import '../logic/mc_paths.dart';
import '../logic/modpack_exporter.dart';
import '../logic/other_launchers/hand_over.dart';
import '../logic/version_change.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';

/// Shows the folder the game runs in, which for a linked instance is the
/// other launcher's.
Future<void> openInstanceFolder(
  BuildContext context,
  McInstance instance,
) async {
  try {
    final dir = await McPaths.instanceDir(instance.id);
    await Process.run('explorer', [dir.path]);
  } on LinkedFolderMissingException catch (e) {
    if (context.mounted) _say(context, '$e');
  }
}

/// Name, library group and notes of an instance.
Future<void> editInstanceDetails(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
) async {
  final groups = await repository.instanceGroups();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _EditInstanceDialog(
      instance: instance,
      repository: repository,
      groups: groups,
    ),
  );
}

class _EditInstanceDialog extends StatefulWidget {
  const _EditInstanceDialog({
    required this.instance,
    required this.repository,
    required this.groups,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final List<String> groups;

  @override
  State<_EditInstanceDialog> createState() => _EditInstanceDialogState();
}

class _EditInstanceDialogState extends State<_EditInstanceDialog> {
  late final _name = TextEditingController(text: widget.instance.name);
  late final _group = TextEditingController(
    text: widget.instance.groupName ?? '',
  );
  late final _notes = TextEditingController(text: widget.instance.notes ?? '');

  @override
  void dispose() {
    _name.dispose();
    _group.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await widget.repository.updateInstanceSettings(
      widget.instance.id,
      name: name,
      groupName: _group.text,
      notes: _notes.text,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.mcLauncherEditInstance),
      content: SizedBox(
        width: lumaDialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: t.commonName,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _group,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: t.mcLauncherGroupLabel,
                  hintText: t.mcLauncherGroupHint,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (widget.groups.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final group in widget.groups)
                      McChip(
                        label: group,
                        selected: _group.text.trim() == group,
                        onTap: () => setState(
                          () => _group.text = _group.text.trim() == group
                              ? ''
                              : group,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _notes,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: t.commonNotes,
                  hintText: t.mcLauncherNotesHint,
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        TextButton(
          onPressed: _name.text.trim().isEmpty ? null : _save,
          child: Text(t.commonSave),
        ),
      ],
    );
  }
}

/// Copies an instance after asking for a name and whether to take its
/// worlds along, then opens the copy.
Future<void> duplicateInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
) async {
  final t = L.of(context);
  final navigator = Navigator.of(context);
  if (ActiveLaunchRegistry.instance.isRunning(instance.id)) {
    _say(context, t.mcLauncherCloseGameFirst);
    return;
  }
  final choice = await showDialog<({String name, bool worlds})>(
    context: context,
    builder: (_) => _DuplicateDialog(name: t.mcLauncherCopyOf(instance.name)),
  );
  if (choice == null || !context.mounted) return;
  final id = await runModpackImport(
    context,
    (onStatus) => InstanceDuplicator.duplicate(
      repository: repository,
      source: instance,
      name: choice.name,
      includeWorlds: choice.worlds,
      onStatus: onStatus,
    ),
    title: t.mcLauncherDuplicating(instance.name),
  );
  if (id == null) return;
  final copy = await repository.watchInstance(id).first;
  if (copy == null || !navigator.mounted) return;
  navigator.popUntil((route) => route.isFirst);
  unawaited(navigator.push(instancePageRoute(copy)));
}

class _DuplicateDialog extends StatefulWidget {
  const _DuplicateDialog({required this.name});
  final String name;

  @override
  State<_DuplicateDialog> createState() => _DuplicateDialogState();
}

class _DuplicateDialogState extends State<_DuplicateDialog> {
  late final _name = TextEditingController(
    text: widget.name.characters.take(110).toString(),
  );
  bool _worlds = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.mcLauncherDuplicateInstance),
      content: SizedBox(
        width: lumaDialogWidth(context, 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: t.commonName,
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _worlds,
              onChanged: (v) => setState(() => _worlds = v ?? true),
              title: Text(t.mcLauncherCopyWorlds),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        TextButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, (
                  name: _name.text.trim(),
                  worlds: _worlds,
                )),
          child: Text(t.mcLauncherDuplicate),
        ),
      ],
    );
  }
}

Future<void> exportInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
) async {
  final t = L.of(context);
  final path = await FilePicker.saveFile(
    dialogTitle: t.mcLauncherExportModpackTitle,
    fileName: '${instance.name}.mrpack',
    type: FileType.custom,
    allowedExtensions: ['mrpack'],
  );
  if (path == null) return;
  try {
    await ModpackExporter.exportInstance(
      repository: repository,
      instance: instance,
      destPath: path,
    );
    if (context.mounted) _say(context, t.mcLauncherExportedTo(path));
  } catch (e) {
    if (context.mounted) _say(context, '$e');
  }
}

/// Takes [instance] out of the library and returns whether luma's own folder
/// for it may be erased. For a linked one that normally holds only logs, the
/// icon and natives. But after a move that was cut off part of the worlds are
/// in it, and the player was told that those stay.
Future<bool> forgetInstance(
  MinecraftLauncherRepository repository,
  McInstance instance, {
  required bool files,
}) async {
  await VersionChange.recover(repository, instance.id);
  final now = await repository.watchInstance(instance.id).first;
  final setAside = await LauncherHandOver.hasSetAside(instance.id);
  await repository.deleteInstance(instance.id);
  return files || now?.linkedDir != null && !setAside;
}

/// Removes an instance from the library, and its folder too only when that
/// box is ticked. A linked folder belongs to another launcher, so there the
/// box is missing. Returns whether the instance was deleted.
Future<bool> confirmDeleteInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
) async {
  final t = L.of(context);
  if (ActiveLaunchRegistry.instance.isRunning(instance.id)) {
    _say(context, t.mcLauncherCloseGameFirst);
    return false;
  }
  final linkedDir = instance.linkedDir;
  var files = false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(t.mcLauncherDeleteInstanceTitle(instance.name)),
        content: SizedBox(
          width: lumaDialogWidth(context, 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                linkedDir != null
                    ? t.mcLauncherDeleteLinkedBody(linkedDir)
                    : files
                    ? t.mcLauncherDeleteFilesWarning
                    : t.mcLauncherDeleteInstanceBody,
                style: files ? TextStyle(color: context.luma.danger) : null,
              ),
              if (linkedDir == null) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: files,
                  onChanged: (v) => setState(() => files = v ?? false),
                  title: Text(t.mcLauncherDeleteFilesToo),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.commonDelete),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true) return false;
  final bool erase;
  try {
    erase = await forgetInstance(repository, instance, files: files);
  } catch (e) {
    if (context.mounted) _say(context, '$e');
    return false;
  }
  unawaited(JumpIn.forgetInstance(instance.id).catchError((_) {}));
  if (erase) {
    try {
      await LauncherStorage.deleteInstanceFiles(instance.id);
    } catch (e) {
      if (context.mounted) _say(context, '$e');
    }
  }
  return true;
}

void _say(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));

/// A small rounded choice, tinted in the play colour when picked.
class McChip extends StatelessWidget {
  const McChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return Material(
      color: selected
          ? brand.fill.withValues(alpha: 0.14)
          : luma.surfaceHover.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? brand.fill : luma.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
