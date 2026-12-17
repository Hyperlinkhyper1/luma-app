import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'cs2_translator_service.dart';

/// How long CS2's C4 burns in competitive and premier (`mp_c4timer`).
const kCs2DefaultFuseMs = 40000;
const kCs2MinFuseMs = 10000;
const kCs2MaxFuseMs = 120000;

/// The fuse as typed in the options: seconds, with only the decimals it needs.
String formatCs2Fuse(int fuseMs) {
  final text = (fuseMs / 1000).toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Reads a typed fuse in seconds (comma or dot, up to millisecond precision).
int? parseCs2Fuse(String text) {
  final seconds = double.tryParse(text.trim().replaceAll(',', '.'));
  if (seconds == null || !seconds.isFinite) return null;
  return (seconds * 1000).round().clamp(kCs2MinFuseMs, kCs2MaxFuseMs);
}

/// Time left with one decimal, rounded up so it never reads 0.0 early.
String formatCs2Countdown(Duration left) {
  final tenths = (left.inMilliseconds / 100).ceil();
  return '${tenths ~/ 10}.${tenths % 10}';
}

/// The loopback port CS2 posts game state to. Fixed, because it is written
/// into the game's config file once and the game reads it at launch.
const kCs2GsiPort = 47821;

/// The file CS2 picks up from `game/csgo/cfg/` at launch. The
/// `gamestate_integration_` prefix is what makes the game load it.
const kCs2GsiConfigFile = 'gamestate_integration_luma.cfg';

/// What happened to the bomb, as far as one game-state update can tell.
enum Cs2BombEvent { planted, defused, exploded, cleared }

/// How much time is left, in the terms a defuser cares about: a defuse takes
/// 10 seconds without a kit and 5 with one.
enum Cs2BombUrgency { anyone, kitOnly, tooLate }

Cs2BombUrgency cs2BombUrgency(Duration left) {
  if (left >= const Duration(seconds: 10)) return Cs2BombUrgency.anyone;
  if (left >= const Duration(seconds: 5)) return Cs2BombUrgency.kitOnly;
  return Cs2BombUrgency.tooLate;
}

/// Whether the running game predates the installed config. CS2 reads its
/// `gamestate_integration_*.cfg` files only at launch, so a game started
/// before the config was written never posts to luma until it restarts.
bool cs2NeedsRestart({
  required DateTime? gameStarted,
  required DateTime? configWritten,
}) =>
    gameStarted != null &&
    configWritten != null &&
    gameStarted.isBefore(configWritten);

/// Reads the `o`-format start time the PowerShell probe prints for `cs2`.
DateTime? parseCs2StartTime(String output) {
  final line = output.trim().split(RegExp(r'\r?\n')).first.trim();
  return line.isEmpty ? null : DateTime.tryParse(line);
}

/// The Game State Integration config luma installs. Only the `round`
/// component is asked for — it carries `bomb` for every player, which is the
/// one thing the timer needs. Buffer and throttle are zero so the plant
/// arrives as soon as the game knows about it.
String cs2GsiConfig({required String token, int port = kCs2GsiPort}) =>
    '"luma bomb timer"\n'
    '{\n'
    '\t"uri"\t\t"http://127.0.0.1:$port"\n'
    '\t"timeout"\t"1.0"\n'
    '\t"buffer"\t"0.0"\n'
    '\t"throttle"\t"0.0"\n'
    '\t"heartbeat"\t"30.0"\n'
    '\t"auth"\n'
    '\t{\n'
    '\t\t"token"\t"$token"\n'
    '\t}\n'
    '\t"data"\n'
    '\t{\n'
    '\t\t"provider"\t"1"\n'
    '\t\t"round"\t\t"1"\n'
    '\t}\n'
    '}\n';

/// Follows `round.bomb` across game-state updates and reports each change.
///
/// A plant only counts when luma saw it happen: if the very first update
/// already says "planted", the plant time is unknown and a countdown from 40
/// would be wrong, so it is skipped unless the update itself marks the bomb
/// as just added or just changed.
class Cs2BombTracker {
  Cs2BombEvent? _bomb;
  bool _seenRound = false;

  Cs2BombEvent? update(Map<String, dynamic> state) {
    final round = state['round'];
    if (round is! Map) return null;

    final phase = round['phase'];
    final bomb = switch (round['bomb']) {
      _ when phase == 'freezetime' => null,
      'defused' => Cs2BombEvent.defused,
      'exploded' => Cs2BombEvent.exploded,
      _ when phase == 'over' => null,
      'planted' => Cs2BombEvent.planted,
      _ when phase == 'live' => null,
      _ => _bomb,
    };
    final previous = _bomb;
    final first = !_seenRound;
    _seenRound = true;
    _bomb = bomb;
    if (bomb == previous) return null;
    if (bomb == Cs2BombEvent.planted && first && !_justChanged(state)) {
      return null;
    }
    return bomb ?? Cs2BombEvent.cleared;
  }

  static bool _justChanged(Map<String, dynamic> state) {
    final added = state['added'];
    final addedRound = added is Map ? added['round'] : null;
    final previously = state['previously'];
    final previousRound = previously is Map ? previously['round'] : null;
    return addedRound == true ||
        (addedRound is Map && addedRound['bomb'] == true) ||
        (previousRound is Map &&
            previousRound.containsKey('bomb') &&
            previousRound['bomb'] != 'planted');
  }

  void reset() {
    _bomb = null;
    _seenRound = false;
  }
}

/// Receives CS2's game-state posts on loopback and turns them into bomb
/// events. Posts without the installed token are ignored, so nothing else on
/// the machine can start a countdown.
class Cs2GsiListener {
  Cs2GsiListener({required this.token, this.port = kCs2GsiPort, this.onUpdate});

  final String token;
  final int port;

  /// Called on every authenticated post, heartbeats included.
  final VoidCallback? onUpdate;
  final _tracker = Cs2BombTracker();
  final _events = StreamController<Cs2BombEvent>.broadcast();
  HttpServer? _server;
  DateTime? _lastUpdate;

  Stream<Cs2BombEvent> get events => _events.stream;

  /// When the game last posted anything, heartbeats included.
  DateTime? get lastUpdate => _lastUpdate;

  int? get boundPort => _server?.port;

  Future<void> start() async {
    if (_server != null) return;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server = server;
    server.listen(_handle, onError: (_) {});
  }

  static const int maxBodyBytes = 256 * 1024;

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method == 'POST') {
        if (request.contentLength > maxBodyBytes) {
          request.response.statusCode = HttpStatus.requestEntityTooLarge;
          await request.response.close();
          return;
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk
            in request.timeout(const Duration(seconds: 5))) {
          builder.add(chunk);
          if (builder.length > maxBodyBytes) {
            request.response.statusCode = HttpStatus.requestEntityTooLarge;
            await request.response.close();
            return;
          }
        }
        final body = utf8.decode(builder.takeBytes());
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) handle(decoded);
      }
      request.response.statusCode = HttpStatus.ok;
    } catch (_) {
      request.response.statusCode = HttpStatus.badRequest;
    }
    try {
      await request.response.close();
    } catch (_) {}
  }

  /// One decoded game-state update. Public so tests can feed it directly.
  @visibleForTesting
  void handle(Map<String, dynamic> state) {
    final auth = state['auth'];
    if (auth is! Map || auth['token'] != token) return;
    _lastUpdate = DateTime.now();
    onUpdate?.call();
    final event = _tracker.update(state);
    if (event != null && !_events.isClosed) _events.add(event);
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _tracker.reset();
    _lastUpdate = null;
    await server?.close(force: true);
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
  }
}

@immutable
class Cs2BombTimerOptions {
  const Cs2BombTimerOptions({
    required this.token,
    this.fuseMs = kCs2DefaultFuseMs,
    this.overlayX,
    this.overlayY,
  });

  /// Shared secret between the installed config and the listener.
  final String token;

  /// Fuse length in milliseconds, so it can be calibrated finer than a second.
  final int fuseMs;

  /// Null places the overlay automatically, centred under CS2's round timer.
  final int? overlayX;
  final int? overlayY;

  Cs2BombTimerOptions copyWith({
    int? fuseMs,
    int? Function()? overlayX,
    int? Function()? overlayY,
  }) => Cs2BombTimerOptions(
    token: token,
    fuseMs: fuseMs ?? this.fuseMs,
    overlayX: overlayX != null ? overlayX() : this.overlayX,
    overlayY: overlayY != null ? overlayY() : this.overlayY,
  );

  Map<String, Object?> toJson() => {
    'token': token,
    'fuseMs': fuseMs,
    'overlayX': overlayX,
    'overlayY': overlayY,
  };

  static Cs2BombTimerOptions fromJson(Map<String, Object?> json) {
    final token = json['token'];
    return Cs2BombTimerOptions(
      token: token is String && token.length >= 16 ? token : newCs2GsiToken(),
      fuseMs: _fuseMsFromJson(json).clamp(kCs2MinFuseMs, kCs2MaxFuseMs),
      overlayX: (json['overlayX'] as num?)?.toInt(),
      overlayY: (json['overlayY'] as num?)?.toInt(),
    );
  }
}

/// Reads `fuseMs`, falling back to the whole-second `fuseSeconds` older
/// versions saved.
int _fuseMsFromJson(Map<String, Object?> json) {
  if (json['fuseMs'] case final num ms) return ms.round();
  if (json['fuseSeconds'] case final num seconds) {
    return (seconds * 1000).round();
  }
  return kCs2DefaultFuseMs;
}

String newCs2GsiToken() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Labels the overlay draws, passed in so it speaks the app's language.
class Cs2BombOverlayLabels {
  const Cs2BombOverlayLabels({
    required this.kitOnly,
    required this.tooLate,
    required this.defused,
    required this.exploded,
    required this.preview,
    required this.move,
  });

  final String kitOnly;
  final String tooLate;
  final String defused;
  final String exploded;
  final String preview;
  final String move;
}

/// The bomb timer overlay: listens to CS2's Game State Integration and,
/// when the bomb is planted, counts the fuse down in a small transparent
/// window on top of the game (`assets/cs2_overlays/cs2-bomb-timer.ps1`).
///
/// GSI is Valve's own feature for overlays and broadcasters — the game posts
/// its state to a local address named in a config file — so nothing reads
/// the game's memory, and it is VAC-safe. One instance for the whole app, so
/// the timer keeps running while the user is elsewhere in luma.
class Cs2BombTimerService extends ChangeNotifier {
  Cs2BombTimerService._();

  static final instance = Cs2BombTimerService._();

  static const _assetPath = 'assets/cs2_overlays/cs2-bomb-timer.ps1';

  Cs2BombTimerOptions? _options;
  Cs2GsiListener? _listener;
  StreamSubscription<Cs2BombEvent>? _subscription;
  Process? _overlay;
  ServerSocket? _commandServer;
  Socket? _commandSocket;
  final List<String> _pendingCommands = [];
  Timer? _ticker;
  DateTime? _plantedAt;
  Cs2BombEvent? _lastEvent;
  bool _starting = false;
  bool _wasConnected = false;

  static bool get supported => Platform.isWindows;

  bool get running => _listener != null;
  bool get starting => _starting;
  Cs2BombTimerOptions? get options => _options;
  Cs2BombEvent? get lastEvent => _lastEvent;

  /// Whether CS2 has posted in the last minute. The config asks for a
  /// heartbeat every 30 seconds, so silence past that means the game is
  /// closed or was started before the config was installed.
  bool get gameConnected {
    final last = _listener?.lastUpdate;
    return last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 1);
  }

  /// Time left on the fuse, or null while no bomb is ticking.
  Duration? get remaining {
    final planted = _plantedAt;
    final options = _options;
    if (planted == null || options == null) return null;
    final left =
        Duration(milliseconds: options.fuseMs) -
        DateTime.now().difference(planted);
    return left.isNegative ? Duration.zero : left;
  }

  Future<File> _optionsFile() async => File(
    '${(await Cs2TranslatorService.instance.dataDir()).path}'
    '${Platform.pathSeparator}bomb_timer.json',
  );

  Future<Cs2BombTimerOptions> loadOptions() async {
    if (_options case final options?) return options;
    Cs2BombTimerOptions options;
    try {
      final file = await _optionsFile();
      options = await file.exists()
          ? Cs2BombTimerOptions.fromJson(
              jsonDecode(await file.readAsString()) as Map<String, Object?>,
            )
          : Cs2BombTimerOptions(token: newCs2GsiToken());
    } catch (_) {
      options = Cs2BombTimerOptions(token: newCs2GsiToken());
    }
    _options = options;
    await _saveOptions(options);
    return options;
  }

  Future<void> _saveOptions(Cs2BombTimerOptions options) async {
    try {
      await (await _optionsFile()).writeAsString(jsonEncode(options.toJson()));
    } catch (_) {}
  }

  Future<void> updateOptions(Cs2BombTimerOptions options) async {
    _options = options;
    notifyListeners();
    await _saveOptions(options);
  }

  Future<File?> _configFile() async {
    final log = await Cs2TranslatorService.instance.findConsoleLog();
    if (log == null) return null;
    final cfg = Directory(
      '${File(log).parent.path}${Platform.pathSeparator}cfg',
    );
    if (!await cfg.exists()) return null;
    return File('${cfg.path}${Platform.pathSeparator}$kCs2GsiConfigFile');
  }

  /// Whether the game folder already holds the config with this device's
  /// token. Null when CS2 itself could not be found.
  Future<bool?> configInstalled() async {
    final file = await _configFile();
    if (file == null) return null;
    final options = await loadOptions();
    try {
      return await file.exists() &&
          (await file.readAsString()).contains(options.token);
    } catch (_) {
      return false;
    }
  }

  /// Writes the config into CS2's cfg folder. Returns an error, or null.
  ///
  /// An identical file is left alone, so a reinstall does not move its
  /// modified time past the game's start and raise a false restart warning.
  Future<String?> installConfig() async {
    final file = await _configFile();
    if (file == null) return 'not_found';
    final options = await loadOptions();
    final config = cs2GsiConfig(token: options.token);
    try {
      if (await file.exists() && await file.readAsString() == config) {
        return null;
      }
      await file.writeAsString(config, flush: true);
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// When the running `cs2.exe` started, or null when the game is closed.
  Future<DateTime?> _gameStartTime() async {
    try {
      final result = await Process.run('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r"$p = Get-Process -Name cs2 -ErrorAction SilentlyContinue | "
            r"Select-Object -First 1; "
            r"if ($p) { $p.StartTime.ToUniversalTime().ToString('o') }",
      ]).timeout(const Duration(seconds: 10));
      return parseCs2StartTime('${result.stdout}');
    } catch (_) {
      return null;
    }
  }

  /// Whether CS2 is open but was started before the config was written, so
  /// it has not loaded it and will stay silent until it is restarted.
  Future<bool> gameNeedsRestart() async {
    if (!supported || gameConnected) return false;
    final file = await _configFile();
    if (file == null) return false;
    try {
      if (!await file.exists()) return false;
      return cs2NeedsRestart(
        gameStarted: await _gameStartTime(),
        configWritten: await file.lastModified(),
      );
    } catch (_) {
      return false;
    }
  }

  /// Starts listening and opens the overlay. Returns an error, or null.
  Future<String?> start(Cs2BombOverlayLabels labels) async {
    if (!supported || running || _starting) return null;
    _starting = true;
    notifyListeners();
    final options = await loadOptions();
    final listener = Cs2GsiListener(
      token: options.token,
      onUpdate: () {
        if (_wasConnected) return;
        _wasConnected = true;
        notifyListeners();
      },
    );
    try {
      await listener.start();
    } on SocketException {
      _starting = false;
      notifyListeners();
      return 'port_in_use';
    }
    _listener = listener;
    _subscription = listener.events.listen(_onEvent);
    final error = await _openOverlay(options, labels);
    _starting = false;
    if (error != null) {
      await _stopListening();
    } else {
      _send('PREVIEW');
    }
    notifyListeners();
    return error;
  }

  Future<String?> _openOverlay(
    Cs2BombTimerOptions options,
    Cs2BombOverlayLabels labels,
  ) async {
    try {
      final dir = await Cs2TranslatorService.instance.dataDir();
      final script = File(
        '${dir.path}${Platform.pathSeparator}cs2-bomb-timer.ps1',
      );
      final data = await rootBundle.load(_assetPath);
      await script.writeAsBytes(data.buffer.asUint8List(), flush: true);
      final commands = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _commandServer = commands;
      commands.listen((socket) {
        if (_commandSocket != null) {
          socket.destroy();
          return;
        }
        _commandSocket = socket;
        socket.done.catchError((_) {}).ignore();
        for (final command in _pendingCommands) {
          socket.writeln(command);
        }
        _pendingCommands.clear();
        if (remaining case final left?) {
          socket.writeln('PLANT ${left.inMilliseconds}');
        }
      });
      final process = await Process.start('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        script.path,
        '-CommandPort',
        '${commands.port}',
        '-OverlayX',
        '${options.overlayX ?? -1}',
        '-OverlayY',
        '${options.overlayY ?? -1}',
        '-FuseSeconds',
        (options.fuseMs / 1000).toString(),
        '-LabelKit',
        labels.kitOnly,
        '-LabelLate',
        labels.tooLate,
        '-LabelDefused',
        labels.defused,
        '-LabelExploded',
        labels.exploded,
        '-LabelPreview',
        labels.preview,
        '-LabelMove',
        labels.move,
      ]);
      _overlay = process;
      process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_onOverlayLine);
      process.stderr.drain<void>().ignore();
      unawaited(
        process.exitCode.then((_) {
          if (identical(_overlay, process)) {
            _overlay = null;
            unawaited(stop());
          }
        }),
      );
      return null;
    } catch (e) {
      await _closeCommands();
      return '$e';
    }
  }

  Future<void> _closeCommands() async {
    _pendingCommands.clear();
    final socket = _commandSocket;
    _commandSocket = null;
    final server = _commandServer;
    _commandServer = null;
    socket?.destroy();
    await server?.close();
  }

  void _onOverlayLine(String line) {
    final position = parseCs2OverlayPosition(line);
    final options = _options;
    if (position == null || options == null) return;
    unawaited(
      updateOptions(
        options.copyWith(
          overlayX: () => position.x,
          overlayY: () => position.y,
        ),
      ),
    );
  }

  /// Sends a command to the overlay, or holds it until the overlay has
  /// connected. A plant is never held: its time left would be stale by then,
  /// so the connect handler sends the countdown as it stands instead.
  void _send(String command) {
    final socket = _commandSocket;
    if (socket == null) {
      if (_overlay != null && !command.startsWith('PLANT')) {
        _pendingCommands.add(command);
      }
      return;
    }
    try {
      socket.writeln(command);
    } catch (_) {}
  }

  void _onEvent(Cs2BombEvent event) {
    _lastEvent = event;
    switch (event) {
      case Cs2BombEvent.planted:
        _plantedAt = DateTime.now();
        _send('PLANT ${remaining!.inMilliseconds}');
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
          if (remaining == Duration.zero) _clearCountdown();
          notifyListeners();
        });
      case Cs2BombEvent.defused:
        _clearCountdown();
        _send('DEFUSED');
      case Cs2BombEvent.exploded:
        _clearCountdown();
        _send('EXPLODED');
      case Cs2BombEvent.cleared:
        _clearCountdown();
        _send('CLEAR');
    }
    notifyListeners();
  }

  void _clearCountdown() {
    _ticker?.cancel();
    _ticker = null;
    _plantedAt = null;
  }

  /// Plays a plant through the overlay without the game, to check where it
  /// sits and how it reads.
  void simulatePlant() {
    if (running) _onEvent(Cs2BombEvent.planted);
  }

  /// Shows the placeholder again so the overlay can be dragged.
  void showPreview() => _send('PREVIEW');

  Future<void> _stopListening() async {
    _wasConnected = false;
    await _subscription?.cancel();
    _subscription = null;
    final listener = _listener;
    _listener = null;
    await listener?.dispose();
  }

  Future<void> stop() async {
    _clearCountdown();
    _lastEvent = null;
    final overlay = _overlay;
    _overlay = null;
    await _closeCommands();
    overlay?.kill();
    await _stopListening();
    notifyListeners();
  }
}
