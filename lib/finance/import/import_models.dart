import '../../l10n/current_l.dart';
import '../data/database.dart';
import '../data/seed_data.dart';

typedef StatementPotDecision = ({int? potId, double confidence});

/// A parsed transaction entry from a bank statement, before it is mapped to
/// the app's [FinanceTransaction] schema.
class ParsedBankEntry {
  ParsedBankEntry({
    required this.date,
    required this.description,
    this.iban,
    this.bic,
    this.merchantName,
    required this.isIncome,
    required this.amountCents,
    this.categorySuggestion,
  });

  final DateTime date;
  final String description;
  final String? iban;
  final String? bic;
  final String? merchantName;
  final bool isIncome;
  final int amountCents;
  final String? categorySuggestion;

  TxnKind get kind => isIncome ? TxnKind.income : TxnKind.expense;

  /// Human-readable summary of the transaction type.
  String get typeLabel =>
      isIncome ? currentL.financeTypeIncome : currentL.financeTypeExpense;

  ParsedBankEntry copyWith({
    DateTime? date,
    String? description,
    String? iban,
    String? bic,
    String? merchantName,
    bool? isIncome,
    int? amountCents,
    String? categorySuggestion,
  }) {
    return ParsedBankEntry(
      date: date ?? this.date,
      description: description ?? this.description,
      iban: iban ?? this.iban,
      bic: bic ?? this.bic,
      merchantName: merchantName ?? this.merchantName,
      isIncome: isIncome ?? this.isIncome,
      amountCents: amountCents ?? this.amountCents,
      categorySuggestion: categorySuggestion ?? this.categorySuggestion,
    );
  }
}

({Merchant? merchant, Category? category}) statementImportFields(
  ParsedBankEntry entry,
  Iterable<Merchant> merchants,
  Iterable<Category> categories,
) {
  final merchantName = entry.merchantName?.toLowerCase();
  final merchant = merchants
      .where((m) => m.name.toLowerCase() == merchantName)
      .firstOrNull;
  final defaultCategory = merchant?.defaultCategoryId;
  if (defaultCategory != null) {
    return (
      merchant: merchant,
      category: categories.where((c) => c.id == defaultCategory).firstOrNull,
    );
  }
  final suggestion = entry.categorySuggestion;
  if (suggestion == null) return (merchant: merchant, category: null);
  final names = {
    suggestion.toLowerCase(),
    seedCategoryName(suggestion).toLowerCase(),
  };
  return (
    merchant: merchant,
    category: categories
        .where((c) => names.contains(c.name.toLowerCase()))
        .firstOrNull,
  );
}

/// Describes a supported bank and the file type it expects.
class SupportedBank {
  const SupportedBank({
    required this.id,
    required this.name,
    required this.allowedExtensions,
    required this.icon,
  });

  final String id;
  final String name;

  /// File extensions (without the leading dot) this bank's export can use.
  /// The first entry is treated as the primary one for display.
  final List<String> allowedExtensions;
  final String icon; // emoji or simple identifier

  /// Human-readable description of the accepted file types, e.g. ".xlsx or .csv".
  String get fileTypeLabel =>
      allowedExtensions.map((e) => '.$e').join(' ${currentL.financeImportOr} ');

  /// How to get the export from the bank, shown under the bank's name.
  String? get exportHint => switch (id) {
    'abn_amro' => currentL.financeImportHintAbnAmro,
    'rabobank' => currentL.financeImportHintRabobank,
    'bunq' => currentL.financeImportHintBunq,
    'sns' => currentL.financeImportHintSns,
    'knab' => currentL.financeImportHintKnab,
    _ => null,
  };
}

const supportedBanks = [
  SupportedBank(
    id: 'buut',
    name: 'BUUT',
    allowedExtensions: ['pdf'],
    icon: '🏦',
  ),
  SupportedBank(
    id: 'ing',
    name: 'ING',
    allowedExtensions: ['xlsx', 'csv'],
    icon: '🦁',
  ),
  SupportedBank(
    id: 'abn_amro',
    name: 'ABN AMRO',
    allowedExtensions: ['tab', 'txt'],
    icon: '🏦',
  ),
  SupportedBank(
    id: 'rabobank',
    name: 'Rabobank',
    allowedExtensions: ['csv'],
    icon: '🏦',
  ),
  SupportedBank(
    id: 'bunq',
    name: 'bunq',
    allowedExtensions: ['csv'],
    icon: '🌈',
  ),
  SupportedBank(id: 'sns', name: 'SNS', allowedExtensions: ['csv'], icon: '🏦'),
  SupportedBank(
    id: 'knab',
    name: 'Knab',
    allowedExtensions: ['csv'],
    icon: '🏦',
  ),
];
