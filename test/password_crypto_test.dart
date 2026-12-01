import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/passwords/password_crypto.dart';
import 'package:luma/features/passwords/password_key_error_app.dart';
import 'package:luma/l10n/app_localizations.dart';

void main() {
  late Directory dir;
  late File keyFile;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_pw_key_');
    keyFile = File('${dir.path}${Platform.pathSeparator}luma_pw.key');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<PasswordCrypto> load() =>
      PasswordCrypto.loadFromDirectory(dir, retryDelay: Duration.zero);

  test('first run writes a 32-byte key and leaves no temp file', () async {
    final crypto = await load();
    expect(base64Decode(keyFile.readAsStringSync().trim()), hasLength(32));
    expect(File('${keyFile.path}.tmp').existsSync(), isFalse);
    expect(crypto.decrypt(crypto.encrypt('hunter2')), 'hunter2');
  });

  test('a later run reuses the same key', () async {
    final token = (await load()).encrypt('hunter2');
    final again = await load();
    expect(again.decrypt(token), 'hunter2');
  });

  test('a corrupt key file throws and is left untouched', () async {
    keyFile.writeAsStringSync('not base64 at all!');
    await expectLater(load(), throwsA(isA<PasswordKeyException>()));
    expect(keyFile.readAsStringSync(), 'not base64 at all!');
  });

  test('a key of the wrong length throws and is left untouched', () async {
    final short = base64Encode(List<int>.filled(16, 7));
    keyFile.writeAsStringSync(short);
    await expectLater(load(), throwsA(isA<PasswordKeyException>()));
    expect(keyFile.readAsStringSync(), short);
  });

  test('a key path that cannot be read throws instead of replacing it',
      () async {
    Directory(keyFile.path).createSync();
    await expectLater(load(), throwsA(isA<PasswordKeyException>()));
    expect(Directory(keyFile.path).existsSync(), isTrue);
  });

  testWidgets('the error page shows the path and a close button',
      (tester) async {
    var closed = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: PasswordKeyErrorPage(
        path: r'C:\luma\luma_pw.key',
        onClose: () => closed = true,
      ),
    ));
    expect(find.textContaining(r'C:\luma\luma_pw.key'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(closed, isTrue);
  });
}
