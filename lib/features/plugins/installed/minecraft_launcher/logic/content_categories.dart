import '../data/minecraft_launcher_database.dart';

/// What the list calls an item: the project's name, or its file name.
String contentTitle(McInstalledMod item) => item.projectName ?? item.fileName;

/// The categories in use among [items], by name.
List<String> contentCategories(Iterable<McInstalledMod> items) =>
    {for (final item in items) ?item.category}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

/// The name to store for what the user typed, null when it is blank. A
/// category that is already there keeps its own capitals, so "performance"
/// doesn't end up next to "Performance".
String? categoryNameFor(String typed, Iterable<String> existing) {
  final name = typed.trim();
  if (name.isEmpty) return null;
  return existing
          .where((c) => c.toLowerCase() == name.toLowerCase())
          .firstOrNull ??
      name;
}

/// Splits an already sorted list by category and keeps that order inside each
/// one. What has no category comes last, under null.
List<({String? category, List<McInstalledMod> items})> groupByCategory(
  List<McInstalledMod> sorted,
) => [
  for (final category in [...contentCategories(sorted), null])
    if ([
          for (final item in sorted)
            if (item.category == category) item,
        ]
        case final items when items.isNotEmpty)
      (category: category, items: items),
];
