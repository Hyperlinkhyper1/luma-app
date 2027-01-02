import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/content_api.dart';
import '../logic/instance_share.dart';
import '../logic/instance_share_importer.dart';
import '../logic/mod_installer.dart';
import '../minecraft_launcher_repository.dart';
import 'curseforge_key_dialog.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';

/// Shows what a Luma file of [instance] would hold, then saves it.
Future<void> shareInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
) async {
  final share = await showDialog<SharedInstance>(
    context: context,
    builder: (_) =>
        ShareInstanceDialog(repository: repository, instance: instance),
  );
  if (share == null || !context.mounted) return;
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await FilePicker.saveFile(
    dialogTitle: t.mcShareSave,
    fileName: '${_fileName(instance.name)}.${SharedInstance.fileExtension}',
    type: FileType.custom,
    allowedExtensions: const [SharedInstance.fileExtension],
  );
  if (picked == null) return;
  try {
    final file = await _withExtension(picked);
    await file.writeAsString(share.encode(), flush: true);
    messenger.showSnackBar(
      SnackBar(content: Text(t.mcLauncherExportedTo(file.path))),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
  }
}

String _fileName(String name) {
  final safe = name
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  return safe.isEmpty ? 'Minecraft' : safe;
}

/// The save window does not add the extension by itself. A name completed
/// here was never confirmed as a replacement, so it must not replace a file.
Future<File> _withExtension(String path) async {
  const extension = '.${SharedInstance.fileExtension}';
  if (path.toLowerCase().endsWith(extension)) return File(path);
  var file = File('$path$extension');
  for (var i = 2; await file.exists(); i++) {
    file = File('$path ($i)$extension');
  }
  return file;
}

/// Opens a Luma file: shows what is in it and builds the instance once the
/// user agrees.
Future<void> importSharedInstance(
  BuildContext context,
  MinecraftLauncherRepository repository,
  File file,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final SharedInstance share;
  try {
    share = await SharedInstance.read(file);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  if (!context.mounted) return;
  final choice = await showDialog<({String name, ResolvedShare resolved})>(
    context: context,
    builder: (_) => ImportSharedInstanceDialog(share: share),
  );
  if (choice == null || !context.mounted) return;

  final t = L.of(context);
  final navigator = Navigator.of(context);
  var failed = const <ResolvedContent>[];
  final id = await runModpackImport(context, (onStatus) async {
    final result = await InstanceShareImporter.import(
      repository: repository,
      share: share,
      resolved: choice.resolved,
      name: choice.name,
      onStatus: onStatus,
    );
    failed = result.failed;
    return result.instanceId;
  }, title: t.mcShareImporting(choice.name));
  if (id == null) return;

  while (failed.isNotEmpty) {
    if (!context.mounted) return;
    final again = await _askRetry(context, choice.name, failed);
    if (!again) break;
    if (!context.mounted) return;
    final retried = await runModpackImport(context, (onStatus) async {
      failed = await InstanceShareImporter.download(
        repository: repository,
        instanceId: id,
        items: failed,
        onStatus: onStatus,
      );
      return id;
    }, title: t.mcShareImporting(choice.name));
    if (retried == null) break;
  }

  final instance = await repository.watchInstance(id).first;
  if (instance == null || !navigator.mounted) return;
  unawaited(navigator.push(instancePageRoute(instance)));
}

Future<bool> _askRetry(
  BuildContext context,
  String name,
  List<ResolvedContent> failed,
) async {
  final t = L.of(context);
  final again = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.mcShareFailedTitle),
      content: SizedBox(
        width: lumaDialogWidth(context, 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.mcShareFailedBody(name)),
              const SizedBox(height: 10),
              for (final item in failed) Text('• ${item.project.title}'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t.commonClose),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(t.commonTryAgain),
        ),
      ],
    ),
  );
  return again ?? false;
}

/// The list that goes into the file. Pops with it when the user saves.
class ShareInstanceDialog extends StatefulWidget {
  const ShareInstanceDialog({
    super.key,
    required this.repository,
    required this.instance,
    this.prepare,
  });

  final MinecraftLauncherRepository repository;
  final McInstance instance;

  /// Overrides how the list is made; tests feed one through it.
  final Future<ShareDraft> Function()? prepare;

  @override
  State<ShareInstanceDialog> createState() => _ShareInstanceDialogState();
}

class _ShareInstanceDialogState extends State<ShareInstanceDialog> {
  late final Future<ShareDraft> _draft =
      widget.prepare?.call() ??
      InstanceSharer.prepare(
        repository: widget.repository,
        instance: widget.instance,
      );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return FutureBuilder<ShareDraft>(
      future: _draft,
      builder: (context, snapshot) {
        final draft = snapshot.data;
        return AlertDialog(
          title: Text(t.mcShareTitle(widget.instance.name)),
          content: SizedBox(
            width: lumaDialogWidth(context, 480),
            child: snapshot.hasError
                ? Text('${snapshot.error}')
                : draft == null
                ? _Working(label: t.mcSharePreparing)
                : SingleChildScrollView(child: _body(context, t, draft)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.commonCancel),
            ),
            TextButton(
              onPressed: draft == null
                  ? null
                  : () => Navigator.pop(context, draft.share),
              child: Text(t.mcShareSave),
            ),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context, L t, ShareDraft draft) {
    final share = draft.share;
    final curseForge = share.content
        .where((item) => item.source == ContentSource.curseforge)
        .length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Muted(t.mcShareExplain),
        const SizedBox(height: 12),
        _VersionLine(share: share),
        if (curseForge > 0) ...[
          const SizedBox(height: 10),
          _Note(
            icon: Icons.vpn_key_outlined,
            text: t.mcShareCurseForgeNote(curseForge),
          ),
        ],
        if (share.content.isEmpty) ...[
          const SizedBox(height: 10),
          _Note(icon: Icons.info_outline_rounded, text: t.mcShareNothing),
        ],
        const SizedBox(height: 6),
        for (final kind in sharedContentKinds)
          ..._section(kind, [
            for (final item in share.content)
              if (item.kind == kind)
                _Row(
                  title: item.name,
                  detail: [
                    item.source.label,
                    if (!item.enabled) t.mcShareTurnedOff,
                  ].join(' · '),
                ),
          ]),
        if (share.leftOut.isNotEmpty)
          _LeftOut(
            names: share.leftOut,
            note: draft.lookupFailed
                ? t.mcShareLookupFailed
                : t.mcShareLeftOutExport,
          ),
      ],
    );
  }
}

/// What a Luma file will download, with the catalogues' own names and sizes.
/// Pops with the chosen name and the files once the user agrees.
class ImportSharedInstanceDialog extends StatefulWidget {
  const ImportSharedInstanceDialog({
    super.key,
    required this.share,
    this.resolve,
  });

  final SharedInstance share;

  /// Overrides the lookup; tests feed a result through it.
  final Future<ResolvedShare> Function()? resolve;

  @override
  State<ImportSharedInstanceDialog> createState() =>
      _ImportSharedInstanceDialogState();
}

class _ImportSharedInstanceDialogState
    extends State<ImportSharedInstanceDialog> {
  late final _name = TextEditingController(text: widget.share.name);
  ResolvedShare? _resolved;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    try {
      final resolved =
          await (widget.resolve?.call() ??
              InstanceShareImporter.resolve(widget.share));
      if (mounted) setState(() => _resolved = resolved);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _again() {
    setState(() {
      _resolved = null;
      _error = null;
    });
    _resolve();
  }

  Future<void> _addKey() async {
    if (await showCurseForgeKeyDialog(context) && mounted) _again();
  }

  bool get _usesCurseForge => widget.share.content.any(
    (item) => item.source == ContentSource.curseforge,
  );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final resolved = _resolved;
    final error = _error;
    final name = _name.text.trim();
    return AlertDialog(
      title: Text(t.mcShareImportTitle),
      content: SizedBox(
        width: lumaDialogWidth(context, 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: t.commonName,
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _VersionLine(share: widget.share),
            const SizedBox(height: 6),
            Flexible(
              child: error != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Note(icon: Icons.cloud_off_rounded, text: error),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              LumaGhostButton(
                                label: t.commonTryAgain,
                                icon: Icons.refresh_rounded,
                                onTap: _again,
                              ),
                              if (_usesCurseForge)
                                LumaGhostButton(
                                  label: t.mcShareAddKey,
                                  icon: Icons.vpn_key_outlined,
                                  onTap: _addKey,
                                ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : resolved == null
                  ? _Working(label: t.mcShareChecking)
                  : SingleChildScrollView(child: _list(context, t, resolved)),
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
          onPressed: resolved == null || name.isEmpty
              ? null
              : () => Navigator.pop(context, (name: name, resolved: resolved)),
          child: Text(
            resolved == null || resolved.totalBytes == 0
                ? t.commonImport
                : t.mcShareImportSize(formatFileSize(resolved.totalBytes)),
          ),
        ),
      ],
    );
  }

  Widget _list(BuildContext context, L t, ResolvedShare resolved) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (resolved.needingKey > 0) ...[
          const SizedBox(height: 4),
          _Note(
            icon: Icons.vpn_key_outlined,
            text: t.mcShareNeedsKey(resolved.needingKey),
            action: LumaGhostButton(label: t.mcShareAddKey, onTap: _addKey),
          ),
        ],
        if (resolved.unavailable.isNotEmpty) ...[
          _Heading(
            t.mcShareUnavailableTitle,
            resolved.unavailable.length,
            color: luma.danger,
          ),
          for (final item in resolved.unavailable)
            _Row(
              title: item.shared.name,
              detail: switch (item.problem) {
                ShareProblem.gone => t.mcShareGone,
                ShareProblem.needsKey => t.mcShareNoKey,
                ShareProblem.curseForgeOnly => t.mcShareCurseForgeOnly,
              },
              trailing: item.pageUrl == null
                  ? null
                  : IconButton(
                      tooltip: t.commonOpen,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: luma.textSecondary,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse(item.pageUrl!),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
            ),
        ],
        for (final kind in sharedContentKinds)
          ..._section(kind, [
            for (final item in resolved.items)
              if (item.shared.kind == kind)
                _Row(
                  leading: ModrinthThumb(
                    url: item.project.iconUrl,
                    kind: kind,
                    size: 28,
                  ),
                  title: item.project.title,
                  detail: [
                    item.version.versionNumber,
                    ContentSource.ofId(item.version.id).label,
                    if (!item.shared.enabled) t.mcShareTurnedOff,
                  ].where((part) => part.isNotEmpty).join(' · '),
                ),
          ]),
        if (widget.share.leftOut.isNotEmpty)
          _LeftOut(names: widget.share.leftOut, note: t.mcShareLeftOutImport),
      ],
    );
  }
}

List<Widget> _section(String kind, List<Widget> rows) => rows.isEmpty
    ? const []
    : [_Heading(modrinthProjectTypeLabel(kind), rows.length), ...rows];

class _VersionLine extends StatelessWidget {
  const _VersionLine({required this.share});
  final SharedInstance share;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final loader = switch (share.loader) {
      'fabric' => 'Fabric',
      'forge' => 'Forge',
      'neoforge' => 'NeoForge',
      'quilt' => 'Quilt',
      _ => L.of(context).minecraftLauncherLoaderVanilla,
    };
    return Row(
      children: [
        Icon(Icons.view_in_ar_rounded, size: 17, color: luma.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            [
              'Minecraft ${share.minecraftVersion}',
              [loader, ?share.loaderVersion].join(' '),
            ].join(' · '),
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.label, this.count, {this.color});
  final String label;
  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Text(
      '$label · $count',
      style: TextStyle(
        color: color ?? context.luma.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.detail,
    this.leading,
    this.trailing,
  });
  final String title;
  final String detail;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            flex: 3,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Text(
              detail,
              maxLines: 1,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _LeftOut extends StatelessWidget {
  const _LeftOut({required this.names, required this.note});
  final List<String> names;
  final String note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Heading(L.of(context).mcShareLeftOutTitle, names.length),
      _Muted(note),
      const SizedBox(height: 4),
      for (final name in names) _Row(title: name, detail: ''),
    ],
  );
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.luma.textSecondary, fontSize: 13),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: luma.surfaceHover.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: luma.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                ),
              ),
              if (action != null && !context.isPhoneWidth) ...[
                const SizedBox(width: 10),
                action!,
              ],
            ],
          ),
          if (action != null && context.isPhoneWidth) ...[
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerEnd, child: action!),
          ],
        ],
      ),
    );
  }
}

class _Working extends StatelessWidget {
  const _Working({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.luma.textMuted, fontSize: 13),
        ),
      ],
    ),
  );
}
