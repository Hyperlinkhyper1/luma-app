import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/curseforge_api_client.dart';
import '../logic/file_tree.dart';
import '../logic/launcher_prefs.dart';
import '../logic/launcher_storage.dart';
import '../logic/library_view.dart';
import '../logic/luma_client.dart';
import '../logic/mc_paths.dart';
import '../logic/other_launchers/installed_launchers.dart';
import '../logic/other_launchers/other_launcher.dart';
import '../logic/shared_game_settings.dart';
import '../minecraft_launcher_scope.dart';

import 'curseforge_key_dialog.dart';
import 'instance_actions.dart';
import 'launch_options_form.dart';
import 'launcher_kit.dart';
import 'other_launcher_hand_off.dart';
import 'stats_import_dialog.dart';

/// The launcher's own settings: what new instances start with, what luma's
/// window does while playing, disk space, Java runtimes and CurseForge.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _prefs = LauncherPrefsStore.instance;
  bool _prefsLoaded = false;
  List<OtherLauncher> _launchers = const [];
  bool _hasCurseForgeKey = false;
  LauncherStorage? _storage;
  bool _cleaning = false;
  SharedSettingsSummary _sharedSummary = SharedSettingsSummary.empty;
  bool _sharedBusy = false;

  @override
  void initState() {
    super.initState();
    _prefs.load().then((_) {
      if (mounted) setState(() => _prefsLoaded = true);
    });
    InstalledLaunchers.all().then((launchers) {
      if (mounted) setState(() => _launchers = launchers);
    }).ignore();
    CurseForgeApiClient.instance.hasKey().then((hasKey) {
      if (mounted) setState(() => _hasCurseForgeKey = hasKey);
    }).ignore();
    SharedGameSettings.changes.addListener(_loadSharedSummary);
    _loadSharedSummary();
    _measure();
  }

  @override
  void dispose() {
    SharedGameSettings.changes.removeListener(_loadSharedSummary);
    super.dispose();
  }

  Future<void> _loadSharedSummary() async {
    try {
      final summary = await SharedGameSettings.summary();
      if (mounted) setState(() => _sharedSummary = summary);
    } catch (_) {
      // Leave the previous counts in place if the file is busy.
    }
  }

  Future<Set<String>> _instanceIds() async => {
    for (final instance in await MinecraftLauncherScope.read(
      context,
    ).watchInstances().first)
      instance.id,
  };

  Future<void> _measure() async {
    try {
      final storage = await LauncherStorage.measure(await _instanceIds());
      if (mounted) setState(() => _storage = storage);
    } catch (_) {
      // The card keeps its spinner; nothing else here needs the sizes.
    }
  }

  Future<void> _clean({
    required String title,
    required String body,
    required Future<void> Function() run,
  }) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (ActiveLaunchRegistry.instance.runningIds.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.mcLauncherCloseGameFirst)),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: lumaDialogWidth(context, 400),
          child: Text(body),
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
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cleaning = true);
    try {
      await run();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
    await _measure();
    if (mounted) setState(() => _cleaning = false);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return SmoothScroll(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          Text(
            t.commonSettings,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          if (_prefsLoaded) ...[
            ListenableBuilder(
              listenable: _prefs,
              builder: (context, _) => _playWithCard(t),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _prefs,
              builder: (context, _) => _clientCard(t),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _prefs,
              builder: (context, _) => _sharedSettingsCard(luma, t),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _prefs,
              builder: (context, _) => _keyArtCard(t),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: _prefs,
              builder: (context, _) => _windowCard(t),
            ),
            const SizedBox(height: 12),
            _Card(
              title: t.mcSettingsDefaults,
              subtitle: t.mcSettingsDefaultsHint,
              child: ListenableBuilder(
                listenable: _prefs,
                builder: (context, _) => LaunchOptionsForm(
                  initial: LaunchOptions.ofPrefs(_prefs.value),
                  onChanged: (options) => _prefs.save(
                    _prefs.value.copyWith(
                      minMemoryMb: options.minMemoryMb,
                      maxMemoryMb: options.maxMemoryMb,
                      resolutionWidth: options.width,
                      resolutionHeight: options.height,
                      fullscreen: options.fullscreen,
                      jvmArgs: options.jvmArgs,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _Card(
            title: t.mcStatsOtherLaunchers,
            subtitle: t.mcStatsImportHint,
            child: McButtonWrap(
              children: [
                LumaGhostButton(
                  label: t.mcStatsImport,
                  icon: Icons.download_rounded,
                  onTap: () => showStatsImportDialog(
                    context,
                    MinecraftLauncherScope.read(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _storageCard(luma, t),
          const SizedBox(height: 12),
          _runtimesCard(luma, t),
          const SizedBox(height: 12),
          _curseForgeCard(t),
        ],
      ),
    );
  }

  Widget _playWithCard(L t) {
    final luma = context.luma;
    final chosen = _prefs.value.playWith;
    final choices = {
      PlayWith.luma,
      PlayWith.officialLauncher,
      for (final launcher in _launchers) PlayWith.of(launcher.kind),
      // Still shown when that launcher has been uninstalled.
      chosen,
    };
    return _Card(
      title: t.mcPlayWithTitle,
      subtitle: t.mcPlayWithHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final choice in choices)
                McChip(
                  label: switch (choice) {
                    PlayWith.luma => 'luma',
                    PlayWith.officialLauncher => 'Minecraft Launcher',
                    _ => choice.other!.displayName,
                  },
                  selected: chosen == choice,
                  onTap: () => choosePlayWith(
                    context,
                    MinecraftLauncherScope.read(context),
                    choice,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            switch (chosen) {
              PlayWith.luma => t.mcPlayWithLumaHint,
              PlayWith.officialLauncher => t.mcPlayWithOfficialHint,
              PlayWith.modrinth => t.mcPlayWithWindowHint(
                chosen.other!.displayName,
              ),
              PlayWith.curseForge => t.mcPlayWithByHandHint(
                chosen.other!.displayName,
              ),
              _ => t.mcPlayWithHiddenHint(chosen.other!.displayName),
            },
            style: TextStyle(color: luma.textMuted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _clientCard(L t) {
    final prefs = _prefs.value;
    return _Card(
      title: t.mcClientTitle,
      subtitle: t.mcClientHint(LumaClient.versions),
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.mcClientUse),
          value: prefs.lumaClient,
          onChanged: (v) => _prefs.save(prefs.copyWith(lumaClient: v)),
        ),
      ),
    );
  }

  Future<void> _copySharedFromInstance() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = MinecraftLauncherScope.read(context);
    final instances = await repository.watchInstances().first;
    final available = <McInstance>[];
    for (final instance in instances) {
      if (await SharedGameSettings.instanceHasSettings(instance.id)) {
        available.add(instance);
      }
    }
    if (!mounted) return;
    if (available.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.mcSharedSettingsNoInstances)),
      );
      return;
    }
    final picked = await showDialog<McInstance>(
      context: context,
      builder: (dialogContext) {
        final luma = dialogContext.luma;
        return AlertDialog(
          title: Text(t.mcSharedSettingsCopyTitle),
          content: SizedBox(
            width: lumaDialogWidth(dialogContext, 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.mcSharedSettingsCopyHint,
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: available.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (_, index) {
                      final instance = available[index];
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading: McInstanceIcon(
                          instance: instance,
                          size: 36,
                          radius: 8,
                        ),
                        title: Text(
                          instance.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          instanceSubtitle(instance),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(dialogContext, instance),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(t.commonCancel),
            ),
          ],
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() => _sharedBusy = true);
    try {
      final dir = await McPaths.instanceDir(picked.id);
      final prefs = _prefs.value;
      final summary = await SharedGameSettings.copyFromInstance(
        instanceDir: dir,
        includeKeybinds: prefs.shareKeybinds,
        includeGeneral: prefs.shareGameSettings,
      );
      if (mounted) {
        setState(() => _sharedSummary = summary);
        messenger.showSnackBar(
          SnackBar(content: Text(t.mcSharedSettingsCopied(picked.name))),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _sharedBusy = false);
    }
  }

  Future<void> _applySharedToAll() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = MinecraftLauncherScope.read(context);
    setState(() => _sharedBusy = true);
    try {
      final instances = await repository.watchInstances().first;
      final count = await SharedGameSettings.applyToAllInstances(
        instances: instances,
        prefs: _prefs.value,
        skipInstanceIds: ActiveLaunchRegistry.instance.runningIds.toSet(),
      );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(t.mcSharedSettingsApplied(count))),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _sharedBusy = false);
    }
  }

  Future<void> _clearSharedSettings() async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcSharedSettingsClearConfirm),
        content: SizedBox(
          width: lumaDialogWidth(context, 400),
          child: Text(t.mcSharedSettingsClearConfirmBody),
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
    );
    if (confirmed != true || !mounted) return;
    setState(() => _sharedBusy = true);
    try {
      await SharedGameSettings.clear();
      if (mounted) setState(() => _sharedSummary = SharedSettingsSummary.empty);
    } finally {
      if (mounted) setState(() => _sharedBusy = false);
    }
  }

  Widget _sharedSettingsCard(LumaPalette luma, L t) {
    final prefs = _prefs.value;
    final hasAny = prefs.hasSharedSettings;
    final summary = _sharedSummary;
    return _Card(
      title: t.mcSharedSettingsTitle,
      subtitle: t.mcSharedSettingsHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.mcSharedKeybinds),
                  subtitle: Text(
                    t.mcSharedKeybindsHint,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                  value: prefs.shareKeybinds,
                  onChanged: (v) =>
                      _prefs.save(prefs.copyWith(shareKeybinds: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.mcSharedGeneral),
                  subtitle: Text(
                    t.mcSharedGeneralHint,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                  value: prefs.shareGameSettings,
                  onChanged: (v) =>
                      _prefs.save(prefs.copyWith(shareGameSettings: v)),
                ),
              ],
            ),
          ),
          if (hasAny || !summary.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              summary.isEmpty
                  ? t.mcSharedSettingsEmpty
                  : t.mcSharedSettingsSaved(
                      summary.keybindCount,
                      summary.generalSettingCount,
                    ),
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            McButtonWrap(
              children: [
                if (hasAny)
                  LumaGhostButton(
                    label: t.mcSharedSettingsCopyFrom,
                    icon: Icons.content_copy_rounded,
                    onTap: _sharedBusy ? null : _copySharedFromInstance,
                  ),
                if (hasAny && !summary.isEmpty)
                  LumaGhostButton(
                    label: t.mcSharedSettingsApplyAll,
                    icon: Icons.done_all_rounded,
                    onTap: _sharedBusy ? null : _applySharedToAll,
                  ),
                if (!summary.isEmpty)
                  LumaGhostButton(
                    label: t.mcSharedSettingsClear,
                    icon: Icons.delete_outline_rounded,
                    onTap: _sharedBusy ? null : _clearSharedSettings,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _keyArtCard(L t) {
    final prefs = _prefs.value;
    return _Card(
      title: t.mcKeyArtTitle,
      subtitle: t.mcKeyArtHint,
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.mcKeyArtUse),
          value: prefs.keyArt,
          onChanged: (v) => _prefs.save(prefs.copyWith(keyArt: v)),
        ),
      ),
    );
  }

  Widget _windowCard(L t) {
    final prefs = _prefs.value;
    return _Card(
      title: t.mcSettingsAfterLaunch,
      subtitle: t.mcSettingsAfterLaunchHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (choice, label) in [
                (AfterLaunch.keep, t.mcSettingsKeepOpen),
                (AfterLaunch.minimize, t.mcSettingsMinimize),
                (AfterLaunch.hide, t.mcSettingsHide),
              ])
                McChip(
                  label: label,
                  selected: prefs.afterLaunch == choice,
                  onTap: () => _prefs.save(prefs.copyWith(afterLaunch: choice)),
                ),
            ],
          ),
          if (prefs.afterLaunch != AfterLaunch.keep)
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t.mcSettingsReopen),
                value: prefs.reopenAfterGame,
                onChanged: (v) =>
                    _prefs.save(prefs.copyWith(reopenAfterGame: v)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _storageCard(LumaPalette luma, L t) {
    final storage = _storage;
    final leftover = storage?.leftovers.values.fold<int>(0, (a, b) => a + b);
    Widget row(String label, String hint, int bytes, {VoidCallback? onClear}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      hint,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatBytes(bytes),
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
              SizedBox(
                width: 48,
                child: onClear == null || bytes == 0
                    ? null
                    : IconButton(
                        tooltip: t.commonDelete,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: luma.textMuted,
                        ),
                        onPressed: _cleaning ? null : onClear,
                      ),
              ),
            ],
          ),
        );
    return _Card(
      title: t.mcSettingsStorage,
      subtitle: storage == null
          ? t.mcSettingsMeasuring
          : t.mcSettingsStorageTotal(formatBytes(storage.total)),
      child: storage == null || _cleaning
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
            )
          : Column(
              children: [
                row(
                  t.mcSettingsInstances,
                  t.mcSettingsInstancesHint,
                  storage.instances,
                ),
                row(
                  t.mcSettingsGameFiles,
                  t.mcSettingsGameFilesHint,
                  storage.gameFiles,
                  onClear: () => _clean(
                    title: t.mcSettingsGameFilesConfirm,
                    body: t.mcSettingsGameFilesConfirmBody,
                    run: LauncherStorage.clearGameFiles,
                  ),
                ),
                row(
                  t.mcSettingsLogs,
                  t.mcSettingsLogsHint,
                  storage.logs,
                  onClear: () => _clean(
                    title: t.mcSettingsLogsConfirm,
                    body: t.mcSettingsLogsConfirmBody,
                    run: () async =>
                        LauncherStorage.clearLogs(await _instanceIds()),
                  ),
                ),
                if (storage.leftovers.isNotEmpty)
                  row(
                    t.mcSettingsLeftovers,
                    t.mcSettingsLeftoversHint(
                      storage.leftovers.length,
                      storage.leftoverWorlds,
                    ),
                    leftover!,
                    onClear: () => _clean(
                      title: t.mcSettingsLeftoversConfirm,
                      body: t.mcSettingsLeftoversConfirmBody(
                        storage.leftovers.length,
                        storage.leftoverWorlds,
                      ),
                      run: () async => LauncherStorage.deleteLeftovers(
                        storage.leftovers.keys,
                        await _instanceIds(),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _runtimesCard(LumaPalette luma, L t) {
    final runtimes = _storage?.runtimes ?? const <String, int>{};
    final versions = runtimes.keys.toList()
      ..sort((a, b) => (int.tryParse(b) ?? 0).compareTo(int.tryParse(a) ?? 0));
    return _Card(
      title: t.mcLauncherJavaRuntimes,
      subtitle: t.mcLauncherRuntimesHint,
      child: versions.isEmpty
          ? Text(
              t.mcLauncherNoRuntimes,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final version in versions)
                  InputChip(
                    label: Text(
                      'Java $version · ${formatBytes(runtimes[version]!)}',
                    ),
                    labelStyle: TextStyle(
                      color: luma.accent,
                      fontWeight: FontWeight.w600,
                    ),
                    backgroundColor: luma.accentSubtle,
                    side: BorderSide.none,
                    deleteButtonTooltipMessage: t.commonDelete,
                    onDeleted: _cleaning
                        ? null
                        : () => _clean(
                            title: t.mcSettingsRuntimeConfirm(version),
                            body: t.mcSettingsRuntimeConfirmBody,
                            run: () => LauncherStorage.deleteRuntime(version),
                          ),
                  ),
              ],
            ),
    );
  }

  Future<void> _editCurseForgeKey() async {
    if (await showCurseForgeKeyDialog(context)) {
      if (mounted) setState(() => _hasCurseForgeKey = true);
    }
  }

  Future<void> _removeCurseForgeKey() async {
    await CurseForgeApiClient.instance.saveKey('');
    if (mounted) setState(() => _hasCurseForgeKey = false);
  }

  Widget _curseForgeCard(L t) => _Card(
    title: 'CurseForge',
    subtitle: _hasCurseForgeKey
        ? t.mcLauncherCurseForgeKeySaved
        : t.mcLauncherCurseForgeKeyAdd,
    child: McButtonWrap(
      children: [
        LumaPrimaryButton(
          label: _hasCurseForgeKey
              ? t.mcLauncherChangeApiKey
              : t.mcLauncherAddApiKey,
          icon: Icons.key_rounded,
          onTap: _editCurseForgeKey,
        ),
        if (_hasCurseForgeKey)
          LumaGhostButton(
            label: t.mcLauncherRemoveKey,
            icon: Icons.delete_outline_rounded,
            onTap: _removeCurseForgeKey,
          ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
