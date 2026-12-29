import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/alerts_112/alert_112.dart';
import 'package:luma/features/plugins/installed/alerts_112/alert_feed_parser.dart';
import 'package:luma/features/plugins/installed/alerts_112/alert_list.dart';
import 'package:luma/features/plugins/installed/alerts_112/alerts_112_page.dart';
import 'package:luma/features/plugins/installed/alerts_112/alerts_112_repository.dart';
import 'package:luma/features/plugins/installed/alerts_112/alerts_112_scope.dart';
import 'package:luma/features/plugins/installed/_shared/windows_webview.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:webview_windows/webview_windows.dart';

String _item(
  String message,
  String headline,
  String path, {
  String date = 'Fri, 18 Dec 2026 14:48:11 +0000',
}) =>
    '<item><title>$message</title>'
    '<link>https://alarmeringen.nl$path?utm_source=rss&amp;utm_medium=nederland</link>'
    '<description>$headline</description><pubDate>$date</pubDate>'
    '<guid isPermaLink="false">${message.hashCode}</guid></item>';

String _feed(List<String> items) =>
    '<?xml version="1.0" encoding="utf-8"?><rss version="2.0"><channel>'
    '<title>Alarmeringen.nl feed</title>${items.join()}</channel></rss>';

final _gorinchem = _item(
  'a1 ambu 18175 banneweg 4204aa gorinchem gorchm bon 198817',
  'Ambulance met spoed naar Banneweg in Gorinchem',
  '/zuid-holland/zuid-holland-zuid/gorinchem/56255599/p2000-ambulance.html',
);
final _rijssen = _item(
  'aanrijding letsel parkstraat rijssen 248418',
  'Politie naar Parkstraat in Rijssen voor ongeval met letsel',
  '/overijssel/twente/rijssen/56255576/p2000-politie.html',
);
final _arnhem = _item(
  'p 1 bon-01 br woning kortlandplaats arnhem 073751 073731',
  'Woningbrand op Kortlandplaats in Arnhem',
  '/gelderland/gelderland-midden/arnhem/56255443/p2000-woningbrand.html',
);

class _MapView extends Fake implements WebviewController {
  final messages = StreamController<dynamic>.broadcast();
  final scripts = <String>[];

  @override
  Stream<dynamic> get webMessage => messages.stream;

  @override
  Future<dynamic> executeScript(String script) async => scripts.add(script);
}

Alert112 _parse(String item, [AlertService feed = AlertService.ambulance]) =>
    parseAlertFeed(_feed([item]), feed).single;

/// A stand-in for both alarmeringen.nl and PDOK.
class _Web {
  List<String> ambulance = [_gorinchem];
  List<String> fire = [];
  List<String> police = [_rijssen];
  bool feedsDown = false;
  bool pdokDown = false;
  final lookups = <Uri>[];

  late final client = MockClient((request) async {
    if (request.url.host == 'alarmeringen.nl') {
      if (feedsDown) throw const SocketException('offline');
      final items = switch (request.url.pathSegments.last) {
        'ambulance.rss' => ambulance,
        'brandweer.rss' => fire,
        _ => police,
      };
      return http.Response.bytes(utf8.encode(_feed(items)), 200);
    }
    if (pdokDown) throw const SocketException('offline');
    lookups.add(request.url);
    final query = request.url.queryParameters['q']!;
    final docs = [
      if (query.startsWith('Banneweg')) ...[
        {
          'straatnaam': 'Banneweg',
          'woonplaatsnaam': 'Schelluinen',
          'provincienaam': 'Zuid-Holland',
          'centroide_ll': 'POINT(4.93 51.84)',
        },
        {
          'straatnaam': 'Banneweg',
          'woonplaatsnaam': 'Gorinchem',
          'provincienaam': 'Zuid-Holland',
          'centroide_ll': 'POINT(4.955 51.841)',
        },
      ],
      if (query == 'Rijssen')
        {
          'woonplaatsnaam': 'Rijssen',
          'provincienaam': 'Overijssel',
          'centroide_ll': 'POINT(6.52 52.31)',
        },
      if (query.startsWith('Kortlandplaats'))
        {
          'straatnaam': 'Kortlandplaats',
          'woonplaatsnaam': 'Arnhem',
          'provincienaam': 'Gelderland',
          'centroide_ll': 'POINT(5.9 51.97)',
        },
    ];
    return http.Response(
      jsonEncode({
        'response': {'docs': docs},
      }),
      200,
    );
  });
}

void main() {
  group('reading the feed', () {
    test('splits a headline into street and town', () {
      final alert = _parse(_gorinchem);
      expect(alert.street, 'Banneweg');
      expect(alert.town, 'Gorinchem');
      expect(alert.province, 'zuid-holland');
      expect(alert.time, DateTime.utc(2026, 12, 18, 14, 48, 11));
      expect(alert.link.query, isEmpty);

      final hengelo = _parse(
        _rijssen
            .replaceAll('rijssen/', 'hengelo-ov/')
            .replaceAll('Rijssen', 'Hengelo'),
      );
      expect(hengelo.location, 'Parkstraat, Hengelo');

      for (final (headline, slug, street, town) in [
        (
          'Ambulance met spoed naar Laan van Meerdervoort in Den Haag',
          'den-haag',
          'Laan van Meerdervoort',
          'Den Haag',
        ),
        (
          'Politie naar Parkstraat in Rijssen voor ongeval met letsel',
          'rijssen',
          'Parkstraat',
          'Rijssen',
        ),
        (
          'Ambulance met spoed naar Polderhof in Ouderkerk Aan Den Ijssel',
          'ouderkerk-aan-den-ijssel',
          'Polderhof',
          'Ouderkerk Aan Den Ijssel',
        ),
        ('Ambulance met spoed naar Utrecht', 'utrecht', null, 'Utrecht'),
        ('Waterongeval op It Aldlân in Marsum', 'marsum', 'It Aldlân', 'Marsum'),
        ('Brandweer', 'den-bosch', null, 'Den Bosch'),
      ]) {
        expect(splitLocation(headline, slug), (street, town));
      }
    });

    test('works out what help is needed', () {
      AlertService of(String message, [String headline = 'Ambulance']) =>
          serviceFor(AlertService.ambulance, message, headline);
      expect(of('a1 utrecht 207954'), AlertService.ambulance);
      expect(
        of('a0 polderhof odkijs : 16386 mmt2 16153'),
        AlertService.helicopter,
      );
      expect(of('1 persoon te water wingerdse donk'), AlertService.water);
      expect(of('p 2 x', 'Waterongeval op It Aldlân'), AlertService.water);
    });

    test('reads the urgency of every service', () {
      expect(priorityOf('a0 dia nijmegen 390448'), AlertPriority.urgent);
      expect(priorityOf('a2 zeewolde 207959'), AlertPriority.soon);
      expect(priorityOf('b2 utrecht rit: 1'), AlertPriority.low);
      expect(priorityOf('p 1 bon-01 br woning'), AlertPriority.urgent);
      expect(priorityOf('prio 4 n11 li 18,0'), AlertPriority.low);
      expect(priorityOf('ongeval/water prio 2 marsum'), AlertPriority.soon);
      expect(priorityOf('2 loslopende dieren a15'), AlertPriority.soon);
      expect(
        priorityOf('aanrijding letsel venlo 248418'),
        AlertPriority.unknown,
      );
    });

    test('skips chatter without a place and links to other sites', () {
      final elsewhere = _gorinchem.replaceAll('alarmeringen.nl', 'example.com');
      expect(
        parseAlertFeed(
          _feed([
            _item('spoed ambu', 'Ambulance', ''),
            elsewhere,
            '<item><title>test test test</title></item>',
          ]),
          AlertService.ambulance,
        ),
        isEmpty,
      );
    });

    test('spreads alerts that only name a town, always the same way', () {
      final first = _parse(_gorinchem)
        ..place = const AlertPlace(52, 5, exact: false);
      final second = _parse(_rijssen)
        ..place = const AlertPlace(52, 5, exact: false);
      expect(first.dot, isNot(second.dot));
      expect(first.dot, first.dot);
      expect(first.dot!.$1, closeTo(52, 0.006));
      expect(first.dot!.$2, closeTo(5, 0.01));
    });
  });

  group('following the feed', () {
    late Directory directory;
    late _Web web;

    Alerts112Repository open() => Alerts112Repository(
      client: web.client,
      directory: () async => directory,
      now: () => DateTime.utc(2026, 12, 18, 15),
    );

    setUp(() {
      directory = Directory.systemTemp.createTempSync('alerts_112');
      web = _Web();
    });
    tearDown(() => directory.deleteSync(recursive: true));

    test('places alerts, and announces only what comes in later', () async {
      final repository = open();
      addTearDown(repository.dispose);
      final arrivals = <Alert112>[];
      repository.arrivals.listen(arrivals.add);

      await repository.refresh();
      expect(repository.status, AlertFeedStatus.live);
      expect(repository.alerts, hasLength(2));
      final exact = repository.alerts.firstWhere((a) => a.town == 'Gorinchem');
      expect(exact.dot, (51.841, 4.955));
      final townOnly = repository.alerts.firstWhere((a) => a.town == 'Rijssen');
      expect(townOnly.place!.exact, isFalse);
      expect(arrivals, isEmpty);

      web.fire = [_arnhem];
      await repository.refresh();
      await repository.refresh();
      await pumpEventQueue();
      expect(arrivals.map((a) => a.town), ['Arnhem']);
      expect(arrivals.single.service, AlertService.fire);
      expect(arrivals.single.arrivedAt, isNotNull);
    });

    test('several units at one incident are one alert', () async {
      web.ambulance = [
        _gorinchem,
        _gorinchem.replaceAll('a1 ambu 18175', 'a0 ambu 18180'),
      ];
      web.police = [];
      final repository = open();
      addTearDown(repository.dispose);
      await repository.refresh();
      expect(repository.alerts, hasLength(1));
    });

    test('drops alerts older than a day', () async {
      web.police = [
        _rijssen.replaceAll('18 Dec 2026', '16 Dec 2026'),
      ];
      final repository = open();
      addTearDown(repository.dispose);
      await repository.refresh();
      expect(repository.alerts.map((a) => a.town), ['Gorinchem']);
    });

    test('keeps the list when offline and recovers', () async {
      final repository = open();
      addTearDown(repository.dispose);
      web.pdokDown = true;
      await repository.refresh();
      expect(repository.alerts, hasLength(2));
      expect(repository.alerts.every((a) => a.place == null), isTrue);

      web.feedsDown = true;
      await repository.refresh();
      expect(repository.status, AlertFeedStatus.offline);
      expect(repository.alerts, hasLength(2));

      web
        ..feedsDown = false
        ..pdokDown = false;
      await repository.refresh();
      expect(repository.status, AlertFeedStatus.live);
      expect(repository.alerts.every((a) => a.place != null), isTrue);
    });

    test('remembers places and hidden services', () async {
      final first = open();
      addTearDown(first.dispose);
      await first.refresh();
      await first.toggleService(AlertService.police);
      expect(first.visibleAlerts.map((a) => a.town), ['Gorinchem']);

      web.lookups.clear();
      final second = open();
      addTearDown(second.dispose);
      await second.refresh();
      expect(second.isHidden(AlertService.police), isTrue);
      expect(second.alerts.every((a) => a.place != null), isTrue);
      expect(web.lookups, isEmpty);
    });
  });

  group('the page', () {
    late Alerts112Repository repository;
    late _Web web;

    Future<void> open(WidgetTester tester, Size size) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const channel = MethodChannel('io.jns.webview.win');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) => Completer<Object?>().future,
      );
      final directory = Directory.systemTemp.createTempSync('alerts_112');
      addTearDown(() => directory.deleteSync(recursive: true));
      web = _Web();
      repository = Alerts112Repository(
        client: web.client,
        directory: () async => directory,
        now: () => DateTime.utc(2026, 12, 18, 15),
      );
      await tester.runAsync(repository.refresh);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: Alerts112Scope(
            repository: repository,
            child: const Scaffold(body: Alerts112Page()),
          ),
        ),
      );
      await tester.pump();
    }

    for (final size in [const Size(1200, 800), const Size(380, 760)]) {
      testWidgets('lists alerts and opens one at ${size.width}', (tester) async {
        await open(tester, size);
        final headline = find.text(
          'Ambulance met spoed naar Banneweg in Gorinchem',
        );
        expect(headline, findsOneWidget);

        await tester.tap(headline);
        await tester.pump();
        expect(
          find.text(
            'a1 ambu 18175 banneweg 4204aa gorinchem gorchm bon 198817',
          ),
          findsOneWidget,
        );
        expect(find.text('Open on alarmeringen.nl'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        repository.dispose();
      });
    }

    for (final size in [const Size(1200, 800), const Size(380, 760)]) {
      testWidgets('tapping a dot shows its details at ${size.width}', (
        tester,
      ) async {
        await open(tester, size);
        final map = _MapView();
        tester
            .widget<WindowsWebview>(find.byType(WindowsWebview))
            .onController!(map);
        map.messages.add('{"name":"mapReady","args":[]}');
        await tester.pump();

        final alert = repository.alerts.firstWhere(
          (a) => a.town == 'Gorinchem',
        );
        final card = find.byType(AlertCard);
        final message = find.text(alert.message);
        Future<void> tapMap(String? id) async {
          map.messages.add(
            jsonEncode({
              'name': 'select',
              'args': [id],
            }),
          );
          await tester.pump();
          await tester.pump();
        }

        expect(card, findsNothing);
        await tapMap(alert.id);
        expect(find.descendant(of: card, matching: message), findsOneWidget);
        expect(message, findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        expect(card, findsNothing);
        expect(map.scripts.last, contains('A112.select(null)'));

        await tapMap(alert.id);
        await tapMap(null);
        expect(card, findsNothing);

        // Picking the same alert in the list moves its details there.
        await tapMap(alert.id);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertPanel),
            matching: find.text(alert.headline),
          ),
        );
        await tester.pump();
        expect(card, findsNothing);
        expect(message, findsOneWidget);

        await tapMap(alert.id);
        await tester.runAsync(() => repository.toggleService(alert.service));
        await tester.pump();
        expect(card, findsNothing);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        repository.dispose();
      }, skip: !Platform.isWindows);
    }

    testWidgets('plays an arrival on the map, unless its service is hidden', (
      tester,
    ) async {
      await open(tester, const Size(1200, 800));
      final map = _MapView();
      tester.widget<WindowsWebview>(find.byType(WindowsWebview)).onController!(
        map,
      );
      map.messages.add('{"name":"mapReady","args":[]}');
      await tester.pump();
      expect(map.scripts.single, contains('A112.setAlerts'));

      Future<Iterable<String>> announced() async {
        map.scripts.clear();
        await tester.runAsync(repository.refresh);
        await tester.pump();
        return map.scripts.where((s) => s.contains('A112.announce'));
      }

      // The page's own first load has to be over: that one is all backlog.
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(await announced(), isEmpty);

      web.fire = [_arnhem];
      final fire = await announced();
      expect(fire.single, contains('Woningbrand op Kortlandplaats in Arnhem'));
      expect(fire.single, contains('Fire brigade · Urgent'));
      expect(await announced(), isEmpty);

      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(() => repository.toggleService(AlertService.fire));
      web.fire = [_arnhem, _arnhem.replaceAll('56255443', '56255999')];
      expect(await announced(), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      repository.dispose();
    }, skip: !Platform.isWindows);
  });
}
