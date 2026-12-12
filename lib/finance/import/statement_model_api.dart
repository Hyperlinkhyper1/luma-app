import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../sync/server_access.dart';
import '../data/database.dart';
import 'import_models.dart';

class StatementModelApi {
  StatementModelApi(String url, String token, {http.Client? client})
    : _uri = Uri.parse(
        '${url.replaceAll(RegExp(r'/+$'), '')}/api/v1/finance/import-model',
      ),
      _headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      _client = GatedServerClient(inner: client);

  static const maxPots = 100;

  /// Batches in flight at once. The server allows a few more
  /// (`financeImportMaxInFlight`), so a second import elsewhere still fits.
  static const maxConcurrent = 6;

  /// The server asks a second time about rows the model left out, each call
  /// taking up to twenty seconds.
  static const _batchTimeout = Duration(seconds: 50);
  static const _minBatch = 8;
  static const _maxBatch = 40;
  static final _date = RegExp(
    r'\b(?:\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}|\d{4}[-/.]\d{1,2}[-/.]\d{1,2})\b',
  );
  static final _time = RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b');
  static final _reference = RegExp(r'\d{6,}');
  static final _space = RegExp(r'\s+');
  final Uri _uri;
  final Map<String, String> _headers;
  final http.Client _client;

  Future<bool> available() async {
    try {
      final response = await _client
          .get(_uri, headers: _headers)
          .timeout(const Duration(seconds: 5));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return response.statusCode == 200 &&
          data is Map &&
          data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Asks the model about [entries] in small batches sent together, so a
  /// statement takes about as long as its slowest batch. Card payments at the
  /// same shop differ only in date, time and reference, so those are asked
  /// once. [onProgress] counts entries whose batch has answered.
  Future<
    ({Map<ParsedBankEntry, StatementPotDecision> decisions, bool complete})
  >
  classify(
    List<ParsedBankEntry> entries,
    List<Pot> pots, {
    void Function(int done, int total)? onProgress,
  }) async {
    final decisions = <ParsedBankEntry, StatementPotDecision>{};
    if (entries.isEmpty) return (decisions: decisions, complete: true);
    if (pots.isEmpty) return (decisions: decisions, complete: false);

    final groups = <(String, bool), List<ParsedBankEntry>>{};
    for (final entry in entries) {
      (groups[(_sameNoteKey(entry.description), entry.isIncome)] ??= []).add(
        entry,
      );
    }
    final keys = groups.keys.toList();
    final size = (keys.length / maxConcurrent).ceil().clamp(
      _minBatch,
      _maxBatch,
    );
    final batches = [
      for (var start = 0; start < keys.length; start += size)
        [
          for (final key in keys.sublist(
            start,
            math.min(start + size, keys.length),
          ))
            groups[key]!,
        ],
    ];

    var done = 0;
    var complete = true;
    var next = 0;
    onProgress?.call(0, entries.length);
    Future<void> worker() async {
      while (next < batches.length) {
        final batch = batches[next++];
        final answers = await _classifyBatch(
          [for (final group in batch) group.first],
          pots,
        );
        if (answers == null || !answers.complete) complete = false;
        answers?.decisions.forEach((row, decision) {
          for (final entry in batch[row]) {
            decisions[entry] = decision;
          }
        });
        done += batch.fold(0, (sum, group) => sum + group.length);
        onProgress?.call(done, entries.length);
      }
    }

    await Future.wait([
      for (var i = 0; i < math.min(maxConcurrent, batches.length); i++)
        worker(),
    ]);
    return (decisions: decisions, complete: complete);
  }

  /// Null when the batch got no usable answer. A decision without a pot is the
  /// main balance; a row the model was unsure about has no decision at all.
  Future<({Map<int, StatementPotDecision> decisions, bool complete})?>
  _classifyBatch(
    List<ParsedBankEntry> batch,
    List<Pot> pots,
  ) async {
    try {
      final response = await _client
          .post(
            _uri,
            headers: _headers,
            body: jsonEncode({
              'pots': [for (final pot in pots) pot.name],
              'rows': [
                for (final entry in batch)
                  {
                    'note': entry.description.length <= 240
                        ? entry.description
                        : String.fromCharCodes(
                            entry.description.runes.take(120),
                          ),
                    'income': entry.isIncome,
                  },
              ],
            }),
          )
          .timeout(_batchTimeout);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final rows = data is Map ? data['decisions'] : null;
      if (rows is! List) return null;
      final answers = <int, StatementPotDecision>{};
      for (final row in rows) {
        if (row is! Map) continue;
        final index = row['row'];
        final pot = row['pot'];
        final confidence = row['confidence'];
        if (index is int &&
            index >= 0 &&
            index < batch.length &&
            row.containsKey('pot') &&
            (pot == null || (pot is int && pot >= 0 && pot < pots.length)) &&
            confidence is int &&
            confidence >= 75 &&
            confidence <= 100) {
          answers[index] = (
            potId: pot is int ? pots[pot].id : null,
            confidence: confidence / 100,
          );
        }
      }
      return (decisions: answers, complete: data['complete'] != false);
    } catch (_) {
      return null;
    }
  }

  static String _sameNoteKey(String note) => note
      .toLowerCase()
      .replaceAll(_date, '#')
      .replaceAll(_time, '#')
      .replaceAll(_reference, '#')
      .replaceAll(_space, ' ')
      .trim();

  void close() => _client.close();
}
