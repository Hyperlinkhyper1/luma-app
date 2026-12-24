import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'uci_engine.dart';

/// An engine that runs as a program of its own.
class ProcessUciTransport implements UciTransport {
  ProcessUciTransport._(this._process) {
    unawaited(_process.stderr.drain<void>());
    unawaited(_process.stdin.done.catchError((Object _) {}));
  }

  static Future<ProcessUciTransport> start(
    String program, [
    List<String> arguments = const [],
  ]) async {
    try {
      return ProcessUciTransport._(await Process.start(program, arguments));
    } on ProcessException {
      throw const EngineMissingException();
    }
  }

  final Process _process;

  @override
  late final Stream<String> lines = _process.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());

  @override
  void send(String command) => _process.stdin.writeln(command);

  @override
  Future<void> close() async {
    _process.kill();
  }
}
