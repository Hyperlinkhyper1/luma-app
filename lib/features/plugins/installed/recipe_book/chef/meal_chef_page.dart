import 'dart:io';
import 'dart:math' as math;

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
import '../recipe_widgets.dart';
import 'meal_chef_api.dart';
import 'meal_chef_groceries.dart';
import 'meal_chef_models.dart';

/// Opens the meal chef: a chat where Nebula plans a meal from a few
/// questions. [day] is the planner day the meal is offered for first.
Future<void> showMealChef(BuildContext context, RecipeBookController controller,
    {DateTime? day}) {
  return Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => MealChefPage(controller: controller, initialDay: day),
  ));
}

enum _Stage { allergies, people, deals, stores, notes, cooking, failed, meal }

class _Msg {
  const _Msg.bot(this.text, {this.error = false})
      : user = false,
        meal = null;
  const _Msg.user(this.text)
      : user = true,
        error = false,
        meal = null;
  const _Msg.meal(ChefMeal this.meal)
      : text = '',
        user = false,
        error = false;

  final String text;
  final bool user;
  final bool error;
  final ChefMeal? meal;
}

class MealChefPage extends StatefulWidget {
  const MealChefPage({super.key, required this.controller, this.initialDay});

  final RecipeBookController controller;
  final DateTime? initialDay;

  @override
  State<MealChefPage> createState() => _MealChefPageState();
}

class _MealChefPageState extends State<MealChefPage> {
  final _messages = <_Msg>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  _Stage _stage = _Stage.allergies;
  String? _busyLabel;
  bool? _inNetherlands;

  String _allergies = '';
  int _people = 2;
  bool? _useDeals;
  final Set<String> _stores = {};
  String _notes = '';
  final List<String> _feedback = [];
  List<RemoteProduct>? _deals;

  ChefMeal? _meal;
  LocalRecipe? _savedRecipe;
  bool _groceryPending = false;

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
      _messages.add(_Msg.bot(t.mealChefGreeting));
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _busy => _busyLabel != null;

  MealChefAnswers get _answers => MealChefAnswers(
        allergies: _allergies,
        people: _people,
        useDeals: _useDeals,
        stores: _stores.toList(),
        notes: _notes,
      );

  void _say(_Msg msg) {
    setState(() => _messages.add(msg));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void _startOver() {
    final t = L.of(context);
    setState(() {
      _messages
        ..clear()
        ..add(_Msg.bot(t.mealChefGreeting));
      _stage = _Stage.allergies;
      _allergies = '';
      _people = 2;
      _useDeals = null;
      _stores.clear();
      _notes = '';
      _feedback.clear();
      _deals = null;
      _meal = null;
      _savedRecipe = null;
      _groceryPending = false;
      _input.clear();
    });
  }

  // ---- The questions ------------------------------------------------------

  void _submitText() {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    final t = L.of(context);
    switch (_stage) {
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
      case _Stage.meal:
        _input.clear();
        _requestChange(text, text);
      default:
        break;
    }
  }

  void _answerAllergies(String shown, String value) {
    _say(_Msg.user(shown));
    _allergies = value;
    _stage = _Stage.people;
    _say(_Msg.bot(L.of(context).mealChefAskPeople));
  }

  void _answerPeople(int people) {
    final t = L.of(context);
    _say(_Msg.user('$people'));
    _people = people;
    if (_inNetherlands == true) {
      _stage = _Stage.deals;
      _say(_Msg.bot(t.mealChefAskDeals));
    } else {
      _stage = _Stage.notes;
      _say(_Msg.bot(t.mealChefAskNotes));
    }
  }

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

  void _requestChange(String shown, String feedback) {
    _say(_Msg.user(shown));
    _feedback.add(feedback);
    if (_feedback.length > 5) _feedback.removeAt(0);
    _cook(changing: true);
  }

  // ---- Cooking ------------------------------------------------------------

  Future<void> _cook({bool changing = false}) async {
    final t = L.of(context);
    final sync = SyncScope.of(context);
    final groceries = _groceriesApi();
    setState(() => _stage = _Stage.cooking);
    if (_useDeals == true && _deals == null && groceries != null) {
      setState(() => _busyLabel = t.mealChefFindingDeals);
      _deals = await fetchMealChefDeals(groceries, _stores.toList());
      if (!mounted) return;
    }
    setState(() => _busyLabel = t.mealChefCooking);
    final serverUrl = sync.serverUrl;
    if (!sync.serverReady || serverUrl == null) {
      setState(() {
        _busyLabel = null;
        _stage = _meal != null ? _Stage.meal : _Stage.failed;
      });
      _say(_Msg.bot(t.mealChefSignInError, error: true));
      return;
    }
    final api = MealChefApi(serverUrl, token: sync.authToken);
    try {
      final meal = await api.plan(
        MealChefApi.requestBody(
          answers: _answers,
          language: t.localeName,
          deals: _deals ?? const [],
          previous: changing ? _meal : null,
          feedback: changing ? _feedback : const [],
        ),
        signIn: t.mealChefSignInError,
        unreachable: t.mealChefUnreachable,
      );
      if (!mounted) return;
      setState(() {
        _busyLabel = null;
        _meal = meal;
        _savedRecipe = null;
        _groceryPending = true;
        _stage = _Stage.meal;
      });
      if (meal.message.isNotEmpty) _say(_Msg.bot(meal.message));
      _say(_Msg.meal(meal));
      _say(_Msg.bot(t.mealChefAskGroceries));
    } on MealChefException catch (e) {
      if (!mounted) return;
      if (changing && _feedback.isNotEmpty) _feedback.removeLast();
      setState(() {
        _busyLabel = null;
        _stage = _meal != null ? _Stage.meal : _Stage.failed;
      });
      _say(_Msg.bot(e.message, error: true));
    } finally {
      api.close();
    }
  }

  GroceriesApi? _groceriesApi() =>
      context.getInheritedWidgetOfExactType<GroceriesApiScope>()?.notifier;

  GroceriesRepository? _groceriesRepository() =>
      context.getInheritedWidgetOfExactType<GroceriesScope>()?.repository;

  // ---- After the meal -----------------------------------------------------

  Future<LocalRecipe?> _ensureSaved() async {
    final meal = _meal;
    if (meal == null) return null;
    if (_savedRecipe case final saved?) return saved;
    final now = DateTime.now();
    final recipe =
        meal.toLocalRecipe('chef_${now.microsecondsSinceEpoch}', now);
    await widget.controller.addLocalRecipe(recipe);
    _savedRecipe = recipe;
    return recipe;
  }

  Future<void> _saveRecipe() async {
    final t = L.of(context);
    final already = _savedRecipe != null;
    await _ensureSaved();
    if (!mounted || already) return;
    _say(_Msg.bot(t.mealChefSaved));
  }

  Future<void> _addToPlanner() async {
    final t = L.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = widget.initialDay ?? today;
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final recipe = await _ensureSaved();
    if (recipe == null) return;
    await widget.controller.addLocalToPlan(date, recipe);
    if (!mounted) return;
    _say(_Msg.bot(t.mealChefPlanned(
        DateFormat('EEEE d MMMM', t.localeName).format(date))));
  }

  void _skipGroceries() {
    final t = L.of(context);
    setState(() => _groceryPending = false);
    _say(_Msg.user(t.mealChefNoList));
    _say(_Msg.bot(t.mealChefAfterMeal));
  }

  Future<void> _makeGroceryList() async {
    final t = L.of(context);
    final meal = _meal;
    final api = _groceriesApi();
    final repository = _groceriesRepository();
    final plugins = PluginScope.of(context);
    if (meal == null || api == null || repository == null) return;
    setState(() {
      _groceryPending = false;
      _busyLabel = t.mealChefBuildingList;
    });
    _say(_Msg.user(t.mealChefMakeList));
    final result = await buildMealChefGroceryList(
      repository: repository,
      api: api,
      meal: meal,
      stores: _stores.toList(),
      deals: _deals ?? const [],
      preferDeals: _useDeals == true,
    );
    final installed = await plugins.isInstalled('groceries-list');
    if (!mounted) return;
    setState(() => _busyLabel = null);
    if (result.listId == null) {
      _say(_Msg.bot(t.mealChefListFailed, error: true));
      return;
    }
    _say(_Msg.bot(t.mealChefListCreated(result.added, meal.title)));
    if (result.missing.isNotEmpty) {
      _say(_Msg.bot(t.mealChefListMissing(result.missing.join(', '))));
    }
    if (!installed) _say(_Msg.bot(t.mealChefListInstallHint));
    _say(_Msg.bot(t.mealChefAfterMeal));
  }

  // ---- UI -----------------------------------------------------------------

  /// The questions this conversation asks, in order, ending with the meal.
  /// The two deal questions only exist for Dutch shoppers.
  List<_Stage> get _steps => [
        _Stage.allergies,
        _Stage.people,
        if (_inNetherlands == true) ...[_Stage.deals, _Stage.stores],
        _Stage.notes,
        _Stage.meal,
      ];

  int get _stepIndex => switch (_stage) {
        _Stage.cooking || _Stage.failed || _Stage.meal => _steps.length - 1,
        final s => _steps.indexOf(s),
      };

  String _stepName(L t, _Stage s) => switch (s) {
        _Stage.allergies => t.mealChefStepAllergies,
        _Stage.people => t.mealChefStepPeople,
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
          _progress(luma, t),
          Expanded(child: _chat(luma, t)),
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
          if (paid && sync.serverReady)
            IconButton(
              tooltip: t.mealChefStartOver,
              icon: Icon(Icons.restart_alt_rounded, color: luma.textSecondary),
              onPressed: _busy ? null : _startOver,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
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
    final done = _stage == _Stage.meal;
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

  Widget _chat(LumaPalette luma, L t) {
    final items = <Widget>[const _Intro()];
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      final next = i + 1 < _messages.length ? _messages[i + 1] : null;
      final Widget child;
      if (m.meal != null) {
        child = _MealCard(meal: m.meal!);
      } else {
        final lastOfRun = m.user ||
            (next == null ? !_busy : next.user);
        child = _Bubble(msg: m, showAvatar: lastOfRun, tight: !lastOfRun);
      }
      items.add(_Appear(key: ValueKey('msg$i'), child: child));
    }
    if (_busyLabel != null) {
      items.add(_Appear(
          key: ValueKey('busy${_messages.length}'),
          child: _TypingBubble(label: _busyLabel!)));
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

  List<Widget> _quickReplies(L t) {
    if (_busy) return const [];
    final chips = <Widget>[];
    switch (_stage) {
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
      case _Stage.meal:
        if (_groceryPending) {
          chips
            ..add(_Chip(
                label: t.mealChefMakeList,
                primary: true,
                icon: Icons.local_grocery_store_rounded,
                onTap: _makeGroceryList))
            ..add(_Chip(label: t.mealChefNoList, onTap: _skipGroceries));
        }
        chips
          ..add(_Chip(
              label: t.mealChefAddToPlanner,
              icon: Icons.calendar_month_rounded,
              onTap: _addToPlanner))
          ..add(_Chip(
              label: t.mealChefSaveRecipe,
              selected: _savedRecipe != null,
              icon: Icons.bookmark_add_outlined,
              onTap: _saveRecipe))
          ..add(_Chip(
              label: t.mealChefAnother,
              icon: Icons.casino_outlined,
              onTap: () =>
                  _requestChange(t.mealChefAnother, t.mealChefAnotherFeedback)));
      case _Stage.cooking:
        break;
    }
    return chips;
  }

  Widget _inputBar(LumaPalette luma, L t) {
    final enabled = !_busy &&
        (_stage == _Stage.allergies ||
            _stage == _Stage.people ||
            _stage == _Stage.notes ||
            _stage == _Stage.meal);
    final canSend = enabled && _input.text.trim().isNotEmpty;
    final hint = switch (_stage) {
      _Stage.meal => t.mealChefFeedbackHint,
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
                keyboardType: _stage == _Stage.people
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

class _MealCard extends StatelessWidget {
  const _MealCard({required this.meal});
  final ChefMeal meal;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final color = recipeCategoryColor(meal.category, luma);
    return Container(
      margin: const EdgeInsets.only(bottom: 14, left: 40),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.16),
                  color.withValues(alpha: 0),
                ],
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LumaIconBadge(
                    icon: recipeCategoryIcon(meal.category),
                    color: color,
                    size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meal.title,
                          style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 18,
                              height: 1.25,
                              fontWeight: FontWeight.w800)),
                      if (meal.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(meal.description,
                            style: TextStyle(
                                color: luma.textSecondary,
                                fontSize: 13,
                                height: 1.4)),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _pill(luma, localizedRecipeCategory(t, meal.category),
                              color),
                          if (meal.totalMinutes > 0)
                            _pill(luma, formatRecipeTime(meal.totalMinutes, t),
                                luma.textSecondary,
                                icon: Icons.schedule_rounded),
                          _pill(luma, t.recipeServingsCount(meal.servings),
                              luma.textSecondary,
                              icon: Icons.people_alt_outlined),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (meal.allergyNote.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: luma.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: luma.warning.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.health_and_safety_outlined,
                            size: 16, color: luma.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(meal.allergyNote,
                              style: TextStyle(
                                  color: luma.textPrimary,
                                  fontSize: 12.5,
                                  height: 1.35)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                _heading(luma, t.mealChefIngredients, meal.ingredients.length),
                const SizedBox(height: 8),
                LayoutBuilder(builder: (context, constraints) {
                  final rows = [
                    for (final i in meal.ingredients) _ingredientRow(luma, t, i),
                  ];
                  if (constraints.maxWidth < 500) {
                    return Column(children: rows);
                  }
                  final half = (constraints.maxWidth - 20) / 2;
                  return Wrap(
                    spacing: 20,
                    children: [
                      for (final r in rows) SizedBox(width: half, child: r),
                    ],
                  );
                }),
                const SizedBox(height: 10),
                Divider(height: 1, color: luma.border),
                const SizedBox(height: 14),
                _heading(luma, t.mealChefSteps, meal.steps.length),
                const SizedBox(height: 10),
                for (final (index, step) in meal.steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: luma.accentSubtle,
                            shape: BoxShape.circle,
                          ),
                          child: Text('${index + 1}',
                              style: TextStyle(
                                  color: luma.accent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(step,
                                style: TextStyle(
                                    color: luma.textPrimary,
                                    fontSize: 13.5,
                                    height: 1.45)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(LumaPalette luma, String text, int count) => Row(
        children: [
          Text(text.toUpperCase(),
              style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 11,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: luma.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: luma.border),
            ),
            child: Text('$count',
                style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      );

  Widget _pill(LumaPalette luma, String text, Color color, {IconData? icon}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
            ],
            Text(text,
                style: TextStyle(
                    color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Widget _ingredientRow(LumaPalette luma, L t, ChefIngredient i) {
    final unit = i.unit.isEmpty ? '' : localizedRecipeUnit(t, i.unit);
    final quantity = [i.amount, unit].where((s) => s.isNotEmpty).join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: i.pantry ? luma.textMuted : luma.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          if (quantity.isNotEmpty) ...[
            Text(quantity,
                style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(i.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: i.pantry ? luma.textSecondary : luma.textPrimary,
                    fontSize: 13.5)),
          ),
          if (i.fromDeal)
            _tag(luma, t.mealChefOnSale, luma.success)
          else if (i.pantry)
            _tag(luma, t.mealChefPantry, luma.textMuted),
        ],
      ),
    );
  }

  Widget _tag(LumaPalette luma, String text, Color color) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
      );
}
