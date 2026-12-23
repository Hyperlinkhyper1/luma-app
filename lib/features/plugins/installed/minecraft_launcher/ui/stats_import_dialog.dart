import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/external_instance_import.dart';
import '../logic/external_play_stats.dart';
import '../minecraft_launcher_repository.dart';
import 'activity_page.dart';

/// Lets the user add the playtime other launchers recorded to luma's own
/// overall figures.
Future<void> showStatsImportDialog(
  BuildContext context,
  MinecraftLauncherRepository repository,
) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final seconds = await showDialog<int>(
    context: context,
    builder: (_) => StatsImportDialog(repository: repository),
  );
  if (seconds == null) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        t.mcStatsImportDone(playLength(t, Duration(seconds: seconds))),
      ),
    ),
  );
}

/// Lists the launchers on this computer with what each recorded, and closes
/// with the number of seconds it imported.
class StatsImportDialog extends StatefulWidget {
  const StatsImportDialog({super.key, required this.repository, this.scan});

  final MinecraftLauncherRepository repository;

  /// Overrides the default-location scan; tests feed fixtures through it.
  final Future<List<ExternalLauncherStats>> Function()? scan;

  @override
  State<StatsImportDialog> createState() => _StatsImportDialogState();
}

class _StatsImportDialogState extends State<StatsImportDialog> {
  List<ExternalLauncherStats>? _found;
  final _unticked = <ExternalLauncher>{};
  bool _importing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    List<ExternalLauncherStats> found;
    try {
      found = await (widget.scan ?? ExternalPlayStatsScanner.scanAll)();
    } catch (_) {
      found = const [];
    }
    if (mounted) setState(() => _found = found);
  }

  Future<void> _browse() async {
    final t = L.of(context);
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: t.mcImportBrowseFolder,
    );
    if (path == null || !mounted) return;
    final found = await ExternalPlayStatsScanner.scanFolder(Directory(path));
    if (!mounted) return;
    setState(() {
      _error = found.isEmpty ? t.mcStatsImportNothingInFolder : null;
      _found = ExternalPlayStatsScanner.merge([...?_found, ...found]);
      _unticked.removeAll(found.map((stats) => stats.launcher));
    });
  }

  List<ExternalLauncherStats> get _picked => [
    for (final stats in _found ?? const <ExternalLauncherStats>[])
      if (stats.instances.isNotEmpty && !_unticked.contains(stats.launcher))
        stats,
  ];

  Future<void> _import() async {
    final picked = _picked;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      await widget.repository.importStats([
        for (final stats in picked) ...stats.instances,
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = '$e';
      });
      return;
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      picked.fold<int>(0, (sum, stats) => sum + stats.playTimeSeconds),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final found = _found;
    return AlertDialog(
      title: Text(t.mcStatsImport),
      content: SizedBox(
        width: lumaDialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.mcStatsImportHint,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 14),
              if (found == null)
                Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.mcStatsImportScanning,
                        style: TextStyle(color: luma.textMuted, fontSize: 13),
                      ),
                    ),
                  ],
                )
              else if (found.isEmpty) ...[
                Text(
                  t.mcStatsImportNone,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.mcStatsImportNoneHint,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
              ] else
                for (final stats in found) _launcherRow(luma, t, stats),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(error, style: TextStyle(color: luma.danger, fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _importing || found == null ? null : _browse,
          child: Text(t.mcImportBrowseFolder),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: _importing || _picked.isEmpty ? null : _import,
          child: Text(t.commonImport),
        ),
      ],
    );
  }

  Widget _launcherRow(LumaPalette luma, L t, ExternalLauncherStats stats) {
    final launcher = stats.launcher;
    final usable = stats.instances.isNotEmpty;
    final String detail;
    if (usable) {
      detail = t.mcStatsImportInstances(stats.instances.length);
    } else if (stats.unreadable) {
      detail = t.mcStatsImportUnreadable(launcher.displayName);
    } else if (launcher == ExternalLauncher.atLauncher) {
      detail = t.mcStatsImportNotRecorded(launcher.displayName);
    } else {
      detail = t.mcStatsImportNoTime;
    }
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: usable && !_unticked.contains(launcher),
      onChanged: !usable || _importing
          ? null
          : (ticked) => setState(
              () => ticked ?? false
                  ? _unticked.remove(launcher)
                  : _unticked.add(launcher),
            ),
      title: Text(
        launcher.displayName,
        style: TextStyle(
          color: usable ? luma.textPrimary : luma.textMuted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        detail,
        style: TextStyle(color: luma.textMuted, fontSize: 12),
      ),
      secondary: usable
          ? Text(
              playLength(t, Duration(seconds: stats.playTimeSeconds)),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
  }
}
