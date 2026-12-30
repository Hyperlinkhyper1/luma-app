import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'audio_types.dart';
import 'resampler.dart';

const _firstAudioStream = 0xFFFFFFFD;
const _endOfStream = 0x2;
const _mfVersion = 0x00020070;

const _majorType = '{48eba18e-f8c9-4687-bf11-0a74c9f96a8f}';
const _subtype = '{f7e34c9a-42e8-4714-b74b-cb29d72c35e5}';
const _channelCount = '{37e48bf5-645e-4c5b-89de-ada9e29b696a}';
const _samplesPerSecond = '{5faeeae7-0290-4c31-9e8a-c534f68d9dba}';
const _audio = '{73647561-0000-0010-8000-00aa00389b71}';
const _float = '{00000003-0000-0010-8000-00aa00389b71}';

/// Decodes any file Windows can play (MP3, WAV, M4A, FLAC…) to mono samples
/// at [kAudioSampleRate], on a background isolate. Stops after
/// [kLongestSound]. Throws a [WindowsException] or [FormatException] when
/// Windows can't read it.
Future<Float32List> decodeSound(String path) => Isolate.run(() {
  // Joined and never left, like the audio engine: see audio_engine_io.dart.
  CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  return using((arena) => _decode(arena, path));
});

final _platform = DynamicLibrary.open('mfplat.dll');
final _readWrite = DynamicLibrary.open('mfreadwrite.dll');

final _startup = _platform
    .lookupFunction<Int32 Function(Uint32, Uint32), int Function(int, int)>(
      'MFStartup',
    );
final _shutdown = _platform.lookupFunction<Int32 Function(), int Function()>(
  'MFShutdown',
);
final _createMediaType = _platform
    .lookupFunction<
      Int32 Function(Pointer<Pointer<COMObject>>),
      int Function(Pointer<Pointer<COMObject>>)
    >('MFCreateMediaType');
final _createReader = _readWrite
    .lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer, Pointer<Pointer<COMObject>>),
      int Function(Pointer<Utf16>, Pointer, Pointer<Pointer<COMObject>>)
    >('MFCreateSourceReaderFromURL');

void _check(int hr) {
  if (FAILED(hr)) throw WindowsException(hr);
}

/// The win32 package has none of Media Foundation, so its methods are called
/// by their place in the interface.
Pointer<NativeFunction<T>> _method<T extends Function>(
  Pointer<COMObject> object,
  int index,
) => (object.ref.lpVtbl + index).cast<Pointer<NativeFunction<T>>>().value;

void _release(Pointer<COMObject> object) {
  if (object == nullptr) return;
  _method<Uint32 Function(Pointer)>(
    object,
    2,
  ).asFunction<int Function(Pointer)>()(object);
}

Float32List _decode(Arena arena, String path) {
  _check(_startup(_mfVersion, 0));
  arena.using(0, (_) => _shutdown());

  Pointer<GUID> guid(String text) => arena<GUID>()..ref.setGUID(text);
  Pointer<COMObject> owned(Pointer<Pointer<COMObject>> slot) =>
      arena.using(slot.value, _release);

  final slot = arena<Pointer<COMObject>>();
  _check(_createReader(path.toNativeUtf16(allocator: arena), nullptr, slot));
  final reader = owned(slot);

  _check(_createMediaType(slot));
  final wanted = owned(slot);
  final setGuid =
      _method<Int32 Function(Pointer, Pointer<GUID>, Pointer<GUID>)>(
        wanted,
        24,
      ).asFunction<int Function(Pointer, Pointer<GUID>, Pointer<GUID>)>();
  _check(setGuid(wanted, guid(_majorType), guid(_audio)));
  _check(setGuid(wanted, guid(_subtype), guid(_float)));
  _check(
    _method<Int32 Function(Pointer, Uint32, Pointer, Pointer)>(
      reader,
      7,
    ).asFunction<int Function(Pointer, int, Pointer, Pointer)>()(
      reader,
      _firstAudioStream,
      nullptr,
      wanted,
    ),
  );

  final number = arena<Uint32>();
  (int, int) format() {
    _check(
      _method<Int32 Function(Pointer, Uint32, Pointer<Pointer<COMObject>>)>(
        reader,
        6,
      ).asFunction<int Function(Pointer, int, Pointer<Pointer<COMObject>>)>()(
        reader,
        _firstAudioStream,
        slot,
      ),
    );
    final type = slot.value;
    try {
      final getUint32 =
          _method<Int32 Function(Pointer, Pointer<GUID>, Pointer<Uint32>)>(
            type,
            7,
          ).asFunction<int Function(Pointer, Pointer<GUID>, Pointer<Uint32>)>();
      _check(getUint32(type, guid(_channelCount), number));
      final channels = number.value;
      _check(getUint32(type, guid(_samplesPerSecond), number));
      return (channels, number.value);
    } finally {
      _release(type);
    }
  }

  final readSample =
      _method<
            Int32 Function(
              Pointer,
              Uint32,
              Uint32,
              Pointer<Uint32>,
              Pointer<Uint32>,
              Pointer<Int64>,
              Pointer<Pointer<COMObject>>,
            )
          >(reader, 9)
          .asFunction<
            int Function(
              Pointer,
              int,
              int,
              Pointer<Uint32>,
              Pointer<Uint32>,
              Pointer<Int64>,
              Pointer<Pointer<COMObject>>,
            )
          >();
  final flags = arena<Uint32>();
  final time = arena<Int64>();
  final data = arena<Pointer<Float>>();
  final blocks = <Float32List>[];
  var frames = 0;
  // Known for certain only once the first piece is decoded: some files say
  // something else in their header.
  (int, int)? known;
  while (true) {
    slot.value = nullptr;
    _check(readSample(reader, _firstAudioStream, 0, number, flags, time, slot));
    final ended = flags.value & _endOfStream != 0;
    final sample = slot.value;
    if (sample != nullptr) {
      try {
        known ??= format();
        final channels = known.$1;
        _check(
          _method<Int32 Function(Pointer, Pointer<Pointer<COMObject>>)>(
            sample,
            41,
          ).asFunction<int Function(Pointer, Pointer<Pointer<COMObject>>)>()(
            sample,
            slot,
          ),
        );
        final buffer = slot.value;
        try {
          _check(
            _method<
                  Int32 Function(
                    Pointer,
                    Pointer<Pointer<Float>>,
                    Pointer<Uint32>,
                    Pointer<Uint32>,
                  )
                >(buffer, 3)
                .asFunction<
                  int Function(
                    Pointer,
                    Pointer<Pointer<Float>>,
                    Pointer<Uint32>,
                    Pointer<Uint32>,
                  )
                >()(buffer, data, nullptr, number),
          );
          final count = number.value ~/ 4 ~/ channels;
          final source = data.value.asTypedList(count * channels);
          final mono = Float32List(count);
          for (var i = 0; i < count; i++) {
            var sum = 0.0;
            for (var ch = 0; ch < channels; ch++) {
              sum += source[i * channels + ch];
            }
            mono[i] = sum / channels;
          }
          blocks.add(mono);
          frames += count;
          _method<Int32 Function(Pointer)>(
            buffer,
            4,
          ).asFunction<int Function(Pointer)>()(buffer);
        } finally {
          _release(buffer);
        }
      } finally {
        _release(sample);
      }
    }
    if (ended) break;
    if (known != null && frames > known.$2 * kLongestSound.inSeconds) break;
  }
  if (known == null || frames == 0) {
    throw const FormatException('No sound in this file');
  }

  final all = Float32List(frames);
  var at = 0;
  for (final block in blocks) {
    all.setAll(at, block);
    at += block.length;
  }
  return Resampler.convert(all, known.$2, kAudioSampleRate);
}
