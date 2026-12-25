import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/download_manager.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/verified_files.dart';

void main() {
  late Directory dir;
  late VerifiedFiles verified;
  final time = DateTime(2026, 12, 22, 18);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('luma_verified');
    verified = VerifiedFiles(File('${dir.path}/verified_files.json'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File put(String name, String text) => File('${dir.path}/$name')
    ..writeAsStringSync(text)
    ..setLastModifiedSync(time);

  DownloadItem item(String name, String text) => DownloadItem(
        url: 'https://example.com/$name',
        destPath: '${dir.path}/$name',
        sha1: sha1.convert(utf8.encode(text)).toString(),
        size: text.length,
      );

  Future<List<String>> missing(List<DownloadItem> items) async =>
      [for (final i in await verified.missing(items)) i.url.split('/').last];

  test('only files that are absent or damaged are downloaded', () async {
    put('good', 'hello');
    put('damaged', 'jello');
    put('cut_off', 'he');
    final items = [for (final n in ['good', 'damaged', 'cut_off', 'absent']) item(n, 'hello')];
    expect(await missing(items), ['damaged', 'cut_off', 'absent']);
  });

  test('a file that was checked is not read again until it changes', () async {
    final file = put('a', 'hello');
    expect(await missing([item('a', 'hello')]), isEmpty);

    put('a', 'jello');
    expect(await missing([item('a', 'hello')]), isEmpty,
        reason: 'same size and time, so the record is used');

    file.setLastModifiedSync(time.add(const Duration(minutes: 1)));
    expect(await missing([item('a', 'hello')]), ['a']);
  });

  test('a new hash for the same path is checked again', () async {
    put('a', 'hello');
    await missing([item('a', 'hello')]);
    expect(await missing([item('a', 'world')]), ['a']);
  });

  test('a file that disappeared is downloaded again', () async {
    final file = put('a', 'hello');
    await missing([item('a', 'hello')]);
    file.deleteSync();
    expect(await missing([item('a', 'hello')]), ['a']);
  });

  test('downloaded files are remembered', () async {
    put('a', 'jello');
    await verified.remember([item('a', 'hello')]);
    expect(await missing([item('a', 'hello')]), isEmpty);
  });

  test('a file that is asked for twice is downloaded once', () async {
    expect(await missing([item('a', 'x'), item('a', 'x')]), ['a']);
  });

  test('a broken record only means checking again', () async {
    verified.record.writeAsStringSync('{"a": 1');
    put('a', 'hello');
    expect(await missing([item('a', 'hello')]), isEmpty);
    expect(jsonDecode(verified.record.readAsStringSync()), hasLength(1));
  });

  test('two checks at once both end up in the record', () async {
    put('a', 'hello');
    put('b', 'world');
    await Future.wait([
      verified.missing([item('a', 'hello')]),
      verified.missing([item('b', 'world')]),
    ]);
    expect(jsonDecode(verified.record.readAsStringSync()), hasLength(2));
  });
}
