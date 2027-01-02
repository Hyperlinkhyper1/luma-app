import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:luma/app/widgets.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_page.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_repository.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_scope.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_types.dart';
import 'package:luma/features/plugins/installed/audio_tools/default_microphone.dart';
import 'package:luma/features/plugins/installed/audio_tools/missed_apps_notice.dart';
import 'package:luma/features/plugins/installed/audio_tools/resampler.dart';
import 'package:luma/features/plugins/installed/audio_tools/sound_decoder.dart';
import 'package:luma/features/plugins/installed/audio_tools/soundboard.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';

const _mic = AudioDevice(id: 'mic', name: 'Microfoon (MICUSB1)');
const _speakers = AudioDevice(id: 'spk', name: 'Hoofdtelefoon (WH-1000XM4)');
const _steamIn = AudioDevice(
  id: 'steam-in',
  name: 'Microfoon (Steam Streaming Microphone)',
);
const _steamOut = AudioDevice(
  id: 'steam-out',
  name: 'Luidsprekers (Steam Streaming Microphone)',
);
const _cableIn = AudioDevice(
  id: 'cable-in',
  name: 'CABLE Output (VB-Audio Virtual Cable)',
);
const _cableOut = AudioDevice(
  id: 'cable-out',
  name: 'CABLE Input (VB-Audio Virtual Cable)',
);

AudioDevices _devices({
  List<AudioDevice> inputs = const [_mic, _steamIn],
  List<AudioDevice> outputs = const [_speakers, _steamOut],
  String defaultInput = 'mic',
}) => AudioDevices(
  inputs: inputs,
  outputs: outputs,
  defaultInputId: defaultInput,
  defaultOutputId: 'spk',
);

class _Shortcuts implements SoundShortcuts {
  final pressed = <String, void Function()>{};
  bool refuse = false;

  @override
  Future<void> register(HotKey key, void Function() onPressed) async {
    if (refuse) throw PlatformException(code: 'taken');
    pressed[key.identifier] = onPressed;
  }

  @override
  Future<void> unregister(HotKey key) async => pressed.remove(key.identifier);
}

class _Preview implements SoundPreview {
  final playing = <String, double>{};

  @override
  Future<void> play(
    String id,
    String path,
    double volume,
    void Function() onEnded,
  ) async => playing[id] = volume;

  @override
  void setVolume(String id, double volume) => playing[id] = volume;

  @override
  Future<void> stop(String id) async => playing.remove(id);
}

class _Output implements SoundOutput {
  final playing = <String, double>{};

  @override
  void playSound(String id, Float32List samples, double volume) =>
      playing[id] = volume;

  @override
  void setSoundVolume(String id, double volume) => playing[id] = volume;

  @override
  void stopSound(String id) => playing.remove(id);
}

Float32List _sine(double hz, int rate, int count) => Float32List.fromList([
  for (var i = 0; i < count; i++) 0.5 * math.sin(2 * math.pi * hz * i / rate),
]);

HotKey _key(PhysicalKeyboardKey key, [List<HotKeyModifier>? modifiers]) =>
    HotKey(key: key, modifiers: modifiers);

void main() {
  group('finding a microphone to feed', () {
    test('both halves of Steam\'s microphone belong together', () {
      final found = _devices().virtualMicrophone!;
      expect(found.output.id, 'steam-out');
      expect(found.input.id, 'steam-in');
      expect(_steamIn.isSteamMicrophone, isTrue);
    });

    test('a cable the user installed goes first', () {
      final found = _devices(
        inputs: const [_mic, _steamIn, _cableIn],
        outputs: const [_speakers, _steamOut, _cableOut],
      ).virtualMicrophone!;
      expect(found.input.id, 'cable-in');
    });

    test('a headset that calls itself virtual is not one', () {
      final devices = _devices(
        inputs: const [
          AudioDevice(id: 'i', name: 'Mic (Oculus Virtual Audio Device)'),
        ],
        outputs: const [
          AudioDevice(id: 'o', name: 'Phones (Oculus Virtual Audio Device)'),
        ],
      );
      expect(devices.virtualMicrophone, isNull);
    });
  });

  group('apps on another microphone', () {
    test('are the ones that do not hear luma at all', () {
      expect(
        appsMissingLuma({
          'mic': {'obs64', 'Discord', 'cs2'},
          'steam-in': {'cs2'},
        }, 'steam-in'),
        ['Discord', 'obs64'],
      );
      expect(
        appsMissingLuma({
          'steam-in': {'Discord'},
        }, 'steam-in'),
        isEmpty,
      );
    });

    testWidgets('are named until they switch, and only looked for on screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var apps = <String, Set<String>>{
        'mic': {'Discord'},
      };
      var looks = 0;
      Widget page({bool shown = true, bool isDefault = true}) => MaterialApp(
        theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: TickerMode(
          enabled: shown,
          child: Scaffold(
            body: MissedAppsNotice(
              microphone: _steamIn,
              isDefault: isDefault,
              look: () async {
                looks++;
                return apps;
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(page());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.textContaining('Discord'), findsOneWidget);
      expect(find.textContaining('"Default" once'), findsOneWidget);
      await tester.pumpWidget(page(isDefault: false));
      expect(find.textContaining(_steamIn.name), findsOneWidget);
      expect(tester.takeException(), isNull);

      apps = {
        'steam-in': {'Discord'},
      };
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.textContaining('Discord'), findsNothing);

      await tester.pumpWidget(page(shown: false));
      final before = looks;
      await tester.pump(const Duration(seconds: 30));
      expect(looks, before);
    });
  });

  group('the microphone luma listens to', () {
    test('is never the one it feeds', () async {
      final repo = AudioToolsRepository(
        devices: _devices(defaultInput: 'steam-in'),
      );
      await repo.setOutput('steam-out');
      expect(repo.activeMicrophone?.input.id, 'steam-in');
      expect(repo.resolvedInputId, 'mic');
      await repo.setInput('steam-in');
      expect(repo.resolvedInputId, 'mic');
    });

    test('is the Windows default otherwise', () {
      final repo = AudioToolsRepository(devices: _devices());
      expect(repo.resolvedInputId, 'mic');
      expect(repo.microphoneOn, isFalse);
    });
  });

  test('the previous default survives being written to disk', () {
    const held = HeldMicrophone(id: 'steam-in', previous: ['a', 'b', '']);
    final back = HeldMicrophone.fromJson(jsonDecode(jsonEncode(held.toJson())));
    expect(back!.id, 'steam-in');
    expect(back.previous, ['a', 'b', '']);
    expect(HeldMicrophone.fromJson({'id': 'x', 'previous': []}), isNull);
    expect(HeldMicrophone.fromJson(null), isNull);
  });

  group('Resampler', () {
    for (final (from, to) in [(48000, 44100), (44100, 48000), (22050, 48000)]) {
      test('keeps a tone clean from $from to $to, in uneven pieces', () {
        final input = _sine(1000, from, from);
        final resampler = Resampler(from, to);
        final out = <double>[];
        var at = 0;
        for (var size = 1; at < input.length; size = size * 7 % 997 + 1) {
          final end = math.min(at + size, input.length);
          out.addAll(
            resampler.process(Float32List.sublistView(input, at, end)),
          );
          at = end;
        }
        expect(out.length, closeTo(to, 40));
        for (var i = 200; i < out.length - 200; i++) {
          expect(
            out[i],
            closeTo(0.5 * math.sin(2 * math.pi * 1000 * i / to), 0.001),
          );
        }
      });
    }

    test('a whole clip keeps its length and place', () {
      final out = Resampler.convert(_sine(440, 44100, 44100), 44100, 48000);
      expect(out.length, closeTo(48000, 2));
    });

    test('speed changes how much comes out', () {
      final faster = Resampler(48000, 48000)..speed = 1.01;
      expect(faster.process(Float32List(48000)).length, closeTo(47510, 30));
    });
  });

  group('decodeSound', () {
    test(
      'reads a stereo file as mono at the rate luma mixes in',
      () async {
        final dir = await Directory.systemTemp.createTemp('luma_decode');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/tone.wav');
        await file.writeAsBytes(_wav(_sine(500, 44100, 44100), 44100));
        final samples = await decodeSound(file.path);
        expect(samples.length, closeTo(48000, 100));
        expect(samples.reduce(math.max), closeTo(0.5, 0.01));

        final text = File('${dir.path}/not_sound.mp3');
        await text.writeAsString('this is not a sound');
        await expectLater(decodeSound(text.path), throwsA(anything));
      },
      skip: Platform.isWindows ? false : 'Media Foundation is Windows only',
    );
  });

  group('Soundboard', () {
    late Directory root;
    late _Shortcuts shortcuts;
    late _Preview preview;

    Soundboard board() => Soundboard(
      folder: () async => Directory('${root.path}/soundboard'),
      decode: (path) async {
        if (path.contains('broken')) throw const FormatException();
        return Float32List(480);
      },
      shortcuts: shortcuts,
      preview: preview,
    );

    Future<String> source(String name) async {
      final file = File('${root.path}/$name');
      await file.writeAsString(name);
      return file.path;
    }

    setUp(() async {
      root = await Directory.systemTemp.createTemp('luma_soundboard');
      shortcuts = _Shortcuts();
      preview = _Preview();
    });
    tearDown(() => root.delete(recursive: true));

    test('keeps its own copy, and only of what Windows can play', () async {
      final b = board();
      await b.init();
      final airhorn = await source('Air horn.MP3');
      final refused = await b.add([airhorn, await source('broken.mp3')]);
      expect(refused, ['broken.mp3']);
      expect(b.clips.single.name, 'Air horn');
      final copy = File(b.pathOf(b.clips.single)!);
      expect(await copy.exists(), isTrue);

      await b.remove(b.clips.single.id);
      expect(b.clips, isEmpty);
      expect(await copy.exists(), isFalse);
      expect(await File(airhorn).exists(), isTrue);
    });

    test('remembers names, volumes and shortcuts', () async {
      final b = board();
      await b.init();
      await b.add([await source('one.mp3')]);
      final id = b.clips.single.id;
      b
        ..rename(id, '  Drum  ')
        ..setClipVolume(id, 0.5)
        ..setVolume(0.4)
        ..setHear(false);
      await b.setHotKey(id, _key(PhysicalKeyboardKey.f8));
      await Future<void>.delayed(const Duration(milliseconds: 700));

      shortcuts = _Shortcuts();
      final again = board();
      await again.init();
      final clip = again.clips.single;
      expect(clip.name, 'Drum');
      expect(clip.volume, 0.5);
      expect(again.volume, 0.4);
      expect(again.hear, isFalse);
      expect(clip.hotKey!.physicalKey, PhysicalKeyboardKey.f8);
      expect(shortcuts.pressed, hasLength(1));
    });

    test(
      'plays into the microphone when it is on, else on the speakers',
      () async {
        final b = board();
        await b.init();
        await b.add([await source('one.mp3')]);
        final id = b.clips.single.id;

        await b.toggle(id);
        expect(preview.playing, {id: 0.8});
        final output = _Output();
        b.attach(output);
        expect(preview.playing, isEmpty);
        expect(b.anyPlaying, isFalse);

        b.setClipVolume(id, 0.5);
        await b.toggle(id);
        expect(output.playing, {id: 0.4});
        b.setVolume(1);
        expect(output.playing, {id: 0.5});
        await b.toggle(id);
        expect(output.playing, isEmpty);

        await b.toggle(id);
        b.ended(id);
        expect(b.isPlaying(id), isFalse);
      },
    );

    test('a sound stopped while it is being read stays quiet', () async {
      final b = board();
      await b.init();
      await b.add([await source('one.mp3')]);
      final id = b.clips.single.id;
      final output = _Output();
      b.attach(output);
      final start = b.toggle(id);
      b.stop(id);
      await start;
      expect(b.isPlaying(id), isFalse);
      await Future<void>.delayed(Duration.zero);
    });

    test('a shortcut plays its sound and belongs to one sound', () async {
      final b = board();
      await b.init();
      await b.add([await source('one.mp3'), await source('two.mp3')]);
      final [one, two] = [for (final c in b.clips) c.id];
      await b.setHotKey(one, _key(PhysicalKeyboardKey.f8));
      shortcuts.pressed.values.single();
      expect(b.isPlaying(one), isTrue);

      await b.setHotKey(two, _key(PhysicalKeyboardKey.f8));
      expect(b.clips.first.hotKey, isNull);
      expect(shortcuts.pressed, hasLength(1));

      shortcuts.refuse = true;
      expect(await b.setHotKey(one, _key(PhysicalKeyboardKey.f9)), isFalse);
      expect(b.clips.first.hotKey, isNull);
    });
  });

  test('a shortcut can\'t take a letter away from typing', () {
    expect(isUsableSoundShortcut(_key(PhysicalKeyboardKey.keyA)), isFalse);
    expect(
      isUsableSoundShortcut(
        _key(PhysicalKeyboardKey.keyA, [HotKeyModifier.shift]),
      ),
      isFalse,
    );
    expect(
      isUsableSoundShortcut(
        _key(PhysicalKeyboardKey.keyA, [HotKeyModifier.control]),
      ),
      isTrue,
    );
    for (final key in [
      PhysicalKeyboardKey.f1,
      PhysicalKeyboardKey.f12,
      PhysicalKeyboardKey.f13,
      PhysicalKeyboardKey.f24,
      PhysicalKeyboardKey.numpad0,
      PhysicalKeyboardKey.numpad5,
      PhysicalKeyboardKey.numpadDecimal,
      PhysicalKeyboardKey.numpadDivide,
    ]) {
      expect(isUsableSoundShortcut(_key(key)), isTrue, reason: '$key');
    }
    for (final key in [
      PhysicalKeyboardKey.numLock,
      PhysicalKeyboardKey.enter,
      PhysicalKeyboardKey.space,
      PhysicalKeyboardKey.delete,
    ]) {
      expect(isUsableSoundShortcut(_key(key)), isFalse, reason: '$key');
    }
  });

  for (final size in const [Size(1400, 1500), Size(360, 780)]) {
    testWidgets('the page offers the microphone and sounds at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final root = Directory.systemTemp.createTempSync('luma_board_page');
      addTearDown(() => root.deleteSync(recursive: true));
      final board = Soundboard(
        folder: () async => root,
        decode: (_) async => Float32List(480),
        shortcuts: _Shortcuts(),
        preview: _Preview(),
      );
      await tester.runAsync(() async {
        await board.init();
        final paths = [
          for (final name in [
            'Air horn.mp3',
            'A sound with a name that is much too long to fit on one line.mp3',
          ])
            (File('${root.path}/$name')..writeAsStringSync('x')).path,
        ];
        await board.add(paths);
        await board.setHotKey(
          board.clips.last.id,
          _key(PhysicalKeyboardKey.numpad5, [
            HotKeyModifier.control,
            HotKeyModifier.shift,
          ]),
        );
      });
      final repo = AudioToolsRepository(devices: _devices(), soundboard: board);
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: AudioToolsScope(
              repository: repo,
              child: const AudioToolsPage(),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Turn on'),
        200,
        scrollable: list,
      );
      expect(find.text('Get VB-CABLE'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Air horn'),
        200,
        scrollable: list,
      );
      await tester.ensureVisible(find.text('Air horn'));
      await tester.pump();
      expect(
        tester
            .getSize(find.widgetWithText(LumaGhostButton, 'Add sounds'))
            .width,
        lessThan(220),
      );
      await tester.tap(find.text('Air horn'));
      await tester.pump();
      expect(find.text('Stop all'), findsOneWidget);
      await tester.tap(find.byTooltip('Settings for Air horn'));
      await tester.pumpAndSettle();
      expect(find.text('Set shortcut'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Horn');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Horn'), findsOneWidget);
      expect(tester.takeException(), isNull);
      board.stopAll();
      await tester.pump(const Duration(seconds: 1));
    });
  }
}

Uint8List _wav(Float32List mono, int rate) {
  final data = ByteData(44 + mono.length * 4);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, data.lengthInBytes - 8, Endian.little);
  text(8, 'WAVEfmt ');
  data
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 2, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 4, Endian.little)
    ..setUint16(32, 4, Endian.little)
    ..setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, mono.length * 4, Endian.little);
  for (var i = 0; i < mono.length; i++) {
    final s = (mono[i] * 32767).round();
    data
      ..setInt16(44 + i * 4, s, Endian.little)
      ..setInt16(46 + i * 4, s, Endian.little);
  }
  return data.buffer.asUint8List();
}
