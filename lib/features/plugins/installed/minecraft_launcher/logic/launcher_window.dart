import '../../../../../app/window_controls.dart';
import 'active_launch_registry.dart';
import 'bedrock_edition.dart';
import 'launcher_prefs.dart';

/// Puts luma's window away while a game runs, and back afterwards, as the
/// launcher's settings say.
class LauncherWindow {
  const LauncherWindow._();

  static bool _putAway = false;

  static Future<void> gameStarted() async {
    final prefs = await LauncherPrefsStore.instance.load();
    switch (prefs.afterLaunch) {
      case AfterLaunch.keep:
        return;
      case AfterLaunch.minimize:
        if (!await windowOnScreen()) return;
        await windowMinimize();
      case AfterLaunch.hide:
        if (!await windowOnScreen()) return;
        await windowClose();
    }
    _putAway = true;
  }

  /// [force] brings the window back whatever the setting: there is a crash
  /// to show.
  static Future<void> gameClosed({bool force = false}) async {
    if (!_putAway || inPetWindow) return;
    if (!force &&
        (ActiveLaunchRegistry.instance.runningIds.isNotEmpty ||
            BedrockEdition.instance.isRunning)) {
      return;
    }
    final prefs = await LauncherPrefsStore.instance.load();
    _putAway = false;
    if (force || prefs.reopenAfterGame) await windowShow();
  }
}
