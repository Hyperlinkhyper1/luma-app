part of 'api.dart';

extension FinanceImportApi on Api {
  String? get _financeImportKey {
    final key = config.aiUpstreamKey(AiUpstream.openrouter)?.trim();
    return key == null || key.isEmpty ? null : key;
  }

  Response _financeImportStatus(Request request, StoredUser user) {
    final key = _financeImportKey;
    final enabled = financeImport.configuredModel != null && key != null;
    if (enabled) financeImport.warm(key);
    return jsonResponse(200, {'enabled': enabled});
  }

  Future<Response> _adminFinanceImportModels(Request request) async {
    final key = _financeImportKey;
    try {
      final models = key == null
          ? <String, FinanceImportModel>{}
          : await financeImport.models(key);
      return jsonResponse(200, {
        'model': financeImport.configuredModel,
        'models': [
          for (final entry in models.entries)
            {'id': entry.key, 'name': entry.value.name},
        ],
      });
    } catch (_) {
      return errorResponse(503, 'catalog_unavailable',
          'The Zero Data Retention catalog is unavailable. Try again.');
    }
  }

  Future<Response> _adminFinanceImportSave(Request request) async {
    final body = await Api._readJson(request, maxBytes: 1024);
    final model = body['model'];
    if (!body.containsKey('model') ||
        (model != null && (model is! String || model.length > 200))) {
      return errorResponse(400, 'bad_request', 'Choose an available model.');
    }
    if (model is String) {
      final key = _financeImportKey;
      if (key == null) {
        return errorResponse(
            503, 'not_configured', 'Set an OpenRouter key on the server.');
      }
      final Map<String, FinanceImportModel> models;
      try {
        models = await financeImport.models(key, refresh: true);
      } catch (_) {
        return errorResponse(503, 'catalog_unavailable',
            'The Zero Data Retention catalog is unavailable. Try again.');
      }
      if (!models.containsKey(model)) {
        return errorResponse(400, 'model_not_eligible',
            'This model has no eligible Zero Data Retention endpoint.');
      }
    }
    await financeImport.select(model as String?);
    return jsonResponse(200, {'model': financeImport.configuredModel});
  }

  Future<Response> _financeImportClassify(
      Request request, StoredUser user) async {
    final model = financeImport.configuredModel;
    final key = _financeImportKey;
    if (model == null || key == null) {
      return errorResponse(
          503, 'not_configured', 'The bank import model is unavailable.');
    }
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request, maxBytes: 64 * 1024);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Invalid bank import batch.');
    }
    final potValues = body['pots'];
    final rowValues = body['rows'];
    if (potValues is! List ||
        potValues.isEmpty ||
        potValues.length > financeImportMaxPots ||
        rowValues is! List ||
        rowValues.isEmpty ||
        rowValues.length > financeImportBatchSize) {
      return errorResponse(400, 'bad_request', 'Invalid bank import batch.');
    }
    final pots = <String>[];
    for (final name in potValues) {
      if (name is! String || name.trim().isEmpty || name.length > 60) {
        return errorResponse(400, 'bad_request', 'Invalid pot name.');
      }
      pots.add(_redactFinanceNote(name));
    }
    final rows = <Map<String, Object>>[];
    for (final row in rowValues) {
      if (row is! Map ||
          row['note'] is! String ||
          (row['note'] as String).length > financeImportNoteLimit ||
          row['income'] is! bool) {
        return errorResponse(400, 'bad_request', 'Invalid transaction note.');
      }
      rows.add({
        'note': _redactFinanceNote(row['note'] as String),
        'direction': row['income'] == true ? 'income' : 'expense',
      });
    }

    final budget = aiTokenBudget(user.planId);
    if ((_financeImportInFlight[user.id] ?? 0) >= financeImportMaxInFlight ||
        !aiUsage.canSpend(user.id, budget) ||
        !_financeImportLimiter.allow(user.id)) {
      return errorResponse(
          429, 'usage_limit', 'The bank import model is busy or over budget.');
    }
    _financeImportInFlight.update(user.id, (n) => n + 1, ifAbsent: () => 1);
    try {
      final answers = <int, ({int? pot, int confidence})>{};
      // Models skip rows and routes get throttled, so whatever has no answer
      // after the first call is asked once more.
      for (var attempt = 0; attempt < 2; attempt++) {
        final open = [
          for (var i = 0; i < rows.length; i++)
            if (!answers.containsKey(i)) i,
        ];
        if (open.isEmpty) break;
        if (attempt > 0 && !aiUsage.canSpend(user.id, budget)) break;
        final asked = [
          for (final (index, row) in open.indexed) {'row': index, ...rows[row]},
        ];
        final Map<String, dynamic> response;
        try {
          response = await financeImport.classify(
              key: key, model: model, pots: pots, rows: asked);
        } catch (error) {
          // Keep what the first call answered.
          if (attempt > 0 ||
              error is StateError ||
              (error is FinanceImportUpstreamError && !error.transient)) {
            break;
          }
          await Future<void>.delayed(financeImportRetryDelay);
          continue;
        }
        final responseBody = jsonEncode(response);
        final usage = AiCallUsage.parse(responseBody);
        await _logAiCall(user, 'Bank import',
            AiModeRoute(AiUpstream.openrouter, model), responseBody);
        final tokens = usage.totalTokens > 0
            ? usage.totalTokens
            : (jsonEncode(asked).length + jsonEncode(pots).length) ~/ 4 + 500;
        await aiUsage.charge(user.id, tokens, 'normal', budget);
        financeImportAnswers(response, asked.length, pots.length)
            .forEach((row, answer) => answers[open[row]] = answer);
      }
      if (answers.isEmpty) {
        return errorResponse(
            503, 'model_unavailable', 'The bank import model is unavailable.');
      }
      return jsonResponse(200, {
        'decisions': [
          for (final MapEntry(key: row, value: answer) in answers.entries)
            if (answer.confidence >= financeImportMinConfidence)
              {
                'row': row,
                'pot': answer.pot,
                'confidence': answer.confidence,
              },
        ],
        'complete': answers.length == rows.length,
      });
    } catch (_) {
      // Neither provider failures nor model replies should log customer notes.
      return errorResponse(
          503, 'model_unavailable', 'The bank import model is unavailable.');
    } finally {
      final left = (_financeImportInFlight[user.id] ?? 1) - 1;
      if (left > 0) {
        _financeImportInFlight[user.id] = left;
      } else {
        _financeImportInFlight.remove(user.id);
      }
    }
  }

  static final _iban = RegExp(r'\b[A-Z]{2}\s*\d{2}(?:[ -]*[A-Z0-9]){11,30}\b',
      caseSensitive: false);
  static final _longNumber = RegExp(r'\b\d(?:[ -]?\d){8,}\b');

  static String _redactFinanceNote(String note) => note
      .replaceAll(_iban, '[account number]')
      .replaceAll(_longNumber, '[number]');
}
