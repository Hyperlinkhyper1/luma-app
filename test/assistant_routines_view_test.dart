import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/routines/assistant_routines_api.dart';
import 'package:luma/features/chat/routines/assistant_routines_view.dart';
import 'package:luma/features/chat/widgets/chat_markdown.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _Sync extends Fake implements SyncService {
  @override
  bool get serverReady => true;

  @override
  String get authToken => 'test-token';

  @override
  String get serverUrl => 'https://sync.example.test';
}

void main() {
  testWidgets('schedules the morning local news starter and opens its result', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ServerAccessGate.instance.setApproved(true);
    addTearDown(() => ServerAccessGate.instance.setApproved(false));

    const zone = 'Europe/Amsterdam';
    const result = 'The Delft library opened its new reading room.';
    Map<String, dynamic>? routine;
    final api = AssistantRoutinesApi(
      syncService: _Sync(),
      createClient: () => MockClient((request) async {
        if (request.method == 'POST') {
          final draft = jsonDecode(request.body) as Map<String, dynamic>;
          routine = {...draft, 'id': 'local-news', 'runs': []};
          return http.Response(jsonEncode(routine), 201);
        }
        expect(request.method, 'GET');
        return http.Response(
          jsonEncode({
            'routines': [?routine],
            'timeZones': [zone, 'UTC'],
            'webSearchAvailable': true,
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: AssistantRoutinesView(api: api, serverReady: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Delft');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();

    final timeZone = find.ancestor(
      of: find.text('Time zone'),
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(timeZone);
    await tester.pumpAndSettle();
    await tester.tap(timeZone);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Amsterdam');
    await tester.pumpAndSettle();
    await tester.tap(find.text(zone));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('This routine hasn’t run yet.'), findsOneWidget);
    expect(routine, containsPair('title', 'Morning local news'));
    expect(
      routine,
      containsPair('prompt', contains('Delft in the past 24 hours')),
    );
    expect(routine, containsPair('hour', 8));
    expect(routine, containsPair('minute', 0));
    expect(routine, containsPair('weekday', null));
    expect(routine, containsPair('timeZone', zone));
    expect(routine, containsPair('enabled', true));
    expect(
      routine,
      containsPair('searchQuery', 'Delft local news past 24 hours'),
    );
    expect(routine, containsPair('searchPastDay', true));

    final scheduledAt = DateTime.utc(2026, 12, 6, 7);
    routine!['runs'] = [
      {
        'scheduledAtMs': scheduledAt.millisecondsSinceEpoch,
        'completedAtMs': scheduledAt.millisecondsSinceEpoch + 1000,
        'text': result,
      },
    ];
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    final history = find.text('Run history');
    await tester.ensureVisible(history);
    await tester.pumpAndSettle();
    await tester.tap(history);
    await tester.pumpAndSettle();

    expect(find.text('Latest result'), findsOneWidget);
    expect(
      tester.widget<ChatMarkdown>(find.byType(ChatMarkdown)).source,
      result,
    );
  });
}
