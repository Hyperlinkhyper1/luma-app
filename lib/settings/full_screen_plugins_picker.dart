import 'package:flutter/material.dart';

import '../features/plugins/builtin_plugins.dart';
import '../features/plugins/plugin_icons.dart';
import '../features/plugins/plugin_l10n.dart';
import '../features/plugins/plugin_repository.dart';
import '../features/plugins/plugin_scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'ai_features.dart';
import 'settings_scope.dart';

/// The built-in plugins the user kept, then the [installed] ones.
List<({String id, String name, String? icon})> pluginsOnDevice(
  BuildContext context,
  List<InstalledPluginRecord> installed,
) {
  final t = L.of(context);
  final hidden = hiddenSections(SettingsScope.of(context));
  return [
    for (final plugin in kBuiltInPlugins)
      if (!hidden.contains(plugin.sectionIndex))
        (id: plugin.id, name: plugin.name(t), icon: plugin.icon),
    for (final plugin in visiblePlugins(context, installed))
      (
        id: plugin.pluginId,
        name: pluginDisplayName(t, plugin.pluginId, plugin.name),
        icon: plugin.icon,
      ),
  ];
}

/// The plugins on this device as chips, to pick the ones that open in full
/// screen. The built-in ones are listed too, as on the Plugins page.
class FullScreenPluginsPicker extends StatefulWidget {
  const FullScreenPluginsPicker({super.key});

  @override
  State<FullScreenPluginsPicker> createState() =>
      _FullScreenPluginsPickerState();
}

class _FullScreenPluginsPickerState extends State<FullScreenPluginsPicker> {
  PluginRepository? _repository;
  Stream<List<InstalledPluginRecord>>? _installed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = PluginScope.of(context);
    if (identical(repository, _repository)) return;
    _repository = repository;
    _installed = repository.watchInstalled();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final settings = SettingsScope.of(context);
    return StreamBuilder<List<InstalledPluginRecord>>(
      stream: _installed,
      builder: (context, snapshot) {
        final plugins = pluginsOnDevice(context, snapshot.data ?? const []);
        final none = snapshot.hasData && plugins.isEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              none
                  ? t.settingsFullScreenPluginsEmpty
                  : t.settingsFullScreenPluginsPick,
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            ),
            if (plugins.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final plugin in plugins)
                    _PluginChip(
                      key: ValueKey('full-screen-plugin-${plugin.id}'),
                      name: plugin.name,
                      icon: pluginIconFor(plugin.icon),
                      selected: settings.fullScreenPluginIds.contains(
                        plugin.id,
                      ),
                      onSelected: (on) =>
                          settings.setPluginFullScreen(plugin.id, on),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PluginChip extends StatelessWidget {
  const _PluginChip({
    super.key,
    required this.name,
    required this.icon,
    required this.selected,
    required this.onSelected,
  });

  final String name;
  final IconData icon;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return FilterChip(
      avatar: Icon(
        selected ? Icons.check_rounded : icon,
        size: 17,
        color: selected ? luma.accent : luma.textSecondary,
      ),
      label: Text(name),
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
      onSelected: onSelected,
    );
  }
}
