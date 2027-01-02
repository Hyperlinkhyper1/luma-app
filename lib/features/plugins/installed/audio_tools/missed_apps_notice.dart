import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'audio_engine.dart';
import 'audio_types.dart';

/// Names the apps that still listen to another microphone while luma's is on,
/// such as a Discord that was set to the user's own. They hear the voice, but
/// not the equalizer or the soundboard. Only looks while it is on screen.
class MissedAppsNotice extends StatefulWidget {
  const MissedAppsNotice({
    super.key,
    required this.microphone,
    required this.isDefault,
    this.look = AudioEngine.listMicrophoneApps,
  });

  /// The one luma feeds.
  final AudioDevice microphone;

  /// Whether luma makes it the Windows default, which an app set to "Default"
  /// then follows by itself every time.
  final bool isDefault;
  final Future<MicrophoneApps> Function() look;

  @override
  State<MissedAppsNotice> createState() => _MissedAppsNoticeState();
}

class _MissedAppsNoticeState extends State<MissedAppsNotice> {
  /// Apps that follow the Windows default need a moment to switch.
  static const _firstLook = Duration(seconds: 1);
  static const _interval = Duration(seconds: 4);

  List<String> _apps = const [];
  Timer? _timer;
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _timer?.cancel();
    if (visible) _timer = Timer(_firstLook, _look);
  }

  Future<void> _look() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused) {
      var apps = const <String>[];
      try {
        apps = appsMissingLuma(await widget.look(), widget.microphone.id);
      } catch (_) {
        // Without an answer there is nothing to warn about.
      }
      if (!mounted) return;
      if (!listEquals(apps, _apps)) setState(() => _apps = apps);
    }
    _timer?.cancel();
    if (_visible) _timer = Timer(_interval, _look);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_apps.isEmpty) return const SizedBox.shrink();
    final luma = context.luma;
    final t = L.of(context);
    final apps = _apps.join(', ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: luma.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: luma.warning, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.isDefault
                    ? t.audioToolsMicMissed(apps)
                    : t.audioToolsMicMissedByName(apps, widget.microphone.name),
                style: TextStyle(color: luma.textPrimary, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
