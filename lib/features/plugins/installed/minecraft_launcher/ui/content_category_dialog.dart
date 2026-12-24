import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/content_categories.dart';
import '../minecraft_launcher_repository.dart';

/// Names a category and ticks what goes in it. [category] is the one to
/// change, null for a new one, which starts with [initial] ticked.
Future<void> editContentCategory(
  BuildContext context, {
  required MinecraftLauncherRepository repository,
  required List<McInstalledMod> items,
  String? category,
  McInstalledMod? initial,
}) => showDialog<void>(
  context: context,
  builder: (_) => _CategoryDialog(
    repository: repository,
    items: items,
    category: category,
    initial: initial,
  ),
);

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({
    required this.repository,
    required this.items,
    this.category,
    this.initial,
  });
  final MinecraftLauncherRepository repository;
  final List<McInstalledMod> items;
  final String? category;
  final McInstalledMod? initial;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _name = TextEditingController(text: widget.category ?? '');
  final _search = TextEditingController();

  /// What was in the category when the dialog opened comes first, and stays
  /// there while things are ticked, so nothing moves under the pointer.
  late final List<McInstalledMod> _items = [...widget.items]
    ..sort((a, b) {
      final inA = _picked.contains(a.id);
      if (inA != _picked.contains(b.id)) return inA ? -1 : 1;
      return contentTitle(
        a,
      ).toLowerCase().compareTo(contentTitle(b).toLowerCase());
    });

  late final Set<int> _picked = {
    ?widget.initial?.id,
    if (widget.category case final category?)
      for (final item in widget.items)
        if (item.category == category) item.id,
  };

  bool get _ready => _name.text.trim().isNotEmpty && _picked.isNotEmpty;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_ready) return;
    final name = categoryNameFor(
      _name.text,
      contentCategories(
        widget.items,
      ).where((category) => category != widget.category),
    );
    final dropped = [
      if (widget.category case final category?)
        for (final item in widget.items)
          if (item.category == category && !_picked.contains(item.id)) item.id,
    ];
    if (dropped.isNotEmpty) {
      await widget.repository.setContentCategory(dropped, null);
    }
    await widget.repository.setContentCategory(_picked, name);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final needle = _search.text.trim().toLowerCase();
    final shown = [
      for (final item in _items)
        if (contentTitle(item).toLowerCase().contains(needle) ||
            item.fileName.toLowerCase().contains(needle))
          item,
    ];
    return AlertDialog(
      title: Text(
        widget.category == null ? t.mcCategoryNew : t.mcCategoryEdit,
      ),
      content: SizedBox(
        width: lumaDialogWidth(context, 440),
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: t.commonName,
                hintText: t.mcCategoryHint,
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                hintText: t.mcContentSearch(_items.length),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        t.mcContentNoMatch,
                        style: TextStyle(color: luma.textMuted),
                      ),
                    )
                  : Material(
                      type: MaterialType.transparency,
                      child: ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) => _row(shown[i], luma),
                      ),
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
        TextButton(
          onPressed: _ready ? _save : null,
          child: Text(t.commonSave),
        ),
      ],
    );
  }

  Widget _row(McInstalledMod item, LumaPalette luma) {
    final elsewhere = item.category == widget.category ? null : item.category;
    return CheckboxListTile(
      key: ValueKey(item.id),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: _picked.contains(item.id),
      onChanged: (v) => setState(
        () => v == true ? _picked.add(item.id) : _picked.remove(item.id),
      ),
      title: Text(
        contentTitle(item),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: luma.textPrimary, fontSize: 14),
      ),
      subtitle: elsewhere == null
          ? null
          : Text(
              elsewhere,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
    );
  }
}
