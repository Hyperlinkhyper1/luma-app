import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'meal_chef_models.dart';

/// A recipe a supermarket published on its own website.
class StoreRecipe {
  const StoreRecipe({
    required this.id,
    required this.store,
    required this.url,
    required this.title,
    this.imageUrl,
    this.minutes = 0,
    this.servings = '',
    this.category = '',
    this.ingredients = const [],
    this.steps = const [],
  });

  final String id;

  /// A key of [kMealChefStores].
  final String store;
  final String url;
  final String title;
  final String? imageUrl;
  final int minutes;
  final String servings;
  final String category;
  final List<String> ingredients;
  final List<String> steps;

  /// Whether luma could read the recipe itself. When not, only its name is
  /// known and the chef writes the whole recipe, so there is no page to send
  /// anyone to for the rest.
  bool get isComplete => ingredients.isNotEmpty;

  /// The JSON the chef reads. The steps only travel with the one recipe that
  /// is about to be cooked.
  Map<String, Object> toRequest({bool withSteps = false}) => {
        'id': id,
        'store': store,
        'title': title,
        if (minutes > 0) 'minutes': minutes,
        if (servings.isNotEmpty) 'servings': servings,
        if (ingredients.isNotEmpty) 'ingredients': ingredients,
        if (withSteps && steps.isNotEmpty) 'steps': steps,
      };

  Map<String, Object?> toJson() => {
        'id': id,
        'store': store,
        'url': url,
        'title': title,
        'imageUrl': imageUrl,
        'minutes': minutes,
        'servings': servings,
        'category': category,
        'ingredients': ingredients,
        'steps': steps,
      };

  factory StoreRecipe.fromJson(Map<String, dynamic> j) => StoreRecipe(
        id: j['id'] as String,
        store: j['store'] as String,
        url: j['url'] as String,
        title: j['title'] as String,
        imageUrl: j['imageUrl'] as String?,
        minutes: j['minutes'] as int? ?? 0,
        servings: j['servings'] as String? ?? '',
        category: j['category'] as String? ?? '',
        ingredients: (j['ingredients'] as List? ?? const []).cast<String>(),
        steps: (j['steps'] as List? ?? const []).cast<String>(),
      );
}

/// Where one store lists its recipes.
class _Shelf {
  const _Shelf(this.host, this.lists, this.link, {this.readable = true});

  final String host;
  final List<String> lists;

  /// Finds recipe addresses in a list; group 1 is the path.
  final String link;

  /// Albert Heijn turns programs away from its recipe pages, so luma leaves
  /// those alone. Its public sitemap still names every recipe, which is
  /// enough for the chef to be inspired by one and link to it.
  final bool readable;
}

const _shelves = <String, _Shelf>{
  'jumbo': _Shelf(
    'www.jumbo.com',
    [
      'https://www.jumbo.com/recepten/hoofdgerecht',
      'https://www.jumbo.com/recepten/pasta',
      'https://www.jumbo.com/recepten/makkelijk',
      'https://www.jumbo.com/recepten/budget',
      'https://www.jumbo.com/recepten/gezond',
      'https://www.jumbo.com/recepten/vegetarisch',
    ],
    r'(/recepten/[a-z0-9-]+-\d{5,})(?![\w-])',
  ),
  'ah': _Shelf(
    'www.ah.nl',
    ['https://www.ah.nl/sitemaps/entities/allerhande/recipes.xml'],
    r'<loc>https://www\.ah\.nl(/allerhande/recept/R-R\d+/[a-z0-9-]+)</loc>',
    readable: false,
  ),
  'lidl': _Shelf(
    'recepten.lidl.nl',
    ['https://recepten.lidl.nl/sitemap.xml'],
    r'<loc>https://recepten\.lidl\.nl(/recept/[a-z0-9-]+)</loc>',
  ),
  'hoogvliet': _Shelf(
    'hoogvliet.nl',
    ['https://hoogvliet.nl/sitemap-recepten.xml'],
    r'<loc>https://hoogvliet\.nl(/recepten/[a-z0-9-]+)</loc>',
  ),
};

/// Hosts a recipe photo may come from, so a page can't point luma elsewhere.
const _photoHosts = [
  'jumbo.com',
  'lidl.nl',
  'recipes.lidl',
  'hoogvliet.nl',
  'hoogvliet.com',
  'prepr.io',
];

final _notAMeal = RegExp(
    r'taart|cake|koek|smoothie|cocktail|mocktail|\bijs(je|jes|taart)?\b|muffin|'
    r'dessert|toetje|mousse|pudding|chocola|limonade|\bjam\b|brownie|cotta|'
    r'sorbet|\bthee\b|koffie|\blatte|punch|tiramisu|trifle|parfait|bonbon|truffel'
    r's\b|donut|cheesecake|bavarois|gebak|scones|granola|havermout|overnight|'
    r'pannenkoek|wafels?\b|oliebol|appelflap|hapjes?\b|borrel|dip\b|crostini|'
    r'toastjes|cracker|dressing|siroop|likeur|lolly|snoep|kruidnoot|speculaas|'
    r'churros|milkshake|drankje|shotje|bijgerecht|kaasplank|'
    r'amuse|ontbijt|belegde bro');

/// Finds recipes with a photo on the supermarkets' own websites, straight from
/// this device: they pass no luma server and are not collected anywhere.
/// Nothing here throws; a store that can't be read simply adds nothing.
class ChefRecipeSource {
  ChefRecipeSource({http.Client? client, this.folder, math.Random? random})
      : _client = client ?? http.Client(),
        _random = random ?? math.Random();

  final http.Client _client;
  final math.Random _random;

  /// Where the lists and the recipes read before are kept; the app's own
  /// support folder when null.
  final Directory? folder;

  static const _timeout = Duration(seconds: 15);
  static const _listAge = Duration(days: 7);
  static const _maxPageBytes = 6 * 1024 * 1024;
  static const _keptRecipes = 400;
  static const _headers = {'User-Agent': 'luma'};

  Map<String, StoreRecipe>? _read;

  /// Recipes to choose [days] dinners from, taken evenly from [stores].
  /// [wishes] are words from the user's notes; recipes that name one come
  /// first. [avoid] holds the ids of recipes the user has already seen.
  Future<List<StoreRecipe>> find({
    required List<String> stores,
    required int days,
    String wishes = '',
    Set<String> avoid = const {},
  }) async {
    final known = [
      for (final s in stores)
        if (_shelves.containsKey(s)) s,
    ];
    if (known.isEmpty) return const [];
    final total = (days * 3 + 5).clamp(8, 26);
    final each = (total / known.length).ceil();
    final words = _wishWords(wishes);
    final perStore = await Future.wait([
      for (final store in known) _fromStore(store, each, words, avoid),
    ]);
    await _saveRead();
    return [for (final recipes in perStore) ...recipes];
  }

  /// The photo's bytes, for a recipe that is being saved.
  Future<List<int>?> photo(String url) async {
    try {
      final response =
          await _client.get(Uri.parse(url), headers: _headers).timeout(_timeout);
      return response.statusCode == 200 &&
              response.bodyBytes.length <= _maxPageBytes
          ? response.bodyBytes
          : null;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close();

  Future<List<StoreRecipe>> _fromStore(
      String store, int count, List<String> words, Set<String> avoid) async {
    final shelf = _shelves[store]!;
    final paths = (await _paths(store, shelf))
        .where((p) => !avoid.contains(_id(store, p)))
        .where((p) => _fits(_words(p), words))
        .toList()
      ..shuffle(_random);
    if (words.isNotEmpty) {
      final first = paths
          .where((p) => words.any(_words(p).contains))
          .take(count).toList();
      paths
        ..removeWhere(first.contains)
        ..insertAll(0, first);
    }
    if (!shelf.readable) {
      return [
        for (final p in paths.take(count))
          StoreRecipe(
            id: _id(store, p),
            store: store,
            url: 'https://${shelf.host}$p',
            title: _titleOf(p),
          ),
      ];
    }
    final recipes = <StoreRecipe>[];
    const atOnce = 4;
    for (var i = 0;
        i < paths.length && recipes.length < count && i < count * 2;
        i += atOnce) {
      final batch = await Future.wait([
        for (final p in paths.skip(i).take(atOnce)) _recipe(store, shelf, p),
      ]);
      recipes.addAll(batch.whereType<StoreRecipe>().where(
          (r) => _fits('${r.title} ${r.category}'.toLowerCase(), words)));
    }
    return recipes.take(count).toList();
  }

  /// Whether a recipe with this name is a dinner, or something that was asked
  /// for by name.
  static bool _fits(String name, List<String> wishes) =>
      !_notAMeal.hasMatch(name) || wishes.any(name.contains);

  static String _id(String store, String path) {
    final slug = path.split('/').where((s) => s.isNotEmpty);
    final name = store == 'ah' ? slug.elementAt(2) : slug.last;
    final id = '$store:$name';
    return id.length > 64 ? id.substring(id.length - 64) : id;
  }

  static String _words(String path) =>
      path.split('/').last.replaceAll('-', ' ').toLowerCase();

  static String _titleOf(String path) {
    final words = _words(path);
    return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
  }

  /// The words of the notes worth looking for in a Dutch recipe name.
  static List<String> _wishWords(String notes) {
    const dutch = {
      'chicken': 'kip',
      'fish': 'vis',
      'salmon': 'zalm',
      'beef': 'rund',
      'pork': 'varken',
      'mince': 'gehakt',
      'rice': 'rijst',
      'noodles': 'noedels',
      'potato': 'aardappel',
      'soup': 'soep',
      'vegetarian': 'vega',
      'vegan': 'vegan',
      'asian': 'wok',
      'mexican': 'taco',
      'breakfast': 'ontbijt',
      'mushroom': 'champignon',
      'spinach': 'spinazie',
    };
    const skip = {
      'geen', 'zonder', 'niet', 'without', 'graag', 'snel', 'quick', 'budget',
      'minuten', 'minutes', 'euro', 'maximaal', 'liefst', 'please', 'recept',
      'oven', 'veel', 'weinig', 'gezond', 'healthy', 'kinderen', 'with', 'voor',
    };
    final words = <String>[];
    var negated = false;
    for (final w in notes.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true))) {
      if (const {'geen', 'zonder', 'niet', 'no', 'not', 'without'}.contains(w)) {
        negated = true;
        continue;
      }
      if (!negated && dutch[w] != null) {
        words.add(dutch[w]!);
      } else if (!negated && w.length >= 4 && !skip.contains(w)) {
        words.add(w);
      }
      negated = false;
    }
    return words;
  }

  // ---- What was read before -------------------------------------------------

  Future<Directory> _dir() async {
    final dir = folder ??
        Directory('${(await getApplicationSupportDirectory()).path}'
            '/store_recipes');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<List<String>> _paths(String store, _Shelf shelf) async {
    File? file;
    try {
      file = File('${(await _dir()).path}/$store.txt');
      if (await file.exists() &&
          DateTime.now().difference(await file.lastModified()) < _listAge) {
        final lines = await file.readAsLines();
        if (lines.isNotEmpty) return lines;
      }
    } catch (_) {}
    final link = RegExp(shelf.link);
    final pages = await Future.wait([for (final l in shelf.lists) _page(l)]);
    final paths = {
      for (final page in pages)
        if (page != null)
          for (final m in link.allMatches(page)) m[1]!,
    }.toList();
    try {
      if (paths.isNotEmpty) {
        await file?.writeAsString(paths.join('\n'));
      } else if (file != null && await file.exists()) {
        return await file.readAsLines();
      }
    } catch (_) {}
    return paths;
  }

  Future<StoreRecipe?> _recipe(String store, _Shelf shelf, String path) async {
    final read = _read ??= await _loadRead();
    final url = 'https://${shelf.host}$path';
    if (read[url] case final recipe?) return recipe;
    final page = await _page(url);
    if (page == null) return null;
    final recipe =
        parseStoreRecipe(page, id: _id(store, path), store: store, url: url);
    if (recipe != null) read[url] = recipe;
    return recipe;
  }

  Future<Map<String, StoreRecipe>> _loadRead() async {
    try {
      final file = File('${(await _dir()).path}/recipes.json');
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString()) as List;
        return {
          for (final r in raw)
            if (StoreRecipe.fromJson(r as Map<String, dynamic>)
                case final recipe)
              recipe.url: recipe,
        };
      }
    } catch (_) {}
    return {};
  }

  Future<void> _saveRead() async {
    final read = _read;
    if (read == null) return;
    while (read.length > _keptRecipes) {
      read.remove(read.keys.first);
    }
    try {
      final file = File('${(await _dir()).path}/recipes.json');
      await file.writeAsString(
          jsonEncode([for (final r in read.values) r.toJson()]));
    } catch (_) {}
  }

  Future<String?> _page(String url) async {
    try {
      final response =
          await _client.get(Uri.parse(url), headers: _headers).timeout(_timeout);
      if (response.statusCode != 200 ||
          response.bodyBytes.length > _maxPageBytes) {
        return null;
      }
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }
}

/// Reads the schema.org recipe that supermarkets put in their pages for search
/// engines. Null when there is none, or it has no ingredients.
StoreRecipe? parseStoreRecipe(String page,
    {required String id, required String store, required String url}) {
  final scripts = RegExp(
      r'<script[^>]*application/ld\+json[^>]*>([\s\S]*?)</script>',
      caseSensitive: false);
  for (final m in scripts.allMatches(page)) {
    Object? data;
    try {
      data = jsonDecode(m[1]!.trim());
    } on FormatException {
      continue;
    }
    final recipe = _findRecipe(data);
    if (recipe == null) continue;
    final title = _text(recipe['name']);
    final ingredients = _texts(recipe['recipeIngredient']);
    if (title.isEmpty || ingredients.isEmpty) continue;
    var minutes = _minutes(recipe['totalTime']);
    if (minutes == 0) {
      minutes = _minutes(recipe['prepTime']) + _minutes(recipe['cookTime']);
    }
    return StoreRecipe(
      id: id,
      store: store,
      url: url,
      title: title,
      imageUrl: _photoUrl(recipe['image']),
      minutes: minutes,
      servings: _texts(recipe['recipeYield']).firstOrNull ?? '',
      category: _texts(recipe['recipeCategory']).join(', '),
      ingredients: ingredients.take(30).toList(),
      steps: _texts(recipe['recipeInstructions']).take(20).toList(),
    );
  }
  return null;
}

Map? _findRecipe(Object? data) {
  if (data is List) {
    for (final item in data) {
      if (_findRecipe(item) case final found?) return found;
    }
  } else if (data is Map) {
    final type = data['@type'];
    if (type == 'Recipe' || (type is List && type.contains('Recipe'))) {
      return data;
    }
    return _findRecipe(data['@graph']);
  }
  return null;
}

String _text(Object? value) => value is String || value is num
    ? '$value'
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&#39;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
    : '';

List<String> _texts(Object? value) => switch (value) {
      final List list => [for (final v in list) ..._texts(v)],
      final Map map when map['itemListElement'] != null =>
        _texts(map['itemListElement']),
      final Map map => _texts(map['text'] ?? map['name']),
      _ => [
          if (_text(value) case final s when s.isNotEmpty) s,
        ],
    };

int _minutes(Object? value) {
  final m = value is String
      ? RegExp(r'^P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?').firstMatch(value)
      : null;
  int part(int i) => int.tryParse(m?.group(i) ?? '') ?? 0;
  return (part(1) * 1440 + part(2) * 60 + part(3)).clamp(0, 1440);
}

/// The widest usable photo: Lidl lists a square one first and a wide one last.
String? _photoUrl(Object? value) {
  final urls = switch (value) {
    final List list => [for (final v in list) _photoUrl(v)],
    final Map map => [_photoUrl(map['url'])],
    final String s => [s],
    _ => const <String?>[],
  };
  for (final url in urls.reversed) {
    final uri = Uri.tryParse(url ?? '');
    if (uri != null &&
        uri.scheme == 'https' &&
        _photoHosts.any((h) => uri.host == h || uri.host.endsWith('.$h'))) {
      return url;
    }
  }
  return null;
}
