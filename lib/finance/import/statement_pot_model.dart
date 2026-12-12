import '../data/database.dart';
import 'import_models.dart';

/// A local classifier. Scores express how specific and consistent the
/// evidence is, rather than a probability estimated from training data.
class StatementPotModel {
  StatementPotModel(List<Pot> pots, Iterable<FinanceTransaction> history)
    : _potNames = {for (final pot in pots) pot.id: _normalize(pot.name)} {
    for (final transaction in history) {
      if (transaction.kind == TxnKind.allocation) continue;
      final potId = transaction.potId;
      if (potId != null && !_potNames.containsKey(potId)) continue;
      final note = _noteKey(transaction.note ?? '');
      if (note.isNotEmpty) {
        (_byNote[(transaction.kind, note)] ??= {}).add(potId);
      }
      final merchant = transaction.merchantId;
      if (merchant != null) {
        final counts = _byMerchant[(transaction.kind, merchant)] ??= {};
        counts.update(potId, (count) => count + 1, ifAbsent: () => 1);
      }
    }
  }

  static const automaticThreshold = 0.75;
  static final _wordBoundary = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static const _genericNotes = {
    'bank transaction',
    'ing transaction',
    'transfer',
    'overschrijving',
    'payment',
    'betaling',
    'card payment',
    'betaalautomaat',
    'incasso',
    'sepa incasso',
  };

  final Map<int, String> _potNames;
  final _byNote = <(TxnKind, String), Set<int?>>{};
  final _byMerchant = <(TxnKind, int), Map<int?, int>>{};

  StatementPotDecision decide(
    ParsedBankEntry entry, {
    int? merchantId,
    String? categoryName,
  }) {
    final note = _noteKey(entry.description);
    if (note.isEmpty) return (potId: null, confidence: 0);

    final scores = <int?, double>{};
    void addEvidence(int? potId, double score) {
      if (score > (scores[potId] ?? 0)) scores[potId] = score;
    }

    final previous = _byNote[(entry.kind, note)] ?? const <int?>{};
    for (final potId in previous) {
      addEvidence(potId, 0.95);
    }
    final merchantHistory = _byMerchant[(entry.kind, merchantId)];
    if (merchantHistory != null && merchantHistory.length == 1) {
      final match = merchantHistory.entries.single;
      if (match.value >= 2) addEvidence(match.key, 0.80);
    }

    final category = _normalize(categoryName ?? '');
    final paddedNote = ' $note ';
    for (final MapEntry(key: id, value: name) in _potNames.entries) {
      // A one-letter pot name would match every initial ("J de Vries").
      if (name.length < 2 || !_letter.hasMatch(name)) continue;
      if (paddedNote.contains(' $name ')) addEvidence(id, 0.90);
      if (!entry.isIncome && name == category) addEvidence(id, 0.75);
    }

    if (scores.length == 1) {
      final match = scores.entries.single;
      return (potId: match.key, confidence: match.value);
    }
    // Conflicting signals need a decision even if each was strong on its own.
    return (potId: null, confidence: scores.isEmpty ? 0 : 0.5);
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(_wordBoundary, ' ').trim();

  static String _noteKey(String value) {
    final normalized = _normalize(value);
    return !_letter.hasMatch(normalized) || _genericNotes.contains(normalized)
        ? ''
        : normalized;
  }
}
