import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/google_model_list.dart';
import 'package:test/test.dart';

String _reply(List<String> ids) => jsonEncode({
      'models': [
        for (final id in ids)
          {
            'name': 'models/$id',
            'supportedGenerationMethods': ['generateContent', 'countTokens'],
          },
        {
          'name': 'models/gemini-embedding-001',
          'supportedGenerationMethods': ['embedContent'],
        },
        {'name': 'models/unknown'},
      ],
    });

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('google_models'));
  tearDown(() => dir.deleteSync(recursive: true));

  GoogleModelList open(Future<String> Function() fetch, {String? key = 'k'}) =>
      GoogleModelList(dir.path, key, fetch: fetch, retryDelay: Duration.zero);

  test('lists only chat models, once per refresh window', () async {
    var asked = 0;
    final list = open(() async {
      asked++;
      return _reply(['gemini-helium', 'gemini-4-hydrogen']);
    });
    final at = DateTime(2026, 12, 19, 11);
    expect(await list.ids(now: at), ['gemini-4-hydrogen', 'gemini-helium']);
    await list.ids(now: at.add(const Duration(minutes: 14)));
    expect(asked, 1);
    await list.ids(now: at.add(const Duration(minutes: 15)));
    expect(asked, 2);
  });

  test('a failed fetch after a restart keeps the saved list', () async {
    await open(() async => _reply(['gemini-helium'])).ids();
    for (final fetch in <Future<String> Function()>[
      () async => throw const SocketException('down'),
      () async => '{"error":{}}',
      () async => '{"models":[]}',
    ]) {
      expect(await open(fetch).ids(), ['gemini-helium']);
    }
  });

  test('with nothing saved, a failed fetch is tried again', () async {
    var asked = 0;
    final list = open(() async {
      if (++asked == 1) throw const SocketException('down');
      return _reply(['gemini-helium']);
    });
    expect(await list.ids(), ['gemini-helium']);
  });

  test('without a key nothing is fetched or listed', () async {
    expect(await open(() => fail('fetched'), key: null).ids(), isEmpty);
  });
}
