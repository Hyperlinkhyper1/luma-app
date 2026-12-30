import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:win32/win32.dart' show EmptyWorkingSet, GetCurrentProcess;

import '../features/chat/providers/local_qwen_client.dart';
import 'window_controls.dart';

/// Gives luma's memory back while its window is in the tray or minimised.
///
/// Closing the window only hides it, and what luma needed to draw itself
/// (its code, the widgets, the pictures) then sat in RAM for nobody. Windows
/// takes such pages back only once memory runs out, so luma hands them over
/// itself: what it still uses comes straight back, the rest when the window
/// opens again.
class BackgroundMemory {
  BackgroundMemory({
    Future<bool> Function()? onScreen,
    VoidCallback? dropCaches,
    VoidCallback? trim,
    Future<void> Function()? releaseModel,
  }) : _onScreen = onScreen ?? windowOnScreen,
       _dropCaches =
           dropCaches ??
           (() => WidgetsBinding.instance.handleMemoryPressure()),
       _trim = trim ?? _trimWorkingSet,
       _releaseModel = releaseModel ?? LocalQwenClient.releaseWhenIdle;

  /// How often the window is asked whether it can be seen. Lifecycle events
  /// can't tell: none arrives when luma starts in the tray.
  static const checkEvery = Duration(seconds: 30);

  /// Work in the background, such as a full sync, fills memory again.
  static const trimEvery = Duration(minutes: 10);

  /// Loading the on-device model takes seconds, so it outlives a short break.
  static const releaseModelEvery = Duration(minutes: 5);

  final Future<bool> Function() _onScreen;
  final VoidCallback _dropCaches;
  final VoidCallback _trim;
  final Future<void> Function() _releaseModel;

  Timer? _timer;
  bool _checking = false;

  /// Checks in a row that found the window out of sight.
  int _hiddenChecks = 0;

  static bool get supported => Platform.isWindows || Platform.isLinux;

  void start() {
    if (!supported) return;
    _timer ??= Timer.periodic(checkEvery, (_) => unawaited(check()));
  }

  @visibleForTesting
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      if (await _onScreen()) {
        _hiddenChecks = 0;
        return;
      }
      _hiddenChecks++;
      if (_hiddenChecks == 1) _dropCaches();
      if (_hiddenChecks % _checksIn(releaseModelEvery) == 0) {
        await _releaseModel();
      }
      if (_hiddenChecks % _checksIn(trimEvery) == 1) _trim();
    } catch (error) {
      debugPrint('Giving memory back failed: $error');
    } finally {
      _checking = false;
    }
  }

  static int _checksIn(Duration time) =>
      time.inSeconds ~/ checkEvery.inSeconds;

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  static void _trimWorkingSet() {
    if (Platform.isWindows) EmptyWorkingSet(GetCurrentProcess());
  }
}
