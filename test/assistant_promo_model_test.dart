import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/providers/google_client.dart';
import 'package:luma/features/chat/widgets/assistant_model_selector.dart';
import 'package:luma/features/chat/widgets/shooting_star_arrival.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// The limited "Luma Shooting Star" model from the dashboard's Messages
/// tab: in the model menu only while the server says it runs, and sent to
/// the server by name so the server does all the counting.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final previousPaths = PathProviderPlatform.instance;
  setUp(() => PathProviderPlatform.instance = _Paths());
  tearDown(() => PathProviderPlatform.instance = previousPaths);

  test('status reads the running limited models and skips broken ones', () {
    final status = AiServerStatus.fromJson({
      'promoModels': [
        _promoJson(remaining: 150000),
        {'id': 'broken'},
        'nonsense',
      ],
    });
    expect(status.promoModels, hasLength(1));
    final promo = status.promoFor('promo:star')!;
    expect(promo.name, 'Luma Shooting Star');
    expect(promo.tokensRemaining, 150000);
    expect(promo.usedFraction, 0.25);
    expect(status.promoFor('promo:other'), isNull);
    expect(AiServerStatus.fromJson(const {}).promoModels, isEmpty);
  });

  test('the proxy names the limited model instead of a mode', () {
    final promo = GoogleProxyClient(
      serverUrl: 'https://sync.example.com/',
      promoMode: 'promo:star',
    );
    expect(promo.defaultModel, 'promo:star');
    expect(
      GoogleProxyClient(serverUrl: 'https://sync.example.com').defaultModel,
      'normal',
    );
  });

  testWidgets('the menu lists the model only while it runs', (tester) async {
    final settings = await SettingsController.load();
    addTearDown(settings.dispose);
    final sync = _Sync();
    await tester.pumpWidget(_app(settings, sync));

    await _openPicker(tester);
    expect(find.text('Luma Shooting Star'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    sync.promos = [_promoJson(remaining: 184000)];
    await _openPicker(tester);
    expect(find.text('Luma Shooting Star'), findsOneWidget);
    expect(find.text('184k left'), findsOneWidget);
    await tester.tap(find.text('Luma Shooting Star'));
    await tester.pumpAndSettle();
    expect(settings.aiProviderId, 'google');
    expect(settings.aiMode, 'promo:star');
    expect(
      find.descendant(
        of: find.byType(AssistantModelSelector),
        matching: find.text('Luma Shooting Star'),
      ),
      findsOneWidget,
    );

    sync.promos = [];
    await _openPicker(tester);
    expect(find.text('Luma Shooting Star'), findsNothing);
    expect(settings.aiMode, 'normal', reason: 'an ended model falls back');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a used-up model stays listed but cannot be picked', (
    tester,
  ) async {
    final settings = await SettingsController.load();
    addTearDown(settings.dispose);
    final sync = _Sync()..promos = [_promoJson(remaining: 0)];
    await tester.pumpWidget(_app(settings, sync));

    await _openPicker(tester);
    expect(find.text('Used up'), findsOneWidget);
    await tester.tap(find.text('Luma Shooting Star'));
    await tester.pumpAndSettle();
    expect(settings.aiMode, isNot('promo:star'));
  });

  testWidgets('a new shooting star lands on the pill once', (tester) async {
    final settings = await SettingsController.load();
    addTearDown(settings.dispose);
    final sync = _Sync()
      ..promos = [_promoJson(remaining: 184000, id: 'comet', name: 'Comet')];
    await tester.pumpWidget(_app(settings, sync));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ShootingStarArrival), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1700));
    expect(find.text('A shooting star landed'), findsOneWidget);
    expect(find.text('Comet is here for a limited time'), findsOneWidget);
    expect(settings.seenPromoModels, contains('comet'));

    await tester.pump(ShootingStarArrival.duration);
    await tester.pump();
    expect(find.byType(ShootingStarArrival), findsNothing);

    await _openPicker(tester);
    expect(
      find.byType(ShootingStarArrival),
      findsNothing,
      reason: 'a star already greeted never lands again',
    );
    expect(tester.takeException(), isNull);
  });
}

Map<String, Object> _promoJson({
  required int remaining,
  String id = 'star',
  String name = 'Luma Shooting Star',
}) => {
  'id': id,
  'mode': 'promo:$id',
  'name': name,
  'endsAtMs': DateTime(2030).millisecondsSinceEpoch,
  'tokensPerUser': 200000,
  'tokensUsed': 200000 - remaining,
  'tokensRemaining': remaining,
  'imageInput': true,
};

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements SyncService {
  List<Map<String, Object>> promos = [];

  @override
  bool get serverReady => true;

  @override
  Future<AiServerStatus?> aiStatus() async => AiServerStatus.fromJson({
    'googleConfigured': true,
    'promoModels': promos,
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Paths extends PathProviderPlatform {
  @override
  Future<String> getApplicationSupportPath() async =>
      throw UnsupportedError('No support directory');
}

Widget _app(SettingsController settings, SyncService sync) => SyncScope(
  service: sync,
  child: MaterialApp(
    theme: LumaTheme.dark,
    locale: const Locale('en'),
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomRight,
        child: AssistantModelSelector(settings: settings, keyStore: _Keys()),
      ),
    ),
  ),
);

Future<void> _openPicker(WidgetTester tester) async {
  await tester.tap(find.byType(AssistantModelSelector));
  await tester.pumpAndSettle();
}
