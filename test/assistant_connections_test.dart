import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/agent/connections/calendar_connections.dart';
import 'package:luma/features/chat/agent/connections/connected_ai_tools.dart';
import 'package:luma/features/chat/agent/connections/ical.dart';
import 'package:luma/features/chat/agent/connections/keep_import.dart';
import 'package:luma/features/chat/agent/connections/luma_library.dart';
import 'package:luma/features/plugins/installed/mail/microsoft_mail_auth.dart';
import 'package:luma/l10n/current_l.dart';

const _amsterdam = '''
BEGIN:VTIMEZONE
TZID:Europe/Amsterdam
BEGIN:DAYLIGHT
TZOFFSETFROM:+0100
TZOFFSETTO:+0200
DTSTART:19700329T020000
RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU
END:DAYLIGHT
BEGIN:STANDARD
TZOFFSETFROM:+0200
TZOFFSETTO:+0100
DTSTART:19701025T030000
RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU
END:STANDARD
END:VTIMEZONE
''';

String _calendar(String events) =>
    'BEGIN:VCALENDAR\r\nX-WR-CALNAME:Ayden\r\n'
    '${'$_amsterdam$events'.trim().replaceAll('\n', '\r\n')}\r\n'
    'END:VCALENDAR\r\n';

String _event(String lines) => 'BEGIN:VEVENT\n$lines\nEND:VEVENT\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('iCal', () {
    List<String> starts(String events, DateTime from, DateTime to) => [
      for (final e in readICal(_calendar(events), from: from, to: to).events)
        e.start.toUtc().toIso8601String().substring(0, 16),
    ];
    final winter = DateTime.utc(2026, 12, 1);

    test('reads one event with folded and escaped text', () {
      final result = readICal(
        _calendar(
          _event(
            'UID:1\nSUMMARY:Lunch\\, with a very long\n  title\n'
            'DESCRIPTION:One\\nTwo\nLOCATION:Caf\\;é\n'
            'DTSTART;TZID=Europe/Amsterdam:20261216T123000\n'
            'DTEND;TZID=Europe/Amsterdam:20261216T133000',
          ),
        ),
        from: winter,
        to: DateTime.utc(2027),
      );
      expect(result.name, 'Ayden');
      final event = result.events.single;
      expect(event.title, 'Lunch, with a very long title');
      expect(event.description, 'One\nTwo');
      expect(event.location, 'Caf;é');
      expect(event.start.toUtc(), DateTime.utc(2026, 12, 16, 11, 30));
      expect(event.duration, const Duration(hours: 1));
    });

    test('keeps the wall clock across summer time', () {
      expect(
        starts(
          _event(
            'UID:1\nDTSTART;TZID=Europe/Amsterdam:20150105T090000\n'
            'DTEND;TZID=Europe/Amsterdam:20150105T100000\n'
            'RRULE:FREQ=WEEKLY;BYDAY=MO',
          ),
          DateTime.utc(2027, 3, 21),
          DateTime.utc(2027, 4, 6),
        ),
        ['2027-03-22T08:00', '2027-03-29T07:00', '2027-04-05T07:00'],
      );
    });

    test('leaves out, moves and cancels single occurrences', () {
      expect(
        starts(
          _event(
                'UID:1\nDTSTART:20261201T100000Z\nDTEND:20261201T110000Z\n'
                'RRULE:FREQ=DAILY;COUNT=5\nEXDATE:20261202T100000Z',
              ) +
              _event(
                'UID:1\nRECURRENCE-ID:20261203T100000Z\n'
                'DTSTART:20261203T150000Z\nDTEND:20261203T160000Z',
              ) +
              _event(
                'UID:1\nRECURRENCE-ID:20261204T100000Z\nSTATUS:CANCELLED\n'
                'DTSTART:20261204T100000Z\nDTEND:20261204T110000Z',
              ),
          winter,
          DateTime.utc(2027),
        ),
        ['2026-12-01T10:00', '2026-12-03T15:00', '2026-12-05T10:00'],
      );
    });

    test('understands the repeats calendars make', () {
      List<String> days(String rule, {String start = '20260115T120000Z'}) => [
        for (final s in starts(
          _event('UID:1\nDTSTART:$start\nDURATION:PT1H\nRRULE:$rule'),
          DateTime.utc(2026),
          DateTime.utc(2026, 7),
        ))
          s.substring(5, 10),
      ];
      expect(days('FREQ=MONTHLY;BYDAY=3TH;COUNT=3'), [
        '01-15',
        '02-19',
        '03-19',
      ]);
      expect(days('FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=3'), [
        '01-30',
        '02-27',
        '03-31',
      ]);
      expect(
        days('FREQ=MONTHLY;UNTIL=20260501T000000Z', start: '20260131T120000Z'),
        ['01-31', '03-31'],
      );
      expect(days('FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;COUNT=4'), [
        '01-15',
        '01-27',
        '01-29',
        '02-10',
      ]);
      expect(days('FREQ=YEARLY;BYMONTH=3;BYMONTHDAY=1'), ['03-01']);
      expect(days('FREQ=SECONDLY'), isEmpty);
    });

    test('an all-day event ends on its last day', () {
      final event = readICal(
        _calendar(
          _event(
            'UID:1\nDTSTART;VALUE=DATE:20261224\nDTEND;VALUE=DATE:20261227',
          ),
        ),
        from: winter,
        to: DateTime.utc(2027),
      ).events.single;
      expect(event.allDay, isTrue);
      expect(event.start, DateTime(2026, 12, 24));
      expect(event.end, DateTime(2026, 12, 26, 23, 59));
    });

    test('skips what it cannot read and refuses what is no calendar', () {
      expect(
        starts(
          _event('UID:1\nDTSTART:soon') +
              _event('UID:2\nDTSTART:20261201T100000Z'),
          DateTime.utc(2026, 11, 30),
          DateTime.utc(2027),
        ),
        hasLength(1),
      );
      expect(
        () => readICal('<html></html>', from: winter, to: winter),
        throwsFormatException,
      );
    });
  });

  group('CalendarConnections', () {
    late _Store store;
    late List<http.Request> requests;
    final now = DateTime(2026, 12, 16, 9);

    CalendarConnections connect(
      Future<http.Response> Function(http.Request) answer,
    ) {
      final client = MockClient((request) {
        requests.add(request);
        return answer(request);
      });
      final created = CalendarConnections(
        store: store,
        client: client,
        clock: () => now,
      );
      addTearDown(created.dispose);
      return created;
    }

    setUp(() {
      store = _Store();
      requests = [];
    });

    http.Response ics() => http.Response(
      _calendar(_event('UID:1\nSUMMARY:Gym\nDTSTART:20261217T170000Z')),
      200,
    );

    test('adds a link, keeps it, and reads it again later', () async {
      final calendars = connect((_) async => ics());
      await calendars.addLink(' webcal://calendar.google.com/x/basic.ics ');
      expect(requests.single.url.scheme, 'https');
      expect(calendars.connections.single.name, 'Ayden');
      expect(calendars.events.single.title, 'Gym');

      final restarted = connect((_) async => ics());
      await restarted.refresh();
      expect(restarted.events.single.title, 'Gym');
      await restarted.refresh();
      expect(requests, hasLength(2), reason: 'still fresh');

      await restarted.remove(restarted.connections.single.id);
      expect(store.value, isNull);
      expect(restarted.events, isEmpty);
    });

    test('refuses other links and pages without saving them', () async {
      final calendars = connect((_) async => http.Response('<html>', 200));
      for (final link in ['http://a.b/c.ics', 'file:///c:/x.ics', 'hello']) {
        await expectLater(
          calendars.addLink(link),
          throwsA(isA<CalendarConnectionException>()),
        );
      }
      expect(requests, isEmpty);
      await expectLater(
        calendars.addLink('https://calendar.google.com/calendar'),
        throwsA(
          isA<CalendarConnectionException>().having(
            (e) => e.message,
            'message',
            currentL.connectCalendarNotCalendar,
          ),
        ),
      );
      expect(store.value, isNull);
    });

    test('keeps the last events when a calendar is unreachable', () async {
      var online = true;
      final calendars = connect(
        (_) async => online ? ics() : throw const SocketException('offline'),
      );
      await calendars.addLink('https://a.b/c.ics');
      online = false;
      await calendars.refresh(force: true);
      expect(calendars.events, hasLength(1));
      expect(
        calendars.errorOf(calendars.connections.single.id),
        currentL.connectCalendarUnreachable,
      );
    });

    test('reads every Outlook calendar, only ever at Microsoft', () async {
      final calendars = connect((request) async {
        expect(request.url.host, 'graph.microsoft.com');
        expect(request.headers['authorization'], 'Bearer access');
        if (request.url.path == '/v1.0/me/calendars') {
          return http.Response(
            jsonEncode({
              'value': [
                {'id': 'AA/b=', 'name': 'Calendar'},
              ],
            }),
            200,
          );
        }
        expect(request.url.pathSegments[3], 'AA/b=');
        return http.Response(
          jsonEncode({
            '@odata.nextLink': 'https://evil.example/next',
            'value': [
              {
                'subject': 'Standup',
                'start': {'dateTime': '2026-12-17T08:00:00.0000000'},
                'end': {'dateTime': '2026-12-17T08:15:00.0000000'},
              },
              {
                'subject': 'Holiday',
                'isAllDay': true,
                'start': {'dateTime': '2026-12-25T00:00:00.0000000'},
                'end': {'dateTime': '2026-12-26T00:00:00.0000000'},
              },
              {
                'subject': 'Off',
                'isCancelled': true,
                'start': {'dateTime': '2026-12-17T08:00:00.0000000'},
                'end': {'dateTime': '2026-12-17T08:15:00.0000000'},
              },
            ],
          }),
          200,
        );
      });
      await calendars.addOutlook(
        MicrosoftMailTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: now.add(const Duration(hours: 1)),
          username: 'a@outlook.com',
        ),
      );
      expect(requests, hasLength(2));
      expect(calendars.connections.single.name, 'a@outlook.com');
      final [standup, holiday] = calendars.events;
      expect(standup.start.toUtc(), DateTime.utc(2026, 12, 17, 8));
      expect(holiday.start, DateTime(2026, 12, 25));
      expect(holiday.end, DateTime(2026, 12, 25, 23, 59));
      expect(store.value, isNot(contains('access')));
    });

    test('asks Microsoft for reading calendars only', () {
      final calendars = connect((_) async => ics());
      expect(
        calendars.microsoft.scopes,
        'https://graph.microsoft.com/Calendars.Read offline_access',
      );
      expect(MicrosoftMailAuth().scopes, MicrosoftMailAuth.mailScopes);
    });
  });

  group('Google Keep', () {
    Map<String, Object?> note(Map<String, Object?> extra) => {
      'title': 'Shopping',
      'createdTimestampUsec': 1700000000000000,
      'userEditedTimestampUsec': 1700000500000000,
      ...extra,
    };

    test('reads notes and lists, and leaves the rest', () {
      final list = keepNoteOf(
        utf8.encode(
          jsonEncode(
            note({
              'listContent': [
                {'text': 'Milk', 'isChecked': true},
                {'text': 'Bread', 'isChecked': false},
              ],
            }),
          ),
        ),
      )!;
      expect(list.id, 'keep-1700000000000000');
      expect(list.content, '☑ Milk\n☐ Bread');
      expect(
        keepNoteOf(
          utf8.encode(
            jsonEncode(note({'textContent': 'x', 'isTrashed': true})),
          ),
        ),
        isNull,
      );
      expect(keepNoteOf(utf8.encode('{"title": "Labels"}')), isNull);
      expect(keepNoteOf(utf8.encode('nope')), isNull);
    });

    test('finds them inside a Takeout zip', () async {
      final directory = await Directory.systemTemp.createTemp('luma_keep_');
      addTearDown(() => directory.delete(recursive: true));
      final bytes = utf8.encode(jsonEncode(note({'textContent': 'Hoi'})));
      final archive = Archive()
        ..addFile(ArchiveFile('Takeout/Notities/a.json', bytes.length, bytes))
        ..addFile(ArchiveFile('Takeout/Notities/a.html', 2, [60, 62]));
      final file = File('${directory.path}/takeout.zip');
      await file.writeAsBytes(ZipEncoder().encode(archive));
      final notes = await readKeepExport([file.path]);
      expect(notes.single.content, 'Hoi');
    });
  });

  group('looking through luma', () {
    late Set<LumaSource> hidden;
    late ConnectedAiTools tools;

    setUp(() {
      hidden = {};
      tools = ConnectedAiTools(
        library: LumaLibrary({
          LumaSource.notes: () async => [
            LumaItem(
              id: '1',
              title: 'Wifi',
              text: 'The router is in the hall.',
              date: DateTime(2026, 12, 1),
            ),
            LumaItem(
              id: '2',
              title: 'Long',
              text: '${'a' * 14999}🌙 router',
              date: DateTime(2026, 12, 2),
            ),
          ],
          LumaSource.mood: () async => [
            const LumaItem(id: '1', title: 'Bad day', text: 'router broke'),
          ],
        }),
        hiddenSources: () => hidden,
      );
    });

    test('searches, lists and reads on in a long item', () async {
      final found = await tools.execute('search_luma', {'query': 'Router!'});
      expect(found['found'], 3);

      final listed = await tools.execute('list_luma', {'source': 'notes'});
      expect((listed['items'] as List).first['id'], 'notes:2');

      var text = '';
      Object? at = 0;
      while (at != null) {
        final part = await tools.execute('read_luma', {
          'id': 'notes:2',
          'offset': at,
        });
        text += part['text'] as String;
        at = part['continue_at'];
      }
      expect(text, endsWith('🌙 router'));
    });

    test('a switched-off source does not exist for the model', () async {
      hidden = {LumaSource.mood};
      expect(
        jsonEncode(tools.schemas.first.parameters),
        isNot(contains('mood')),
      );
      final found = await tools.execute('search_luma', {'query': 'router'});
      expect(found['found'], 2);
      for (final (tool, input) in [
        ('list_luma', {'source': 'mood'}),
        ('read_luma', {'id': 'mood:1'}),
        ('search_mail', <String, dynamic>{}),
        ('read_mail', {'id': 'a|INBOX|1'}),
      ]) {
        expect((await tools.execute(tool, input))['status'], 'unavailable');
      }
    });

    test('offers no mail tools until mail may be read', () {
      expect(
        tools.schemas.map((tool) => tool.name),
        isNot(contains('search_mail')),
      );
    });
  });

  test('turns an HTML mail into plain lines', () {
    expect(
      mailPlainText(
        '<html><head><style>p{}</style></head><body><p>Hi&nbsp;there</p>'
        '<div>Total:<br>€ 12</div><script>x()</script></body></html>',
      ),
      'Hi there\nTotal:\n€ 12',
    );
  });
}

class _Store implements CalendarConnectionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? next) async => value = next;
}
