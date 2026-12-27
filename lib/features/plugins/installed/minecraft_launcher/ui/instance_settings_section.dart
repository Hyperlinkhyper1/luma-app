import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/launcher_prefs.dart';
import '../logic/library_view.dart';
import '../logic/luma_client.dart';
import '../logic/mc_paths.dart';
import '../minecraft_launcher_repository.dart';
import 'change_version_dialog.dart';
import 'instance_actions.dart';
import 'launch_options_form.dart';
import 'launcher_kit.dart';

/// The instance page's Settings tab: its icon and name, the Minecraft
/// version and loader, memory, window and Java.
class InstanceSettingsSection extends StatefulWidget {
  const InstanceSettingsSection({
    super.key,
    required this.instance,
    required this.repository,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<InstanceSettingsSection> createState() =>
      _InstanceSettingsSectionState();
}

class _InstanceSettingsSectionState extends State<InstanceSettingsSection> {
  late final _javaPath = TextEditingController(
    text: widget.instance.javaPath ?? '',
  );

  @override
  void initState() {
    super.initState();
    LauncherPrefsStore.instance.load().ignore();
  }

  @override
  void dispose() {
    _javaPath.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    final path = result?.files.single.path;
    if (path == null) return;
    final ownDir = await McPaths.ownDir(widget.instance.id);
    final ext = path.split('.').last;
    // A new name each time: images are cached by path, so overwriting the
    // old file would keep showing the old icon.
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final destPath =
        '${ownDir.path}${Platform.pathSeparator}icon-$stamp.$ext';
    await File(path).copy(destPath);
    final previous = widget.instance.iconPath;
    await widget.repository.updateInstanceSettings(
      widget.instance.id,
      iconPath: destPath,
    );
    if (previous != null && previous.startsWith(ownDir.path)) {
      try {
        await File(previous).delete();
      } on FileSystemException {
        // Already gone, or still being drawn.
      }
    }
  }

  Future<void> _pickJava() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['exe'],
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;
    _javaPath.text = path;
    unawaited(_saveJava(path));
  }

  Future<void> _saveJava(String path) => widget.repository
      .updateInstanceSettings(widget.instance.id, javaPath: path);

  Future<void> _changeVersion() => showChangeVersionDialog(
    context,
    repository: widget.repository,
    instance: widget.instance,
  );

  /// The Luma Client switch, or why this instance cannot have it.
  Widget _clientCard(L t, TextStyle title, TextStyle muted) {
    final store = LauncherPrefsStore.instance;
    final id = widget.instance.id;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final prefs = store.value;
        final reason = switch (LumaClient.fitOf(widget.instance)) {
          LumaClientFit.otherVersion => t.mcClientOtherVersion(
            LumaClient.versions,
          ),
          LumaClientFit.otherLoader => t.mcClientOtherLoader,
          LumaClientFit.oldLoader => t.mcClientOldLoader(
            LumaClient.oldestLoaders[LumaClient.releaseOf(
              widget.instance.versionId,
            )]!,
          ),
          LumaClientFit.ready when !prefs.lumaClient => t.mcClientOffEverywhere,
          LumaClientFit.ready => null,
        };
        return LumaCard(
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.mcClientTitle, style: title),
              subtitle: Text(reason ?? t.mcClientInstanceHint, style: muted),
              value: reason == null && prefs.usesLumaClient(id),
              onChanged: reason != null
                  ? null
                  : (on) => store.save(
                      prefs.copyWith(
                        lumaClientOff: on
                            ? ({...prefs.lumaClientOff}..remove(id))
                            : {...prefs.lumaClientOff, id},
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  /// Whether this instance shares launcher-wide keybinds and game settings.
  Widget _sharedSettingsCard(L t, TextStyle title, TextStyle muted) {
    final store = LauncherPrefsStore.instance;
    final id = widget.instance.id;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final prefs = store.value;
        final enabledGlobally = prefs.hasSharedSettings;
        final on = prefs.usesSharedSettings(id);
        final subtitle = !enabledGlobally
            ? t.mcClientOffEverywhere
            : !on
            ? t.mcSharedSettingsInstanceOff
            : prefs.shareKeybinds && prefs.shareGameSettings
            ? t.mcSharedSettingsInstanceBoth
            : prefs.shareKeybinds
            ? t.mcSharedSettingsInstanceKeys
            : t.mcSharedSettingsInstanceGeneral;
        return LumaCard(
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.mcSharedSettingsTitle, style: title),
              subtitle: Text(subtitle, style: muted),
              value: on,
              onChanged: !enabledGlobally
                  ? null
                  : (use) => store.save(
                      prefs.copyWith(
                        sharedSettingsOff: use
                            ? ({...prefs.sharedSettingsOff}..remove(id))
                            : {...prefs.sharedSettingsOff, id},
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final instance = widget.instance;
    final title = TextStyle(
      color: luma.textPrimary,
      fontWeight: FontWeight.w700,
    );
    final muted = TextStyle(color: luma.textMuted, fontSize: 12.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaCard(
          child: Wrap(
            spacing: 14,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  McInstanceIcon(instance: instance, size: 48, radius: 12),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          instance.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: title,
                        ),
                        Text(
                          instance.groupName ?? t.mcLauncherNoGroup,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              McButtonWrap(
                children: [
                  LumaGhostButton(
                    label: t.mcLauncherChangeIcon,
                    icon: Icons.image_outlined,
                    onTap: _pickIcon,
                  ),
                  LumaGhostButton(
                    label: t.commonEdit,
                    icon: Icons.edit_outlined,
                    onTap: () => editInstanceDetails(
                      context,
                      widget.repository,
                      instance,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LumaCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.mcLauncherVersionAndLoader, style: title),
                    Text(
                      [
                        instanceSubtitle(instance),
                        ?instance.loaderVersion,
                      ].join(' · '),
                      style: muted,
                    ),
                  ],
                ),
              ),
              LumaGhostButton(
                label: t.mcVersionChange,
                icon: Icons.swap_horiz_rounded,
                onTap: _changeVersion,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _clientCard(t, title, muted),
        const SizedBox(height: 12),
        _sharedSettingsCard(t, title, muted),
        const SizedBox(height: 12),
        LumaCard(
          child: LaunchOptionsForm(
            initial: LaunchOptions.of(instance),
            onChanged: (options) => widget.repository.updateInstanceSettings(
              instance.id,
              minMemoryMb: options.minMemoryMb,
              maxMemoryMb: options.maxMemoryMb,
              resolutionWidth: options.width,
              resolutionHeight: options.height,
              fullscreen: options.fullscreen,
              jvmArgs: options.jvmArgs,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LumaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.mcLauncherJavaOverride, style: title),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _javaPath,
                      decoration: InputDecoration(
                        hintText: t.mcLauncherJavaOverrideHint,
                      ),
                      onChanged: _saveJava,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: t.mcLauncherBrowseForJava,
                    icon: const Icon(Icons.folder_open_rounded),
                    onPressed: _pickJava,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
