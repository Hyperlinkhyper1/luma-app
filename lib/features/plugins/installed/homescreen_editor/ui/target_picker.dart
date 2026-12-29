import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';

/// Makes a shortcut to [target] with the icon Windows shows for it.
Future<HomeShortcut> shortcutTo(
  HomescreenRepository repository,
  String target,
  String name,
) async {
  final web = isWebAddress(target);
  final own = web ? null : await repository.iconOf(target);
  return HomeShortcut(
    name: name,
    target: target,
    ownIcon: own,
    icon: own == null
        ? IconDesign.symbol(web ? 'globe' : 'document')
        : IconDesign.picture(own),
  );
}

bool isWebAddress(String target) {
  final uri = Uri.tryParse(target);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.contains('.');
}

/// A file's name the way a shortcut shows it.
String shortcutName(String path) {
  final program = const {
    '.exe',
    '.lnk',
    '.url',
  }.contains(p.extension(path).toLowerCase());
  final name = program ? p.basenameWithoutExtension(path) : p.basename(path);
  return name.isEmpty ? path : name;
}

Future<List<HomeShortcut>> shortcutsToPaths(
  HomescreenRepository repository,
  Iterable<String> paths,
) async => [
  for (final path in paths)
    if (await FileSystemEntity.type(path) != FileSystemEntityType.notFound)
      await shortcutTo(repository, path, shortcutName(path)),
];

Future<List<HomeShortcut>> pickFiles(HomescreenRepository repository) async {
  final picked = await FilePicker.pickFiles(allowMultiple: true);
  return shortcutsToPaths(
    repository,
    picked?.files.map((file) => file.path).nonNulls ?? const [],
  );
}

Future<List<HomeShortcut>> pickFolder(HomescreenRepository repository) async {
  final path = await FilePicker.getDirectoryPath();
  return shortcutsToPaths(repository, [?path]);
}

Future<String?> pickPicture(HomescreenRepository repository) async {
  final picked = await FilePicker.pickFiles(type: FileType.image);
  final path = picked?.files.single.path;
  return path == null ? null : repository.keepPicture(path);
}

Future<HomeShortcut?> pickApp(
  BuildContext context,
  HomescreenRepository repository,
) async {
  final app = await showDialog<InstalledApp>(
    context: context,
    builder: (_) => _AppDialog(repository),
  );
  return app == null ? null : shortcutTo(repository, app.target, app.name);
}

Future<HomeShortcut?> pickWebsite(
  BuildContext context,
  HomescreenRepository repository,
) async {
  final address = await showDialog<String>(
    context: context,
    builder: (_) => const _WebsiteDialog(),
  );
  return address == null
      ? null
      : shortcutTo(
          repository,
          address,
          Uri.parse(address).host.replaceFirst('www.', ''),
        );
}

class _AppDialog extends StatefulWidget {
  const _AppDialog(this.repository);

  final HomescreenRepository repository;

  @override
  State<_AppDialog> createState() => _AppDialogState();
}

class _AppDialogState extends State<_AppDialog> {
  late final _apps = widget.repository.apps();
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Dialog(
      child: SizedBox(
        width: 460,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: t.homescreenSearchApps,
                ),
                onChanged: (text) =>
                    setState(() => _search = text.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _apps,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final apps = [
                    for (final app in snapshot.data ?? const <InstalledApp>[])
                      if (app.name.toLowerCase().contains(_search)) app,
                  ];
                  if (apps.isEmpty) {
                    return Center(
                      child: Text(
                        t.homescreenNoApps,
                        style: TextStyle(color: luma.textMuted),
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: apps.length,
                    itemExtent: 48,
                    itemBuilder: (context, i) => ListTile(
                      dense: true,
                      leading: TargetIcon(
                        key: ValueKey(apps[i].target),
                        repository: widget.repository,
                        target: apps[i].target,
                      ),
                      title: Text(
                        apps[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, apps[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TargetIcon extends StatefulWidget {
  const TargetIcon({
    super.key,
    required this.repository,
    required this.target,
    this.size = 28,
  });

  final HomescreenRepository repository;
  final String target;
  final double size;

  @override
  State<TargetIcon> createState() => _TargetIconState();
}

class _TargetIconState extends State<TargetIcon> {
  late final _icon = widget.repository.iconOf(widget.target);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _icon,
    builder: (context, snapshot) => SizedBox.square(
      dimension: widget.size,
      child: snapshot.data == null
          ? Icon(Icons.apps_rounded, color: context.luma.textMuted)
          : Image.file(File(snapshot.data!), cacheWidth: 64),
    ),
  );
}

class _WebsiteDialog extends StatefulWidget {
  const _WebsiteDialog();

  @override
  State<_WebsiteDialog> createState() => _WebsiteDialogState();
}

class _WebsiteDialogState extends State<_WebsiteDialog> {
  final _text = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final text = _text.text.trim();
    final address = text.contains('://') ? text : 'https://$text';
    if (isWebAddress(address)) {
      Navigator.pop(context, address);
    } else {
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(t.homescreenAddWebsite),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: _text,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'example.com',
            errorText: _wrong ? t.homescreenWebsiteWrong : null,
          ),
          onSubmitted: (_) => _done(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(onPressed: _done, child: Text(material.okButtonLabel)),
      ],
    );
  }
}
