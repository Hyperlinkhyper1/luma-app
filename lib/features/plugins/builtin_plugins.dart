import '../../l10n/app_localizations.dart';
import '../../settings/ai_features.dart';
import '../../settings/settings_controller.dart';
import 'plugin_catalog_service.dart';

/// A section that ships with luma (one of the shell's fixed pages) but is
/// listed in the Plugins marketplace like any downloaded plugin, so it can be
/// removed and added back. Removing one only hides it: its data stays on the
/// device, so adding it back brings everything back.
class BuiltInPlugin {
  const BuiltInPlugin({
    required this.id,
    required this.sectionIndex,
    required this.icon,
    required this.tags,
  });

  /// Stable id, stored in [SettingsController.removedBuiltIns]. Prefixed so
  /// it can never collide with a registry plugin id.
  final String id;

  /// The AppShell section this plugin is.
  final int sectionIndex;

  /// A [pluginIconFor] name.
  final String icon;
  final List<String> tags;

  String name(L t) => switch (sectionIndex) {
    1 => t.navFileConverter,
    2 => t.navFinance,
    3 => t.navPasswordManager,
    4 => t.navNotes,
    _ => t.navAssistant,
  };

  String description(L t) => switch (sectionIndex) {
    1 => t.builtInConverterDescription,
    2 => t.builtInFinanceDescription,
    3 => t.builtInPasswordsDescription,
    4 => t.builtInNotesDescription,
    _ => t.builtInAssistantDescription,
  };

  /// This plugin as a marketplace entry, already in [t]'s language.
  PluginCatalogEntry toCatalogEntry(L t) => PluginCatalogEntry(
    id: id,
    name: name(t),
    description: description(t),
    icon: icon,
    category: tags.first,
    version: '1.0.0',
    tags: tags,
  );
}

/// Every removable built-in section. Home, Plugins, Settings and Account are
/// the app itself and always stay.
const kBuiltInPlugins = [
  BuiltInPlugin(
    id: 'builtin:converter',
    sectionIndex: 1,
    icon: 'swap_horiz',
    tags: ['Utility', 'Media'],
  ),
  BuiltInPlugin(
    id: 'builtin:finance',
    sectionIndex: 2,
    icon: 'account_balance_wallet',
    tags: ['Finance', 'Productivity'],
  ),
  BuiltInPlugin(
    id: 'builtin:passwords',
    sectionIndex: 3,
    icon: 'lock',
    tags: ['Utility', 'System'],
  ),
  BuiltInPlugin(
    id: 'builtin:notes',
    sectionIndex: 4,
    icon: 'sticky_note_2',
    tags: ['Productivity', 'Writing'],
  ),
  BuiltInPlugin(
    id: 'builtin:assistant',
    sectionIndex: kAssistantSectionIndex,
    icon: 'smart_toy',
    tags: ['AI', 'Productivity'],
  ),
];

/// The built-in plugin with [id], or null.
BuiltInPlugin? builtInPluginById(String id) {
  for (final plugin in kBuiltInPlugins) {
    if (plugin.id == id) return plugin;
  }
  return null;
}

/// The shell sections that are hidden right now: removed built-ins, plus the
/// Assistant while "No AI" is on.
Set<int> hiddenSections(SettingsController settings) => {
  for (final plugin in kBuiltInPlugins)
    if (settings.removedBuiltIns.contains(plugin.id)) plugin.sectionIndex,
  if (settings.noAi) kAssistantSectionIndex,
};
