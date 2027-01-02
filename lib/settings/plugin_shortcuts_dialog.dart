import 'dart:async';

import 'package:flutter/material.dart';

import '../app/plugin_shortcuts.dart';
import '../features/plugins/plugin_icons.dart';
import '../features/plugins/plugin_repository.dart';
import '../features/plugins/plugin_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'full_screen_plugins_picker.dart';

/// Every plugin on this device, with a switch for each place its shortcut can
/// be put.
class PluginShortcutsDialog extends StatefulWidget {
  const PluginShortcutsDialog({super.key, this.shortcuts});

  /// Null uses the device's own.
  final PluginShortcuts? shortcuts;

  @override
  State<PluginShortcutsDialog> createState() => _PluginShortcutsDialogState();
}

class _PluginShortcutsDialogState extends State<PluginShortcutsDialog> {
  late final _shortcuts = widget.shortcuts ?? PluginShortcuts.instance;
  late final AppLifecycleListener _lifecycle;
  PluginRepository? _repository;
  Stream<List<InstalledPluginRecord>>? _installed;
  Map<ShortcutPlace, Set<String>>? _existing;
  final _busy = <(ShortcutPlace, String)>{};
  String _search = '';
  String? _message;

  @override
  void initState() {
    super.initState();
    // They can also be removed outside luma, and Android's own question
    // whether to add one is only answered once luma is back in front.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_read()));
    unawaited(_read());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = PluginScope.of(context);
    if (identical(repository, _repository)) return;
    _repository = repository;
    _installed = repository.watchInstalled();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final existing = await _shortcuts.read();
    if (mounted) setState(() => _existing = existing);
  }

  bool _has(ShortcutPlace place, String id) =>
      _existing?[place]?.contains(id) ?? false;

  Future<void> _toggle(ShortcutPlace place, ShortcutPlugin plugin) async {
    final t = L.of(context);
    final key = (place, plugin.id);
    if (!_busy.add(key)) return;
    setState(() => _message = null);
    final adding = !_has(place, plugin.id);
    final done = adding
        ? await _shortcuts.add(place, plugin) != ShortcutResult.failed
        : await _shortcuts.remove(place, plugin.id);
    await _read();
    if (!mounted) return;
    setState(() {
      _busy.remove(key);
      if (done) return;
      _message = switch (place) {
        ShortcutPlace.desktop => t.shortcutsDesktopFailed,
        ShortcutPlace.taskbar => adding ? null : t.shortcutsUnpinYourself,
        ShortcutPlace.homeScreen =>
          adding ? t.shortcutsHomeUnsupported : t.shortcutsHomeRemoveYourself,
      };
    });
    if (!done && adding && place == ShortcutPlace.taskbar) {
      await _askToPin(plugin);
    }
  }

  Future<void> _askToPin(ShortcutPlugin plugin) async {
    final t = L.of(context);
    final show = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.shortcutsPinYourselfTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(t.shortcutsPinYourself(plugin.name)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.shortcutsShowInExplorer),
          ),
        ],
      ),
    );
    if (show != true) return;
    final shown = await _shortcuts.showForTaskbar(plugin);
    if (!shown && mounted) {
      setState(() => _message = L.of(context).shortcutsDesktopFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.settingsShortcuts,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('shortcuts-search'),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: t.marketplaceSearchHint,
                ),
                onChanged: (text) =>
                    setState(() => _search = text.trim().toLowerCase()),
              ),
              if (_message case final message?) ...[
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(child: _list(t)),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t.commonDone),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(L t) => StreamBuilder<List<InstalledPluginRecord>>(
    stream: _installed,
    builder: (context, snapshot) {
      if (_existing == null) {
        return const Center(child: CircularProgressIndicator());
      }
      final plugins = [
        for (final plugin in pluginsOnDevice(
          context,
          snapshot.data ?? const [],
        ))
          if (plugin.name.toLowerCase().contains(_search)) plugin,
      ];
      if (plugins.isEmpty) {
        return Center(
          child: Text(
            t.shortcutsNoneFound,
            style: TextStyle(color: context.luma.textMuted),
          ),
        );
      }
      return ListView.builder(
        itemCount: plugins.length,
        itemBuilder: (context, index) {
          final plugin = plugins[index];
          return _row(t, (
            id: plugin.id,
            name: plugin.name,
            icon: pluginIconFor(plugin.icon),
          ));
        },
      );
    },
  );

  Widget _row(L t, ShortcutPlugin plugin) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(plugin.icon, size: 20, color: luma.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              plugin.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final place in _shortcuts.places)
                  _placeChip(t, place, plugin),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeChip(L t, ShortcutPlace place, ShortcutPlugin plugin) {
    final luma = context.luma;
    final selected = _has(place, plugin.id);
    return FilterChip(
      key: ValueKey('shortcut-${place.name}-${plugin.id}'),
      avatar: Icon(
        selected ? Icons.check_rounded : Icons.add_rounded,
        size: 17,
        color: selected ? luma.accent : luma.textSecondary,
      ),
      label: Text(switch (place) {
        ShortcutPlace.desktop => t.shortcutsDesktop,
        ShortcutPlace.taskbar => t.shortcutsTaskbar,
        ShortcutPlace.homeScreen => t.shortcutsHomeScreen,
      }),
      labelStyle: TextStyle(
        color: selected ? luma.accent : luma.textPrimary,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: luma.background,
      selectedColor: luma.accentSubtle,
      side: BorderSide(color: selected ? luma.accent : luma.border),
      onSelected: _busy.contains((place, plugin.id))
          ? null
          : (_) => unawaited(_toggle(place, plugin)),
    );
  }
}
