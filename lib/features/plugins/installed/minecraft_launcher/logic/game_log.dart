import 'dart:async';

import 'package:flutter/foundation.dart';

enum LogLevel { info, warning, error }

class LogLine {
  const LogLine(this.text, this.level);
  final String text;
  final LogLevel level;
}

final _tagged = RegExp(r'\[[^\]]*/(TRACE|DEBUG|INFO|WARN|ERROR|FATAL)\]');
final _bareTag = RegExp(r'\[(TRACE|DEBUG|INFO|WARN|WARNING|ERROR|FATAL|SEVERE)\]');
final _traceLine = RegExp(
  r'^(\s+at |\s*Caused by: |\s*Suppressed: |\s+\.\.\. \d+ more|Exception in thread|[\w$.]+(Exception|Error)(:|$))',
);

/// The level of one line of game output. A line without a tag of its own
/// carries on with [previous]'s, so a stack trace stays with the error that
/// printed it.
LogLevel logLevelOf(String line, {LogLevel previous = LogLevel.info}) {
  final tag =
      _tagged.firstMatch(line)?.group(1) ?? _bareTag.firstMatch(line)?.group(1);
  if (tag != null) {
    return switch (tag) {
      'WARN' || 'WARNING' => LogLevel.warning,
      'ERROR' || 'FATAL' || 'SEVERE' => LogLevel.error,
      _ => LogLevel.info,
    };
  }
  if (_traceLine.hasMatch(line)) {
    return previous == LogLevel.warning ? LogLevel.warning : LogLevel.error;
  }
  return previous;
}

List<LogLine> parseLog(Iterable<String> lines) {
  final result = <LogLine>[];
  var level = LogLevel.info;
  for (final line in lines) {
    level = logLevelOf(line, previous: level);
    result.add(LogLine(line, level));
  }
  return result;
}

List<LogLine> filterLog(
  List<LogLine> lines, {
  String query = '',
  LogLevel minimum = LogLevel.info,
}) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty && minimum == LogLevel.info) return lines;
  return [
    for (final line in lines)
      if (line.level.index >= minimum.index &&
          (needle.isEmpty || line.text.toLowerCase().contains(needle)))
        line,
  ];
}

final _connecting = RegExp(
  r'(?:\]:|/INFO\] \([^)]*\)) Connecting to ([^,\s]+), (\d+)\s*$',
);
final _integrated = RegExp(
  r'(?:\]:|/INFO\] \([^)]*\)) Starting integrated minecraft server',
);

/// The output of a game that is still running, kept from its first line so
/// the Logs tab has all of it however late it is opened.
class LiveGameLog extends ChangeNotifier {
  LiveGameLog(Stream<String> source) {
    _sub = source.listen(_add);
  }

  static const maxLines = 20000;
  static const _notifyEvery = Duration(milliseconds: 150);

  final List<LogLine> lines = [];
  late final StreamSubscription<String> _sub;
  Timer? _pending;

  /// Whether the game has opened a world or joined a server since it started.
  bool get hasOpenedSomething => _hasOpenedSomething;
  bool _hasOpenedSomething = false;

  /// The server last joined, unless a world was opened after it. The game
  /// prints nothing on leaving one for the title screen.
  ({String host, int port})? get server => _server;
  ({String host, int port})? _server;

  void _add(String text) {
    final joined = _connecting.firstMatch(text);
    if (joined != null) {
      _hasOpenedSomething = true;
      _server = (host: joined.group(1)!, port: int.parse(joined.group(2)!));
    } else if (_integrated.hasMatch(text)) {
      _hasOpenedSomething = true;
      _server = null;
    }
    lines.add(
      LogLine(
        text,
        logLevelOf(
          text,
          previous: lines.isEmpty ? LogLevel.info : lines.last.level,
        ),
      ),
    );
    if (lines.length > maxLines) lines.removeRange(0, maxLines ~/ 10);
    // A starting game prints hundreds of lines a second.
    _pending ??= Timer(_notifyEvery, () {
      _pending = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _pending?.cancel();
    unawaited(_sub.cancel());
    super.dispose();
  }
}
