import 'package:flutter/widgets.dart';

import '../features/plugins/plugin_repository.dart';
import 'settings_scope.dart';

/// The fixed shell section that holds the Assistant (see AppShell's
/// section list and NavRail's destinations).
const kAssistantSectionIndex = 5;

/// Plugins that exist only to do something with AI. Hidden everywhere while
/// Settings → General → No AI is on.
const kAiPluginIds = {'ai-usage', 'ai-detector', 'machine-learning'};

bool isAiPlugin(String pluginId) => kAiPluginIds.contains(pluginId);

/// Whether AI-powered features should be shown. False while the user has
/// turned on "No AI" in Settings → General. Registers a dependency on the
/// settings, so the caller rebuilds when the toggle flips. With no
/// [SettingsScope] above (a bare widget test) AI stays on.
bool aiFeaturesEnabled(BuildContext context) =>
    context
        .dependOnInheritedWidgetOfExactType<SettingsScope>()
        ?.notifier
        ?.noAi !=
    true;

/// [installed] without the AI plugins while "No AI" is on.
List<InstalledPluginRecord> visiblePlugins(
  BuildContext context,
  List<InstalledPluginRecord> installed,
) {
  if (aiFeaturesEnabled(context)) return installed;
  return [
    for (final plugin in installed)
      if (!isAiPlugin(plugin.pluginId)) plugin,
  ];
}
