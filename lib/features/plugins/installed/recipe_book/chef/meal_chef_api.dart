import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../../sync/server_access.dart';
import '../../groceries/groceries_api.dart';
import 'chef_recipes.dart';
import 'meal_chef_models.dart';

/// Why the chef could not plan a meal. [code] is the server's error code
/// (`plan_required`, `weekly_usage_limit`, …) when there was one.
class MealChefException implements Exception {
  const MealChefException(this.message, {this.code, this.status});

  final String message;
  final String? code;
  final int? status;

  @override
  String toString() => message;
}

/// Sends the household's answers to the luma server, where Nebula plans the
/// meal under fixed chef instructions. Like everything that talks to a luma
/// server, only through [GatedServerClient].
class MealChefApi {
  MealChefApi(String baseUrl, {this.token, http.Client? client})
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
        _client = GatedServerClient(inner: client);

  final String baseUrl;
  final String? token;
  final http.Client _client;

  static const _timeout = Duration(seconds: 100);

  /// The request body for [answers]. [previous] and [feedback] ask for a
  /// changed meal. Deals only travel when the household asked for them.
  static Map<String, Object?> requestBody({
    required MealChefAnswers answers,
    required String language,
    List<RemoteProduct> deals = const [],
    ChefMeal? previous,
    List<String> feedback = const [],
    ChefDish? dish,
    StoreRecipe? recipe,
  }) =>
      {
        'language': language,
        'people': answers.people,
        'allergies': answers.allergies,
        if (answers.useDeals != null) 'useDeals': answers.useDeals,
        'stores': answers.stores,
        'notes': answers.notes,
        if (answers.appliances case final a?) 'appliances': a.toList(),
        if (answers.useDeals == true)
          'deals': [for (final d in deals) _dealJson(d)],
        if (previous != null) 'previous': previous.toJson(),
        if (feedback.isNotEmpty) 'feedback': feedback,
        if (dish != null)
          'dish': {
            'title': dish.title,
            'description': dish.description,
            'note': dish.note,
          },
        if (recipe != null) 'recipe': recipe.toRequest(withSteps: true),
      };

  /// The request for the dishes of [days] days, the first on [start].
  /// [previous] is the menu on screen and [swapDays] (1 for the first day)
  /// the days that need another dish.
  static Map<String, Object?> menuRequestBody({
    required MealChefAnswers answers,
    required String language,
    required int days,
    required DateTime start,
    List<RemoteProduct> deals = const [],
    List<StoreRecipe> recipes = const [],
    List<ChefDish> previous = const [],
    Set<int> swapDays = const {},
    List<String> feedback = const [],
  }) =>
      {
        ...requestBody(
            answers: answers,
            language: language,
            deals: deals,
            feedback: feedback),
        'days': days,
        'startWeekday': start.weekday,
        if (recipes.isNotEmpty)
          'recipes': [for (final r in recipes) r.toRequest()],
        if (previous.isNotEmpty)
          'previous': [
            for (final d in previous) {'title': d.title, 'recipeId': d.recipeId},
          ],
        if (swapDays.isNotEmpty) 'swapDays': swapDays.toList(),
      };

  static String _dealName(RemoteProduct p) {
    final brand = p.brand?.trim() ?? '';
    if (brand.isEmpty || p.name.toLowerCase().contains(brand.toLowerCase())) {
      return p.name;
    }
    return '$brand ${p.name}';
  }

  static Map<String, Object> _dealJson(RemoteProduct p) => {
        'id': p.id,
        'store': p.market.slug,
        'name': _dealName(p),
        if (p.price != null) 'price': '€${p.price!.toStringAsFixed(2)}',
        if (p.oldPrice != null) 'oldPrice': '€${p.oldPrice!.toStringAsFixed(2)}',
        if (p.discountText case final text? when text.isNotEmpty)
          'discount': text,
        if (p.quantity case final q? when q.isNotEmpty) 'quantity': q,
      };

  Future<ChefMeal> plan(
    Map<String, Object?> body, {
    required String signIn,
    required String unreachable,
  }) async {
    final meal = ChefMeal.tryParse(await _post('/api/v1/ai/meal-chef', body,
        signIn: signIn, unreachable: unreachable));
    if (meal == null) throw MealChefException(unreachable);
    return meal;
  }

  /// Chooses the dishes of a menu: the chef's message and one dish per day.
  Future<(String, List<ChefDish>)> menu(
    Map<String, Object?> body, {
    required String signIn,
    required String unreachable,
  }) async {
    final raw = await _post('/api/v1/ai/meal-chef/plan', body,
        signIn: signIn, unreachable: unreachable);
    final days = raw is Map ? raw['days'] : null;
    final dishes = [
      if (days is List)
        for (final d in days)
          if (ChefDish.tryParse(d) case final dish?) dish,
    ];
    if (raw is! Map || dishes.isEmpty || dishes.length != body['days']) {
      throw MealChefException(unreachable);
    }
    return (raw['message'] as String? ?? '', dishes);
  }

  Future<Object?> _post(
    String path,
    Map<String, Object?> body, {
    required String signIn,
    required String unreachable,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl$path'),
            headers: {
              'Content-Type': 'application/json',
              if (token case final value?) 'Authorization': 'Bearer $value',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on ServerAccessDeniedException {
      throw MealChefException(signIn);
    } catch (_) {
      throw MealChefException(unreachable);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode != 200) {
      final message = decoded is Map ? decoded['message'] : null;
      final code = decoded is Map ? decoded['error'] : null;
      throw MealChefException(
        message is String && message.isNotEmpty
            ? message
            : 'HTTP ${response.statusCode}',
        code: code is String ? code : null,
        status: response.statusCode,
      );
    }
    return decoded;
  }

  void close() => _client.close();
}
