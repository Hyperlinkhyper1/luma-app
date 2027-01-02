import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../l10n/current_l.dart';
import 'audio_engine.dart';
import 'audio_types.dart';
import 'default_microphone.dart';
import 'eq.dart';
import 'soundboard.dart';
import 'system_eq.dart';

/// Owns the Audio Tools settings and the running mic → EQ → output route.
/// Lives for the app's lifetime (see [main.dart]) rather than the page's, so
/// the voice changer keeps running during a call while luma is elsewhere.
class AudioToolsRepository extends ChangeNotifier {
  AudioToolsRepository({
    @visibleForTesting AudioDevices? devices,
    @visibleForTesting SystemEq? systemEq,
    @visibleForTesting this._defaultMicrophone = const DefaultMicrophone(),
    @visibleForTesting Soundboard? soundboard,
  }) : _devices = devices ?? AudioDevices.empty,
       _systemEq = systemEq ?? SystemEq(),
       soundboard = soundboard ?? Soundboard() {
    this.soundboard.addListener(_updateHearing);
  }

  /// The user's own sounds, mixed into the voice while the engine runs.
  final Soundboard soundboard;

  File? _file;
  bool _loaded = false;

  AudioDevices _devices;
  bool _refreshingDevices = false;
  String? _inputId;
  String? _outputId;
  bool _monitor = false;
  bool _bypass = false;
  bool _autoStart = false;
  bool _outputChosen = false;

  final DefaultMicrophone _defaultMicrophone;
  bool _beDefault = true;
  HeldMicrophone? _held;
  Future<void> _defaultWork = Future.value();
  (bool, bool)? _hearing;
  bool _disposed = false;
  EqSettings _eq = EqPreset.flat.settings;

  AudioEngine? _engine;
  bool _starting = false;
  AudioEngineError? _error;
  Timer? _saveTimer;

  final SystemEq _systemEq;
  SystemEqStatus _systemEqStatus = SystemEqStatus.none;
  bool _systemEqPaused = false;
  bool _systemEqBusy = false;
  SystemEqResult? _systemEqResult;
  Timer? _systemEqWriteTimer;

  /// Updated ~20 times a second while running; kept apart from
  /// [notifyListeners] so the meters don't rebuild the whole page.
  final ValueNotifier<AudioLevels> levels = ValueNotifier(AudioLevels.silent);

  bool get supported => AudioEngine.supported;
  bool get loaded => _loaded;
  AudioDevices get devices => _devices;
  bool get refreshingDevices => _refreshingDevices;

  /// Null means "follow the Windows default device".
  String? get inputId => _inputId;
  String? get outputId => _outputId;
  bool get monitor => _monitor;
  bool get bypass => _bypass;
  bool get autoStart => _autoStart;
  EqSettings get eq => _eq;

  bool get running => _engine != null;
  bool get starting => _starting;
  AudioEngineError? get error => _error;

  /// The preset the current curve matches exactly, if any.
  EqPreset? get activePreset {
    for (final p in EqPreset.values) {
      if (p.settings == _eq) return p;
    }
    return null;
  }

  /// The system-wide EQ: luma's curve applied to a microphone inside
  /// Windows, so Discord hears it with no virtual cable (see [SystemEq]).
  bool get systemEqAvailable => supported && _systemEq.available;
  SystemEqStatus get systemEqStatus => _systemEqStatus;
  bool get systemEqPaused => _systemEqPaused;
  bool get systemEqBusy => _systemEqBusy;

  /// The outcome of the last install/uninstall, while it's worth showing.
  SystemEqResult? get systemEqResult => _systemEqResult;

  /// A microphone Discord and games can choose that luma can feed, if this
  /// PC has one.
  VirtualMicrophone? get virtualMicrophone => _devices.virtualMicrophone;

  /// The microphone other apps hear with the output as it is now.
  VirtualMicrophone? get activeMicrophone =>
      _devices.microphoneFedBy(_outputId ?? _devices.defaultOutputId);

  /// Others hear luma right now.
  bool get microphoneOn => running && activeMicrophone != null;

  /// Whether luma's microphone becomes the Windows default while it is on.
  bool get beDefault => _beDefault;

  /// The user's own default microphone, also while luma's has its place.
  String? get defaultInputId {
    final id = _devices.defaultInputId;
    final held = _held;
    if (held != null && id == held.id) return held.previous.first;
    return id;
  }

  /// The mic the routing uses: the chosen one, else the Windows default.
  /// Never the one luma feeds, which would only hear itself.
  String? get resolvedInputId {
    final own = activeMicrophone?.input.id;
    bool usable(String? id) => id != null && id != own;
    if (usable(_inputId)) return _inputId;
    final standard = defaultInputId;
    if (usable(standard) || own == null) return standard;
    for (final d in _devices.inputs) {
      if (usable(d.id) && !d.isVirtualCable) return d.id;
    }
    return null;
  }

  AudioDevice? get resolvedInput {
    final id = resolvedInputId;
    for (final d in _devices.inputs) {
      if (d.id == id) return d;
    }
    return null;
  }

  bool get systemEqOnInput {
    final id = resolvedInputId;
    return id != null && _systemEqStatus.endpoints.contains(id.toLowerCase());
  }

  /// Once Windows applies the curve to the mic itself, routing that mic
  /// through the engine as well would EQ the voice twice.
  bool get _engineBypass => _bypass || (systemEqOnInput && !_systemEqPaused);

  /// True when the chosen output is a real speaker/headset rather than a
  /// virtual cable, i.e. nothing else will pick the processed voice up.
  bool get outputIsVirtualCable {
    final id = _outputId ?? _devices.defaultOutputId;
    for (final d in _devices.outputs) {
      if (d.id == id) return d.isVirtualCable;
    }
    return false;
  }

  Future<void> init() async {
    await _load();
    await soundboard.init();
    if (!supported) return;
    await _recoverDefault();
    await refreshDevices();
    await refreshSystemEq();
    if (_autoStart) await start();
  }

  Future<void> refreshSystemEq() async {
    if (!systemEqAvailable) return;
    _systemEqStatus = await _systemEq.status();
    if (_systemEqStatus.installed) await _writeSystemEqConfig();
    _engine?.setBypass(_engineBypass);
    notifyListeners();
  }

  Future<void> _writeSystemEqConfig() => _systemEq.writeConfig(
    SystemEqConfig.encode(_eq, enabled: !_bypass && !_systemEqPaused),
  );

  void _scheduleSystemEqWrite() {
    if (!_systemEqStatus.installed) return;
    _systemEqWriteTimer?.cancel();
    _systemEqWriteTimer = Timer(
      const Duration(milliseconds: 60),
      _writeSystemEqConfig,
    );
  }

  /// Puts the EQ on the routing's microphone. Raises a UAC prompt.
  Future<void> enableSystemEq() => _runSystemEq((id) async {
    final result = await _systemEq.install(id);
    if (result.succeeded) _systemEqPaused = false;
    return result;
  });

  /// Reinstalls on the same mic so Program Files gets this build's APO.
  Future<void> updateSystemEq() => _runSystemEq(_systemEq.install);

  /// Restores the routing's microphone exactly as it was. Raises a UAC
  /// prompt.
  Future<void> disableSystemEq() => _runSystemEq(_systemEq.uninstall);

  Future<void> _runSystemEq(
    Future<SystemEqResult> Function(String deviceId) action,
  ) async {
    final id = resolvedInputId;
    if (id == null || _systemEqBusy) return;
    _systemEqBusy = true;
    _systemEqResult = null;
    notifyListeners();
    // The helper restarts Windows audio, which would knock the engine's
    // streams over anyway; reopen them cleanly afterwards.
    final wasRunning = running;
    if (wasRunning) await _stopEngine();
    final result = await action(id);
    _systemEqStatus = await _systemEq.status();
    if (_systemEqStatus.installed) await _writeSystemEqConfig();
    _systemEqResult = result == SystemEqResult.ok ? null : result;
    _systemEqBusy = false;
    _scheduleSave();
    notifyListeners();
    if (wasRunning) await start();
  }

  void setSystemEqPaused(bool paused) {
    _systemEqPaused = paused;
    _engine?.setBypass(_engineBypass);
    _scheduleSystemEqWrite();
    _scheduleSave();
    notifyListeners();
  }

  void clearSystemEqResult() {
    _systemEqResult = null;
    notifyListeners();
  }

  Future<void> _load() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _file = File('${dir.path}/audio_tools_settings.json');
      if (await _file!.exists()) {
        final data =
            jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        _inputId = data['inputId'] as String?;
        _outputId = data['outputId'] as String?;
        _outputChosen = data['outputChosen'] as bool? ?? _outputId != null;
        _beDefault = data['beDefault'] as bool? ?? true;
        _held = HeldMicrophone.fromJson(data['heldMicrophone']);
        _monitor = data['monitor'] as bool? ?? false;
        _bypass = data['bypass'] as bool? ?? false;
        _autoStart = data['autoStart'] as bool? ?? false;
        _systemEqPaused = data['systemEqPaused'] as bool? ?? false;
        final eq = data['eq'];
        if (eq is Map) _eq = EqSettings.fromJson(eq.cast<String, dynamic>());
      }
    } catch (_) {
      // Best-effort load; defaults stand if the file is missing or corrupt.
    }
    _loaded = true;
    notifyListeners();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  /// Bumped on every save, so sync follows the EQ without also waking up
  /// for every level-meter repaint.
  final ValueNotifier<int> syncRevision = ValueNotifier(0);

  /// Only the curve and the bypass switch travel between devices — device
  /// ids and the system EQ install are specific to this machine.
  Future<Object?> exportData() async => {'bypass': _bypass, 'eq': _eq.toJson()};

  Future<void> importData(Object? data) async {
    if (data is! Map<String, dynamic>) {
      throw FormatException(currentL.audioToolsInvalidSnapshot);
    }
    final eq = data['eq'];
    if (eq is Map) setEq(EqSettings.fromJson(eq.cast<String, dynamic>()));
    final bypass = data['bypass'];
    if (bypass is bool && bypass != _bypass) setBypass(bypass);
  }

  Future<void> _saving = Future.value();

  /// Whole files only, one after the other: it also remembers which
  /// microphone to give back.
  Future<void> _save() {
    syncRevision.value++;
    return _saving = _saving.then((_) => _write());
  }

  Future<void> _write() async {
    final file = _file;
    if (file == null) return;
    try {
      final whole = File('${file.path}.new');
      await whole.writeAsString(
        jsonEncode({
          'inputId': _inputId,
          'outputId': _outputId,
          'outputChosen': _outputChosen,
          'beDefault': _beDefault,
          'heldMicrophone': _held?.toJson(),
          'monitor': _monitor,
          'bypass': _bypass,
          'autoStart': _autoStart,
          'systemEqPaused': _systemEqPaused,
          'eq': _eq.toJson(),
        }),
        flush: true,
      );
      await whole.rename(file.path);
    } catch (_) {
      // Best-effort save; a failure here shouldn't crash the app.
    }
  }

  Future<void> refreshDevices() async {
    if (!supported || _refreshingDevices) return;
    _refreshingDevices = true;
    notifyListeners();
    try {
      _devices = await AudioEngine.listDevices();
    } catch (_) {
      _devices = AudioDevices.empty;
    }
    _refreshingDevices = false;
    notifyListeners();
  }

  Future<void> start() async {
    if (!supported || running || _starting) return;
    _starting = true;
    _error = null;
    notifyListeners();
    final microphone = activeMicrophone;
    final hearing = _hearing = _wantedHearing;
    try {
      final engine = _engine = await AudioEngine.start(
        inputId: resolvedInputId,
        outputId: _outputId,
        steamMicrophoneId: microphone?.input.isSteamMicrophone ?? false
            ? microphone!.input.id
            : null,
        hearVoice: hearing.$1,
        hearSounds: hearing.$2,
        eq: _eq,
        bypass: _engineBypass,
        onLevels: (l) => levels.value = l,
        onError: _onEngineError,
        onSoundEnded: soundboard.ended,
      );
      soundboard.attach(engine);
    } on AudioEngineException catch (e) {
      _error = e.error;
    } catch (_) {
      _error = AudioEngineError.failed;
    }
    _starting = false;
    notifyListeners();
    _updateHearing();
    _updateDefault();
  }

  (bool, bool) get _wantedHearing =>
      (_monitor, soundboard.hear && soundboard.clips.isNotEmpty);

  void _updateHearing() {
    final engine = _engine;
    final wanted = _wantedHearing;
    if (engine == null || wanted == _hearing) return;
    _hearing = wanted;
    engine.setHearing(voice: wanted.$1, sounds: wanted.$2);
  }

  /// Makes the Windows default microphone what it should be now. One change
  /// at a time, in the order they were asked for.
  void _updateDefault() => _defaultWork = _defaultWork.then((_) async {
    final target = microphoneOn && _beDefault
        ? activeMicrophone!.input.id
        : null;
    if (target == _held?.id) return;
    try {
      if (_held != null) {
        await _defaultMicrophone.giveBack();
        _held = null;
      }
      if (target != null) {
        final previous = await _defaultMicrophone.read();
        if (previous.length == 3 && previous.any((id) => id != target)) {
          final held = _held = HeldMicrophone(id: target, previous: previous);
          await _save();
          if (!await _defaultMicrophone.take(held)) _held = null;
        }
      }
    } catch (_) {
      // The microphone itself still works; the user can choose it by hand.
    }
    await _save();
    if (!_disposed) notifyListeners();
  });

  /// A luma that was cut off left its own microphone as the default, and
  /// that one is silent now.
  Future<void> _recoverDefault() async {
    final held = _held;
    if (held == null) return;
    _held = null;
    try {
      await _defaultMicrophone.recover(held);
    } catch (_) {
      // Nothing more can be done from here; Windows still lets the user pick.
    }
    await _save();
  }

  void _onEngineError(AudioEngineError error) {
    _engine = null;
    soundboard.attach(null);
    _error = error;
    levels.value = AudioLevels.silent;
    notifyListeners();
    _updateDefault();
  }

  Future<void> stop() async {
    await _stopEngine();
    _updateDefault();
  }

  Future<void> _stopEngine() async {
    final engine = _engine;
    if (engine == null) return;
    _engine = null;
    soundboard.attach(null);
    levels.value = AudioLevels.silent;
    notifyListeners();
    await engine.stop();
  }

  Future<void> toggle() async {
    if (running) return stop();
    final microphone = virtualMicrophone;
    if (!_outputChosen && microphone != null) _choose(microphone.output.id);
    await start();
  }

  /// Everything it takes for Discord and games to hear luma.
  Future<void> turnOnMicrophone() async {
    final microphone = activeMicrophone ?? virtualMicrophone;
    if (microphone == null) return;
    if (_outputId != microphone.output.id) {
      await _stopEngine();
      _choose(microphone.output.id);
    }
    await start();
  }

  void _choose(String? outputId) {
    _outputId = outputId;
    _outputChosen = true;
    _scheduleSave();
    notifyListeners();
  }

  void setBeDefault(bool value) {
    _beDefault = value;
    _scheduleSave();
    notifyListeners();
    _updateDefault();
  }

  /// Device and monitor changes need the streams reopened.
  Future<void> _restartIfRunning() async {
    if (!running) return;
    // The default microphone stays as it is meanwhile, so that apps don't
    // switch back and forth.
    await _stopEngine();
    await start();
  }

  Future<void> setInput(String? id) async {
    _inputId = id;
    _systemEqResult = null;
    _scheduleSave();
    notifyListeners();
    await _restartIfRunning();
  }

  Future<void> setOutput(String? id) async {
    final changed = id != _outputId;
    _choose(id);
    if (changed) await _restartIfRunning();
  }

  void setMonitor(bool value) {
    _monitor = value;
    _updateHearing();
    _scheduleSave();
    notifyListeners();
  }

  void setBypass(bool value) {
    _bypass = value;
    _engine?.setBypass(_engineBypass);
    _scheduleSystemEqWrite();
    _scheduleSave();
    notifyListeners();
  }

  void setAutoStart(bool value) {
    _autoStart = value;
    _scheduleSave();
    notifyListeners();
  }

  void setEq(EqSettings eq) {
    if (eq == _eq) return;
    _eq = eq;
    _engine?.updateEq(eq);
    _scheduleSystemEqWrite();
    _scheduleSave();
    notifyListeners();
  }

  void setBand(int index, EqBand band) => setEq(_eq.withBand(index, band));

  void setPreamp(double db) => setEq(_eq.copyWith(preampDb: db));

  void setPitch(double semitones) => setEq(_eq.copyWith(pitchSemitones: semitones));

  void setFormant(double semitones) =>
      setEq(_eq.copyWith(formantSemitones: semitones));

  void applyPreset(EqPreset preset) => setEq(preset.settings);

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    unawaited(_save());
    if (_systemEqWriteTimer?.isActive ?? false) {
      _systemEqWriteTimer!.cancel();
      unawaited(_writeSystemEqConfig());
    }
    soundboard
      ..removeListener(_updateHearing)
      ..dispose();
    unawaited(_engine?.stop());
    _engine = null;
    levels.dispose();
    super.dispose();
  }
}
