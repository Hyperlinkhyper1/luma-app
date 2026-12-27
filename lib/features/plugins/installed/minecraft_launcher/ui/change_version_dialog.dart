import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/library_view.dart';
import '../logic/loader_versions.dart';
import '../logic/piston_meta_client.dart';
import '../logic/version_change.dart';
import '../logic/version_plan.dart';
import '../minecraft_launcher_repository.dart';
import 'instance_actions.dart';
import 'version_review.dart';

/// Moves an existing instance to another Minecraft version, loader or
/// loader build. First comes the choice of version, then what that means for
/// its mods and worlds, and only then does anything change.
Future<void> showChangeVersionDialog(
  BuildContext context, {
  required MinecraftLauncherRepository repository,
  required McInstance instance,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final t = L.of(context);
  if (ActiveLaunchRegistry.instance.isRunning(instance.id)) {
    messenger.showSnackBar(
      SnackBar(content: Text(t.mcLauncherCloseGameFirst)),
    );
    return;
  }
  try {
    await VersionChange.recover(repository, instance.id);
    instance = await repository.watchInstance(instance.id).first ?? instance;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  if (!context.mounted) return;
  final version = await showDialog<String>(
    context: context,
    builder: (_) =>
        _ChangeVersionDialog(repository: repository, instance: instance),
  );
  if (version == null) return;
  messenger.showSnackBar(
    SnackBar(content: Text(t.mcVersionDone(instance.name, version))),
  );
}

class _ChangeVersionDialog extends StatefulWidget {
  const _ChangeVersionDialog({
    required this.repository,
    required this.instance,
  });
  final MinecraftLauncherRepository repository;
  final McInstance instance;

  @override
  State<_ChangeVersionDialog> createState() => _ChangeVersionDialogState();
}

class _ChangeVersionDialogState extends State<_ChangeVersionDialog> {
  List<VersionManifestEntry>? _versions;
  bool _snapshots = false;
  late String _version = widget.instance.versionId;
  late String _loader = widget.instance.loader;
  List<String>? _builds;
  String? _build;
  String? _error;
  int _request = 0;

  /// The version being looked at, once the choice is made.
  VersionTarget? _target;

  @override
  void initState() {
    super.initState();
    _loadVersions();
    _loadBuilds();
  }

  Future<void> _loadVersions() async {
    try {
      final manifest = await PistonMetaClient.instance.fetchManifest();
      if (!mounted) return;
      setState(() {
        _versions = manifest.versions;
        _snapshots = manifest.versions.any(
          (v) => v.id == _version && !v.isRelease,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _loadBuilds() async {
    final request = ++_request;
    setState(() {
      _builds = null;
      _build = null;
      _error = null;
    });
    if (_loader == 'vanilla') return;
    try {
      final builds = await fetchLoaderVersions(_loader, _version);
      if (!mounted || request != _request) return;
      final current = widget.instance.loaderVersion;
      final unchanged =
          _loader == widget.instance.loader &&
          _version == widget.instance.versionId;
      setState(() {
        _builds = unchanged && current != null && !builds.contains(current)
            ? [current, ...builds]
            : builds;
        _build = unchanged && current != null ? current : builds.firstOrNull;
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    }
  }

  Future<void> _next() async {
    final target = VersionTarget(
      versionId: _version,
      loader: _loader,
      loaderVersion: _loader == 'vanilla' ? null : _build,
    );
    if (_version != widget.instance.versionId ||
        _loader != widget.instance.loader) {
      setState(() => _target = target);
      return;
    }
    // Another build of the same loader runs the same mods.
    await widget.repository.changeVersion(
      widget.instance.id,
      versionId: _version,
      loader: _loader,
      loaderVersion: target.loaderVersion,
    );
    if (mounted) Navigator.pop(context, _version);
  }

  @override
  Widget build(BuildContext context) {
    if (_target case final target?) {
      return VersionReview(
        repository: widget.repository,
        instance: widget.instance,
        target: target,
        releases: {
          for (final v in _versions ?? const <VersionManifestEntry>[])
            v.id: v.releaseTime,
        },
        onBack: () => setState(() => _target = null),
      );
    }
    final luma = context.luma;
    final t = L.of(context);
    final versions = _versions;
    final shown = [
      for (final v in versions ?? const <VersionManifestEntry>[])
        if (_snapshots || v.isRelease || v.id == _version) v.id,
    ];
    if (!shown.contains(_version)) shown.insert(0, _version);
    final builds = _builds;
    final ready = _loader == 'vanilla' || _build != null;
    final changed =
        _version != widget.instance.versionId ||
        _loader != widget.instance.loader ||
        (_loader != 'vanilla' && _build != widget.instance.loaderVersion);
    final label = TextStyle(
      color: luma.textSecondary,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return AlertDialog(
      title: Text(t.mcLauncherVersionAndLoader),
      content: SizedBox(
        width: lumaDialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(t.minecraftLauncherVersion, style: label),
                  ),
                  Text(
                    t.minecraftLauncherShowSnapshots,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                  Switch(
                    value: _snapshots,
                    onChanged: versions == null
                        ? null
                        : (v) => setState(() => _snapshots = v),
                  ),
                ],
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('$_snapshots ${versions?.length}'),
                initialValue: _version,
                isExpanded: true,
                menuMaxHeight: 360,
                items: [
                  for (final id in shown)
                    DropdownMenuItem(value: id, child: Text(id)),
                ],
                onChanged: versions == null
                    ? null
                    : (value) {
                        if (value == null || value == _version) return;
                        _version = value;
                        _loadBuilds();
                      },
              ),
              const SizedBox(height: 16),
              Text(t.minecraftLauncherModLoader, style: label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final loader in const ['vanilla', ...modLoaders])
                    McChip(
                      label: loaderDisplayName(loader),
                      selected: _loader == loader,
                      onTap: () {
                        if (_loader == loader) return;
                        _loader = loader;
                        _loadBuilds();
                      },
                    ),
                ],
              ),
              if (_loader != 'vanilla') ...[
                const SizedBox(height: 16),
                Text(
                  t.minecraftLauncherLoaderVersion(loaderDisplayName(_loader)),
                  style: label,
                ),
                const SizedBox(height: 8),
                if (builds == null && _error == null)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (builds != null && builds.isEmpty)
                  Text(
                    t.minecraftLauncherNoLoaderBuilds(
                      loaderDisplayName(_loader),
                      _version,
                    ),
                    style: TextStyle(color: luma.danger, fontSize: 13),
                  )
                else if (builds != null)
                  DropdownButtonFormField<String>(
                    key: ValueKey('$_loader $_version'),
                    initialValue: _build,
                    isExpanded: true,
                    menuMaxHeight: 360,
                    items: [
                      for (final build in builds)
                        DropdownMenuItem(value: build, child: Text(build)),
                    ],
                    onChanged: (value) => setState(() => _build = value),
                  ),
              ],
              if (_error case final String error) ...[
                const SizedBox(height: 12),
                Text(error, style: TextStyle(color: luma.danger, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              Text(
                t.mcVersionIntro,
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 12.5,
                  height: 1.4,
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
          onPressed: ready && changed ? _next : null,
          child: Text(t.commonContinue),
        ),
      ],
    );
  }
}
