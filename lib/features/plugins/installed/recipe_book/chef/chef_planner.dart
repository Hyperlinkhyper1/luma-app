import 'package:flutter/foundation.dart';

import '../../groceries/groceries_api.dart';
import 'chef_recipes.dart';
import 'meal_chef_api.dart';
import 'meal_chef_models.dart';

const kMealChefMaxDays = 7;

/// How many days are cooked at once. Mirrors the server's own limit.
const _atOnce = 3;

enum ChefPhase { idle, deals, recipes, choosing, cooking }

enum ChefDayState { cooking, ready, failed }

/// One day of the menu: the dish that was chosen, and once it is cooked the
/// full meal.
class ChefDay {
  ChefDay(this.dish, {this.recipe});

  final ChefDish dish;

  /// The supermarket recipe it is based on.
  final StoreRecipe? recipe;
  ChefMeal? meal;
  ChefDayState state = ChefDayState.cooking;
  String? error;

  String get title => meal?.title ?? dish.title;
  int get minutes => meal?.totalMinutes ?? dish.minutes;
  String get category => meal?.category ?? dish.category;
}

/// Texts for the errors the planner makes itself.
typedef ChefErrors = ({String signIn, String unreachable});

/// Makes a menu of one to seven days: finds deals and supermarket recipes, has
/// the chef choose the dishes, then has every day cooked. Days come in one by
/// one, and a day that fails can be tried again without the others.
class ChefPlanner extends ChangeNotifier {
  ChefPlanner({
    required this.api,
    required this.recipes,
    required this.findDeals,
    required this.answers,
    required this.days,
    required this.language,
    required this.errors,
    required DateTime start,
  }) : _start = start;

  final MealChefApi api;
  final ChefRecipeSource recipes;
  final Future<List<RemoteProduct>> Function() findDeals;
  MealChefAnswers answers;
  final int days;
  final String language;
  final ChefErrors errors;

  DateTime _start;
  DateTime get start => _start;
  set start(DateTime value) {
    _start = DateTime(value.year, value.month, value.day);
    notifyListeners();
  }

  DateTime dateOf(int index) =>
      DateTime(_start.year, _start.month, _start.day + index);

  ChefPhase phase = ChefPhase.idle;
  String message = '';
  List<ChefDay> menu = const [];

  /// The deals the chef could choose from; null until they were looked up.
  List<RemoteProduct>? deals;

  final _pool = <String, StoreRecipe>{};
  final _seen = <String>{};
  final _feedback = <String>[];
  bool _disposed = false;

  bool get busy => phase != ChefPhase.idle;
  bool get complete =>
      menu.isNotEmpty && menu.every((d) => d.state == ChefDayState.ready);
  List<ChefMeal> get meals => [for (final d in menu) ?d.meal];

  @override
  void dispose() {
    _disposed = true;
    api.close();
    recipes.close();
    super.dispose();
  }

  void _set(ChefPhase value) {
    phase = value;
    if (!_disposed) notifyListeners();
  }

  /// Makes the menu, or changes the one there is: [feedback] is what the user
  /// wants different and [swap] the days (0 for the first) that need another
  /// dish. Throws a [MealChefException] when no dishes could be chosen; the
  /// menu there was then stays.
  Future<void> plan({String? feedback, Set<int> swap = const {}}) async {
    if (busy) return;
    final previous = menu;
    if (feedback != null) {
      _feedback.add(feedback);
      if (_feedback.length > 5) _feedback.removeAt(0);
    }
    try {
      if (answers.useDeals == true && deals == null) {
        _set(ChefPhase.deals);
        deals = await findDeals();
        if (_disposed) return;
      }
      _set(ChefPhase.recipes);
      final offered = await _offer(previous);
      if (_disposed) return;
      _set(ChefPhase.choosing);
      final (text, dishes) = await _choose(previous, offered, swap);
      if (_disposed) return;
      message = text;
      menu = [
        for (final (i, dish) in dishes.indexed)
          if (dish.keep &&
              !swap.contains(i) &&
              i < previous.length &&
              previous[i].state == ChefDayState.ready)
            previous[i]
          else
            ChefDay(dish, recipe: _pool[dish.recipeId]),
      ];
      _seen.addAll([
        for (final d in menu)
          if (d.recipe case final r?) r.id,
      ]);
      _set(ChefPhase.cooking);
      final todo = [
        for (final (i, d) in menu.indexed)
          if (d.state != ChefDayState.ready) i,
      ];
      Future<void> worker() async {
        while (todo.isNotEmpty && !_disposed) {
          final i = todo.removeAt(0);
          await _cook(
              i, i < previous.length && !swap.contains(i) ? previous[i] : null);
        }
      }

      await Future.wait([for (var i = 0; i < _atOnce; i++) worker()]);
    } on MealChefException {
      if (feedback != null) _feedback.removeLast();
      rethrow;
    } finally {
      _set(ChefPhase.idle);
    }
  }

  /// Cooks one day again after it failed.
  Future<void> retry(int index) async {
    if (busy) return;
    _set(ChefPhase.cooking);
    await _cook(index, null);
    _set(ChefPhase.idle);
  }

  /// The recipes the chef may choose from: those on the menu, so it can keep
  /// them, and enough the user has not seen yet.
  Future<List<StoreRecipe>> _offer(List<ChefDay> previous) async {
    final current = [
      for (final d in previous)
        if (d.recipe case final r?) r,
    ];
    var fresh = _pool.values.where((r) => !_seen.contains(r.id)).toList();
    if (fresh.length < days + 3) {
      final found = await recipes.find(
        stores: answers.stores,
        days: days,
        wishes: [answers.notes, ..._feedback].join(' '),
        avoid: {..._seen, ..._pool.keys},
      );
      for (final r in found) {
        _pool[r.id] = r;
      }
      fresh = [...found, ...fresh];
    }
    return [...current, ...fresh].take(32).toList();
  }

  Future<(String, List<ChefDish>)> _choose(
      List<ChefDay> previous, List<StoreRecipe> offered, Set<int> swap) async {
    try {
      return await api.menu(
        MealChefApi.menuRequestBody(
          answers: answers,
          language: language,
          days: days,
          start: start,
          deals: deals ?? const [],
          recipes: offered,
          previous: [for (final d in previous) d.dish],
          swapDays: {for (final i in swap) i + 1},
          feedback: _feedback,
        ),
        signIn: errors.signIn,
        unreachable: errors.unreachable,
      );
    } on MealChefException catch (e) {
      // A server from before menus can still cook a single meal by itself.
      if (e.status == 404 && e.code != 'not_configured' && days == 1) {
        return ('', const [ChefDish(title: '')]);
      }
      rethrow;
    }
  }

  Future<void> _cook(int index, ChefDay? before) async {
    final day = menu[index];
    day
      ..state = ChefDayState.cooking
      ..error = null;
    if (!_disposed) notifyListeners();
    final free = day.dish.title.isEmpty;
    final dealIds = day.dish.dealIds.toSet();
    final dayDeals = [
      for (final d in deals ?? const <RemoteProduct>[])
        if (free || dealIds.contains(d.id)) d,
    ];
    final previous = free || before?.dish.title == day.dish.title
        ? before?.meal ?? (free ? _lastFree : null)
        : null;
    final body = MealChefApi.requestBody(
      answers: MealChefAnswers(
        allergies: answers.allergies,
        people: answers.people,
        useDeals: answers.useDeals == null ? null : dayDeals.isNotEmpty,
        stores: answers.stores,
        notes: answers.notes,
        appliances: answers.appliances,
      ),
      language: language,
      deals: dayDeals,
      previous: previous,
      feedback: free || previous != null ? _feedback : const [],
      dish: free ? null : day.dish,
      recipe: day.recipe,
    );
    for (var attempt = 0;; attempt++) {
      try {
        day.meal = await api.plan(body,
            signIn: errors.signIn, unreachable: errors.unreachable);
        day.state = ChefDayState.ready;
        if (free) {
          _lastFree = day.meal;
          message = day.meal!.message;
        }
      } on MealChefException catch (e) {
        // Another device, or a menu that was just closed, may still be cooking.
        if (e.code == 'already_cooking' && attempt < 5 && !_disposed) {
          await Future<void>.delayed(const Duration(seconds: 4));
          continue;
        }
        day
          ..state = ChefDayState.failed
          ..error = e.message;
      }
      break;
    }
    if (!_disposed) notifyListeners();
  }

  ChefMeal? _lastFree;
}
