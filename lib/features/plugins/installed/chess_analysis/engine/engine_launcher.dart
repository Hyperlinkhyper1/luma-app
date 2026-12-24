import 'engine_launcher_stub.dart'
    if (dart.library.io) 'engine_launcher_io.dart'
    as platform;
import 'uci_engine.dart';

/// Starts the engine this device can run. Throws an [EngineMissingException]
/// when there is none.
Future<UciEngine> launchChessEngine() => platform.launchChessEngine();
