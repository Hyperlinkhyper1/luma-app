import 'dart:io';

import 'process_uci_transport.dart';
import 'uci_engine.dart';
import 'web_uci_transport.dart';

/// The bundled Stockfish is WebAssembly and runs in a WebView nobody sees.
/// Linux has no WebView in luma, so there it is the Stockfish the user
/// installed.
Future<UciEngine> launchChessEngine() async => UciEngine.start(
  Platform.isLinux
      ? await ProcessUciTransport.start(await _findStockfish())
      : await WebUciTransport.start(),
);

Future<String> _findStockfish() async {
  final folders = [
    ...?Platform.environment['PATH']?.split(':'),
    '/usr/games',
    '/usr/local/bin',
  ];
  for (final folder in folders) {
    if (folder.isEmpty) continue;
    final file = File('$folder/stockfish');
    if (await file.exists()) return file.path;
  }
  throw const EngineMissingException();
}
