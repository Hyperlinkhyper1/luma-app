import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/import/import_models.dart';
import 'package:luma/finance/import/statement_model_api.dart';
import 'package:luma/sync/server_access.dart';

void main() {
  setUp(() => ServerAccessGate.instance.setApproved(true));
  tearDown(() => ServerAccessGate.instance.setApproved(false));

  const pots = [
    Pot(
      id: 7,
      name: 'Groceries',
      colorValue: 0,
      iconCodepoint: 0,
      sortOrder: 0,
    ),
  ];

  ParsedBankEntry entry(String note, {bool income = false}) => ParsedBankEntry(
    date: DateTime(2026, 12, 4),
    description: note,
    isIncome: income,
    amountCents: 508,
  );

  test('a statement goes up as parallel batches, not one after another', () async {
    var inFlight = 0;
    var peak = 0;
    var posts = 0;
    final api = StatementModelApi(
      'https://luma.test',
      'token',
      client: MockClient((request) async {
        posts++;
        inFlight++;
        peak = inFlight > peak ? inFlight : peak;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        inFlight--;
        final rows = jsonDecode(request.body)['rows'] as List;
        return http.Response(
          jsonEncode({
            'decisions': [
              for (var i = 0; i < rows.length; i++)
                {'row': i, 'pot': 0, 'confidence': 90},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    final entries = [for (var i = 0; i < 100; i++) entry('Shop number $i')];
    final progress = <int>[];

    final result = await api.classify(
      entries,
      pots,
      onProgress: (done, total) {
        expect(total, 100);
        progress.add(done);
      },
    );

    expect(result.complete, isTrue);
    expect(result.decisions, hasLength(100));
    expect(result.decisions.values.every((d) => d.potId == 7), isTrue);
    expect(posts, StatementModelApi.maxConcurrent);
    expect(peak, StatementModelApi.maxConcurrent);
    expect(progress.first, 0);
    expect(progress.last, 100);
    expect(progress, orderedEquals([...progress]..sort()));
  });

  test('card payments at one shop are asked once', () async {
    final sent = <Map>[];
    final api = StatementModelApi(
      'https://luma.test',
      'token',
      client: MockClient((request) async {
        final rows = (jsonDecode(request.body)['rows'] as List).cast<Map>();
        sent.addAll(rows);
        return http.Response(
          jsonEncode({
            'decisions': [
              for (var i = 0; i < rows.length; i++)
                {'row': i, 'pot': 0, 'confidence': 80},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    final entries = [
      entry(
        'Card Purchase - HEMA EV0061 Gouda 3699150701 NLTransaction: '
        '04-12-2026 16:05',
      ),
      entry(
        'Card Purchase - HEMA EV0061 Gouda 3699150844 NLTransaction: '
        '05-12-2026 09:41',
      ),
      entry('Card Purchase - HEMA EV0061 Gouda', income: true),
      entry('Naar Vakantie 2026'),
      entry('Naar Vakantie 2027'),
    ];

    final result = await api.classify(entries, pots);

    expect(sent, hasLength(4));
    expect(result.decisions.keys, unorderedEquals(entries));
  });

  test('a failed batch keeps the answers of the others', () async {
    var posts = 0;
    final api = StatementModelApi(
      'https://luma.test',
      'token',
      client: MockClient((request) async {
        if (posts++ == 0) return http.Response('{}', 503);
        final rows = jsonDecode(request.body)['rows'] as List;
        return http.Response(
          jsonEncode({
            'decisions': [
              for (var i = 0; i < rows.length; i++)
                {'row': i, 'pot': 0, 'confidence': 95},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    final entries = [for (var i = 0; i < 48; i++) entry('Payee $i')];

    final result = await api.classify(entries, pots);

    expect(result.complete, isFalse);
    expect(result.decisions, hasLength(40));
  });

  test('main balance is an answer and missing rows are reported', () async {
    final api = StatementModelApi(
      'https://luma.test',
      'token',
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'decisions': [
              {'row': 0, 'pot': null, 'confidence': 90},
              {'row': 1, 'confidence': 90},
              {'row': 2, 'pot': 4, 'confidence': 90},
            ],
            'complete': false,
          }),
          200,
        ),
      ),
    );
    addTearDown(api.close);
    final entries = [entry('Salary'), entry('Shop'), entry('Cinema')];

    final result = await api.classify(entries, pots);

    expect(result.decisions, {entries[0]: (potId: null, confidence: 0.9)});
    expect(result.complete, isFalse);
  });
}
