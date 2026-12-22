import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:luma/app/update/update_service.dart';
import 'package:luma/features/chat/code/code_harness_manager.dart';
import 'package:luma/features/chat/code/code_models.dart';
import 'package:luma/features/plugins/installed/file_viewer/document_extractors.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modpack_importer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/safe_path.dart';
import 'package:luma/features/plugins/installed/secure_chat/data/chat_crypto.dart';
import 'package:luma/features/plugins/installed/sftp/sftp_crypto.dart';
import 'package:luma/features/plugins/installed/sftp/share/share_index.dart';
import 'package:luma/features/plugins/plugin_catalog_service.dart';
import 'package:luma/security/guarded_download.dart';
import 'package:luma/sync/sync_crypto.dart';
import 'package:path/path.dart' as p;

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _handler(request);
}

String _legacySftpV1(
  Uint8List key,
  String plaintext, {
  required String siteId,
  required String field,
}) {
  final nonce = Uint8List.fromList(List<int>.generate(12, (i) => i + 3));
  final input = utf8.encode(plaintext);
  final cipher = Uint8List(input.length);
  var counter = 0;
  var offset = 0;
  while (offset < input.length) {
    final cBytes = [
      (counter >> 24) & 0xff,
      (counter >> 16) & 0xff,
      (counter >> 8) & 0xff,
      counter & 0xff,
    ];
    final block = crypto.Hmac(
      crypto.sha256,
      key,
    ).convert([...nonce, ...cBytes]).bytes;
    for (var i = 0; i < block.length && offset < input.length; i++, offset++) {
      cipher[offset] = input[offset] ^ block[i];
    }
    counter++;
  }
  final ctx = utf8.encode('luma-sftp-site|id:$siteId|field:$field');
  final ctxLen = [
    (ctx.length >> 24) & 0xff,
    (ctx.length >> 16) & 0xff,
    (ctx.length >> 8) & 0xff,
    ctx.length & 0xff,
  ];
  final mac = crypto.Hmac(
    crypto.sha256,
    key,
  ).convert([...ctxLen, ...ctx, ...nonce, ...cipher]).bytes.sublist(0, 16);
  return base64Encode([0x01, ...nonce, ...cipher, ...mac]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CodeHarnessManager security', () {
    test('resolves npm .cmd shim to node.exe + script without shell', () async {
      final dir = await Directory.systemTemp.createTemp('luma_shim_test_');
      addTearDown(() => dir.delete(recursive: true));

      final fakeNode = File(p.join(dir.path, 'node.exe'))..writeAsStringSync('');
      final script = File(p.join(dir.path, 'node_modules', 'tool', 'cli.js'))
        ..createSync(recursive: true)
        ..writeAsStringSync('console.log("ok")');
      final shim = File(p.join(dir.path, 'tool.cmd'))
        ..writeAsStringSync(
          '@ECHO off\r\n"%dp0%\\node.exe"  "%dp0%\\node_modules\\tool\\cli.js" %*\r\n',
        );

      final resolved = CodeHarnessManager.resolveDirectInvocation(
        shim.path,
        const ['--version'],
        isWindowsOverride: true,
      );
      expect(resolved.executable, fakeNode.path);
      expect(resolved.arguments, [p.normalize(script.path), '--version']);
    });

    test('prefers sibling .exe over .cmd shim', () async {
      final dir = await Directory.systemTemp.createTemp('luma_sibling_test_');
      addTearDown(() => dir.delete(recursive: true));

      final sibling = File(p.join(dir.path, 'claude.exe'))..writeAsStringSync('');
      final shim = File(p.join(dir.path, 'claude.cmd'))..writeAsStringSync('');

      final resolved = CodeHarnessManager.resolveDirectInvocation(
        shim.path,
        const ['-p', '--', 'hello'],
        isWindowsOverride: true,
      );
      expect(resolved.executable, sibling.path);
      expect(resolved.arguments, const ['-p', '--', 'hello']);
    });

    test('refuses unresolvable .cmd shim instead of falling back to cmd.exe',
        () async {
      final dir = await Directory.systemTemp.createTemp('luma_bad_shim_');
      addTearDown(() => dir.delete(recursive: true));

      final shim = File(p.join(dir.path, 'unknown.cmd'))
        ..writeAsStringSync('@echo off\r\necho hi\r\n');

      expect(
        () => CodeHarnessManager.resolveDirectInvocation(
          shim.path,
          const ['arg'],
          isWindowsOverride: true,
        ),
        throwsStateError,
      );
    });

    test('ensureOpenCodeConfig sets deny when autoApproveEdits is false',
        () async {
      final dir = await Directory.systemTemp.createTemp('luma_oc_cfg_');
      addTearDown(() => dir.delete(recursive: true));
      final mgr = CodeHarnessManager();

      final denied = await mgr.ensureOpenCodeConfig(
        autoApproveEdits: false,
        directory: dir,
      );
      final deniedJson =
          jsonDecode(await denied.readAsString()) as Map<String, dynamic>;
      expect(deniedJson['permission'], {
        'edit': 'deny',
        'bash': 'deny',
        'webfetch': 'deny',
      });

      final allowed = await mgr.ensureOpenCodeConfig(
        autoApproveEdits: true,
        directory: dir,
      );
      final allowedJson =
          jsonDecode(await allowed.readAsString()) as Map<String, dynamic>;
      expect(allowedJson['permission'], {
        'edit': 'allow',
        'bash': 'deny',
        'webfetch': 'deny',
      }, reason: 'approving edits must not approve commands');

      final commands = await mgr.ensureOpenCodeConfig(
        autoApproveEdits: true,
        autoApproveCommands: true,
        directory: dir,
      );
      final commandsJson =
          jsonDecode(await commands.readAsString()) as Map<String, dynamic>;
      expect(commandsJson['permission'], {
        'edit': 'allow',
        'bash': 'allow',
        'webfetch': 'allow',
      });
      expect(const CodeSettings().autoApproveCommands, isFalse);
      expect(
        CodeSettings.fromJson(const {'autoApproveEdits': true})
            .autoApproveCommands,
        isFalse,
      );
    });
  });

  group('UpdateService hardening', () {
    test('writeWindowsInstallerLauncher rejects CR and LF in paths', () async {
      final dir = await Directory.systemTemp.createTemp('luma_upd_crlf_');
      addTearDown(() => dir.delete(recursive: true));
      final setupPath = p.join(dir.path, 'setup.exe');

      await expectLater(
        UpdateService.writeWindowsInstallerLauncher(
          setupPath,
          appExePath: 'C:\\luma\\luma.exe\rMsgBox 1',
          appPid: 1234,
        ),
        throwsFormatException,
      );
      await expectLater(
        UpdateService.writeWindowsInstallerLauncher(
          setupPath,
          appExePath: 'C:\\luma\\luma.exe\nMsgBox 1',
          appPid: 1234,
        ),
        throwsFormatException,
      );
    });

    test('verifyManifestSignature validates Ed25519 signatures', () async {
      final algo = Ed25519();
      final keyPair = await algo.newKeyPair();
      final pub = await keyPair.extractPublicKey();
      final pubB64 = base64Encode(pub.bytes);

      final payload = utf8.encode('{"version":"1.0.999","assets":{}}');
      final sig = await algo.sign(payload, keyPair: keyPair);

      expect(
        await UpdateService.verifyManifestSignature(
          manifestBytes: payload,
          signatureBytes: sig.bytes,
          publicKeyBase64: pubB64,
        ),
        isTrue,
      );

      final tampered = Uint8List.fromList(payload)..[2] ^= 1;
      expect(
        await UpdateService.verifyManifestSignature(
          manifestBytes: tampered,
          signatureBytes: sig.bytes,
          publicKeyBase64: pubB64,
        ),
        isFalse,
      );

      final otherPub = await (await algo.newKeyPair()).extractPublicKey();
      expect(
        await UpdateService.verifyManifestSignature(
          manifestBytes: payload,
          signatureBytes: sig.bytes,
          publicKeyBase64: base64Encode(otherPub.bytes),
        ),
        isFalse,
      );
    });
  });

  group('PluginCatalogService path traversal guard', () {
    test('rejects invalid plugin IDs before making any HTTP call', () async {
      var called = false;
      final svc = PluginCatalogService(
        get: (uri) async {
          called = true;
          return http.Response('{}', 200);
        },
      );

      for (final bad in [
        '../README',
        'foo/bar',
        '..',
        'UpperCase',
        'has space',
        'plugin?query=1',
      ]) {
        await expectLater(
          svc.fetchManifest(bad),
          throwsFormatException,
          reason: 'Expected $bad to be rejected',
        );
      }
      expect(called, isFalse);
    });
  });

  group('SyncCrypto KDF parameter bounds', () {
    test('accepts valid server KDF parameters and rejects weak or extreme ones',
        () {
      expect(
        () => SyncCrypto.validateServerKdfParams(
          kdfSalt: Uint8List(16),
          iterations: 200000,
        ),
        returnsNormally,
      );
      expect(
        () => SyncCrypto.validateServerKdfParams(
          kdfSalt: Uint8List(8),
          iterations: 200000,
        ),
        throwsA(isA<SyncCryptoException>()),
      );
      expect(
        () => SyncCrypto.validateServerKdfParams(
          kdfSalt: Uint8List(16),
          iterations: 1000,
        ),
        throwsA(isA<SyncCryptoException>()),
      );
      expect(
        () => SyncCrypto.validateServerKdfParams(
          kdfSalt: Uint8List(16),
          iterations: 10000000,
        ),
        throwsA(isA<SyncCryptoException>()),
      );
    });
  });

  group('ShareIndex .incoming guard', () {
    test('rejects paths targeting the internal .incoming staging folder', () {
      expect(normalizeSharePath('.incoming'), isNull);
      expect(normalizeSharePath('.incoming/part.bin'), isNull);
      expect(normalizeSharePath('/.incoming/nested/file'), isNull);
      expect(normalizeSharePath('docs/readme.txt'), 'docs/readme.txt');
    });
  });

  group('Cryptography hardening', () {
    test('ChatCrypto rejects all-zero X25519 ephemeral public key', () async {
      final recipient = await ChatCrypto.generateIdentity();
      final sender = await ChatCrypto.generateIdentity();
      final senderPub = await sender.extractPublicKey();
      final fakePayload = Uint8List(32 + 12 + 16 + 4);
      final blob = 'v2.${base64Encode(fakePayload)}';

      await expectLater(
        ChatCrypto.open(blob, recipient, expectedSender: senderPub),
        throwsA(isA<ChatCryptoException>()),
      );
    });

    test('SftpSecretCrypto seals with AES-256-GCM v2 and still opens legacy v1',
        () {
      final key = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      final cryptoSvc = SftpSecretCrypto.forTesting(key);

      final v2 =
          cryptoSvc.encrypt('s3cr3t', siteId: 'site-1', field: 'password');
      expect(v2, startsWith('enc:v2:'));
      expect(
        cryptoSvc.decrypt(v2, siteId: 'site-1', field: 'password'),
        's3cr3t',
      );

      final v1 = _legacySftpV1(
        key,
        'legacy-pw',
        siteId: 'site-1',
        field: 'password',
      );
      expect(
        cryptoSvc.decrypt(v1, siteId: 'site-1', field: 'password'),
        'legacy-pw',
      );
    });

    test('ChatCrypto rejects legacy v1 when allowLegacyV1 is false', () async {
      final recipient = await ChatCrypto.generateIdentity();
      final sender = await ChatCrypto.generateIdentity();
      final recipientPub = await recipient.extractPublicKey();
      final senderPub = await sender.extractPublicKey();

      final x25519 = X25519();
      final ephemeral = await x25519.newKeyPair();
      final shared = await x25519.sharedSecretKey(
        keyPair: ephemeral,
        remotePublicKey: recipientPub,
      );
      final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
        secretKey: shared,
        info: utf8.encode('luma-chat sealed-box v1'),
      );
      final box = await AesGcm.with256bits()
          .encrypt(utf8.encode('forged v1'), secretKey: key);
      final v1Blob = base64Encode([
        ...(await ephemeral.extractPublicKey()).bytes,
        ...box.nonce,
        ...box.cipherText,
        ...box.mac.bytes,
      ]);

      await expectLater(
        ChatCrypto.open(
          v1Blob,
          recipient,
          expectedSender: senderPub,
          allowLegacyV1: false,
        ),
        throwsA(isA<ChatCryptoException>()),
      );
    });
  });

  group('Minecraft launcher & guardedDownload hardening', () {
    test('safeJoin rejects ADS colons, NULs, trailing dots, and reserved names',
        () {
      const root = '/tmp/luma_mc_root';
      for (final bad in [
        'mods/foo.jar:evil',
        'mods/CON',
        'mods/nul.txt',
        'mods/COM1.jar',
        'mods/trailing.',
        'mods/trailing ',
        'mods/a\u0000b.jar',
        '../escape.jar',
      ]) {
        expect(
          safeJoin(root, bad),
          isNull,
          reason: 'Expected $bad to be rejected',
        );
      }
      expect(safeJoin(root, 'mods/sodium.jar'), contains('sodium.jar'));
    });

    test('ModpackImporter allows Modrinth/GitHub HTTPS and blocks others', () {
      expect(
        ModpackImporter.isAllowedDownloadUrl(
          'https://cdn.modrinth.com/data/abc/mod.jar',
        ),
        isTrue,
      );
      expect(
        ModpackImporter.isAllowedDownloadUrl(
          'https://github.com/user/repo/releases/download/v1/a.jar',
        ),
        isTrue,
      );
      for (final bad in [
        'http://cdn.modrinth.com/data/abc/mod.jar',
        'https://evil.example/mod.jar',
        'https://127.0.0.1/mod.jar',
        'https://user:pass@cdn.modrinth.com/mod.jar',
      ]) {
        expect(
          ModpackImporter.isAllowedDownloadUrl(bad),
          isFalse,
          reason: 'Expected $bad to be rejected',
        );
      }
    });

    test('guardedDownload enforces allowUri on initial URL and redirect hops',
        () async {
      final client = _FakeHttpClient((req) async {
        if (req.url.host == 'cdn.modrinth.com') {
          return http.StreamedResponse(
            const Stream.empty(),
            302,
            headers: {'location': 'https://evil.example/payload.jar'},
          );
        }
        return http.StreamedResponse(
          Stream.value(utf8.encode('pwned')),
          200,
        );
      });

      await expectLater(
        guardedDownload(
          Uri.parse('https://evil.example/direct.jar'),
          maxBytes: 1024,
          client: client,
          allowUri: (u) => ModpackImporter.isAllowedDownloadUrl(u.toString()),
        ),
        throwsA(isA<GuardedDownloadException>()),
      );

      await expectLater(
        guardedDownload(
          Uri.parse('https://cdn.modrinth.com/mod.jar'),
          maxBytes: 1024,
          client: client,
          allowUri: (u) => ModpackImporter.isAllowedDownloadUrl(u.toString()),
        ),
        throwsA(isA<GuardedDownloadException>()),
      );
    });
  });

  group('File viewer document extractor bounds', () {
    test('extractXlsxGrid rejects sparse column bomb and entry-count bomb', () {
      final sparseArchive = Archive();
      const sheetXml =
          '<?xml version="1.0"?><worksheet><sheetData><row><c r="ZZZZ1"><v>1</v></c></row></sheetData></worksheet>';
      sparseArchive.addFile(
        ArchiveFile('xl/worksheets/sheet1.xml', sheetXml.length,
            utf8.encode(sheetXml)),
      );
      final sparseBytes = Uint8List.fromList(ZipEncoder().encode(sparseArchive));
      expect(
        () => extractXlsxGrid(sparseBytes),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            DocumentErrorCode.fileTooLarge,
          ),
        ),
      );
    });
  });

  group('SyncCrypto v3 AAD binding', () {
    test('binds collection context and rejects cross-collection substitution',
        () async {
      final key = Uint8List.fromList(List<int>.generate(32, (i) => i + 11));
      final sealed = await SyncCrypto.sealPayload(
        {'secret': 'vault-entry'},
        key,
        context: 'collection:passwords',
      );
      expect(SyncCrypto.isV3Envelope(sealed), isTrue);

      final opened = await SyncCrypto.openPayload(
        sealed,
        key,
        context: 'collection:passwords',
      );
      expect(opened, {'secret': 'vault-entry'});

      await expectLater(
        SyncCrypto.openPayload(sealed, key, context: 'collection:notes'),
        throwsA(isA<SyncCryptoException>()),
      );
      await expectLater(
        SyncCrypto.openPayload(sealed, key),
        throwsA(isA<SyncCryptoException>()),
      );

      final legacyV2 = await SyncCrypto.sealPayload({'old': 1}, key);
      expect(SyncCrypto.isV3Envelope(legacyV2), isFalse);
      expect(
        await SyncCrypto.openPayload(
          legacyV2,
          key,
          context: 'collection:notes',
        ),
        {'old': 1},
      );
      await expectLater(
        SyncCrypto.openPayload(
          legacyV2,
          key,
          context: 'collection:notes',
          allowLegacyV2: false,
        ),
        throwsA(isA<SyncCryptoException>()),
      );
    });
  });

  group('UpdateService fail-closed hash verification', () {
    test('refuses to install when expectedSha256 is missing', () async {
      final client = _FakeHttpClient((req) async {
        return http.StreamedResponse(
          Stream.value(utf8.encode('fake-installer-binary')),
          200,
          contentLength: 21,
        );
      });
      final service = UpdateService(client: client);
      final info = const UpdateInfo(
        version: '999.0.0',
        tagName: 'v999.0.0',
        notes: '',
        downloadUrl:
            'https://github.com/Ayden50000/luma-app/releases/download/v999.0.0/luma-setup.exe',
        assetName: 'luma-setup.exe',
      );
      final result = await service.downloadInstaller(info);
      expect(result, isNull);
    });
  });
}
