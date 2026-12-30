import 'dart:convert';

import 'package:flutter/material.dart';

/// Font preset for writing, reading and compiling a book.
enum BookFont {
  serif('Georgia', ['Palatino Linotype', 'Times New Roman', 'serif']),
  sans('Roboto', ['Segoe UI', 'Helvetica', 'sans-serif']),
  mono('Courier New', ['Consolas', 'monospace']);

  const BookFont(this.docxName, this.fallbacks);

  final String docxName;
  final List<String> fallbacks;

  String get fontFamily => docxName;

  static BookFont parse(String name) =>
      values.asNameMap()[name] ?? BookFont.serif;
}

/// How far along a chapter is.
enum ChapterStatus {
  outline(Color(0xFF8A8799)),
  draft(Color(0xFFD98E4A)),
  revised(Color(0xFF4C93D9)),
  done(Color(0xFF5D9E6B));

  const ChapterStatus(this.color);

  final Color color;

  static ChapterStatus parse(String name) =>
      values.asNameMap()[name] ?? ChapterStatus.draft;
}

/// Output format when compiling a book.
enum BookExportFormat {
  docx('docx'),
  pdf('pdf'),
  markdown('md'),
  txt('txt');

  const BookExportFormat(this.extension);

  final String extension;
}

/// Parses and updates a book's `dailyWords` JSON (`{"YYYY-MM-DD": 123}`).
abstract final class BookDailyWords {
  static String dayKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Map<String, int> decode(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is num)
            entry.key as String: (entry.value as num).round(),
      };
    } on FormatException {
      return const {};
    }
  }

  static int forDay(String json, DateTime date) =>
      decode(json)[dayKey(date)] ?? 0;

  static String add(String json, DateTime date, int delta) {
    if (delta == 0) return json;
    final map = Map<String, int>.of(decode(json));
    final key = dayKey(date);
    final next = (map[key] ?? 0) + delta;
    if (next <= 0) {
      map.remove(key);
    } else {
      map[key] = next;
    }
    return jsonEncode(map);
  }
}
