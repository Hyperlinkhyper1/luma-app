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
  static const _batchSize = 40;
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

  Future<
    ({Map<ParsedBankEntry, StatementPotDecision> decisions, bool complete})
  >
  classify(List<ParsedBankEntry> entries, List<Pot> pots) async {
    final decisions = <ParsedBankEntry, StatementPotDecision>{};
    var complete = true;
    for (var start = 0; start < entries.length; start += _batchSize) {
      final batch = entries.sublist(
        start,
        math.min(start + _batchSize, entries.length),
      );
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
            .timeout(const Duration(seconds: 55));
        if (response.statusCode != 200) {
          complete = false;
          break;
        }
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final rows = data is Map ? data['decisions'] : null;
        if (rows is! List) {
          complete = false;
          break;
        }
        for (final row in rows) {
          if (row is! Map) continue;
          final index = row['row'];
          final pot = row['pot'];
          final confidence = row['confidence'];
          if (index is int &&
              index >= 0 &&
              index < batch.length &&
              pot is int &&
              pot >= 0 &&
              pot < pots.length &&
              confidence is int &&
              confidence >= 75 &&
              confidence <= 100) {
            decisions[batch[index]] = (
              potId: pots[pot].id,
              confidence: confidence / 100,
            );
          }
        }
      } catch (_) {
        complete = false;
        break;
      }
    }
    return (decisions: decisions, complete: complete);
  }

  void close() => _client.close();
}
