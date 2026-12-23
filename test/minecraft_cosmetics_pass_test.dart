import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics_pass.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _Account extends ChangeNotifier implements CosmeticsAccount {
  _Account(this.email);

  @override
  bool ready = true;
  @override
  String? email;
  @override
  String? serverUrl = 'https://luma.example';
  int asked = 0;
  bool offline = false;

  /// Runs while the server is thinking.
  void Function()? meanwhile;

  @override
  bool get serverReady => email != null;

  void signIn(String? as) {
    email = as;
    notifyListeners();
  }

  @override
  Future<Map<String, dynamic>> minecraftCosmeticsPass() async {
    expect(serverReady, isTrue, reason: 'the gate is shut');
    asked++;
    final pass = 'pass $asked of $email';
    if (offline) throw const SocketException('offline');
    meanwhile?.call();
    return {'pass': pass};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late CosmeticsPass pass;
  setUp(() {
    support = Directory.systemTemp.createTempSync('luma-pass-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    pass = CosmeticsPass();
    addTearDown(() {
      pass.detach();
      PathProviderPlatform.instance = previous;
      support.deleteSync(recursive: true);
    });
  });

  Future<Object?> saved() async {
    await pass.settled;
    final file = await CosmeticsPass.file();
    return file.existsSync() ? jsonDecode(file.readAsStringSync()) : null;
  }

  test('nothing is asked before a game starts', () async {
    final account = _Account('a@example.com');
    pass.attach(account);
    account.signIn('b@example.com');
    expect(await saved(), isNull);
    expect(account.asked, 0);
  });

  test('a game gets the pass and the server, and nothing else', () async {
    pass.attach(_Account('a@example.com'));
    await pass.refresh();
    expect(await saved(), {
      'server': 'https://luma.example',
      'pass': 'pass 1 of a@example.com',
    });
  });

  test('without an approved account there is no pass, nor an old one', () async {
    (await CosmeticsPass.file())
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{}');
    final account = _Account(null);
    pass.attach(account);
    await pass.refresh();
    expect(await saved(), isNull);
    expect(account.asked, 0);
  });

  test('signing out takes it away, signing in brings one for a running game', () async {
    final account = _Account('a@example.com');
    pass.attach(account);
    await pass.refresh();
    account.signIn(null);
    expect(await saved(), isNull);
    account.signIn('b@example.com');
    expect((await saved() as Map)['pass'], 'pass 2 of b@example.com');
  });

  test('a pass that arrives after signing out is thrown away', () async {
    final account = _Account('a@example.com');
    account.meanwhile = () => account.signIn(null);
    pass.attach(account);
    await pass.refresh();
    expect(await saved(), isNull);
  });

  test('an earlier pass outlives a restart and a server that is down', () async {
    pass.attach(_Account('a@example.com'));
    await pass.refresh();
    pass.detach();
    final account = _Account('a@example.com')
      ..ready = false
      ..offline = true;
    pass.attach(account);
    account
      ..ready = true
      ..signIn('a@example.com');
    await pass.refresh();
    expect(account.asked, 1);
    expect((await saved() as Map)['pass'], 'pass 1 of a@example.com');
  });
}
