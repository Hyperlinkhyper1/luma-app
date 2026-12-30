import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/settings/sync_section.dart';
import 'package:luma/sync/sync_collections.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeCollection extends SyncCollection {
  _FakeCollection(this.id, this.label);

  @override
  final String id;
  @override
  final String label;
  @override
  IconData get icon => Icons.folder_rounded;
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<Object?> export() async => null;
  @override
  Future<void> import(Object? data) async {}
}

void main() {
  testWidgets('an ended session asks to sign in again, not to go local',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    final settings = (await tester.runAsync(SettingsController.load))!;
    final sync = SyncService(collections: const []);
    addTearDown(settings.dispose);
    addTearDown(sync.dispose);
    await tester.runAsync(() async {
      FlutterSecureStorage.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('luma-sync-section-');
      messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
      await File('${dir.path}${Platform.pathSeparator}luma_sync.json')
          .writeAsString(jsonEncode({
        'serverUrl': 'https://sync.luma-app.cc',
        'email': 'expired@example.invalid',
        'encryptionKey': base64Encode(List.filled(32, 0)),
        'accountApproved': true,
        'localAccountMigrated': true,
      }));
      await sync.init();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: SyncScope(
          service: sync,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            theme: LumaTheme.dark,
            home: const Scaffold(
              body: SingleChildScrollView(child: SyncSection()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final t = lookupL(const Locale('en'));
    expect(find.text('expired@example.invalid'), findsOneWidget);
    expect(find.text(t.syncSettingsSessionExpired), findsOneWidget);
    expect(find.text(t.commonSignIn), findsOneWidget);
    expect(find.text(t.syncSettingsLocalOnly), findsNothing);
    expect(find.text(t.syncSettingsBackUpToServer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sync toggles render as a compact searchable grid',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final collections = <SyncCollection>[
      _FakeCollection('settings', 'Settings'),
      _FakeCollection('home_desktop', 'Home layout'),
      for (final name in [
        'Notes',
        'Finance',
        'Passwords',
        'Calendar',
        'Bulletin board',
        'QR codes',
        'Card wallet',
        'Errands',
        'Mood journal',
      ])
        _FakeCollection(name.toLowerCase().replaceAll(' ', '_'), name),
    ];
    final settings = (await tester.runAsync(SettingsController.load))!;
    final sync = SyncService(collections: collections);
    addTearDown(settings.dispose);
    addTearDown(sync.dispose);
    await tester.runAsync(() async {
      await sync.init();
      await sync.setLocalAccount(
          email: 'me@example.com', password: 'a-long-local-password');
    });

    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: SyncScope(
          service: sync,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            theme: LumaTheme.dark,
            home: const Scaffold(
              body: SingleChildScrollView(child: SyncSection()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final t = lookupL(const Locale('en'));
    expect(find.text(t.syncSettingsEnabledCount(0, 9)), findsOneWidget);
    expect(find.textContaining('Settings · Home layout', findRichText: true),
        findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(9));

    // Three columns at this width: the first row's tiles share a y.
    final notes = tester.getTopLeft(find.text('Notes'));
    final passwords = tester.getTopLeft(find.text('Passwords'));
    expect(passwords.dy, notes.dy);
    expect(passwords.dx, greaterThan(notes.dx));

    await tester.enterText(find.byType(TextField), 'card');
    await tester.pump();
    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('Card wallet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text(t.syncSettingsNoMatches), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text(t.commonOn));
    await tester.pump();
    expect(find.byType(Switch), findsNothing);
    expect(find.text(t.syncSettingsNoMatches), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
