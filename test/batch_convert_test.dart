import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/converter/batch/batch_image.dart';
import 'package:luma/features/converter/batch/batch_io.dart';
import 'package:luma/features/converter/batch/batch_plan.dart';
import 'package:luma/features/converter/batch/batch_runner.dart';
import 'package:luma/features/converter/converter_page.dart';
import 'package:luma/features/converter/image_convert.dart';
import 'package:luma/features/converter/media/ffmpeg_service.dart';
import 'package:luma/features/converter/media/media_formats.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0]);

class _FakeIo implements BatchIo {
  final files = <String, Uint8List>{};
  final dirs = <String>{};
  final transcodes = <({String input, List<String> args, String output})>[];
  final failing = <String>{};

  @override
  String get separator => '/';

  @override
  Future<bool> exists(String path) async =>
      files.containsKey(path) || dirs.contains(path);

  @override
  Future<void> createDir(String path) async => dirs.add(path);

  @override
  Future<Uint8List> read(String path) async => files[path]!;

  @override
  Future<void> write(String path, Uint8List bytes) async =>
      files[path] = bytes;

  @override
  Future<int> transcode({
    required String input,
    required List<String> args,
    required String output,
  }) async {
    if (failing.contains(input)) {
      throw const FfmpegException('ffmpeg failed: broken input');
    }
    transcodes.add((input: input, args: args, output: output));
    files[output] = Uint8List(10);
    return 10;
  }
}

BatchSource _src(String path, {String dir = '', int size = 100}) =>
    BatchSource(path: path, size: size, relativeDir: dir);

Uint8List _silentWav({required int seconds}) {
  const rate = 8000;
  final dataLength = rate * 2 * seconds;
  final b = ByteData(44 + dataLength);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  b.setUint32(4, 36 + dataLength, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  b.setUint32(40, dataLength, Endian.little);
  return b.buffer.asUint8List();
}

void main() {
  group('batchKindOf', () {
    test('sorts by extension, case-insensitively', () {
      expect(batchKindOf('a.PNG'), BatchKind.image);
      expect(batchKindOf('/x/y/photo.jpeg'), BatchKind.image);
      expect(batchKindOf(r'C:\music\song.FLAC'), BatchKind.audio);
      expect(batchKindOf('clip.mkv'), BatchKind.video);
    });

    test('leaves out everything else', () {
      expect(batchKindOf('notes.txt'), isNull);
      expect(batchKindOf('README'), isNull);
      expect(batchKindOf('.png'), isNull);
    });

    test('jpeg and jpg are one format', () {
      expect(batchSameFormat('jpeg', 'jpg'), isTrue);
      expect(batchSameFormat('tif', 'tiff'), isTrue);
      expect(batchSameFormat('mp3', 'ogg'), isFalse);
    });
  });

  group('BatchNaming', () {
    final date = DateTime(2026, 3, 7);

    test('fills every token and pads the number to the batch size', () {
      expect(
        BatchNaming.render(
          '{date}_{n}_{name}-{ext}',
          stem: 'beach',
          index: 7,
          total: 120,
          sourceExtension: 'png',
          date: date,
        ),
        '2026-03-07_007_beach-png',
      );
    });

    test('replaces characters Windows refuses and trailing dots', () {
      expect(
        BatchNaming.render(
          '{name}: a/b?.',
          stem: 'x',
          index: 1,
          total: 1,
          sourceExtension: 'png',
          date: date,
        ),
        'x_ a_b_',
      );
    });

    test('an empty result falls back to the original name', () {
      expect(
        BatchNaming.render(
          '...',
          stem: 'photo',
          index: 1,
          total: 1,
          sourceExtension: 'png',
          date: date,
        ),
        'photo',
      );
    });
  });

  group('batchOutputDir', () {
    const settings = BatchSettings(outputFolder: '/out');

    test('beside originals uses the file own folder', () {
      expect(
        batchOutputDir(
          source: _src('/pics/a.png', dir: 'pics'),
          settings: settings.copyWith(
            outputMode: BatchOutputMode.besideOriginals,
          ),
          separator: '/',
        ),
        '/pics',
      );
    });

    test('a folder keeps the added folder layout when asked', () {
      final source = _src('/home/Holiday/day 2/a.png', dir: 'Holiday/day 2');
      expect(
        batchOutputDir(source: source, settings: settings, separator: '/'),
        '/out/Holiday/day 2',
      );
      expect(
        batchOutputDir(
          source: source,
          settings: settings.copyWith(keepStructure: false),
          separator: '/',
        ),
        '/out',
      );
    });

    test('never climbs out of the output folder', () {
      expect(
        batchOutputDir(
          source: _src('/a.png', dir: '../../etc'),
          settings: settings,
          separator: '/',
        ),
        '/out/etc',
      );
    });
  });

  group('claimUniquePath', () {
    test('steps past files on disk and names already handed out', () async {
      final onDisk = {'/out/a.jpg'};
      final claimed = <String>{};
      Future<String> next() => claimUniquePath(
            dir: '/out',
            name: 'a',
            extension: 'jpg',
            separator: '/',
            exists: (p) async => onDisk.contains(p),
            claimed: claimed,
          );
      expect(await next(), '/out/a (2).jpg');
      expect(await next(), '/out/a (3).jpg');
    });
  });

  group('BatchRunner', () {
    late _FakeIo io;
    late List<String> encoded;
    late BatchRunner runner;

    setUp(() {
      io = _FakeIo();
      encoded = [];
      runner = BatchRunner(
        io: io,
        encodeImage: (bytes, source, target, quality) async {
          encoded.add('${source.name}->${target.name}@$quality');
          return Uint8List.fromList([1, 2, 3]);
        },
        clock: () => DateTime(2026, 1, 2),
      );
    });

    tearDown(() => runner.dispose());

    test('add ignores duplicates and files no converter takes', () {
      expect(runner.add([_src('/a.png'), _src('/A.PNG'), _src('/b.txt')]), 1);
      expect(runner.items, hasLength(1));
    });

    test('converts each kind to its own target in the chosen folder',
        () async {
      io.files['/in/a.png'] = _png;
      runner.add([_src('/in/a.png'), _src('/in/s.wav'), _src('/in/v.mov')]);

      await runner.run(BatchSettings(
        imageTarget: PictureFormat.jpg,
        jpgQuality: 70,
        audioTarget: kAudioTargets.indexWhere((f) => f.extension == 'mp3'),
        audioQuality: 2,
        videoTarget: kVideoTargets.indexWhere((f) => f.extension == 'webm'),
        outputFolder: '/out',
      ));

      expect(runner.count(BatchItemStatus.done), 3);
      expect(encoded, ['png->jpg@70']);
      expect(io.files['/out/a.jpg'], [1, 2, 3]);
      expect(io.transcodes.map((t) => t.output), ['/out/s.mp3', '/out/v.webm']);
      expect(io.transcodes.first.args, kAudioTargets.first.qualityArgs[2]);
    });

    test('two originals with one name never overwrite each other', () async {
      io.files['/in/a.png'] = _png;
      io.files['/in/a.bmp'] = Uint8List.fromList([0x42, 0x4D, 0, 0]);
      io.files['/out/a.jpg'] = Uint8List(1);
      runner.add([_src('/in/a.png'), _src('/in/a.bmp')]);

      await runner.run(const BatchSettings(
        imageTarget: PictureFormat.jpg,
        outputFolder: '/out',
      ));

      expect(io.files['/out/a.jpg'], hasLength(1));
      expect(
        runner.items.map((i) => i.outputPath),
        ['/out/a (2).jpg', '/out/a (3).jpg'],
      );
    });

    test('skips files already in the target format when asked', () async {
      io.files['/in/a.png'] = _png;
      runner.add([_src('/in/a.png'), _src('/in/s.mp3')]);

      await runner.run(const BatchSettings(outputFolder: '/out'));

      expect(runner.count(BatchItemStatus.skipped), 2);
      expect(
        runner.items.map((i) => i.skipReason),
        everyElement(BatchSkipReason.sameFormat),
      );
      expect(encoded, isEmpty);
      expect(io.transcodes, isEmpty);

      final again = BatchRunner(
        io: io,
        encodeImage: (b, s, t, q) async => Uint8List(1),
      )..add([_src('/in/a.png')]);
      await again.run(const BatchSettings(
        outputFolder: '/out',
        skipSameFormat: false,
      ));
      expect(again.items.single.status, BatchItemStatus.done);
      expect(again.items.single.outputPath, '/out/a.png');
      again.dispose();
    });

    test('one failure is reported and the rest still convert', () async {
      io.failing.add('/in/bad.wav');
      runner.add([_src('/in/bad.wav'), _src('/in/good.wav')]);

      await runner.run(const BatchSettings(outputFolder: '/out'));

      expect(runner.items.first.status, BatchItemStatus.failed);
      expect(runner.items.first.error, contains('broken input'));
      expect(runner.items.last.status, BatchItemStatus.done);
      expect(runner.pending, 1);
    });

    test('stop lets the current file finish and keeps the rest queued',
        () async {
      final gate = Completer<void>();
      final slow = BatchRunner(
        io: io,
        encodeImage: (b, s, t, q) async {
          await gate.future;
          return Uint8List(1);
        },
      );
      for (final n in ['a', 'b', 'c']) {
        io.files['/in/$n.png'] = _png;
      }
      slow.add([_src('/in/a.png'), _src('/in/b.png'), _src('/in/c.png')]);

      final run = slow.run(const BatchSettings(
        imageTarget: PictureFormat.jpg,
        outputFolder: '/out',
      ));
      await Future<void>.delayed(Duration.zero);
      expect(slow.running, isTrue);
      slow.cancel();
      gate.complete();
      await run;

      expect(slow.running, isFalse);
      expect(slow.items.map((i) => i.status), [
        BatchItemStatus.done,
        BatchItemStatus.queued,
        BatchItemStatus.queued,
      ]);
      expect(slow.runProgress, (finished: 1, total: 3));

      await slow.run(const BatchSettings(
        imageTarget: PictureFormat.jpg,
        outputFolder: '/out',
      ));
      expect(slow.count(BatchItemStatus.done), 3);
      expect(io.files.keys.where((k) => k.startsWith('/out/')), hasLength(3));
      slow.dispose();
    });

    test('does nothing without a folder to write to', () async {
      runner.add([_src('/in/a.png')]);
      await runner.run(const BatchSettings());
      expect(runner.items.single.status, BatchItemStatus.queued);
    });

    test('keeps the added folder layout under the output folder', () async {
      io.files['/home/Trip/day1/a.png'] = _png;
      runner.add([_src('/home/Trip/day1/a.png', dir: 'Trip/day1')]);

      await runner.run(const BatchSettings(
        imageTarget: PictureFormat.jpg,
        outputFolder: '/out',
        nameTemplate: '{n}-{name}',
      ));

      expect(runner.items.single.outputPath, '/out/Trip/day1/1-a.jpg');
      expect(io.dirs, contains('/out/Trip/day1'));
    });
  });

  test('scans a real folder and writes real JPEGs beside a kept layout',
      () async {
    final tmp = await Directory.systemTemp.createTemp('luma_batch_test_');
    addTearDown(() => tmp.delete(recursive: true));
    final sep = Platform.pathSeparator;
    final trip = Directory('${tmp.path}${sep}Trip');
    final day = Directory('${trip.path}${sep}day1')
      ..createSync(recursive: true);
    final picture = img.Image(width: 4, height: 3)
      ..clear(img.ColorRgb8(200, 30, 30));
    File('${trip.path}${sep}cover.png').writeAsBytesSync(img.encodePng(picture));
    File('${day.path}${sep}beach.png').writeAsBytesSync(img.encodePng(picture));
    File('${day.path}${sep}notes.txt').writeAsStringSync('not a picture');

    final flat = await scanBatchFolder(trip.path, recursive: false);
    expect(flat.map((s) => s.name), ['cover.png']);

    final sources = await scanBatchFolder(trip.path, recursive: true);
    expect(sources.map((s) => s.name), ['cover.png', 'beach.png']);
    expect(sources.map((s) => s.relativeDir), ['Trip', 'Trip/day1']);

    final out = '${tmp.path}${sep}out';
    final runner = BatchRunner(
      io: LocalBatchIo(),
      encodeImage: (bytes, source, target, quality) => encodeBatchImage(
        bytes,
        source,
        target,
        quality,
        svgFailedMessage: 'svg',
        unreadableMessage: 'unreadable',
      ),
    )..add(sources);
    addTearDown(runner.dispose);

    await runner.run(BatchSettings(
      imageTarget: PictureFormat.jpg,
      outputFolder: out,
    ));

    expect(runner.count(BatchItemStatus.done), 2);
    final beach = File('$out${sep}Trip${sep}day1${sep}beach.jpg');
    expect(beach.existsSync(), isTrue);
    final bytes = beach.readAsBytesSync();
    expect(ImageConvert.detect(bytes, 'x'), PictureFormat.jpg);
    expect(img.decodeJpg(bytes)!.width, 4);
    expect(File('$out${sep}Trip${sep}cover.jpg').existsSync(), isTrue);
    expect(
      Directory(out)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.part')),
      isEmpty,
    );
  });

  test(
    'converts real audio through ffmpeg into the output folder',
    () async {
      Ffmpeg.useBinary(Platform.environment['LUMA_FFMPEG']!);
      final tmp = await Directory.systemTemp.createTemp('luma_batch_ff_');
      addTearDown(() => tmp.delete(recursive: true));
      final sep = Platform.pathSeparator;
      final wav = File('${tmp.path}${sep}tone.wav')
        ..writeAsBytesSync(_silentWav(seconds: 1));
      final out = '${tmp.path}${sep}out';
      final runner = BatchRunner(
        io: LocalBatchIo(),
        encodeImage: (b, s, t, q) async => b,
      )..add([BatchSource(path: wav.path, size: wav.lengthSync())]);
      addTearDown(runner.dispose);

      await runner.run(BatchSettings(outputFolder: out));

      final item = runner.items.single;
      expect(item.error, isNull);
      expect(item.status, BatchItemStatus.done);
      final mp3 = File('$out${sep}tone.mp3');
      expect(mp3.existsSync(), isTrue);
      expect(item.outputSize, mp3.lengthSync());
      expect(item.outputSize, greaterThan(0));
    },
    skip: Platform.environment['LUMA_FFMPEG'] == null
        ? 'set LUMA_FFMPEG to an ffmpeg binary to run'
        : false,
  );

  testWidgets('the hub opens batch convert on the desktop', (tester) async {
    if (kIsWeb) return;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: const Scaffold(body: ConverterPage()),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.text('Batch convert');
    expect(tile, findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pump();

    expect(find.text('Add files or a whole folder'), findsOneWidget);
    expect(find.text('Add folder'), findsOneWidget);
  });
}
