import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import 'audio_types.dart';
import 'eq.dart';
import 'resampler.dart';

const _sampleRate = kAudioSampleRate;

/// Lets the shared-mode engine resample and remix to the format we ask for,
/// so every device is opened as 48 kHz float regardless of its mix format.
const _autoConvertPcm = 0x80000000;
const _srcDefaultQuality = 0x08000000;
const _eventCallback = 0x00040000;

/// 100 ms shared buffers, in 100 ns units.
const _bufferDuration = 1000000;

/// Silence queued on the output before the first block, to absorb jitter.
const _prefillMs = 20;

/// No two devices keep exactly the same time, and over a long call that adds
/// up. So the output speeds up or slows down by at most this share,
/// inaudibly, to keep [_prefillMs] queued.
const _maxSpeedChange = 0.01;

/// Beyond this much queued audio, incoming blocks are dropped, so that the
/// delay after a hiccup doesn't stay.
const _maxQueuedMs = 60;

const _levelInterval = Duration(milliseconds: 50);

/// Routes a microphone through the EQ into an output device in real time,
/// using WASAPI shared mode. All audio work happens on a background isolate;
/// this object is the main isolate's handle to it.
class AudioEngine implements SoundOutput {
  AudioEngine._(this._isolate, this._commands, this._exited);

  static bool get supported => Platform.isWindows;

  final Isolate _isolate;
  final SendPort _commands;
  final Future<void> _exited;

  static Future<AudioDevices> listDevices() async {
    if (!supported) return AudioDevices.empty;
    return Isolate.run(_enumerateDevices);
  }

  /// Which apps are listening to which microphone right now, luma left out.
  /// It only asks Windows who has one open and hears nothing itself.
  static Future<MicrophoneApps> listMicrophoneApps() async {
    if (!supported) return const {};
    return Isolate.run(_enumerateMicrophoneApps);
  }

  /// Opens the devices and starts routing. Throws [AudioEngineException]
  /// when a device can't be opened. After a successful start, [onError]
  /// reports the engine stopping on its own (e.g. the mic was unplugged).
  ///
  /// [steamMicrophoneId] is the microphone side when the output is Steam's:
  /// its driver hands samples over as they are, so luma has to play at the
  /// rate that side runs at.
  static Future<AudioEngine> start({
    required String? inputId,
    required String? outputId,
    required String? steamMicrophoneId,
    required bool hearVoice,
    required bool hearSounds,
    required EqSettings eq,
    required bool bypass,
    required void Function(AudioLevels levels) onLevels,
    required void Function(AudioEngineError error) onError,
    required void Function(String id) onSoundEnded,
  }) async {
    if (!supported) {
      throw const AudioEngineException(AudioEngineError.failed);
    }
    final port = ReceivePort();
    final ready = Completer<SendPort>();
    final exited = Completer<void>();
    SendPort? commands;

    void fail(AudioEngineError error, String? detail) {
      if (!ready.isCompleted) {
        ready.completeError(AudioEngineException(error, detail));
      } else {
        onError(error);
      }
    }

    port.listen((msg) {
      if (msg is SendPort) {
        commands = msg;
      } else if (msg == null) {
        if (!ready.isCompleted) fail(AudioEngineError.failed, 'exited');
        if (!exited.isCompleted) exited.complete();
        port.close();
      } else if (msg is List) {
        fail(AudioEngineError.failed, msg.isEmpty ? null : '${msg.first}');
      } else if (msg is Map) {
        switch (msg['t']) {
          case 'started':
            if (!ready.isCompleted) ready.complete(commands!);
          case 'levels':
            onLevels(
              AudioLevels(
                (msg['in'] as num).toDouble(),
                (msg['out'] as num).toDouble(),
              ),
            );
          case 'soundEnded':
            onSoundEnded(msg['id'] as String);
          case 'error':
            fail(
              AudioEngineError.values.byName(msg['code'] as String),
              msg['detail'] as String?,
            );
        }
      }
    });

    final isolate = await Isolate.spawn(
      _audioMain,
      _StartArgs(
        reply: port.sendPort,
        inputId: inputId,
        outputId: outputId,
        steamMicrophoneId: steamMicrophoneId,
        hearVoice: hearVoice,
        hearSounds: hearSounds,
        eq: eq.toJson(),
        bypass: bypass,
      ),
      onError: port.sendPort,
      onExit: port.sendPort,
      debugName: 'luma-audio-tools',
    );
    final sendPort = await ready.future;
    return AudioEngine._(isolate, sendPort, exited.future);
  }

  void updateEq(EqSettings eq) =>
      _commands.send({'t': 'eq', 'eq': eq.toJson()});

  void setBypass(bool bypass) => _commands.send({'t': 'bypass', 'v': bypass});

  /// What also plays on the default speakers.
  void setHearing({required bool voice, required bool sounds}) =>
      _commands.send({'t': 'hearing', 'voice': voice, 'sounds': sounds});

  /// Mixes a clip (mono, 48 kHz) into the voice, after the EQ.
  @override
  void playSound(String id, Float32List samples, double volume) =>
      _commands.send({
        't': 'play',
        'id': id,
        'pcm': TransferableTypedData.fromList([samples]),
        'v': volume,
      });

  @override
  void setSoundVolume(String id, double volume) =>
      _commands.send({'t': 'volume', 'id': id, 'v': volume});

  @override
  void stopSound(String id) => _commands.send({'t': 'stopSound', 'id': id});

  Future<void> stop() async {
    _commands.send({'t': 'stop'});
    try {
      await _exited.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _isolate.kill(priority: Isolate.immediate);
    }
  }
}

class _StartArgs {
  const _StartArgs({
    required this.reply,
    required this.inputId,
    required this.outputId,
    required this.steamMicrophoneId,
    required this.hearVoice,
    required this.hearSounds,
    required this.eq,
    required this.bypass,
  });

  final SendPort reply;
  final String? inputId;
  final String? outputId;
  final String? steamMicrophoneId;
  final bool hearVoice;
  final bool hearSounds;
  final Map<String, dynamic> eq;
  final bool bypass;
}

class _HResultFailure implements Exception {
  _HResultFailure(int hr, {bool opening = false})
    : error = _errorFor(hr, opening),
      detail = '0x${(hr & 0xFFFFFFFF).toRadixString(16)}';

  final AudioEngineError error;
  final String detail;

  static AudioEngineError _errorFor(int hr, bool opening) => switch (hr &
      0xFFFFFFFF) {
    0x88890004 =>
      opening ? AudioEngineError.deviceMissing : AudioEngineError.deviceLost,
    0x8889000A => AudioEngineError.deviceInUse,
    0x80070005 => AudioEngineError.micBlocked,
    0x80070490 || 0x80070002 => AudioEngineError.deviceMissing,
    _ => AudioEngineError.failed,
  };
}

void _check(int hr, {bool opening = false}) {
  if (FAILED(hr)) throw _HResultFailure(hr, opening: opening);
}

/// Releases a COM object now rather than whenever the finalizer runs, so a
/// stopped engine lets go of the devices straight away.
void _dispose(IUnknown? object) {
  if (object == null) return;
  object.detach();
  object.release();
  free(object.ptr);
}

// The isolate may resume on another pool thread after an await, so COM is
// joined as MTA and never uninitialised here; the MTA outlives the isolate.
void _initCom() => CoInitializeEx(nullptr, COINIT_MULTITHREADED);

AudioDevices _enumerateDevices() {
  _initCom();
  final enumerator = MMDeviceEnumerator.createInstance();
  try {
    return AudioDevices(
      inputs: _listDevices(enumerator, eCapture),
      outputs: _listDevices(enumerator, eRender),
      defaultInputId: _defaultId(enumerator, eCapture),
      defaultOutputId: _defaultId(enumerator, eRender),
    );
  } finally {
    _dispose(enumerator);
  }
}

List<AudioDevice> _listDevices(IMMDeviceEnumerator enumerator, int flow) {
  final ppCollection = calloc<COMObject>();
  if (FAILED(
    enumerator.enumAudioEndpoints(
      flow,
      DEVICE_STATE_ACTIVE,
      ppCollection.cast(),
    ),
  )) {
    free(ppCollection);
    return const [];
  }
  final collection = IMMDeviceCollection(ppCollection);
  final pCount = calloc<Uint32>();
  final devices = <AudioDevice>[];
  try {
    if (FAILED(collection.getCount(pCount))) return const [];
    for (var i = 0; i < pCount.value; i++) {
      final ppDevice = calloc<COMObject>();
      if (FAILED(collection.item(i, ppDevice.cast()))) {
        free(ppDevice);
        continue;
      }
      final device = IMMDevice(ppDevice);
      try {
        final id = _deviceId(device);
        if (id != null) {
          devices.add(AudioDevice(id: id, name: _friendlyName(device)));
        }
      } finally {
        _dispose(device);
      }
    }
  } finally {
    free(pCount);
    _dispose(collection);
  }
  devices.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return devices;
}

MicrophoneApps _enumerateMicrophoneApps() {
  _initCom();
  final enumerator = MMDeviceEnumerator.createInstance();
  try {
    final apps = <String, Set<String>>{};
    for (final microphone in _listDevices(enumerator, eCapture)) {
      try {
        final found = _appsListeningTo(
          _openDevice(enumerator, microphone.id, eCapture),
        );
        if (found.isNotEmpty) apps[microphone.id] = found;
      } on _HResultFailure {
        // Unplugged in the meantime.
      }
    }
    return apps;
  } finally {
    _dispose(enumerator);
  }
}

/// Takes over [device] and releases it.
Set<String> _appsListeningTo(IMMDevice device) {
  final number = calloc<Int32>();
  final iid = convertToIID(IID_IAudioSessionManager2);
  IAudioSessionManager2? manager;
  IAudioSessionEnumerator? sessions;
  final apps = <String>{};
  try {
    final ppManager = calloc<COMObject>();
    final hr = device.activate(iid, CLSCTX_ALL, nullptr, ppManager.cast());
    if (FAILED(hr)) {
      free(ppManager);
      throw _HResultFailure(hr);
    }
    manager = IAudioSessionManager2(ppManager);
    final ppSessions = calloc<COMObject>();
    final listed = manager.getSessionEnumerator(ppSessions.cast());
    if (FAILED(listed)) {
      free(ppSessions);
      throw _HResultFailure(listed);
    }
    sessions = IAudioSessionEnumerator(ppSessions);
    _check(sessions.getCount(number));
    final count = number.value;
    for (var i = 0; i < count; i++) {
      final ppSession = calloc<COMObject>();
      if (FAILED(sessions.getSession(i, ppSession.cast()))) {
        free(ppSession);
        continue;
      }
      final session = IAudioSessionControl(ppSession);
      IAudioSessionControl2? details;
      try {
        if (FAILED(session.getState(number)) ||
            number.value != AudioSessionStateActive) {
          continue;
        }
        details = IAudioSessionControl2.from(session);
        if (FAILED(details.getProcessId(number.cast()))) continue;
        final process = number.value;
        if (process == 0 || process == pid) continue;
        final name = _processName(process);
        if (name != null) apps.add(name);
      } on WindowsException {
        continue;
      } finally {
        _dispose(details);
        _dispose(session);
      }
    }
    return apps;
  } finally {
    _dispose(sessions);
    _dispose(manager);
    _dispose(device);
    free(iid);
    free(number);
  }
}

/// "Discord" for `C:\\…\\Discord.exe`, or null when Windows won't say.
String? _processName(int processId) {
  final process = OpenProcess(
    PROCESS_QUERY_LIMITED_INFORMATION,
    FALSE,
    processId,
  );
  if (process == 0) return null;
  const longest = 1024;
  final path = wsalloc(longest);
  final length = calloc<Uint32>()..value = longest;
  try {
    if (QueryFullProcessImageName(process, 0, path, length) == 0) return null;
    return p.basenameWithoutExtension(path.toDartString());
  } finally {
    free(length);
    free(path);
    CloseHandle(process);
  }
}

String? _defaultId(IMMDeviceEnumerator enumerator, int flow) {
  final ppDevice = calloc<COMObject>();
  if (FAILED(
    enumerator.getDefaultAudioEndpoint(flow, eConsole, ppDevice.cast()),
  )) {
    free(ppDevice);
    return null;
  }
  final device = IMMDevice(ppDevice);
  try {
    return _deviceId(device);
  } finally {
    _dispose(device);
  }
}

String? _deviceId(IMMDevice device) {
  final ppId = calloc<Pointer<Utf16>>();
  try {
    if (FAILED(device.getId(ppId))) return null;
    final id = ppId.value.toDartString();
    CoTaskMemFree(ppId.value);
    return id;
  } finally {
    free(ppId);
  }
}

String _friendlyName(IMMDevice device) {
  final ppStore = calloc<COMObject>();
  if (FAILED(device.openPropertyStore(STGM_READ, ppStore.cast()))) {
    free(ppStore);
    return '';
  }
  final store = IPropertyStore(ppStore);
  final key = PROPERTYKEY.Device_FriendlyName();
  final value = calloc<PROPVARIANT>();
  try {
    if (SUCCEEDED(store.getValue(key, value)) && value.ref.vt == VT_LPWSTR) {
      return value.ref.pwszVal.toDartString();
    }
    return '';
  } finally {
    PropVariantClear(value);
    free(value);
    free(key);
    _dispose(store);
  }
}

IMMDevice _openDevice(IMMDeviceEnumerator enumerator, String? id, int flow) {
  final ppDevice = calloc<COMObject>();
  final int hr;
  if (id == null) {
    hr = enumerator.getDefaultAudioEndpoint(flow, eConsole, ppDevice.cast());
  } else {
    final pId = id.toNativeUtf16();
    hr = enumerator.getDevice(pId, ppDevice.cast());
    free(pId);
  }
  if (FAILED(hr)) {
    free(ppDevice);
    throw _HResultFailure(hr, opening: true);
  }
  return IMMDevice(ppDevice);
}

IAudioClient _activate(IMMDevice device) {
  final iid = convertToIID(IID_IAudioClient);
  final ppClient = calloc<COMObject>();
  final hr = device.activate(iid, CLSCTX_ALL, nullptr, ppClient.cast());
  free(iid);
  if (FAILED(hr)) {
    free(ppClient);
    throw _HResultFailure(hr, opening: true);
  }
  return IAudioClient(ppClient);
}

/// The rate the device runs at inside Windows.
int _deviceRate(IMMDevice device) {
  IAudioClient? client;
  final ppFormat = calloc<Pointer<WAVEFORMATEX>>();
  try {
    client = _activate(device);
    _check(client.getMixFormat(ppFormat), opening: true);
    final rate = ppFormat.value.ref.nSamplesPerSec;
    CoTaskMemFree(ppFormat.value);
    return rate;
  } finally {
    free(ppFormat);
    _dispose(client);
    _dispose(device);
  }
}

/// One opened WASAPI stream: the device, its IAudioClient and the capture or
/// render service. Shared streams are 48 kHz float at [channels]; an
/// exclusive one is 16-bit at [rate].
class _Stream {
  _Stream._(this.device, this.client, this.channels, int? exclusiveRate)
    : exclusive = exclusiveRate != null,
      rate = exclusiveRate ?? _sampleRate,
      _resampler = Resampler(_sampleRate, exclusiveRate ?? _sampleRate);

  final IMMDevice device;
  final IAudioClient client;
  final int channels;
  final int rate;
  final bool exclusive;
  final Resampler _resampler;
  double _usualQueue = 0;
  IAudioCaptureClient? capture;
  IAudioRenderClient? render;
  int event = 0;
  int bufferFrames = 0;

  final _ppData = calloc<Pointer<Uint8>>();
  final _pFrames = calloc<Uint32>();
  final _pFlags = calloc<Uint32>();

  static _Stream open(
    IMMDevice device, {
    required bool isCapture,
    int? exclusiveRate,
  }) {
    final channels = isCapture ? 1 : 2;
    final IAudioClient client;
    try {
      client = _activate(device);
    } catch (_) {
      _dispose(device);
      rethrow;
    }
    final stream = _Stream._(device, client, channels, exclusiveRate);
    try {
      stream._initialize(isCapture);
    } catch (_) {
      stream.close();
      rethrow;
    }
    return stream;
  }

  void _initialize(bool isCapture) {
    final format = calloc<WAVEFORMATEX>();
    final sampleBytes = exclusive ? 2 : 4;
    format.ref
      ..wFormatTag = exclusive ? WAVE_FORMAT_PCM : WAVE_FORMAT_IEEE_FLOAT
      ..nChannels = channels
      ..nSamplesPerSec = rate
      ..wBitsPerSample = sampleBytes * 8
      ..nBlockAlign = sampleBytes * channels
      ..nAvgBytesPerSec = rate * sampleBytes * channels
      ..cbSize = 0;
    try {
      _check(
        client.initialize(
          exclusive ? AUDCLNT_SHAREMODE_EXCLUSIVE : AUDCLNT_SHAREMODE_SHARED,
          exclusive
              ? 0
              : _autoConvertPcm |
                    _srcDefaultQuality |
                    (isCapture ? _eventCallback : 0),
          _bufferDuration,
          0,
          format,
          nullptr,
        ),
        opening: true,
      );
    } finally {
      free(format);
    }

    if (isCapture) {
      event = CreateEvent(nullptr, FALSE, FALSE, nullptr);
      _check(client.setEventHandle(event), opening: true);
    }
    _check(client.getBufferSize(_pFrames), opening: true);
    bufferFrames = _pFrames.value;

    final iid = convertToIID(
      isCapture ? IID_IAudioCaptureClient : IID_IAudioRenderClient,
    );
    final ppService = calloc<COMObject>();
    final hr = client.getService(iid, ppService.cast());
    free(iid);
    if (FAILED(hr)) {
      free(ppService);
      throw _HResultFailure(hr, opening: true);
    }
    if (isCapture) {
      capture = IAudioCaptureClient(ppService);
    } else {
      render = IAudioRenderClient(ppService);
      _writeSilence(rate * _prefillMs ~/ 1000);
    }
  }

  void start() => _check(client.start(), opening: true);

  /// The next captured packet as mono samples, or null when none is waiting.
  Float32List? read() {
    final cap = capture!;
    _check(cap.getNextPacketSize(_pFrames));
    if (_pFrames.value == 0) return null;
    _check(cap.getBuffer(_ppData, _pFrames, _pFlags, nullptr, nullptr));
    final frames = _pFrames.value;
    final block = Float32List(frames);
    if (_pFlags.value & AUDCLNT_BUFFERFLAGS_SILENT == 0) {
      block.setAll(0, _ppData.value.cast<Float>().asTypedList(frames));
    }
    _check(cap.releaseBuffer(frames));
    return block;
  }

  /// Queues a mono block on every output channel.
  void write(Float32List block) {
    _check(client.getCurrentPadding(_pFrames));
    var queued = _pFrames.value;
    if (queued > rate * _maxQueuedMs ~/ 1000) return;
    final wanted = rate * _prefillMs ~/ 1000;
    if (queued == 0) {
      _writeSilence(wanted);
      queued = wanted;
      _usualQueue = wanted.toDouble();
    }
    _usualQueue += (queued - _usualQueue) * 0.02;
    _resampler.speed =
        1 +
        ((_usualQueue - wanted) / rate * 0.5).clamp(
          -_maxSpeedChange,
          _maxSpeedChange,
        );
    final mono = _resampler.process(block);
    final frames = math.min(bufferFrames - queued, mono.length);
    if (frames <= 0) return;
    _check(render!.getBuffer(frames, _ppData));
    if (exclusive) {
      final out = _ppData.value.cast<Int16>().asTypedList(frames * channels);
      for (var i = 0; i < frames; i++) {
        final s = (mono[i] * 32767).round().clamp(-32768, 32767);
        for (var ch = 0; ch < channels; ch++) {
          out[i * channels + ch] = s;
        }
      }
    } else {
      final out = _ppData.value.cast<Float>().asTypedList(frames * channels);
      for (var i = 0; i < frames; i++) {
        final s = mono[i];
        for (var ch = 0; ch < channels; ch++) {
          out[i * channels + ch] = s;
        }
      }
    }
    _check(render!.releaseBuffer(frames, 0));
  }

  void _writeSilence(int frames) {
    final n = math.min(frames, bufferFrames);
    _check(render!.getBuffer(n, _ppData), opening: true);
    _check(render!.releaseBuffer(n, AUDCLNT_BUFFERFLAGS_SILENT), opening: true);
  }

  void close() {
    client.stop();
    _dispose(capture);
    _dispose(render);
    _dispose(client);
    _dispose(device);
    if (event != 0) CloseHandle(event);
    free(_ppData);
    free(_pFrames);
    free(_pFlags);
  }
}

/// A soundboard clip on its way out.
class _Playing {
  _Playing(this.samples, this.volume);

  final Float32List samples;
  double volume;
  int position = 0;
}

/// Everything the audio isolate owns while it runs.
class _Session {
  _Session._(this.enumerator, this.input, this.output, this.eq, this._outputId);

  final IMMDeviceEnumerator enumerator;
  final _Stream input;
  final _Stream output;
  final EqProcessor eq;
  final String? _outputId;
  bool bypass = false;

  /// The default speakers, open while there is something to hear on them.
  _Stream? _speakers;
  bool _hearVoice = false;
  bool _hearSounds = false;
  final _sounds = <String, _Playing>{};

  double _inPeak = 0;
  double _outPeak = 0;
  final _levelClock = Stopwatch()..start();

  static _Session open(_StartArgs args) {
    final enumerator = MMDeviceEnumerator.createInstance();
    final opened = <_Stream>[];
    try {
      final input = _Stream.open(
        _openDevice(enumerator, args.inputId, eCapture),
        isCapture: true,
      );
      opened.add(input);
      final steamId = args.steamMicrophoneId;
      final output = _Stream.open(
        _openDevice(enumerator, args.outputId, eRender),
        isCapture: false,
        exclusiveRate: steamId == null
            ? null
            : _deviceRate(_openDevice(enumerator, steamId, eCapture)),
      );
      opened.add(output);

      final session = _Session._(
        enumerator,
        input,
        output,
        EqProcessor(
          sampleRate: _sampleRate.toDouble(),
          channels: 1,
          settings: EqSettings.fromJson(args.eq),
        ),
        args.outputId ?? _defaultId(enumerator, eRender),
      )..bypass = args.bypass;
      output.start();
      input.start();
      session.setHearing(args.hearVoice, args.hearSounds);
      return session;
    } catch (_) {
      for (final s in opened) {
        s.close();
      }
      _dispose(enumerator);
      rethrow;
    }
  }

  void setHearing(bool voice, bool sounds) {
    _hearVoice = voice;
    _hearSounds = sounds;
    if (voice || sounds) {
      _openSpeakers();
    } else {
      _closeSpeakers();
    }
  }

  /// Hearing yourself is an extra: speakers that can't be opened, or that go
  /// away during a call, never take the microphone down with them.
  void _openSpeakers() {
    if (_speakers != null) return;
    final id = _defaultId(enumerator, eRender);
    if (id == null || id == _outputId) return;
    try {
      _speakers = _Stream.open(
        _openDevice(enumerator, id, eRender),
        isCapture: false,
      )..start();
    } on _HResultFailure {
      _closeSpeakers();
    }
  }

  void _closeSpeakers() {
    _speakers?.close();
    _speakers = null;
  }

  void play(String id, Float32List samples, double volume) {
    _sounds[id] = _Playing(samples, volume);
    if (_hearSounds) _openSpeakers();
  }

  void setVolume(String id, double volume) => _sounds[id]?.volume = volume;

  void stopSound(String id) => _sounds.remove(id);

  /// The next [frames] of everything the soundboard is playing, or null when
  /// that is nothing.
  Float32List? _mixSounds(int frames, SendPort reply) {
    if (_sounds.isEmpty) return null;
    final mix = Float32List(frames);
    final ended = <String>[];
    _sounds.forEach((id, sound) {
      final samples = sound.samples;
      final count = math.min(frames, samples.length - sound.position);
      for (var i = 0; i < count; i++) {
        mix[i] += samples[sound.position + i] * sound.volume;
      }
      sound.position += count;
      if (sound.position >= samples.length) ended.add(id);
    });
    for (final id in ended) {
      _sounds.remove(id);
      reply.send({'t': 'soundEnded', 'id': id});
    }
    return mix;
  }

  void _writeToSpeakers(Float32List voice, Float32List? sounds) {
    final speakers = _speakers;
    if (speakers == null) return;
    final heard = Float32List(voice.length);
    for (var i = 0; i < heard.length; i++) {
      var s = _hearVoice ? voice[i] : 0.0;
      if (_hearSounds && sounds != null) s += sounds[i];
      heard[i] = EqProcessor.softClip(s);
    }
    try {
      speakers.write(heard);
    } on _HResultFailure {
      _closeSpeakers();
    }
  }

  /// Waits for the mic (at most 20 ms), then moves every waiting packet
  /// through the EQ to the outputs.
  void pump(SendPort reply) {
    WaitForSingleObject(input.event, 20);
    for (var block = input.read(); block != null; block = input.read()) {
      _inPeak = math.max(_inPeak, EqProcessor.peak(block));
      if (!bypass) eq.process(block);
      final sounds = _mixSounds(block.length, reply);
      _writeToSpeakers(block, sounds);
      if (sounds != null) {
        for (var i = 0; i < block.length; i++) {
          block[i] = EqProcessor.softClip(block[i] + sounds[i]);
        }
      }
      _outPeak = math.max(_outPeak, EqProcessor.peak(block));
      output.write(block);
    }
    if (_levelClock.elapsed >= _levelInterval) {
      reply.send({'t': 'levels', 'in': _inPeak, 'out': _outPeak});
      _inPeak = 0;
      _outPeak = 0;
      _levelClock.reset();
    }
  }

  void close() {
    input.close();
    output.close();
    _closeSpeakers();
    _dispose(enumerator);
  }
}

Future<void> _audioMain(_StartArgs args) async {
  final inbox = ReceivePort();
  args.reply.send(inbox.sendPort);
  _initCom();

  final _Session session;
  try {
    session = _Session.open(args);
  } on _HResultFailure catch (e) {
    args.reply.send({'t': 'error', 'code': e.error.name, 'detail': e.detail});
    inbox.close();
    return;
  }

  var running = true;
  inbox.listen((msg) {
    if (msg is! Map) return;
    switch (msg['t']) {
      case 'eq':
        session.eq.apply(
          EqSettings.fromJson((msg['eq'] as Map).cast<String, dynamic>()),
        );
      case 'bypass':
        session.bypass = msg['v'] as bool;
      case 'hearing':
        session.setHearing(msg['voice'] as bool, msg['sounds'] as bool);
      case 'play':
        session.play(
          msg['id'] as String,
          (msg['pcm'] as TransferableTypedData).materialize().asFloat32List(),
          (msg['v'] as num).toDouble(),
        );
      case 'volume':
        session.setVolume(msg['id'] as String, (msg['v'] as num).toDouble());
      case 'stopSound':
        session.stopSound(msg['id'] as String);
      case 'stop':
        running = false;
    }
  });
  args.reply.send({'t': 'started'});

  try {
    while (running) {
      session.pump(args.reply);
      await Future<void>.delayed(Duration.zero);
    }
  } on _HResultFailure catch (e) {
    args.reply.send({'t': 'error', 'code': e.error.name, 'detail': e.detail});
  } finally {
    session.close();
    inbox.close();
  }
}
