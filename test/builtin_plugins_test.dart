import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/builtin_plugins.dart';
import 'package:luma/settings/ai_features.dart';
import 'package:luma/settings/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every built-in plugin is a removable section, never Home', () {
    final sections = {for (final p in kBuiltInPlugins) p.sectionIndex};
    expect(sections, {1, 2, 3, 4, kAssistantSectionIndex});
    for (final plugin in kBuiltInPlugins) {
      expect(plugin.id, startsWith('builtin:'));
      expect(builtInPluginById(plugin.id), same(plugin));
    }
  });

  test('removing a built-in hides its section, adding it back shows it', () async {
    final settings = await SettingsController.load();
    expect(hiddenSections(settings), isEmpty);

    settings.setBuiltInInstalled('builtin:finance', false);
    expect(settings.removedBuiltIns, {'builtin:finance'});
    expect(hiddenSections(settings), {2});

    settings.setBuiltInInstalled('builtin:notes', false);
    expect(hiddenSections(settings), {2, 4});

    settings.setBuiltInInstalled('builtin:finance', true);
    expect(hiddenSections(settings), {4});

    settings.resetToDefaults();
    expect(hiddenSections(settings), isEmpty);
  });

  test('No AI hides the Assistant section on its own', () async {
    final settings = await SettingsController.load();
    settings.setNoAi(true);
    expect(hiddenSections(settings), {kAssistantSectionIndex});
  });

  test('a repeated remove does not notify again', () async {
    final settings = await SettingsController.load();
    var notified = 0;
    settings.addListener(() => notified++);
    settings.setBuiltInInstalled('builtin:passwords', false);
    settings.setBuiltInInstalled('builtin:passwords', false);
    expect(notified, 1);
  });
}
