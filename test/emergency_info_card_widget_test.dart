import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/emergency_info_card/emergency_info_card_page.dart';
import 'package:luma/features/plugins/installed/emergency_info_card/emergency_info_card_repository.dart';
import 'package:luma/features/plugins/installed/emergency_info_card/emergency_info_card_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  testWidgets('publishes the emergency card only after explicit consent', (
    tester,
  ) async {
    final android = _mockAndroid(tester);
    await _openEditor(tester);
    final t = lookupL(const Locale('en'));
    final lockScreenSwitch = find.byType(SwitchListTile);
    final allergies = find.widgetWithText(TextField, t.emergencyInfoAllergies);
    final addContact = find.text(t.emergencyInfoAddContact);

    expect(tester.widget<SwitchListTile>(lockScreenSwitch).onChanged, isNull);
    await tester.enterText(allergies, '  Penicillin  ');
    await tester.ensureVisible(addContact);
    await tester.tap(addContact);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, t.commonName),
      'Alex',
    );
    await tester.enterText(
      find.widgetWithText(TextField, t.emergencyInfoPhone),
      '+31 6 00000000',
    );
    await tester.tap(find.widgetWithText(FilledButton, t.commonSave));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);

    await tester.ensureVisible(lockScreenSwitch);
    await tester.tap(lockScreenSwitch);
    await tester.pumpAndSettle();
    expect(find.text(t.emergencyInfoConsent), findsOneWidget);
    await tester.tap(find.text(t.commonCancel));
    await tester.pumpAndSettle();
    expect(android.calls, ['load']);

    await tester.tap(lockScreenSwitch);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.emergencyInfoSaveAndShow));
    await tester.pumpAndSettle();

    expect(android.calls, ['load', 'requestNotifications', 'save']);
    expect(android.enabled, isTrue);
    expect(android.card, {
      'allergies': 'Penicillin',
      'bloodType': '',
      'medicalNotes': '',
      'contacts': [
        {'name': 'Alex', 'phone': '+31 6 00000000'},
      ],
    });
    expect(find.text(t.emergencyInfoLockScreenHint), findsOneWidget);
  });

  testWidgets('turning off lock screen access keeps unsaved edits private', (
    tester,
  ) async {
    final android = _mockAndroid(tester)
      ..card = const EmergencyInfoCard(allergies: 'Penicillin').toMap()
      ..enabled = true
      ..notificationsAllowed = true;
    await _openEditor(tester);
    final t = lookupL(const Locale('en'));
    final lockScreenSwitch = find.byType(SwitchListTile);
    final allergies = find.widgetWithText(TextField, t.emergencyInfoAllergies);

    expect(tester.widget<SwitchListTile>(lockScreenSwitch).value, isTrue);
    await tester.enterText(allergies, 'Unsaved change');
    await tester.ensureVisible(lockScreenSwitch);
    await tester.tap(lockScreenSwitch);
    await tester.pumpAndSettle();

    expect(android.calls, ['load', 'save']);
    expect(android.enabled, isFalse);
    expect(android.card['allergies'], 'Penicillin');
    expect(
      tester.widget<TextField>(allergies).controller!.text,
      'Unsaved change',
    );
  });

  testWidgets('older Android can save a card with lock screen access off', (
    tester,
  ) async {
    final android = _mockAndroid(tester)..lockScreenSupported = false;
    await _openEditor(tester);
    final t = lookupL(const Locale('en'));
    final lockScreenSwitch = find.byType(SwitchListTile);
    final allergies = find.widgetWithText(TextField, t.emergencyInfoAllergies);

    await tester.enterText(allergies, 'Penicillin');
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(lockScreenSwitch).onChanged, isNull);
    expect(
      find.text(t.emergencyInfoLockScreenRequiresAndroid10),
      findsOneWidget,
    );

    final save = find.text(t.commonSave);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(android.calls, ['load', 'save']);
    expect(android.card['allergies'], 'Penicillin');
    expect(android.enabled, isFalse);
  });
}

Future<void> _openEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    EmergencyInfoCardScope(
      repository: const EmergencyInfoCardRepository(),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: const Scaffold(body: EmergencyInfoCardPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

_AndroidEmergencyInfo _mockAndroid(WidgetTester tester) {
  const channel = MethodChannel('luma/emergency_info');
  final android = _AndroidEmergencyInfo();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, android.handle);
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return android;
}

class _AndroidEmergencyInfo {
  final calls = <String>[];
  Map<Object?, Object?> card = const EmergencyInfoCard().toMap();
  bool enabled = false;
  bool lockScreenSupported = true;
  bool notificationsAllowed = false;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'load':
        return _status;
      case 'save':
        final arguments = call.arguments as Map<Object?, Object?>;
        card = arguments['card'] as Map<Object?, Object?>;
        enabled = arguments['enabled'] as bool;
        return _status;
      case 'requestNotifications':
        notificationsAllowed = true;
        return true;
      default:
        throw MissingPluginException(call.method);
    }
  }

  Map<String, Object?> get _status => {
    'card': card,
    'enabled': enabled,
    'lockScreenSupported': lockScreenSupported,
    'notificationsAllowed': notificationsAllowed,
    'notificationActive': enabled && notificationsAllowed,
    'lockScreenNotificationsAllowed': null,
  };
}
