import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../model/story_text.dart';
import 'story_desk.dart';
import 'story_labels.dart';

/// A small button that names an entry and opens it.
class EntryChip extends StatelessWidget {
  const EntryChip({
    super.key,
    required this.entry,
    this.prefix,
    this.onTap,
    this.onRemove,
  });

  final StoryEntry entry;
  final String? prefix;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = entry.type.color;
    return Material(
      color: Color.alphaBlend(color.withValues(alpha: .12), luma.surface),
      shape: StadiumBorder(
        side: BorderSide(color: color.withValues(alpha: .4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? () => StoryDesk.read(context).openEntry(entry.id),
        child: Padding(
          padding: EdgeInsets.fromLTRB(9, 4, onRemove == null ? 10 : 2, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(entry.type.icon, size: 13, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  prefix == null ? entry.name : '$prefix ${entry.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textPrimary, fontSize: 12),
                ),
              ),
              if (onRemove != null)
                Tooltip(
                  message: L.of(context).commonRemove,
                  child: InkResponse(
                    onTap: onRemove,
                    radius: 14,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: luma.textMuted,
                      ),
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

/// A picture out of the story, or [fallback] without one.
class StoryPicture extends StatefulWidget {
  const StoryPicture({
    super.key,
    required this.imageId,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final int? imageId;
  final Widget fallback;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  State<StoryPicture> createState() => _StoryPictureState();
}

class _StoryPictureState extends State<StoryPicture> {
  Stream<Uint8List?>? _bytes;
  int? _id;

  @override
  Widget build(BuildContext context) {
    final id = widget.imageId;
    if (id == null) return widget.fallback;
    if (_id != id) {
      _id = id;
      _bytes = StoryDesk.read(context).repository.watchImage(id);
    }
    return StreamBuilder(
      stream: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return widget.fallback;
        return Image.memory(
          bytes,
          fit: widget.fit,
          cacheWidth: widget.cacheWidth,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => widget.fallback,
        );
      },
    );
  }
}

/// An entry's portrait, or its kind's icon on a tint.
class EntryPortrait extends StatelessWidget {
  const EntryPortrait({super.key, required this.entry, required this.size});

  final StoryEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = entry.type.color;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .2),
      child: SizedBox.square(
        dimension: size,
        child: StoryPicture(
          imageId: entry.imageId,
          cacheWidth: (size * 2.5).round(),
          fallback: ColoredBox(
            color: color.withValues(alpha: .18),
            child: Icon(entry.type.icon, color: color, size: size * .5),
          ),
        ),
      ),
    );
  }
}

/// The heading of a part of a panel.
class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 32),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: context.luma.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// A small icon button that keeps to luma's quiet colours.
class QuietIcon extends StatelessWidget {
  const QuietIcon({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
    this.size = 18,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      isSelected: selected,
      iconSize: size,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: selected ? luma.accent : luma.textSecondary,
        disabledForegroundColor: luma.textMuted.withValues(alpha: .5),
        backgroundColor: selected ? luma.accentSubtle : null,
      ),
      icon: Icon(icon),
    );
  }
}

/// Text with its headings, emphasis and links to other entries.
class StoryTextView extends StatefulWidget {
  const StoryTextView(
    this.text, {
    super.key,
    this.fontSize = 15,
    this.fontFamily,
    this.fontFamilyFallback,
    this.lineHeight = 1.6,
  });

  final String text;
  final double fontSize;
  final String? fontFamily;
  final List<String>? fontFamilyFallback;
  final double lineHeight;

  @override
  State<StoryTextView> createState() => _StoryTextViewState();
}

class _StoryTextViewState extends State<StoryTextView> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  Future<void> _follow(String name) async {
    final desk = StoryDesk.read(context);
    final entry = desk.data.named(name);
    if (entry != null) return desk.openEntry(entry.id);
    final kind = await pickKind(context, name: name);
    if (kind == null || !mounted) return;
    desk.openEntry(
      await desk.repository.createEntry(desk.data.story.id, kind, name),
    );
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final luma = context.luma;
    final data = StoryDesk.of(context).data;
    final size = widget.fontSize;
    final base = TextStyle(
      color: luma.textPrimary,
      fontSize: size,
      height: widget.lineHeight,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: widget.fontFamilyFallback,
    );

    InlineSpan span(StorySpan s) {
      final style = TextStyle(
        fontWeight: s.bold ? FontWeight.w700 : null,
        fontStyle: s.italic ? FontStyle.italic : null,
      );
      final link = s.link;
      if (link == null) return TextSpan(text: s.text, style: style);
      final known = data.named(link) != null;
      final tap = TapGestureRecognizer()..onTap = () => _follow(link);
      _taps.add(tap);
      return TextSpan(
        text: s.text,
        recognizer: tap,
        mouseCursor: SystemMouseCursors.click,
        style: style.copyWith(
          color: known ? luma.accent : luma.textMuted,
          decoration: TextDecoration.underline,
          decorationColor: (known ? luma.accent : luma.textMuted).withValues(
            alpha: .45,
          ),
          decorationStyle: known
              ? TextDecorationStyle.solid
              : TextDecorationStyle.dashed,
        ),
      );
    }

    Widget block(StoryBlock b) {
      final spans = [for (final s in b.spans) span(s)];
      return switch (b.kind) {
        StoryBlockKind.paragraph => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text.rich(TextSpan(children: spans), style: base),
        ),
        StoryBlockKind.heading => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text.rich(
            TextSpan(children: spans),
            style: base.copyWith(
              fontSize: size + 4,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
        StoryBlockKind.bullet => Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('•', style: base.copyWith(color: luma.accent)),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: spans), style: base),
              ),
            ],
          ),
        ),
        StoryBlockKind.quote => Padding(
          padding: const EdgeInsets.only(left: 22, top: 2, bottom: 14),
          child: Text.rich(
            TextSpan(children: spans),
            style: base.copyWith(
              color: luma.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      };
    }

    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final b in StoryText.parse(widget.text)) block(b)],
      ),
    );
  }
}

// ─── Asking ─────────────────────────────────────────────────────────────────

Future<String?> askStoryName(
  BuildContext context, {
  required String title,
  String initial = '',
  String? action,
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, initial: initial, action: action),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial, this.action});

  final String title;
  final String initial;
  final String? action;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: _name,
          autofocus: true,
          decoration: InputDecoration(labelText: t.commonName),
          onSubmitted: (_) => _done(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: _done,
          child: Text(widget.action ?? t.commonCreate),
        ),
      ],
    );
  }
}

Future<bool> confirmStoryDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final t = L.of(dialog);
        return AlertDialog(
          title: Text(title),
          content: SizedBox(width: 380, child: Text(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t.commonCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: dialog.luma.danger,
              ),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t.commonDelete),
            ),
          ],
        );
      },
    ) ??
    false;

Future<StoryKind?> pickKind(BuildContext context, {String? name}) =>
    showDialog<StoryKind>(
      context: context,
      builder: (dialog) {
        final t = L.of(dialog);
        return SimpleDialog(
          title: Text(name == null ? t.storyNewEntry : t.storyCreateAs(name)),
          children: [
            for (final kind in StoryKind.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, kind),
                child: Row(
                  children: [
                    Icon(kind.icon, size: 18, color: kind.color),
                    const SizedBox(width: 12),
                    Text(storyKindLabel(t, kind)),
                  ],
                ),
              ),
          ],
        );
      },
    );

/// Asks for a name and makes an entry of [kind]. Returns its id.
Future<int?> createStoryEntry(
  BuildContext context,
  StoryKind kind, {
  int? groupId,
  int? placeId,
}) async {
  final desk = StoryDesk.read(context);
  final t = L.of(context);
  final name = await askStoryName(
    context,
    title: t.storyNewKind(storyKindLabel(t, kind)),
  );
  if (name == null) return null;
  return desk.repository.createEntry(
    desk.data.story.id,
    kind,
    name,
    groupId: groupId,
    placeId: placeId,
  );
}

/// Asks for a title and starts a new book in this story. Returns its id.
Future<int?> createStoryBook(BuildContext context) async {
  final desk = StoryDesk.read(context);
  final t = L.of(context);
  final title = await askStoryName(
    context,
    title: t.storyNewBook,
    initial: desk.data.books.isEmpty ? desk.data.story.title : '',
  );
  if (title == null) return null;
  return desk.repository.createBook(
    desk.data.story.id,
    title,
    firstChapterTitle: t.storyChapterDefault(1),
  );
}

/// Lets the user find an entry, or make one of [kinds] on the spot.
Future<int?> pickEntry(
  BuildContext context, {
  Iterable<StoryKind> kinds = StoryKind.values,
  bool Function(StoryEntry entry)? where,
}) {
  final desk = StoryDesk.read(context);
  return showDialog<int>(
    context: context,
    builder: (_) =>
        _EntryPicker(desk: desk, kinds: kinds.toList(), where: where),
  );
}

class _EntryPicker extends StatefulWidget {
  const _EntryPicker({required this.desk, required this.kinds, this.where});

  final StoryDesk desk;
  final List<StoryKind> kinds;
  final bool Function(StoryEntry entry)? where;

  @override
  State<_EntryPicker> createState() => _EntryPickerState();
}

class _EntryPickerState extends State<_EntryPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _create(String name) async {
    final kind = widget.kinds.length == 1
        ? widget.kinds.single
        : await pickKind(context, name: name);
    if (kind == null) return;
    final id = await widget.desk.repository.createEntry(
      widget.desk.data.story.id,
      kind,
      name,
    );
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final data = widget.desk.data;
    final query = _query.text.trim();
    final found = [
      for (final kind in widget.kinds)
        for (final e in data.ofKind(kind))
          if (data.matches(e, query) && (widget.where?.call(e) ?? true)) e,
    ];
    final canCreate = query.isNotEmpty && data.named(query) == null;
    return AlertDialog(
      title: Text(t.storyChooseEntry),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      content: SizedBox(
        width: 380,
        height: 400,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (found.isNotEmpty) {
                  Navigator.pop(context, found.first.id);
                } else if (canCreate) {
                  _create(query);
                }
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: t.storyFindOrCreate,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (canCreate)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.add_rounded, color: luma.accent),
                      title: Text(t.storyCreateNamed(query)),
                      onTap: () => _create(query),
                    ),
                  for (final e in found)
                    ListTile(
                      dense: true,
                      leading: Icon(e.type.icon, size: 18, color: e.type.color),
                      title: Text(e.name),
                      subtitle: Text(storyKindLabel(t, e.type)),
                      onTap: () => Navigator.pop(context, e.id),
                    ),
                  if (found.isEmpty && !canCreate)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        t.commonNothingHereYet,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: luma.textMuted),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
      ],
    );
  }
}

/// Connects [from], or an entry the user picks, to another one.
Future<void> connectEntries(BuildContext context, {int? from}) {
  final desk = StoryDesk.read(context);
  return showDialog<void>(
    context: context,
    builder: (_) => StoryDesk(
      data: desk.data,
      repository: desk.repository,
      go: desk.go,
      child: _ConnectDialog(from: from),
    ),
  );
}

class _ConnectDialog extends StatefulWidget {
  const _ConnectDialog({this.from});
  final int? from;

  @override
  State<_ConnectDialog> createState() => _ConnectDialogState();
}

class _ConnectDialogState extends State<_ConnectDialog> {
  /// Names of entries made in the picker are not in the story yet that this
  /// dialog was opened with, so it reads them again.
  late StoryData _data = StoryDesk.read(context).data;
  late int? _from = widget.from;
  int? _to;
  StoryRelation? _relation = StoryRelation.friend;
  final _own = TextEditingController();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  String get _word => _relation?.name ?? _own.text.trim();

  Future<void> _pick(bool from) async {
    final other = from ? _to : _from;
    final repository = StoryDesk.read(context).repository;
    final id = await pickEntry(context, where: (e) => e.id != other);
    if (id == null) return;
    final data = await repository.load(_data.story.id);
    if (!mounted || data == null) return;
    setState(() {
      _data = data;
      from ? _from = id : _to = id;
    });
  }

  Widget _end(int? id, bool from) {
    final entry = _data.entry(id);
    return OutlinedButton.icon(
      onPressed: from && widget.from != null ? null : () => _pick(from),
      icon: Icon(entry?.type.icon ?? Icons.add_rounded, size: 18),
      label: Text(
        entry?.name ?? L.of(context).storyChooseEntry,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final ready = _from != null && _to != null && _word.isNotEmpty;
    return AlertDialog(
      title: Text(t.storyConnect),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _end(_from, true),
            const SizedBox(height: 12),
            DropdownButtonFormField<StoryRelation?>(
              initialValue: _relation,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: t.storyRelationIs,
              ),
              items: [
                for (final r in StoryRelation.values)
                  DropdownMenuItem(
                    value: r,
                    child: Text(storyRelationLabel(t, r.name)),
                  ),
                DropdownMenuItem(child: Text(t.storyRelationOwn)),
              ],
              onChanged: (r) => setState(() => _relation = r),
            ),
            if (_relation == null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _own,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: t.storyRelationOwnHint,
                ),
              ),
            ],
            const SizedBox(height: 12),
            _end(_to, false),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: !ready
              ? null
              : () {
                  StoryDesk.read(
                    context,
                  ).repository.connect(_data.story.id, _from!, _to!, _word);
                  Navigator.pop(context);
                },
          child: Text(t.storyConnect),
        ),
      ],
    );
  }
}

// ─── Pictures ───────────────────────────────────────────────────────────────

/// Lets the user choose a picture and makes it at most [maxSide] wide or
/// high, because every picture travels along when the story syncs. Returns
/// null when they changed their mind; says so when it can't be read.
Future<Uint8List?> pickStoryPicture(
  BuildContext context, {
  required int maxSide,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = L.of(context).storyPictureFailed;
  try {
    final picked = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final bytes = picked?.files.firstOrNull?.bytes;
    if (bytes == null) return null;
    final small = await compute(shrinkStoryPicture, (bytes, maxSide));
    if (small == null) messenger.showSnackBar(SnackBar(content: Text(failed)));
    return small;
  } on Exception {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
    return null;
  }
}

Uint8List? shrinkStoryPicture((Uint8List, int) job) {
  final (bytes, maxSide) = job;
  final img.Image? source;
  try {
    source = img.decodeImage(bytes);
  } on Object {
    return null;
  }
  if (source == null) return null;
  var picture = img.bakeOrientation(source);
  if (picture.width > maxSide || picture.height > maxSide) {
    picture = picture.width >= picture.height
        ? img.copyResize(
            picture,
            width: maxSide,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            picture,
            height: maxSide,
            interpolation: img.Interpolation.average,
          );
  }
  return picture.hasAlpha
      ? img.encodePng(picture)
      : img.encodeJpg(picture, quality: 86);
}
