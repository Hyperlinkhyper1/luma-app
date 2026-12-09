import 'dart:convert';

/// Pure-Dart data model for recorded Auto Clicker macros.
///
/// A macro is a flat list of [MacroEvent]s. Each event records the delay
/// since the previous event, so playback can reconstruct the original
/// timing. Coordinates are physical screen pixels, matching the values the
/// low-level Windows hooks report.

/// Version of the `auto_clicker_macros.json` file format. Bump when the
/// on-disk shape changes incompatibly; older builds ignore files they do
/// not understand instead of guessing.
const int kMacroFileVersion = 1;

/// Minimum spacing between two kept move events after coalescing.
const int kMacroMinMoveIntervalMs = 10;

enum MacroEventType { move, down, up, wheel, keyDown, keyUp }

/// Mouse button an event belongs to. [none] for moves, wheels, and keys.
enum MacroButton { none, left, middle, right, x1, x2 }

/// How many times playback repeats a macro.
enum MacroLoopMode { once, times, untilStopped }

/// True when a low-level mouse hook Flags word says the event was injected
/// by synthetic input (`LLMHF_INJECTED`), e.g. by our own playback. Events
/// like these must never be recorded or a recording would capture itself.
bool isInjectedMouseEvent(int flags) => flags & 0x01 != 0;

/// True when a low-level keyboard hook Flags word says the event was
/// injected (`LLKHF_INJECTED`, 0x10). Note the extended-key bit is 0x01 for
/// keyboards, unlike the mouse flags, so the masks differ on purpose.
bool isInjectedKeyboardEvent(int flags) => flags & 0x10 != 0;

/// One recorded input event.
class MacroEvent {
  const MacroEvent({
    required this.type,
    this.button = MacroButton.none,
    this.x = 0,
    this.y = 0,
    this.delayMs = 0,
    this.wheelDelta = 0,
    this.virtualKey = 0,
    this.scanCode = 0,
  });

  final MacroEventType type;
  final MacroButton button;
  final int x;
  final int y;

  /// Milliseconds since the previous event (or since recording started).
  final int delayMs;

  /// Signed wheel delta for [MacroEventType.wheel] events (120 per notch).
  final int wheelDelta;

  /// Windows virtual-key code for key events; 0 for mouse events.
  final int virtualKey;

  /// Hardware scan code for key events; recorded for fidelity, playback
  /// synthesizes by virtual-key code.
  final int scanCode;

  MacroEvent withDelayMs(int delay) => MacroEvent(
        type: type,
        button: button,
        x: x,
        y: y,
        delayMs: delay,
        wheelDelta: wheelDelta,
        virtualKey: virtualKey,
        scanCode: scanCode,
      );

  Map<String, Object?> toJson() => {
        'type': type.name,
        'button': button.name,
        'x': x,
        'y': y,
        'delayMs': delayMs,
        if (wheelDelta != 0) 'wheelDelta': wheelDelta,
        if (virtualKey != 0) 'virtualKey': virtualKey,
        if (scanCode != 0) 'scanCode': scanCode,
      };

  factory MacroEvent.fromJson(Map<String, dynamic> json) {
    return MacroEvent(
      type: MacroEventType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => MacroEventType.move,
      ),
      button: MacroButton.values.firstWhere(
        (b) => b.name == json['button'],
        orElse: () => MacroButton.none,
      ),
      x: (json['x'] as num?)?.toInt() ?? 0,
      y: (json['y'] as num?)?.toInt() ?? 0,
      delayMs: (json['delayMs'] as num?)?.toInt() ?? 0,
      wheelDelta: (json['wheelDelta'] as num?)?.toInt() ?? 0,
      virtualKey: (json['virtualKey'] as num?)?.toInt() ?? 0,
      scanCode: (json['scanCode'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MacroEvent &&
      other.type == type &&
      other.button == button &&
      other.x == x &&
      other.y == y &&
      other.delayMs == delayMs &&
      other.wheelDelta == wheelDelta &&
      other.virtualKey == virtualKey &&
      other.scanCode == scanCode;

  @override
  int get hashCode => Object.hash(
        type,
        button,
        x,
        y,
        delayMs,
        wheelDelta,
        virtualKey,
        scanCode,
      );
}

/// A named, recorded sequence of events.
class RecordedMacro {
  const RecordedMacro({
    required this.id,
    required this.name,
    required this.events,
    this.createdAtMs = 0,
  });

  final String id;
  final String name;
  final List<MacroEvent> events;
  final int createdAtMs;

  int get eventCount => events.length;

  /// Total replay time at 1x speed: the sum of every event delay.
  int get durationMs => events.fold(0, (sum, e) => sum + e.delayMs);

  RecordedMacro copyWith({String? name}) => RecordedMacro(
        id: id,
        name: name ?? this.name,
        events: events,
        createdAtMs: createdAtMs,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'createdAtMs': createdAtMs,
        'events': [for (final e in events) e.toJson()],
      };

  factory RecordedMacro.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    return RecordedMacro(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      events: [
        if (rawEvents is List)
          for (final e in rawEvents)
            if (e is Map) MacroEvent.fromJson(e.cast<String, dynamic>()),
      ],
    );
  }
}

/// Serializes the whole macro library to the on-disk file shape.
String encodeMacroLibrary(List<RecordedMacro> macros) {
  return jsonEncode({
    'version': kMacroFileVersion,
    'macros': [for (final m in macros) m.toJson()],
  });
}

/// Parses [encodeMacroLibrary] output. Returns an empty list for files
/// from a newer format version rather than misreading them.
List<RecordedMacro> decodeMacroLibrary(String source) {
  final decoded = jsonDecode(source);
  if (decoded is! Map<String, dynamic>) return const [];
  final version = (decoded['version'] as num?)?.toInt() ?? 0;
  if (version > kMacroFileVersion) return const [];
  final raw = decoded['macros'];
  if (raw is! List) return const [];
  return [
    for (final m in raw)
      if (m is Map) RecordedMacro.fromJson(m.cast<String, dynamic>()),
  ];
}

/// Reduces [input] so kept move events are at most one per
/// [minMoveIntervalMs], while never losing the cursor position a click
/// depends on:
///
/// - A move that arrives sooner than the interval after the last kept move
///   is held back as "pending".
/// - The next qualifying move supersedes the pending one (its delay rolls
///   into the kept move, so total timing is preserved).
/// - If a non-move event arrives while a move is pending, the pending move
///   is emitted first, so a click fires at the latest recorded position.
/// - A trailing pending move is emitted so the final position survives.
///
/// Emitted delays are recomputed from absolute event times, so the sum of
/// delays is unchanged apart from the first event's own delay.
List<MacroEvent> coalesceMacroEvents(
  List<MacroEvent> input, {
  int minMoveIntervalMs = kMacroMinMoveIntervalMs,
}) {
  final out = <MacroEvent>[];
  var now = 0;
  var lastEmittedAt = 0;
  int? lastKeptMoveAt;
  MacroEvent? pendingMove;
  var pendingAt = 0;

  void emit(MacroEvent e, int at) {
    out.add(e.withDelayMs(at - lastEmittedAt));
    lastEmittedAt = at;
  }

  for (final e in input) {
    now += e.delayMs;
    if (e.type == MacroEventType.move) {
      final sinceMove = lastKeptMoveAt == null ? null : now - lastKeptMoveAt!;
      if (sinceMove == null || sinceMove >= minMoveIntervalMs) {
        pendingMove = null;
        lastKeptMoveAt = now;
        emit(e, now);
      } else {
        pendingMove = e;
        pendingAt = now;
      }
    } else {
      if (pendingMove != null) {
        emit(pendingMove, pendingAt);
        lastKeptMoveAt = pendingAt;
        pendingMove = null;
      }
      emit(e, now);
    }
  }
  if (pendingMove != null) {
    emit(pendingMove, pendingAt);
  }
  return out;
}
