import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/lightning_maps/lightning_map_url.dart';
import 'package:luma/features/plugins/installed/lightning_maps/lightning_maps_page.dart';
import 'package:luma/features/plugins/installed/lightning_maps/lightning_maps_repository.dart';
import 'package:luma/features/plugins/installed/lightning_maps/lightning_maps_scope.dart';
import 'package:luma/features/plugins/installed/lightning_maps/lightning_models.dart';
import 'package:luma/features/plugins/installed/lightning_maps/storm_weather_service.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeOpenMeteo {
  bool offline = false;
  int weatherCode = 95;
  double cape = 1280;
  double temperatureC = 22.0;
  final requests = <Uri>[];

  late final client = MockClient((request) async {
    requests.add(request.url);
    if (offline) throw const SocketException('offline');
    if (request.url.host == 'geocoding-api.open-meteo.com') {
      return http.Response(
        jsonEncode({
          'results': [
            {
              'name': 'Utrecht',
              'admin1': 'Utrecht',
              'country': 'Netherlands',
              'latitude': 52.0907,
              'longitude': 5.1214,
            },
            {
              'name': 'Amsterdam',
              'admin1': 'North Holland',
              'country': 'Netherlands',
              'latitude': 52.3676,
              'longitude': 4.9041,
            },
          ],
        }),
        200,
      );
    }
    return http.Response(
      jsonEncode({
        'current': {
          'temperature_2m': temperatureC,
          'weather_code': weatherCode,
          'cape': cape,
          'wind_gusts_10m': 54.0,
          'precipitation': 3.2,
        },
        'hourly': {
          'time': [
            for (var h = 0; h < 12; h++)
              '2026-07-15T${(12 + h).toString().padLeft(2, '0')}:00',
          ],
          'cape': [
            1280,
            1450,
            1100,
            700,
            400,
            200,
            100,
            50,
            20,
            10,
            0,
            0,
          ],
          'weather_code': [95, 95, 80, 61, 3, 3, 2, 1, 0, 0, 0, 0],
          'precipitation_probability': [
            85,
            80,
            60,
            40,
            25,
            15,
            10,
            5,
            0,
            0,
            0,
            0,
          ],
        },
      }),
      200,
    );
  });
}

void main() {
  group('URL builder', () {
    test('builds official Blitzortung URL with theme sync and options', () {
      final darkUri = buildLightningMapUri(
        source: LightningMapSource.blitzortung,
        latitude: 52.13,
        longitude: 5.29,
        zoom: 7,
        isDarkTheme: true,
        style: LightningMapStyle.auto,
        options: const LightningMapOptions(
          thunderRings: true,
          strikeCounters: true,
          detectorLinks: true,
          detectors: false,
          dayNight: true,
          sound: false,
          historyMinutes: 20,
        ),
      );
      expect(darkUri.host, kBlitzortungHost);
      expect(darkUri.queryParameters['interactive'], '1');
      expect(darkUri.queryParameters['Advertisment'], '0');
      expect(darkUri.queryParameters['Cookies'], '0');
      expect(darkUri.queryParameters['MapStyle'], '1');
      expect(darkUri.queryParameters['CirclesCheckboxChecked'], '1');
      expect(darkUri.queryParameters['CountingCheckboxChecked'], '1');
      expect(darkUri.queryParameters['InfoDiv'], '1');
      expect(darkUri.queryParameters['LinksCheckboxChecked'], '1');
      expect(darkUri.queryParameters['DetectorsCheckboxChecked'], '0');
      expect(darkUri.queryParameters['DayNightCheckboxChecked'], '1');
      expect(darkUri.queryParameters['AudioCheckboxChecked'], '0');
      expect(darkUri.queryParameters['LightningRangeValue'], '4');
      expect(darkUri.fragment, '7/52.1300/5.2900');

      final lightUri = buildLightningMapUri(
        source: LightningMapSource.blitzortung,
        latitude: 52.13,
        longitude: 5.29,
        zoom: 7,
        isDarkTheme: false,
        style: LightningMapStyle.auto,
        options: const LightningMapOptions(
          thunderRings: false,
          strikeCounters: false,
          historyMinutes: 120,
        ),
      );
      expect(lightUri.queryParameters['MapStyle'], '2');
      expect(lightUri.queryParameters['CirclesCheckboxChecked'], '0');
      expect(lightUri.queryParameters['CountingCheckboxChecked'], '0');
      expect(lightUri.queryParameters['InfoDiv'], '0');
      expect(lightUri.queryParameters['LightningRangeValue'], '23');

      final satUri = buildLightningMapUri(
        source: LightningMapSource.blitzortung,
        latitude: 20,
        longitude: 10,
        zoom: 3,
        isDarkTheme: true,
        style: LightningMapStyle.satellite,
        options: const LightningMapOptions(),
      );
      expect(satUri.queryParameters['MapStyle'], '0');
    });

    test('builds LightningMaps URL with thunder wavefronts and language', () {
      final uri = buildLightningMapUri(
        source: LightningMapSource.lightningMaps,
        latitude: 52.0907,
        longitude: 5.1214,
        zoom: 9,
        isDarkTheme: true,
        style: LightningMapStyle.auto,
        options: const LightningMapOptions(
          thunderRings: true,
          detectorLinks: true,
          detectors: true,
          dayNight: true,
          sound: true,
        ),
        languageCode: 'nl',
      );
      expect(uri.host, kLightningMapsHost);
      expect(uri.queryParameters['lang'], 'nl');
      expect(uri.fragment, contains('m=oss;'));
      expect(uri.fragment, contains('t=4;'));
      expect(uri.fragment, contains('b=55;'));
      expect(uri.fragment, contains('s=11;'));
      expect(uri.fragment, contains('d=2;'));
      expect(uri.fragment, contains('dl=2;'));
      expect(uri.fragment, contains('dn=1;'));
      expect(uri.fragment, contains('y=52.0907;x=5.1214;z=9;'));

      final zhSat = buildLightningMapUri(
        source: LightningMapSource.lightningMaps,
        latitude: 30,
        longitude: 105,
        zoom: 4,
        isDarkTheme: false,
        style: LightningMapStyle.satellite,
        options: const LightningMapOptions(thunderRings: false),
        languageCode: 'zh',
      );
      expect(zhSat.queryParameters['lang'], 'en');
      expect(zhSat.fragment, contains('m=sat;'));
      expect(zhSat.fragment, contains('t=1;'));
      expect(zhSat.fragment, contains('b=0;'));
    });

    test('restricts webview navigation to official map paths', () {
      expect(
        isAllowedLightningMapUri(
          Uri.parse('https://map.blitzortung.org/index.php?interactive=1#4/50/10'),
        ),
        isTrue,
      );
      expect(
        isAllowedLightningMapUri(
          Uri.parse('https://www.lightningmaps.org/?lang=en#m=oss;z=5;'),
        ),
        isTrue,
      );
      expect(
        isAllowedLightningMapUri(
          Uri.parse('https://www.blitzortung.org/en/contact.php'),
        ),
        isFalse,
      );
      expect(
        isAllowedLightningMapUri(
          Uri.parse('http://map.blitzortung.org/index.php'),
        ),
        isFalse,
      );
      expect(
        isAllowedLightningMapUri(Uri.parse('https://example.com/')),
        isFalse,
      );
    });
  });

  group('storm physics and statistics', () {
    test('computes temperature-compensated speed of sound and distance', () {
      expect(speedOfSoundAt(0), closeTo(331.3, 0.01));
      expect(speedOfSoundAt(20), closeTo(343.42, 0.01));
      expect(thunderDistanceKm(10, temperatureC: 20), closeTo(3.434, 0.01));
      expect(thunderDistanceKm(0), 0);
    });

    test('classifies storm risk from CAPE and WMO codes', () {
      expect(classifyStormRisk(cape: 20, weatherCode: 1), StormRiskLevel.calm);
      expect(
        classifyStormRisk(cape: 250, weatherCode: 3),
        StormRiskLevel.marginal,
      );
      expect(
        classifyStormRisk(cape: 900, weatherCode: 61),
        StormRiskLevel.moderate,
      );
      expect(
        classifyStormRisk(cape: 1800, weatherCode: 3),
        StormRiskLevel.high,
      );
      expect(
        classifyStormRisk(cape: 200, weatherCode: 95),
        StormRiskLevel.high,
      );
      expect(
        classifyStormRisk(cape: 300, weatherCode: 96),
        StormRiskLevel.extreme,
      );
      expect(
        classifyStormRisk(cape: 2700, weatherCode: 3),
        StormRiskLevel.extreme,
      );
    });

    test('detects approaching storm trend and computes ETA to alert zone', () {
      final base = DateTime.utc(2026, 7, 15, 16, 0, 0);
      final stats = computeStormStats(
        [
          ThunderMeasurement(
            id: '1',
            timestamp: base,
            delaySeconds: 120,
            distanceKm: 40,
            inAlertRadius: false,
          ),
          ThunderMeasurement(
            id: '2',
            timestamp: base.add(const Duration(minutes: 2)),
            delaySeconds: 105,
            distanceKm: 36,
            inAlertRadius: false,
          ),
          ThunderMeasurement(
            id: '3',
            timestamp: base.add(const Duration(minutes: 4)),
            delaySeconds: 90,
            distanceKm: 32,
            inAlertRadius: false,
          ),
        ],
        alertRadiusKm: 20,
        now: base.add(const Duration(minutes: 4)),
      );
      expect(stats.trend, StormTrend.approaching);
      expect(stats.closestKm, 32);
      expect(stats.latestKm, 32);
      expect(stats.inRadiusCount, 0);
      expect(stats.approachSpeedKmh, closeTo(120, 1));
      expect(stats.etaMinutes, 6);
      expect(stats.strikesPerMinute, closeTo(0.75, 0.05));
    });

    test('detects receding and steady storms', () {
      final base = DateTime.utc(2026, 7, 15, 16, 0, 0);
      final receding = computeStormStats(
        [
          ThunderMeasurement(
            id: '1',
            timestamp: base,
            delaySeconds: 30,
            distanceKm: 10,
            inAlertRadius: true,
          ),
          ThunderMeasurement(
            id: '2',
            timestamp: base.add(const Duration(minutes: 2)),
            delaySeconds: 45,
            distanceKm: 15,
            inAlertRadius: true,
          ),
        ],
        alertRadiusKm: 25,
        now: base.add(const Duration(minutes: 2)),
      );
      expect(receding.trend, StormTrend.receding);
      expect(receding.inRadiusCount, 2);
      expect(receding.etaMinutes, isNull);

      final steady = computeStormStats(
        [
          ThunderMeasurement(
            id: '1',
            timestamp: base,
            delaySeconds: 30,
            distanceKm: 10.0,
            inAlertRadius: true,
          ),
          ThunderMeasurement(
            id: '2',
            timestamp: base.add(const Duration(minutes: 3)),
            delaySeconds: 30.3,
            distanceKm: 10.1,
            inAlertRadius: true,
          ),
        ],
        alertRadiusKm: 25,
        now: base.add(const Duration(minutes: 3)),
      );
      expect(steady.trend, StormTrend.steady);
    });
  });

  group('repository persistence and live conditions', () {
    late Directory directory;
    late _FakeOpenMeteo web;
    late DateTime clock;

    LightningMapsRepository open() => LightningMapsRepository(
      weather: StormWeatherService(client: web.client, now: () => clock),
      directory: () async => directory,
      now: () => clock,
    );

    setUp(() {
      directory = Directory.systemTemp.createTempSync('lightning_maps');
      web = _FakeOpenMeteo();
      clock = DateTime.utc(2026, 7, 15, 16, 0, 0);
    });

    tearDown(() => directory.deleteSync(recursive: true));

    test('persists source, options, saved places, home and alert radius', () async {
      final first = open();
      addTearDown(first.dispose);
      await first.ready;

      await first.setSource(LightningMapSource.lightningMaps);
      await first.setStyle(LightningMapStyle.dark);
      await first.setOptions(
        const LightningMapOptions(
          thunderRings: true,
          strikeCounters: false,
          detectorLinks: true,
          historyMinutes: 120,
        ),
      );
      final results = await first.searchPlaces('Utrecht');
      expect(results.map((r) => r.name), ['Utrecht', 'Amsterdam']);

      final utrecht = await first.addPlace(results.first);
      expect(utrecht.isHome, isTrue);
      expect(first.activeConditions?.activeThunderstorm, isTrue);
      expect(first.activeConditions?.cape, 1280);
      await first.setAlertRadiusKm(50);

      final amsterdam = await first.addPlace(results.last);
      await first.setHomePlace(amsterdam.id);

      final second = open();
      addTearDown(second.dispose);
      await second.ready;
      expect(second.source, LightningMapSource.lightningMaps);
      expect(second.style, LightningMapStyle.dark);
      expect(second.options.detectorLinks, isTrue);
      expect(second.options.strikeCounters, isFalse);
      expect(second.options.historyMinutes, 120);
      expect(second.places, hasLength(2));
      expect(second.homePlace?.name, 'Amsterdam');
      expect(
        second.places.firstWhere((p) => p.name == 'Utrecht').alertRadiusKm,
        50,
      );
    });

    test('records flash-to-bang distances using local temperature', () async {
      final repo = open();
      addTearDown(repo.dispose);
      await repo.ready;

      final results = await repo.searchPlaces('Utrecht');
      await repo.addPlace(results.first);
      await repo.setAlertRadiusKm(10);

      repo.startFlashTimer();
      expect(repo.isTimingFlash, isTrue);
      clock = clock.add(const Duration(seconds: 15));
      final m = repo.completeFlashTimer();
      expect(m, isNotNull);
      expect(m!.delaySeconds, closeTo(15.0, 0.01));
      expect(
        m.distanceKm,
        closeTo(thunderDistanceKm(15.0, temperatureC: 22.0), 0.01),
      );
      expect(m.inAlertRadius, isTrue);
      expect(repo.latestInsideAlertRadius?.id, m.id);

      repo.logQuickStrike();
      expect(repo.measurements, hasLength(2));

      repo.startFlashTimer();
      repo.cancelFlashTimer();
      expect(repo.isTimingFlash, isFalse);
      expect(repo.measurements, hasLength(2));

      repo.clearMeasurements();
      expect(repo.measurements, isEmpty);
    });

    test('handles Open-Meteo offline gracefully', () async {
      final repo = open();
      addTearDown(repo.dispose);
      await repo.ready;

      final results = await repo.searchPlaces('Utrecht');
      web.offline = true;
      await repo.addPlace(results.first);
      expect(repo.conditionsError, isTrue);
      expect(repo.activeConditions, isNull);
    });
  });

  group('LightningMapsPage widget', () {
    late LightningMapsRepository repository;
    late _FakeOpenMeteo web;
    late DateTime clock;

    Future<void> pumpPage(WidgetTester tester, Size size) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const channel = MethodChannel('io.jns.webview.win');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) => Completer<Object?>().future,
      );

      final directory = Directory.systemTemp.createTempSync('lightning_ui');
      web = _FakeOpenMeteo();
      clock = DateTime.utc(2026, 7, 15, 16, 0, 0);
      repository = LightningMapsRepository(
        weather: StormWeatherService(client: web.client, now: () => clock),
        directory: () async => directory,
        now: () => clock,
      );
      addTearDown(() async {
        repository.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (directory.existsSync()) {
          try {
            directory.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      await tester.runAsync(() => repository.ready);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: LightningMapsScope(
            repository: repository,
            child: const Scaffold(body: LightningMapsPage()),
          ),
        ),
      );
      await tester.pump();
    }

    for (final size in [const Size(1200, 800), const Size(380, 760)]) {
      testWidgets('switches sources, regions, times thunder and manages places at ${size.width}', (
        tester,
      ) async {
        await pumpPage(tester, size);

        expect(find.text('Blitzortung'), findsOneWidget);
        expect(find.text('LightningMaps'), findsOneWidget);
        expect(find.text('Netherlands'), findsOneWidget);

        await tester.tap(find.text('LightningMaps'));
        await tester.pump();
        expect(repository.source, LightningMapSource.lightningMaps);

        await tester.tap(find.text('Netherlands'));
        await tester.pump();
        expect(repository.selectedRegionId, 'netherlands');

        await tester.ensureVisible(find.text('Saw flash'));
        await tester.pump();
        await tester.tap(find.text('Saw flash'));
        await tester.pump();
        expect(find.text('Heard thunder'), findsOneWidget);

        clock = clock.add(const Duration(seconds: 12));
        await tester.ensureVisible(find.text('Heard thunder'));
        await tester.pump();
        await tester.tap(find.text('Heard thunder'));
        await tester.pump();
        expect(repository.measurements, hasLength(1));
        await tester.ensureVisible(
          find.textContaining('Strike inside 25 km alert radius'),
        );
        await tester.pump();
        expect(
          find.textContaining('Strike inside 25 km alert radius'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Map options'));
        await tester.pump();
        expect(find.text('Thunder rings & circles'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pump();

        await tester.tap(find.text('Places'));
        await tester.pump();
        await tester.tap(find.text('50 km'));
        await tester.pump();
        expect(repository.alertRadiusKm, 50);

        final panelScroll = find.byType(ListView).first;
        await tester.drag(panelScroll, const Offset(0, -180));
        await tester.pump();
        await tester.ensureVisible(find.text('Add place').first);
        await tester.pump();
        await tester.tap(find.text('Add place').first);
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'Utrecht');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(find.text('Utrecht, Netherlands'), findsOneWidget);

        await tester.tap(find.text('Utrecht, Netherlands'));
        await tester.pump();
        await tester.runAsync(() => repository.refreshConditions(force: true));
        await tester.pump();
        expect(repository.places, hasLength(1));

        await tester.tap(find.text('Proximity & stats'));
        await tester.pump();
        expect(
          find.text('Active thunderstorm reported at Utrecht'),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  });
}
