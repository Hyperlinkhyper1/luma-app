import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/cs2_heatmap_card.dart';
import 'package:luma/features/plugins/installed/ai_usage/cs2_radar.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// A minimal Source 2 texture: header, one DATA block, then the top mip.
Uint8List _vtex(int width, int height, int format, List<int> pixels) {
  const headerSize = 128;
  final file = ByteData(headerSize + pixels.length);
  file.setUint32(0, headerSize, Endian.little);
  file.setUint16(4, 12, Endian.little);
  file.setUint32(8, 8, Endian.little);
  file.setUint32(12, 1, Endian.little);
  const block = 16;
  for (final (i, c) in 'DATA'.codeUnits.indexed) {
    file.setUint8(block + i, c);
  }
  const data = 40;
  file.setUint32(block + 4, data - (block + 4), Endian.little);
  file.setUint16(data + 20, width, Endian.little);
  file.setUint16(data + 22, height, Endian.little);
  file.setUint16(data + 24, 1, Endian.little);
  file.setUint8(data + 26, format);
  file.setUint8(data + 27, 1);
  file.setUint32(data + 32, 8, Endian.little);
  file.setUint32(data + 36, 0, Endian.little);
  final bytes = file.buffer.asUint8List();
  bytes.setRange(headerSize, bytes.length, pixels);
  return bytes;
}

/// A VPK v1 directory holding every file inline (archive 0x7fff).
Uint8List _vpk(Map<String, List<int>> files) {
  final tree = BytesBuilder();
  final body = BytesBuilder();
  void str(String s) => tree
    ..add(latin1.encode(s))
    ..addByte(0);
  final byExt = <String, Map<String, Map<String, List<int>>>>{};
  for (final MapEntry(:key, :value) in files.entries) {
    final slash = key.lastIndexOf('/');
    final dot = key.lastIndexOf('.');
    ((byExt[key.substring(dot + 1)] ??= {})[key.substring(0, slash)] ??= {})[key
            .substring(slash + 1, dot)] =
        value;
  }
  for (final MapEntry(key: ext, value: paths) in byExt.entries) {
    str(ext);
    for (final MapEntry(key: path, value: names) in paths.entries) {
      str(path);
      for (final MapEntry(key: name, value: data) in names.entries) {
        str(name);
        final entry = ByteData(18)
          ..setUint16(6, 0x7fff, Endian.little)
          ..setUint32(8, body.length, Endian.little)
          ..setUint32(12, data.length, Endian.little)
          ..setUint16(16, 0xffff, Endian.little);
        tree.add(entry.buffer.asUint8List());
        body.add(data);
      }
      str('');
    }
    str('');
  }
  str('');
  final header = ByteData(12)
    ..setUint32(0, 0x55aa1234, Endian.little)
    ..setUint32(4, 1, Endian.little)
    ..setUint32(8, tree.length, Endian.little);
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(tree.takeBytes())
        ..add(body.takeBytes()))
      .takeBytes();
}

const _overview = '''
"de_test"
{
	"material"	"overviews/de_test"
	"pos_x"		"-1000"	// X coordinate,
	"pos_y"		"2000"
	"scale"		"4.00"
	"bombA_x"	"0.25"
	"bombA_y"	"0.75"
}
''';

void main() {
  test('reads the overview transform and bombsite positions', () {
    final overview = Cs2Overview.parse(_overview)!;
    expect(overview.posX, -1000);
    expect(overview.posY, 2000);
    expect(overview.scale, 4);
    expect(overview.bombA, (0.25, 0.75));
    expect(overview.bombB, isNull);
    expect(Cs2Overview.parse('"pos_x" "1"'), isNull);
  });

  test('decodes an LZ4 block with literals and an overlapping match', () {
    final out = lz4Block(
      Uint8List.fromList([0x33, 1, 2, 3, 0x01, 0x00, 0x30, 9, 8, 7]),
      13,
    );
    expect(out, [1, 2, 3, 3, 3, 3, 3, 3, 3, 3, 9, 8, 7]);
  });

  test('decodes BGRA and DXT1 textures to RGBA', () {
    final bgra = decodeVtex(_vtex(1, 1, 28, [10, 20, 30, 255]))!;
    expect(bgra.$3, [30, 20, 10, 255]);

    final dxt = decodeVtex(
      _vtex(4, 4, 1, [0x00, 0xf8, 0x1f, 0x00, 0, 0, 0, 0]),
    )!;
    expect(dxt.$1, 4);
    expect(dxt.$3.sublist(0, 4), [255, 0, 0, 255]);
  });

  test('pulls the radar and overview out of a VPK directory', () {
    final root = Directory.systemTemp.createTempSync('cs2_radar');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/pak01_dir.vpk').writeAsBytesSync(
      _vpk({
        'resource/overviews/de_test.txt': latin1.encode(_overview),
        'panorama/images/overheadmaps/de_test_radar_psd.vtex_c': _vtex(
          2,
          1,
          28,
          [0, 0, 255, 255, 255, 255, 255, 0],
        ),
      }),
    );
    final radar = Cs2RadarSource.readRadar(root.path, 'de_test')!;
    expect((radar.width, radar.height), (2, 1));
    expect(radar.overview.scale, 4);
    expect(radar.rgba, [255, 0, 0, 255, 0, 0, 0, 0]);
    expect(Cs2RadarSource.readRadar(root.path, 'de_missing'), isNull);
  });

  test('heatmap cells survive a JSON round trip', () {
    final heat = Cs2Heatmap.fromSamples([
      [100, 100, 2],
      [100, 100, 3],
      [-200, 900, 2],
    ]);
    final copy = Cs2Heatmap.fromJson(
      jsonDecode(jsonEncode(heat.toJson())) as Map<String, dynamic>,
    );
    expect(copy.samples, 3);
    expect(copy.entries.toSet(), {(1, 1, 1, 1), (-4, 14, 1, 0)});
    expect(
      () => Cs2Heatmap.fromJson({
        'cell': 32,
        'replays': 1,
        'samples': 0,
        'cells': [],
      }),
      throwsFormatException,
    );
  });

  /// Image decoding runs on the real event loop, outside fake async.
  Future<void> decoded(WidgetTester tester, String text) async {
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (find.text(text).evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 500));
  }

  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    theme: LumaTheme.dark,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('paints the heatmap over the radar and switches sides', (
    tester,
  ) async {
    final heat = Cs2Heatmap.fromSamples([
      [0, 0, 2],
      [0, 0, 2],
      [640, 640, 3],
    ]);
    final radar = Cs2Radar(4, 4, Uint8List(64), Cs2Overview.parse(_overview)!);
    await tester.pumpWidget(
      host(
        Cs2HeatmapCard(
          map: 'de_test',
          heatmap: heat,
          loading: false,
          prediction: Cs2Prediction(const [3, 1, 0], conditioned: false),
          loadRadar: (_) async => radar,
        ),
      ),
    );
    await decoded(tester, '3 position samples from 1 replay');
    expect(find.text('3 position samples from 1 replay'), findsOneWidget);
    expect(find.textContaining('Install CS2'), findsNothing);

    await tester.ensureVisible(find.text('CT'));
    await tester.tap(find.text('CT'));
    await decoded(tester, '1 position samples from 1 replay');
    expect(find.text('1 position samples from 1 replay'), findsOneWidget);
  });

  testWidgets('starts on the smooth heatmap and turns movement lines on', (
    tester,
  ) async {
    final heat = Cs2Heatmap.fromSamples(
      [
        [0, 0, 2],
        [640, 0, 3],
      ],
      [
        [0, 0, 200, 0, 2],
        [200, 0, 400, 0, 2],
        [640, 0, 500, 0, 3],
      ],
    );
    await tester.pumpWidget(
      host(
        Cs2HeatmapCard(
          map: 'de_test',
          heatmap: heat,
          loading: false,
          loadRadar: (_) async => null,
        ),
      ),
    );
    await decoded(tester, '2 position samples from 1 replay');
    expect(find.text('3 movement steps'), findsOneWidget);
    expect(find.textContaining('every second'), findsOneWidget);

    expect(find.text('Both sides'), findsNothing);

    await tester.ensureVisible(find.text('Movement lines'));
    await tester.tap(find.text('Movement lines'));
    await tester.pump();
    expect(find.text('Both sides'), findsOneWidget);

    await tester.ensureVisible(find.text('T').first);
    await tester.tap(find.text('T').first);
    await decoded(tester, '1 position samples from 1 replay');
    expect(find.text('2 movement steps'), findsOneWidget);
  });

  testWidgets('says when there is no position data or radar', (tester) async {
    await tester.pumpWidget(
      host(
        Cs2HeatmapCard(
          map: 'de_test',
          heatmap: null,
          loading: false,
          loadRadar: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No position data'), findsOneWidget);
    expect(find.textContaining('Install CS2'), findsOneWidget);
  });
}
