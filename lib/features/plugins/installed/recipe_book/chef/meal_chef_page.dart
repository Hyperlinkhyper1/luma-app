import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../account/plan.dart';
import '../../../../../account/plan_selection_page.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../settings/settings_scope.dart';
import '../../../../../sync/sync_scope.dart';
import '../../../../../theme/luma_theme.dart';
import '../../../plugin_scope.dart';
import '../../groceries/groceries_api.dart';
import '../../groceries/groceries_repository.dart';
import '../../groceries/groceries_scope.dart';
import '../recipe_book_controller.dart';
import '../recipe_models.dart';
import 'chef_deals.dart';
import 'chef_kitchen.dart';
import 'chef_menu_view.dart';
import 'chef_planner.dart';
import 'chef_recipes.dart';
import 'meal_chef_api.dart';
import 'meal_chef_groceries.dart';
import 'meal_chef_models.dart';

/// Opens the meal chef: a few questions, after which Nebula makes a menu of
/// one meal up to a full week. [day] is the planner day it starts on.
Future<void> showMealChef(BuildContext context, RecipeBookController controller,
    {DateTime? day}) {
  return Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => MealChefPage(controller: controller, initialDay: day),
  ));
}

enum _Stage {
  days,
  allergies,
  people,
  kitchen,
  deals,
  stores,
  notes,
  failed,
  menu,
}

class _Msg {
  const _Msg.bot(this.text, {this.error = false}) : user = false;
  const _Msg.user(this.text)
      : user = true,
        error = false;

  final String text;
  final bool user;
  final bool error;
}

class MealChefPage extends StatefulWidget {
  const MealChefPage({
    super.key,
    required this.controller,
    this.initialDay,
    this.api,
    this.recipes,
  });

  final RecipeBookController controller;
  final DateTime? initialDay;

  /// Stand-ins for the server and the supermarkets, for tests.
  final MealChefApi? api;
  final ChefRecipeSource? recipes;

  @override
  State<MealChefPage> createState() => _MealChefPageState();
}

class _MealChefPageState extends State<MealChefPage> {
  final _messages = <_Msg>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  _Stage _stage = _Stage.days;
  bool? _inNetherlands;

  /// Whether this conversation asks what is in the kitchen: only the first
  /// time, because the answer is saved.
  bool _asksKitchen = false;

  int _days = 1;
  String _allergies = '';
  int _people = 2;
  Set<String> _kitchen = kUsualAppliances;
  bool? _useDeals;
  final Set<String> _stores = {};
  String _notes = '';

  ChefPlanner? _planner;
  int _selected = 0;

  /// What the last action came to, shown above the buttons.
  _Msg? _notice;

  /// What is being done with the finished menu: saving it, or its groceries.
  String? _working;

  /// Meals that are in the Recipe Book already, and where the menu was put in
  /// the planner, so doing it again after a change replaces it.
  final _saved = <ChefMeal, LocalRecipe>{};
  final _planned = <(DateTime, String)>[];
  List<Object>? _plannedMenu;

  @override
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
    _focus.addListener(_onInputChanged);
  }

  /// Repaints the send button and the composer's focus ring.
  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inNetherlands == null) {
      final t = L.of(context);
      var platformLocale = '';
      try {
        platformLocale = Platform.localeName;
      } catch (_) {}
      _inNetherlands = mealChefShopsInNetherlands(platformLocale, t.localeName);
      _asksKitchen = widget.controller.appliances == null;
      _messages.add(_Msg.bot(t.mealChefGreeting));
    }
  }

  @override
  void dispose() {
    _planner?.dispose();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _busy => _working != null || (_planner?.busy ?? false);

  void _say(_Msg msg) {
    setState(() => _messages.add(msg));
    _toEnd();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void _startOver() {
    final t = L.of(context);
    _planner?.dispose();
    setState(() {
      _planner = null;
      _messages
        ..clear()
        ..add(_Msg.bot(t.mealChefGreeting));
      _stage = _Stage.days;
      _asksKitchen = widget.controller.appliances == null;
      _days = 1;
      _allergies = '';
      _people = 2;
      _useDeals = null;
      _stores.clear();
      _notes = '';
      _selected = 0;
      _notice = null;
      _saved.clear();
      _planned.clear();
      _plannedMenu = null;
      _input.clear();
    });
  }

  // ---- The questions ------------------------------------------------------

  void _submitText() {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    final t = L.of(context);
    switch (_stage) {
      case _Stage.days:
        final n = int.tryParse(text);
        _input.clear();
        if (n == null || n < 1 || n > kMealChefMaxDays) {
          _say(_Msg.user(text));
          _say(_Msg.bot(t.mealChefDaysInvalid, error: true));
        } else {
          _answerDays(n);
        }
      case _Stage.allergies:
        _input.clear();
        _answerAllergies(text, text);
      case _Stage.people:
        final n = int.tryParse(text);
        _input.clear();
        if (n == null || n < 1 || n > 20) {
          _say(_Msg.user(text));
          _say(_Msg.bot(t.mealChefPeopleInvalid, error: true));
        } else {
          _answerPeople(n);
        }
      case _Stage.notes:
        _input.clear();
        _answerNotes(text, text);
      case _Stage.menu:
        _input.clear();
        _change(feedback: text);
      default:
        break;
    }
  }

  void _answerDays(int days) {
    final t = L.of(context);
    _say(_Msg.user(_daysLabel(t, days)));
    _days = days;
    _stage = _Stage.allergies;
    _say(_Msg.bot(t.mealChefAskAllergies));
  }

  String _daysLabel(L t, int days) => days == kMealChefMaxDays
      ? t.mealChefFullWeek
      : t.mealChefDaysCount(days);

  void _answerAllergies(String shown, String value) {
    _say(_Msg.user(shown));
    _allergies = value;
    _stage = _Stage.people;
    _say(_Msg.bot(L.of(context).mealChefAskPeople));
  }

  void _answerPeople(int people) {
    _say(_Msg.user('$people'));
    _people = people;
    if (_asksKitchen) {
      _stage = _Stage.kitchen;
      _say(_Msg.bot(L.of(context).mealChefAskKitchen));
    } else {
      _askShopping();
    }
  }

  Future<void> _confirmKitchen() async {
    final t = L.of(context);
    _say(_Msg.user(_kitchenLabel(t, _kitchen)));
    _askShopping();
    await widget.controller.setAppliances(_kitchen);
  }

  String _kitchenLabel(L t, Set<String> kitchen) => kitchen.isEmpty
      ? t.mealChefKitchenNone
      : [
          for (final id in kKitchenAppliances.keys)
            if (kitchen.contains(id)) kitchenApplianceName(t, id),
        ].join(', ');

  void _askShopping() {
    final t = L.of(context);
    if (_inNetherlands == true) {
      _stage = _Stage.deals;
      _say(_Msg.bot(t.mealChefAskDeals));
    } else {
      _stage = _Stage.notes;
      _say(_Msg.bot(t.mealChefAskNotes));
    }
  }

  /// Changes the saved kitchen. A menu that is already there keeps its dishes;
  /// anything cooked from now on follows the new kitchen.
  Future<void> _editKitchen() async {
    final chosen = await showKitchenDialog(
        context, widget.controller.appliances ?? _kitchen);
    if (chosen == null || !mounted) return;
    await widget.controller.setAppliances(chosen);
    if (!mounted) return;
    setState(() => _kitchen = chosen);
    _planner?.answers = _answers;
    if (_stage == _Stage.kitchen) await _confirmKitchen();
  }

  MealChefAnswers get _answers => MealChefAnswers(
        allergies: _allergies,
        people: _people,
        useDeals: _useDeals,
        stores: _stores.toList(),
        notes: _notes,
        appliances: widget.controller.appliances,
      );

  void _answerDeals(bool yes) {
    final t = L.of(context);
    _say(_Msg.user(yes ? t.mealChefYesDeals : t.mealChefNoDeals));
    _useDeals = yes;
    _stage = _Stage.stores;
    _say(_Msg.bot(t.mealChefAskStores));
  }

  void _confirmStores() {
    if (_stores.isEmpty) return;
    _say(_Msg.user(
        [for (final s in kMealChefStores.keys) if (_stores.contains(s)) kMealChefStores[s]!].join(', ')));
    _stage = _Stage.notes;
    _say(_Msg.bot(L.of(context).mealChefAskNotes));
  }

  void _answerNotes(String shown, String value) {
    _say(_Msg.user(shown));
    _notes = value;
    _cook();
  }

  // ---- Cooking ------------------------------------------------------------

  Future<void> _cook() async {
    final t = L.of(context);
    final sync = SyncScope.of(context);
    final groceries = _groceriesApi();
    final serverUrl = sync.serverUrl;
    if (!sync.serverReady || serverUrl == null) {
      setState(() => _stage = _Stage.failed);
      _say(_Msg.bot(t.mealChefSignInError, error: true));
      return;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = widget.initialDay ?? today;
    final stores = _stores.toList();
    _planner?.dispose();
    final planner = ChefPlanner(
      api: widget.api ?? MealChefApi(serverUrl, token: sync.authToken),
      recipes: widget.recipes ?? ChefRecipeSource(),
      findDeals: () async => groceries == null
          ? const []
          : await fetchMealChefDeals(groceries, stores),
      answers: _answers,
      days: _days,
      language: t.localeName,
      errors: (
        signIn: t.mealChefSignInError,
        unreachable: t.mealChefUnreachable,
      ),
      start: day.isBefore(today) ? today : day,
    )..addListener(_onPlannerChanged);
    setState(() {
      _planner = planner;
      _selected = 0;
      _stage = _Stage.menu;
    });
    _toEnd();
    try {
      await planner.plan();
    } on MealChefException catch (e) {
      if (!mounted || _planner != planner) return;
      setState(() => _stage = _Stage.failed);
      _say(_Msg.bot(e.message, error: true));
    }
  }

  bool _hadMenu = false;

  void _onPlannerChanged() {
    if (!mounted) return;
    final hasMenu = _planner?.menu.isNotEmpty ?? false;
    if (hasMenu && !_hadMenu && _scroll.hasClients) _scroll.jumpTo(0);
    _hadMenu = hasMenu;
    setState(() {});
  }

  Future<void> _change({String? feedback, Set<int> swap = const {}}) async {
    final planner = _planner;
    if (planner == null || _busy) return;
    setState(() => _notice = feedback == null ? null : _Msg.user(feedback));
    try {
      await planner.plan(feedback: feedback, swap: swap);
      if (!mounted || _planner != planner) return;
      if (planner.message.isNotEmpty) {
        setState(() => _notice = null);
      }
    } on MealChefException catch (e) {
      if (!mounted || _planner != planner) return;
      setState(() => _notice = _Msg.bot(e.message, error: true));
    }
  }

  GroceriesApi? _groceriesApi() =>
      context.getInheritedWidgetOfExactType<GroceriesApiScope>()?.notifier;

  GroceriesRepository? _groceriesRepository() =>
      context.getInheritedWidgetOfExactType<GroceriesScope>()?.repository;

  // ---- After the menu ------------------------------------------------------

  Future<void> _work(String label, Future<_Msg?> Function() action) async {
    if (_busy) return;
    setState(() {
      _working = label;
      _notice = null;
    });
    _Msg? result;
    try {
      result = await action();
    } finally {
      if (mounted) {
        setState(() {
          _working = null;
          _notice = result;
        });
      }
    }
  }

  /// Puts [day]'s meal in the Recipe Book, with the supermarket's photo.
  Future<LocalRecipe> _ensureSaved(ChefPlanner planner, ChefDay day) async {
    final meal = day.meal!;
    if (_saved[meal] case final saved?) return saved;
    final now = DateTime.now();
    final photoUrl = day.recipe?.imageUrl;
    final photo =
        photoUrl == null ? null : await planner.recipes.photo(photoUrl);
    return _saved[meal] = await widget.controller.addLocalRecipe(
      meal.toLocalRecipe('chef_${now.microsecondsSinceEpoch}', now,
          sourceUrl:
              day.recipe?.isComplete ?? false ? day.recipe!.url : null),
      sourcePhoto: photo == null ? null : Uint8List.fromList(photo),
    );
  }

  bool get _allSaved =>
      _planner?.meals.every(_saved.containsKey) ?? false;

  Future<void> _saveRecipes() {
    final t = L.of(context);
    final planner = _planner!;
    return _work(t.mealChefSaving, () async {
      for (final day in planner.menu) {
        await _ensureSaved(planner, day);
      }
      return _Msg.bot(t.mealChefSavedCount(planner.menu.length));
    });
  }

  List<Object> get _menuNow =>
      [_planner!.start, for (final m in _planner!.meals) m];

  bool get _isPlanned {
    final then = _plannedMenu;
    final now = _menuNow;
    return then != null &&
        then.length == now.length &&
        [for (var i = 0; i < now.length; i++) then[i] == now[i]]
            .every((same) => same);
  }

  Future<void> _addToPlanner() async {
    final t = L.of(context);
    final planner = _planner!;
    if (planner.menu.length == 1 && !await _pickStart()) return;
    await _work(t.mealChefSaving, () async {
      for (final (date, id) in _planned) {
        await widget.controller.removeFromPlan(date, id);
      }
      _planned.clear();
      for (final (i, day) in planner.menu.indexed) {
        final date = planner.dateOf(i);
        await widget.controller
            .addLocalToPlan(date, await _ensureSaved(planner, day));
        _planned.add((date, widget.controller.plannedForDate(date).last.id));
      }
      _plannedMenu = _menuNow;
      return _Msg.bot(t.mealChefPlannedCount(planner.menu.length,
          DateFormat('EEEE d MMMM', t.localeName).format(planner.start)));
    });
  }

  Future<bool> _pickStart() async {
    final planner = _planner!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: planner.start,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return false;
    planner.start = date;
    return true;
  }

  Future<void> _makeGroceryList() async {
    final t = L.of(context);
    final planner = _planner!;
    final api = _groceriesApi();
    final repository = _groceriesRepository();
    final plugins = PluginScope.of(context);
    if (api == null || repository == null) return;
    await _work(t.mealChefBuildingList, () async {
      final name = planner.menu.length == 1
          ? planner.menu.single.title
          : t.mealChefListName(
              DateFormat('d MMMM', t.localeName).format(planner.start));
      final result = await buildMealChefGroceryList(
        repository: repository,
        api: api,
        name: name,
        meals: planner.meals,
        stores: _stores.toList(),
        deals: planner.deals ?? const [],
        preferDeals: _useDeals == true,
      );
      if (result.listId == null) {
        return _Msg.bot(t.mealChefListFailed, error: true);
      }
      final installed = await plugins.isInstalled('groceries-list');
      return _Msg.bot([
        t.mealChefListCreated(result.added, name),
        if (result.missing.isNotEmpty)
          t.mealChefListMissing(result.missing.join(', ')),
        if (!installed) t.mealChefListInstallHint,
      ].join(' '));
    });
  }

  // ---- UI -----------------------------------------------------------------

  /// The questions this conversation asks, in order, ending with the menu.
  /// The two deal questions only exist for Dutch shoppers.
  List<_Stage> get _steps => [
        _Stage.days,
        _Stage.allergies,
        _Stage.people,
        if (_asksKitchen) _Stage.kitchen,
        if (_inNetherlands == true) ...[_Stage.deals, _Stage.stores],
        _Stage.notes,
        _Stage.menu,
      ];

  int get _stepIndex => switch (_stage) {
        _Stage.failed || _Stage.menu => _steps.length - 1,
        final s => _steps.indexOf(s),
      };

  String _stepName(L t, _Stage s) => switch (s) {
        _Stage.days => t.mealChefStepDays,
        _Stage.allergies => t.mealChefStepAllergies,
        _Stage.people => t.mealChefStepPeople,
        _Stage.kitchen => t.mealChefStepKitchen,
        _Stage.deals => t.mealChefStepDeals,
        _Stage.stores => t.mealChefStepStores,
        _Stage.notes => t.mealChefStepNotes,
        _ => t.mealChefStepMeal,
      };

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final settings = SettingsScope.of(context);
    final sync = SyncScope.of(context);
    final paid = planAtLeast(settings.selectedPlanId, 'orbit');
    final hasMenu =
        _stage == _Stage.menu && (_planner?.menu.isNotEmpty ?? false);

    Widget body;
    if (!paid) {
      body = LumaEmptyState(
        icon: Icons.auto_awesome_rounded,
        title: t.mealChefGateTitle,
        subtitle: t.mealChefGateSubtitle,
        action: LumaPrimaryButton(
          label: t.mealChefUpgradeTo(planById('orbit').name),
          icon: Icons.auto_awesome_rounded,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PlanSelectionPage()),
          ),
        ),
      );
    } else if (!sync.serverReady) {
      body = LumaEmptyState(
        icon: Icons.cloud_off_rounded,
        title: t.mealChefSignInTitle,
        subtitle: t.mealChefSignInSubtitle,
      );
    } else {
      body = Column(
        children: [
          if (!hasMenu) _progress(luma, t),
          Expanded(child: hasMenu ? _menu(luma, t) : _chat(luma, t)),
          if (hasMenu) _actions(luma, t),
          _inputBar(luma, t),
        ],
      );
    }

    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        iconTheme: IconThemeData(color: luma.textSecondary),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.mealChefTitle,
                style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
            Text(t.mealChefUsageNote,
                style: TextStyle(color: luma.textMuted, fontSize: 11)),
          ],
        ),
        actions: [
          if (paid && sync.serverReady) ...[
            IconButton(
              tooltip: t.kitchenTitle,
              icon: Icon(Icons.kitchen_rounded, color: luma.textSecondary),
              onPressed: _busy ? null : _editKitchen,
            ),
            IconButton(
              tooltip: t.mealChefStartOver,
              icon: Icon(Icons.restart_alt_rounded, color: luma.textSecondary),
              onPressed: _working != null ? null : _startOver,
            ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: hasMenu ? 1080 : 720),
            child: body,
          ),
        ),
      ),
    );
  }

  /// A segmented bar under the app bar: how far through the questions the
  /// conversation is, and what is being asked now.
  Widget _progress(LumaPalette luma, L t) {
    final steps = _steps;
    final index = _stepIndex;
    final done = _stage == _Stage.menu;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(t.mealChefStepOf(index + 1, steps.length),
                  style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
              Text('  ·  ',
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5)),
              Flexible(
                child: Text(_stepName(t, steps[index]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              for (var i = 0; i < steps.length; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 4,
                    margin: EdgeInsets.only(
                        right: i == steps.length - 1 ? 0 : 4),
                    decoration: BoxDecoration(
                      color: i < index || done
                          ? luma.accent
                          : (i == index
                              ? luma.accent.withValues(alpha: 0.45)
                              : luma.border),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String? _phaseLabel(L t) => switch (_planner?.phase) {
        ChefPhase.deals => t.mealChefFindingDeals,
        ChefPhase.recipes when _stores.isNotEmpty => t.mealChefFindingRecipes,
        ChefPhase.recipes || ChefPhase.choosing => t.mealChefChoosing,
        ChefPhase.cooking => t.mealChefWritingRecipes,
        _ => null,
      };

  Widget _chat(LumaPalette luma, L t) {
    final items = <Widget>[const _Intro()];
    final busy = _phaseLabel(t);
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      final next = i + 1 < _messages.length ? _messages[i + 1] : null;
      final lastOfRun =
          m.user || (next == null ? busy == null : next.user);
      items.add(_Appear(
          key: ValueKey('msg$i'),
          child: _Bubble(msg: m, showAvatar: lastOfRun, tight: !lastOfRun)));
    }
    if (busy != null) {
      items.add(_Appear(
          key: ValueKey('busy${_messages.length}'),
          child: _TypingBubble(label: busy)));
    }
    if (_stage == _Stage.kitchen) {
      items.add(_Appear(
        key: const ValueKey('kitchen'),
        child: Padding(
          padding: const EdgeInsets.only(left: 40, bottom: 12),
          child: KitchenPicker(
            selected: _kitchen,
            onChanged: (k) => setState(() => _kitchen = k),
          ),
        ),
      ));
    }
    final chips = _quickReplies(t);
    if (chips.isNotEmpty) {
      items.add(_Appear(
        key: ValueKey('chips${_messages.length}'),
        child: Padding(
          padding: const EdgeInsets.only(left: 40, top: 2, bottom: 8),
          child: Wrap(spacing: 8, runSpacing: 8, children: chips),
        ),
      ));
    }
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: items,
    );
  }

  /// The finished menu. The questions make room for one line that sums up
  /// the answers.
  Widget _menu(LumaPalette luma, L t) {
    final planner = _planner!;
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        Text(
            [
              t.recipeServingsCount(_people),
              if (_allergies.isNotEmpty) _allergies,
              for (final s in kMealChefStores.keys)
                if (_stores.contains(s)) kMealChefStores[s]!,
              if (_useDeals == true) t.mealChefStepDeals,
              if (_notes.isNotEmpty) _notes,
            ].join('  ·  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 12.5)),
        const SizedBox(height: 14),
        if (planner.message.isNotEmpty) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _ChefAvatar(),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SelectableText(planner.message,
                      style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14.5,
                          height: 1.45)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        ChefMenuView(
          planner: planner,
          selected: _selected,
          onSelect: (i) => setState(() => _selected = i),
          onSwap: (i) {
            setState(() => _selected = i);
            _change(swap: {i});
          },
          onRetry: planner.retry,
          onPickStart: _pickStart,
        ),
      ],
    );
  }

  /// What can be done with the menu, always in reach below it.
  Widget _actions(LumaPalette luma, L t) {
    final planner = _planner!;
    final ready = !_busy && planner.complete;
    final many = planner.menu.length > 1;
    final busy = _working ?? _phaseLabel(t);
    final notice = _notice;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (busy != null)
            _TypingBubble(label: busy)
          else if (notice != null)
            Align(
              alignment: Alignment.centerLeft,
              child: _Bubble(msg: notice),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(
                  label: t.mealChefAddToPlanner,
                  primary: !_isPlanned,
                  selected: _isPlanned,
                  icon: Icons.calendar_month_rounded,
                  onTap: ready ? _addToPlanner : null),
              _Chip(
                  label: t.mealChefMakeList,
                  icon: Icons.local_grocery_store_rounded,
                  onTap: ready ? _makeGroceryList : null),
              _Chip(
                  label: many ? t.mealChefSaveRecipes : t.mealChefSaveRecipe,
                  selected: _allSaved && planner.complete,
                  icon: Icons.bookmark_add_outlined,
                  onTap: ready ? _saveRecipes : null),
              _Chip(
                  label: many ? t.mealChefAnotherMenu : t.mealChefAnother,
                  icon: Icons.shuffle_rounded,
                  onTap: _busy
                      ? null
                      : () => _change(swap: {
                            for (var i = 0; i < planner.menu.length; i++) i,
                          })),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _quickReplies(L t) {
    if (_busy) return const [];
    final chips = <Widget>[];
    switch (_stage) {
      case _Stage.days:
        for (var n = 1; n <= kMealChefMaxDays; n++) {
          chips.add(_Chip(
              label: _daysLabel(t, n),
              primary: n == kMealChefMaxDays,
              onTap: () => _answerDays(n)));
        }
      case _Stage.kitchen:
        chips.add(_Chip(
          label: t.mealChefContinue,
          primary: true,
          icon: Icons.arrow_forward_rounded,
          onTap: _confirmKitchen,
        ));
      case _Stage.allergies:
        chips.add(_Chip(
            label: t.mealChefNoAllergies,
            onTap: () => _answerAllergies(t.mealChefNoAllergies, '')));
      case _Stage.people:
        for (var n = 1; n <= 6; n++) {
          chips.add(_Chip(label: '$n', onTap: () => _answerPeople(n)));
        }
      case _Stage.deals:
        chips
          ..add(_Chip(
              label: t.mealChefYesDeals, onTap: () => _answerDeals(true)))
          ..add(_Chip(
              label: t.mealChefNoDeals, onTap: () => _answerDeals(false)));
      case _Stage.stores:
        for (final entry in kMealChefStores.entries) {
          chips.add(_Chip(
            label: entry.value,
            selected: _stores.contains(entry.key),
            onTap: () => setState(() {
              if (!_stores.remove(entry.key)) _stores.add(entry.key);
            }),
          ));
        }
        chips.add(_Chip(
          label: t.mealChefContinue,
          primary: true,
          icon: Icons.arrow_forward_rounded,
          onTap: _stores.isEmpty ? null : _confirmStores,
        ));
      case _Stage.notes:
        chips.add(_Chip(
            label: t.mealChefNoNotes,
            onTap: () => _answerNotes(t.mealChefNoNotes, '')));
      case _Stage.failed:
        chips.add(_Chip(
            label: t.mealChefRetry,
            primary: true,
            icon: Icons.refresh_rounded,
            onTap: () => _cook()));
      case _Stage.menu:
        break;
    }
    return chips;
  }

  Widget _inputBar(LumaPalette luma, L t) {
    final enabled = !_busy &&
        (_stage == _Stage.days ||
            _stage == _Stage.allergies ||
            _stage == _Stage.people ||
            _stage == _Stage.notes ||
            (_stage == _Stage.menu && _planner!.menu.isNotEmpty));
    final canSend = enabled && _input.text.trim().isNotEmpty;
    final hint = switch (_stage) {
      _Stage.menu => t.mealChefFeedbackHint,
      _Stage.kitchen ||
      _Stage.deals || _Stage.stores || _Stage.failed => t.mealChefPickAbove,
      _ => t.mealChefInputHint,
    };
    final focused = _focus.hasFocus && enabled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
        decoration: BoxDecoration(
          color: enabled ? luma.surface : luma.background,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: focused ? luma.accent.withValues(alpha: 0.7) : luma.border,
            width: focused ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _focus,
                enabled: enabled,
                maxLength: 600,
                minLines: 1,
                maxLines: 4,
                keyboardType: _stage == _Stage.people || _stage == _Stage.days
                    ? TextInputType.number
                    : TextInputType.text,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submitText(),
                style: TextStyle(color: luma.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(color: luma.textMuted, fontSize: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  counterText: '',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Tooltip(
                message: t.mealChefSend,
                child: MouseRegion(
                  cursor: canSend
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: GestureDetector(
                    onTap: canSend ? _submitText : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: canSend ? luma.accent : luma.surfaceHover,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.arrow_upward_rounded,
                          size: 20,
                          color: canSend ? luma.onAccent : luma.textMuted),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fades and lifts a chat item in the first time it is built.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
            offset: Offset(0, 8 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/// The header at the top of the conversation: what the chef does and what
/// it costs.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 26),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [luma.accent, luma.accent.withValues(alpha: 0.65)],
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: luma.accent.withValues(alpha: 0.35),
                  blurRadius: 22,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(Icons.restaurant_menu_rounded,
                size: 28, color: luma.onAccent),
          ),
          const SizedBox(height: 14),
          Text(t.mealChefIntroTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(t.mealChefIntroBody,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: luma.textSecondary, fontSize: 13, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg, this.showAvatar = true, this.tight = false});
  final _Msg msg;

  /// Only the last of several bot messages in a row carries the avatar.
  final bool showAvatar;

  /// Pulls the next bubble of the same run closer.
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final user = msg.user;
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 520),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: user
            ? luma.accent
            : (msg.error
                ? luma.danger.withValues(alpha: 0.1)
                : luma.surface),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(user || !showAvatar ? 16 : 5),
          bottomRight: Radius.circular(user ? 5 : 16),
        ),
        border: user
            ? null
            : Border.all(
                color: msg.error
                    ? luma.danger.withValues(alpha: 0.4)
                    : luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (msg.error) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.error_outline_rounded,
                  size: 16, color: luma.danger),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: SelectableText(msg.text,
                style: TextStyle(
                    color: user
                        ? luma.onAccent
                        : (msg.error ? luma.danger : luma.textPrimary),
                    fontSize: 14,
                    height: 1.4)),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: tight ? 4 : 12, left: user ? 48 : 0),
      child: Row(
        mainAxisAlignment:
            user ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!user) ...[
            showAvatar ? const _ChefAvatar() : const SizedBox(width: 30),
            const SizedBox(width: 10),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

class _ChefAvatar extends StatelessWidget {
  const _ChefAvatar();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [luma.accent, luma.accent.withValues(alpha: 0.65)],
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(Icons.auto_awesome_rounded, size: 15, color: luma.onAccent),
    );
  }
}

/// Three pulsing dots and what the chef is busy with.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble({required this.label});
  final String label;

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const _ChefAvatar(),
          const SizedBox(width: 10),
          Flexible(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: luma.surface,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(5),
                  bottomRight: Radius.circular(16),
                ),
                border: Border.all(color: luma.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 3; i++) _dot(luma, i),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(widget.label,
                        style: TextStyle(
                            color: luma.textSecondary, fontSize: 13)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(LumaPalette luma, int i) {
    final phase = (_pulse.value - i * 0.18) % 1.0;
    final lift = phase < 0.5 ? math.sin(phase * 2 * math.pi) : 0.0;
    return Container(
      width: 6,
      height: 6,
      margin: EdgeInsets.only(right: i == 2 ? 0 : 4, bottom: 3 * lift),
      decoration: BoxDecoration(
        color: luma.accent.withValues(alpha: 0.4 + 0.6 * lift),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _Chip extends StatefulWidget {
  const _Chip({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.primary = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool primary;
  final IconData? icon;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = widget.onTap != null;
    final primary = widget.primary;
    final selected = widget.selected;
    final fg = !enabled
        ? luma.textMuted
        : (primary
            ? luma.onAccent
            : (selected ? luma.accent : luma.textPrimary));
    final bg = !enabled
        ? luma.surface
        : (primary
            ? (_hover ? luma.accentHover : luma.accent)
            : (selected
                ? luma.accentSubtle
                : (_hover ? luma.surfaceHover : luma.surface)));
    final border = !enabled
        ? luma.border
        : (primary || selected
            ? luma.accent
            : (_hover ? luma.accent.withValues(alpha: 0.5) : luma.border));
    final icon = selected && !primary ? Icons.check_rounded : widget.icon;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              Text(widget.label,
                  style: TextStyle(
                      color: fg, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
