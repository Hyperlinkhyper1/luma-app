import 'dart:async';
import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:win32/win32.dart' show GetForegroundWindow, SetForegroundWindow;

import '../../../../l10n/current_l.dart';
import '../../live/live_talk.dart';
import '../agent_status.dart';
import '../assistant_agent.dart';
import 'island_protocol.dart';

/// Opens the island's window without it taking the keyboard: Windows makes
/// every new window of ours the active one, even while it is hidden.
Future<WindowController> openIslandWindow(IslandState state) async {
  final before = GetForegroundWindow();
  final window = await WindowController.create(
    WindowConfiguration(
      hiddenAtLaunch: true,
      arguments: jsonEncode({'kind': islandWindowKind, ...state.toJson()}),
    ),
  );
  if (before != 0 && GetForegroundWindow() != before) {
    SetForegroundWindow(before);
  }
  return window;
}

/// The main window's side of the island: opens its window while the agent
/// runs, keeps it up to date, and passes on what is tapped.
class IslandController {
  IslandController({
    required this.agent,
    required this.accent,
    required this.onOpenLuma,
    required this.onOpenChat,
  }) {
    agent.addListener(_schedule);
    agent.talk.level.addListener(_sendLevel);
    unawaited(islandMainChannel.setMethodCallHandler(_onCall));
    _coverTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkCovered(),
    );
    _schedule();
  }

  final AssistantAgent agent;
  final int Function() accent;
  final VoidCallback onOpenLuma;
  final VoidCallback onOpenChat;

  WindowController? _window;
  bool _opening = false;
  bool _ready = false;
  bool _covered = false;
  bool _disposed = false;
  Timer? _sendTimer;
  Timer? _coverTimer;
  ValueListenable<String>? _draft;
  String? _sent;

  bool get _wanted => agent.running && agent.config.island;

  /// The theme or the language changed.
  void refresh() => _schedule();

  /// Gathers changes that come close together, such as a reply streaming in.
  void _schedule() {
    if (_disposed) return;
    final draft = agent.draftReply;
    if (draft != _draft) {
      _draft?.removeListener(_schedule);
      _draft = draft?..addListener(_schedule);
    }
    _sendTimer ??= Timer(const Duration(milliseconds: 80), () {
      _sendTimer = null;
      unawaited(_sync());
    });
  }

  /// A film or game that fills the screen keeps it to itself.
  void _checkCovered() {
    if (!_wanted) return;
    final front = agent.screen?.foreground();
    final covered = front != null && !front.isLuma && front.fullScreen;
    if (covered == _covered) return;
    _covered = covered;
    _schedule();
  }

  Future<void> _sync() async {
    if (_disposed) return;
    if (_window == null) {
      if (_wanted && !_opening) await _open();
      return;
    }
    if (!_ready) return;
    final state = jsonEncode(_state().toJson());
    if (state == _sent) return;
    _sent = state;
    try {
      await _window!.invokeMethod<void>(islandUpdate, state);
    } catch (_) {
      _sent = null;
    }
  }

  Future<void> _open() async {
    _opening = true;
    try {
      _window = await openIslandWindow(_state());
    } catch (error) {
      debugPrint('The island could not open: $error');
    } finally {
      _opening = false;
    }
  }

  IslandState _state() {
    final t = currentL;
    final notice = agent.notice;
    final looking = agent.watching;
    return IslandState(
      visible: _wanted && !_covered,
      locale: currentLocale.languageCode,
      accent: accent(),
      x: agent.config.islandX,
      mood: agent.mood,
      eye: !looking
          ? IslandEye.off
          : agent.pause == AgentPause.none
          ? IslandEye.watching
          : IslandEye.paused,
      canLook: agent.screen != null && agent.config.watchExplained,
      canTalk: agent.canTalk,
      status: agent.talk.problem ?? agentStatusLine(agent, t),
      question: agent.question,
      reply: agent.reply,
      replyFailed: agent.replyFailed,
      draft: agent.draft,
      notice: notice == null
          ? null
          : IslandNotice(id: notice.id, text: notice.text, title: notice.title),
      suggestions: agent.suggestions,
    );
  }

  void _sendLevel() {
    if (!_ready || agent.talk.mic != LiveMic.recording) return;
    unawaited(
      _window
          ?.invokeMethod<void>(islandLevel, agent.talk.level.value)
          .catchError((_) {}),
    );
  }

  Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case islandReady:
        _ready = true;
        _sent = null;
        _schedule();
      case islandAsk:
        final ask = Map<String, dynamic>.from(call.arguments as Map);
        unawaited(
          agent.ask(
            ask['text'] as String,
            look: ask['look'] == true && agent.config.watchExplained,
          ),
        );
      case islandTalk:
        agent.toggleTalk();
      case islandWatch:
        if (agent.watching) {
          agent.pause == AgentPause.snoozed
              ? agent.wake()
              : agent.setWatching(false);
        } else if (agent.config.watchExplained) {
          agent.setWatching(true);
        } else {
          // What watching sends is explained in the app first.
          onOpenChat();
        }
      case islandSnooze:
        agent.snooze(const Duration(hours: 1));
      case islandOpenLuma:
        onOpenLuma();
      case islandOpenChat:
        onOpenChat();
      case islandStartOver:
        agent.startOver();
      case islandDismiss:
        agent.dismissNotice();
      case islandMoved:
        agent.setIslandX((call.arguments as num).toDouble());
      default:
        throw MissingPluginException('Unknown island method ${call.method}');
    }
    return null;
  }

  void dispose() {
    _disposed = true;
    agent.removeListener(_schedule);
    agent.talk.level.removeListener(_sendLevel);
    _draft?.removeListener(_schedule);
    _sendTimer?.cancel();
    _coverTimer?.cancel();
    unawaited(islandMainChannel.setMethodCallHandler(null));
    unawaited(_window?.hide().catchError((_) {}));
  }
}
