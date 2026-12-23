import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../finance/fx_service.dart';
import '../finance/logic/money.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme_style.dart';
import 'pricing_currency.dart';

/// Access codes that unlock paid plans without billing. Only the SHA-256
/// hash is kept in source so the codes aren't sitting in plain text — see
/// [SettingsController.redeemPlanCode]. Each redemption grants the mapped
/// plan for [SettingsController.planCodeDurationDays] days before the user
/// is bumped back to Core.
const Map<String, String> _kPlanCodeHashes = {
  '485f3bb7ac90f976fa41d61715313e92ab62db7aed502d4f197e0c61e32ab749': 'orbit',
  'fa28c62aa8e08a2e98cccdff56f36c3ffed110c37355240d44429e538f9b649b': 'nova',
};

/// Which destination the app opens on when launched.
enum StartScreen { home, converter, finance }

/// Which plugins open without luma's top and side bar around them.
enum FullScreenPlugins { off, on, selected }

/// The app-wide language preference. `system` follows the OS locale,
/// falling back to English (the template/default) when unsupported.
enum AppLanguage { system, english, dutch, chinese, spanish, french }

/// Maps [AppLanguage] to a [Locale], or null for `system` (let MaterialApp
/// resolve from the platform).
Locale? localeForLanguage(AppLanguage lang) => switch (lang) {
  AppLanguage.english => const Locale('en'),
  AppLanguage.dutch => const Locale('nl'),
  AppLanguage.chinese => const Locale('zh'),
  AppLanguage.spanish => const Locale('es'),
  AppLanguage.french => const Locale('fr'),
  AppLanguage.system => null,
};

/// A selectable accent color. A null [seed] keeps luma's default lavender.
class AccentPreset {
  const AccentPreset(this.id, this.seed);

  /// Stable English identifier, never shown to the user.
  final String id;
  final Color? seed;

  String label(L t) => switch (id) {
    'Indigo' => t.settingsAccentIndigo,
    'Ocean' => t.settingsAccentOcean,
    'Teal' => t.settingsAccentTeal,
    'Forest' => t.settingsAccentForest,
    'Amber' => t.settingsAccentAmber,
    'Coral' => t.settingsAccentCoral,
    'Rose' => t.settingsAccentRose,
    _ => t.settingsAccentLavender,
  };
}

/// The palette the user can pick from in Settings. The first entry is the
/// built-in lavender (no override), the rest recolor the accent family.
const List<AccentPreset> kAccentPresets = [
  AccentPreset('Lavender', null),
  AccentPreset('Indigo', Color(0xFF6C7DF0)),
  AccentPreset('Ocean', Color(0xFF3D8BEF)),
  AccentPreset('Teal', Color(0xFF1FB6A6)),
  AccentPreset('Forest', Color(0xFF45B36B)),
  AccentPreset('Amber', Color(0xFFE0A431)),
  AccentPreset('Coral', Color(0xFFF0744E)),
  AccentPreset('Rose', Color(0xFFEC6A8B)),
];

/// App-wide preferences. Mutations notify listeners and are persisted to a
/// small JSON file (best-effort — failures never break the app).
class SettingsController extends ChangeNotifier {
  SettingsController._({
    required ThemeMode themeMode,
    required LumaThemeStyle themeStyle,
    required int accentIndex,
    required StartScreen startScreen,
    required AppLanguage appLanguage,
    required bool hideAmounts,
    required PricingCurrency? pricingCurrency,
    required int? monthlySpendCapCents,
    required Map<PricingCurrency, double> pricingRates,
    required String? lockPasswordHash,
    required String? avatarPath,
    required String selectedPlanId,
    required String? planExpiresAt,
    required String adminPlanId,
    required String? paidSince,
    required int aiCallsToday,
    required String? aiCallsResetDate,
    required String aiProviderId,
    required String aiMode,
    String pictureTier = 'standard',
    String assistantEffort = 'medium',
    bool ultraReasoning = false,
    bool assistantSpeaks = true,
    Map<String, String> aiModels = const {},
    Map<String, List<String>> savedAiModels = const {},
    required Map<String, int> modelUsage,
    required List<String> navOrder,
    required List<String> visitedCountries,
    List<String> seenPromoModels = const [],
    required bool useAmericanGpaScale,
    bool noAi = false,
    Set<String> removedBuiltIns = const {},
    FullScreenPlugins fullScreenPlugins = FullScreenPlugins.off,
    Set<String> fullScreenPluginIds = const {},
    required bool includeCs2InInvestments,
    bool trackBackendAiUsage = false,
    Map<String, Object?> noteView = const {},
    required File? file,
  }) : _themeMode = themeMode,
       _themeStyle = themeStyle,
       _accentIndex = accentIndex,
       _startScreen = startScreen,
       _appLanguage = appLanguage,
       _hideAmounts = hideAmounts,
       _pricingCurrency = pricingCurrency,
       _monthlySpendCapCents = monthlySpendCapCents,
       _pricingRates = pricingRates,
       _lockPasswordHash = lockPasswordHash,
       _avatarPath = avatarPath,
       _selectedPlanId = selectedPlanId,
       _planExpiresAt = planExpiresAt,
       _adminPlanId = adminPlanId,
       _paidSince = paidSince,
       _aiCallsToday = aiCallsToday,
       _aiCallsResetDate = aiCallsResetDate,
       _aiProviderId = aiProviderId,
       _aiMode = aiMode,
       _pictureTier = pictureTier,
       _assistantEffort = assistantEffort,
       _ultraReasoning = ultraReasoning,
       _assistantSpeaks = assistantSpeaks,
       _aiModels = aiModels,
       _savedAiModels = savedAiModels,
       _modelUsage = modelUsage,
       _navOrder = navOrder,
       _visitedCountries = visitedCountries,
       _seenPromoModels = seenPromoModels,
       _useAmericanGpaScale = useAmericanGpaScale,
       _noAi = noAi,
       _removedBuiltIns = removedBuiltIns,
       _fullScreenPlugins = fullScreenPlugins,
       _fullScreenPluginIds = fullScreenPluginIds,
       _includeCs2InInvestments = includeCs2InInvestments,
       _trackBackendAiUsage = trackBackendAiUsage,
       _noteView = noteView,
       _file = file;

  // These fields are deliberately assigned in the initializer list (rather than
  // via initializing formals) so the constructor exposes clean public names.
  // ignore_for_file: prefer_initializing_formals

  ThemeMode _themeMode;

  /// The style the user picked. Read [themeStyle] rather than this field —
  /// a paid style stays stored here while the plan lapses, so it comes back
  /// on its own when they resubscribe.
  LumaThemeStyle _themeStyle;
  int _accentIndex;
  StartScreen _startScreen;
  AppLanguage _appLanguage;
  bool _hideAmounts;
  PricingCurrency? _pricingCurrency;
  int? _monthlySpendCapCents;
  final Map<PricingCurrency, double> _pricingRates;
  bool _disposed = false;
  String? _lockPasswordHash;
  String? _avatarPath;
  String _selectedPlanId;

  /// ISO-8601 timestamp of when a code-redeemed plan reverts to Core, or
  /// null if the current plan doesn't expire (Core, or never redeemed).
  String? _planExpiresAt;

  /// Plan tier granted to this account by an admin on the dashboard (see
  /// Api._adminSetPlan server-side), refreshed from /account on every sync.
  /// Defaults to 'core'. Unlike a code-redeemed plan it never expires, and
  /// the effective plan is the higher of this and [_selectedPlanId] — so an
  /// admin-granted subscription can't be lost by picking the free plan.
  /// Local-only (persisted, not synced): each device learns it from the
  /// server directly.
  String _adminPlanId;

  /// ISO-8601 timestamp of when the current unbroken run on a paid plan
  /// began, or null while on Core. Drives the loyalty rank and the yearly
  /// discount (see lib/account/loyalty.dart); kept current by
  /// [_trackPaidSince] whenever the effective plan changes.
  String? _paidSince;
  int _aiCallsToday;
  String? _aiCallsResetDate;
  String _aiProviderId;
  String _aiMode;
  Map<String, String> _aiModels;
  Map<String, List<String>> _savedAiModels;
  String _pictureTier;
  String _assistantEffort;
  bool _ultraReasoning;
  bool _assistantSpeaks;

  /// Lifetime successful-message count per model, keyed by
  /// `modelUsageKeyFor(...)` (see providers/ai_usage.dart) — e.g.
  /// `"google:smartest"` or `"mistral"`. Local-device-only, like the rest of
  /// the AI provider/key state.
  Map<String, int> _modelUsage;
  List<String> _navOrder;
  List<String> _visitedCountries;
  List<String> _seenPromoModels;
  bool _useAmericanGpaScale;
  bool _noAi;

  /// Built-in sections the user removed from the Plugins page (ids from
  /// `kBuiltInPlugins`). Local to this device, like downloaded plugins.
  Set<String> _removedBuiltIns;

  /// Local to this device, like the plugins themselves: what suits a phone
  /// need not suit a desktop.
  FullScreenPlugins _fullScreenPlugins;
  Set<String> _fullScreenPluginIds;
  bool _includeCs2InInvestments;
  bool _trackBackendAiUsage;
  bool get trackBackendAiUsage => _trackBackendAiUsage;

  void setTrackBackendAiUsage(bool value) {
    if (value == _trackBackendAiUsage) return;
    _trackBackendAiUsage = value;
    _changed();
  }

  /// How the notes editor shows its page (paper colour, layout, zoom, word
  /// count). Local to this device, like a window size, so it is not synced.
  Map<String, Object?> _noteView;
  Map<String, Object?> get noteView => _noteView;

  void setNoteView(Map<String, Object?> value) {
    if (mapEquals(value, _noteView)) return;
    _noteView = Map.unmodifiable(value);
    _changed();
  }

  final File? _file;

  static const _aiDailyCallLimit = 10;

  ThemeMode get themeMode => _themeMode;

  /// The style actually in effect. A paid style the current plan no longer
  /// covers falls back to [LumaThemeStyle.standard] rather than being erased,
  /// so downgrading to Core doesn't cost the user their choice — it's simply
  /// not applied until they're back on Orbit or Nova.
  LumaThemeStyle get themeStyle =>
      themeStyleUnlocked(_themeStyle, selectedPlanId)
      ? _themeStyle
      : LumaThemeStyle.standard;

  /// What the user last picked, unlocked or not. Used by the Settings picker
  /// to keep the locked entry visibly selected.
  LumaThemeStyle get preferredThemeStyle => _themeStyle;

  /// Whether [style] is available on the current plan.
  bool canUseThemeStyle(LumaThemeStyle style) =>
      themeStyleUnlocked(style, selectedPlanId);

  int get accentIndex => _accentIndex;
  StartScreen get startScreen => _startScreen;
  AppLanguage get appLanguage => _appLanguage;

  /// When true, monetary figures on the Home dashboard are masked.
  bool get hideAmounts => _hideAmounts;

  PricingCurrency? get pricingCurrency => _pricingCurrency;

  /// Stored in EUR cents, the same unit as the Finance ledger.
  int? get monthlySpendCapCents => _monthlySpendCapCents;

  FinanceMoney get financeMoney {
    final currency = _pricingCurrency;
    final rate = _pricingRates[currency];
    if (currency == null || rate == null) return const FinanceMoney();
    return FinanceMoney(code: currency.code, eurPerUnit: rate);
  }

  void setPricingCurrency(PricingCurrency? currency) {
    if (currency == _pricingCurrency) return;
    _pricingCurrency = currency;
    _changed();
    unawaited(_refreshPricingRate());
  }

  void setMonthlySpendCapCents(int? cents) {
    final cap = _positiveCents(cents);
    if (cap == _monthlySpendCapCents) return;
    _monthlySpendCapCents = cap;
    _changed();
  }

  Future<void> _refreshPricingRate() async {
    final currency = _pricingCurrency;
    if (currency == null || currency == PricingCurrency.eur) return;
    final rate = await FxService.eurPerUnit(currency.code);
    if (_disposed ||
        rate == null ||
        !rate.isFinite ||
        rate <= 0 ||
        _pricingRates[currency] == rate) {
      return;
    }
    _pricingRates[currency] = rate;
    if (currency == _pricingCurrency) notifyListeners();
    await _persist();
  }

  static int? _positiveCents(Object? value) =>
      value is int && value > 0 ? value : null;

  static Map<PricingCurrency, double> _parsePricingRates(Object? data) => {
    if (data is Map)
      for (final currency in PricingCurrency.values)
        if (data[currency.code] case final num rate)
          if (rate.isFinite && rate > 0) currency: rate.toDouble(),
  };

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The hashed lock PIN, if enabled.
  String? get lockPasswordHash => _lockPasswordHash;

  /// Path to the user's chosen profile picture on disk, if any.
  String? get avatarPath => _avatarPath;

  /// When true, the School plugin's GPA calculator uses the US 4.0 scale
  /// instead of the Dutch 1-10 grading scale, which is the default.
  bool get useAmericanGpaScale => _useAmericanGpaScale;

  /// When true, every AI-powered feature is hidden: the Assistant, the AI
  /// plugins, and the AI buttons inside other pages (see ai_features.dart).
  bool get noAi => _noAi;

  /// Ids of the built-in sections removed on this device.
  Set<String> get removedBuiltIns => _removedBuiltIns;

  /// Removes ([installed] false) or adds back a built-in section.
  void setBuiltInInstalled(String id, bool installed) {
    if (installed != _removedBuiltIns.contains(id)) return;
    _removedBuiltIns = Set.unmodifiable(
      installed
          ? (_removedBuiltIns.toSet()..remove(id))
          : {..._removedBuiltIns, id},
    );
    _changed();
  }

  FullScreenPlugins get fullScreenPlugins => _fullScreenPlugins;

  /// The plugins picked for [FullScreenPlugins.selected]: registry ids and
  /// the built-in ones from `kBuiltInPlugins`. Kept while another mode is on.
  Set<String> get fullScreenPluginIds => _fullScreenPluginIds;

  /// Whether the plugin [id] opens without the top and side bar.
  bool opensFullScreen(String id) => switch (_fullScreenPlugins) {
    FullScreenPlugins.off => false,
    FullScreenPlugins.on => true,
    FullScreenPlugins.selected => _fullScreenPluginIds.contains(id),
  };

  void setFullScreenPlugins(FullScreenPlugins value) {
    if (value == _fullScreenPlugins) return;
    _fullScreenPlugins = value;
    _changed();
  }

  /// Adds the plugin [id] to the picked ones, or takes it out.
  void setPluginFullScreen(String id, bool fullScreen) {
    if (fullScreen == _fullScreenPluginIds.contains(id)) return;
    _fullScreenPluginIds = Set.unmodifiable(
      fullScreen
          ? {..._fullScreenPluginIds, id}
          : (_fullScreenPluginIds.toSet()..remove(id)),
    );
    _changed();
  }

  bool get includeCs2InInvestments => _includeCs2InInvestments;

  /// Number of days a redeemed plan code grants before reverting to Core.
  static const planCodeDurationDays = 30;

  /// No billing exists yet — Orbit/Nova are unlocked only via
  /// [redeemPlanCode] and expire automatically after
  /// [planCodeDurationDays]. Defaults to 'core' (free). An admin-granted
  /// plan ([_adminPlanId]) takes precedence when it's the higher tier, so a
  /// subscription assigned on the dashboard can't be dropped by picking the
  /// free plan locally.
  String get selectedPlanId {
    _rolloverPlanExpiryIfNeeded();
    return _effectivePlanId;
  }

  /// When the current plan reverts to Core, or null if it doesn't expire.
  DateTime? get planExpiresAt {
    _rolloverPlanExpiryIfNeeded();
    // The admin-granted plan never expires; only surface a reversion date
    // when the effective plan is the locally-redeemed one.
    if (_effectivePlanId != _selectedPlanId) return null;
    return _planExpiresAt == null ? null : DateTime.tryParse(_planExpiresAt!);
  }

  /// The higher of the admin-granted and locally-selected tiers. Tiers:
  /// core < orbit < nova. Unknown ids fall back to core.
  String get _effectivePlanId =>
      _tierIndex(_adminPlanId) > _tierIndex(_selectedPlanId)
      ? _adminPlanId
      : _selectedPlanId;

  static int _tierIndex(String id) => switch (id) {
    'nova' => 2,
    'orbit' => 1,
    _ => 0,
  };

  /// Records the plan tier the server has on file for this account, learned
  /// from /account on every sync. Idempotent. Passing null/empty clears it
  /// back to 'core' (covers admin revocation and older servers).
  void setAdminPlan(String? planId) {
    final next = (planId == null || planId.isEmpty) ? 'core' : planId;
    if (next == _adminPlanId) return;
    _adminPlanId = next;
    _changed();
  }

  /// When the current unbroken paid streak began, or null while on Core.
  DateTime? get paidSince {
    _rolloverPlanExpiryIfNeeded();
    final raw = _paidSince;
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// Starts the paid streak the moment the effective plan turns paid and
  /// ends it the moment it falls back to Core, so a lapse resets the loyalty
  /// ladder. Renewing a code before it expires never touches it. Returns
  /// whether anything changed.
  bool _trackPaidSince() {
    final paid = _tierIndex(_effectivePlanId) > 0;
    if (paid && _paidSince == null) {
      _paidSince = DateTime.now().toIso8601String();
      return true;
    }
    if (!paid && _paidSince != null) {
      _paidSince = null;
      return true;
    }
    return false;
  }

  void _rolloverPlanExpiryIfNeeded() {
    final expiresAt = _planExpiresAt;
    if (expiresAt == null) return;
    final parsed = DateTime.tryParse(expiresAt);
    if (parsed != null && DateTime.now().isBefore(parsed)) return;
    _selectedPlanId = 'core';
    _planExpiresAt = null;
    _changed();
  }

  /// Validates [code] against the known plan-code hashes and, if it
  /// matches, switches to the corresponding plan for
  /// [planCodeDurationDays] days. Returns the granted plan id, or null if
  /// the code is invalid.
  String? redeemPlanCode(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;
    final hash = sha256.convert(utf8.encode(trimmed)).toString();
    final planId = _kPlanCodeHashes[hash];
    if (planId == null) return null;
    _selectedPlanId = planId;
    _planExpiresAt = DateTime.now()
        .add(const Duration(days: planCodeDurationDays))
        .toIso8601String();
    _changed();
    return planId;
  }

  /// Which AI provider (`AiProviderId.name`) the Assistant tab talks to.
  /// Local-device-only — each device has its own set of saved API keys, so
  /// this isn't synced (see [exportData]).
  String get aiProviderId => _aiProviderId;

  void setAiProviderId(String id) {
    if (id == _aiProviderId) return;
    _aiProviderId = id;
    _changed();
  }

  /// Which "Luma AI" intelligence mode is selected (`AiMode.name`:
  /// normal/smarter/smartest — shown as Aurora/Nebula/Pulsar). Only
  /// meaningful for the Google provider; like the provider id, this is a
  /// local per-device choice, not synced.
  String get aiMode => _aiMode;

  void setAiMode(String mode) {
    if (mode == _aiMode) return;
    _aiMode = mode;
    _changed();
  }

  /// Which of the operator's two picture models the Assistant's picture
  /// mode draws with: `standard` (cheaper) or `pro`. A local per-device
  /// choice, like [aiMode].
  String get pictureTier => _pictureTier;

  void setPictureTier(String tier) {
    final next = tier == 'pro' ? 'pro' : 'standard';
    if (next == _pictureTier) return;
    _pictureTier = next;
    _changed();
  }

  /// The Assistant's effort level (`AssistantEffort.name`) for Luma AI. A
  /// local per-device choice, like [aiMode]; the server charges for it.
  String get assistantEffort => _assistantEffort;

  void setAssistantEffort(String effort) {
    if (effort == _assistantEffort) return;
    _assistantEffort = effort;
    _changed();
  }

  /// Ultra Reasoning: research, then check and improve the answer over
  /// several rounds at the highest effort.
  bool get ultraReasoning => _ultraReasoning;

  void setUltraReasoning(bool on) {
    if (on == _ultraReasoning) return;
    _ultraReasoning = on;
    _changed();
  }

  /// Whether the live assistant reads its replies aloud on this device.
  bool get assistantSpeaks => _assistantSpeaks;

  void setAssistantSpeaks(bool on) {
    if (on == _assistantSpeaks) return;
    _assistantSpeaks = on;
    _changed();
  }

  /// The selected model for a bring-your-own-key provider, or null to use
  /// its default. Local to this device, like the keys themselves.
  String? aiModelFor(String providerId) => _aiModels[providerId];

  /// Includes the single model already configured by older installs.
  List<String> savedAiModelsFor(String providerId) =>
      {...?_savedAiModels[providerId], ?_aiModels[providerId]}.toList();

  void selectAiModel(String providerId, String model) {
    final value = model.trim();
    if (value.isEmpty) return;
    final modelChanged = _updateAiModel(providerId, value);
    if (_aiProviderId == providerId && !modelChanged) return;
    _aiProviderId = providerId;
    _changed();
  }

  void setAiModel(String providerId, String? model) {
    if (_updateAiModel(providerId, model?.trim() ?? '')) _changed();
  }

  bool _updateAiModel(String providerId, String value) {
    if ((_aiModels[providerId] ?? '') == value) return false;
    _savedAiModels = {
      ..._savedAiModels,
      providerId: {
        ...savedAiModelsFor(providerId),
        if (value.isNotEmpty) value,
      }.toList(),
    };
    _aiModels = Map.of(_aiModels);
    if (value.isEmpty) {
      _aiModels.remove(providerId);
    } else {
      _aiModels[providerId] = value;
    }
    return true;
  }

  /// Lifetime successful-message count per model (see [_modelUsage]).
  Map<String, int> get modelUsage => Map.unmodifiable(_modelUsage);

  /// Records one successful assistant reply from [modelKey] (a
  /// `modelUsageKeyFor(...)` result). Call only after a successful send —
  /// this is a usage stat, not a budget guard.
  void recordModelUsage(String modelKey) {
    _modelUsage = Map.of(_modelUsage)
      ..update(modelKey, (n) => n + 1, ifAbsent: () => 1);
    _changed();
  }

  /// Custom display order of nav-rail items. Each entry is either
  /// `"fixed:<index>"` (one of the six built-in destinations) or
  /// `"plugin:<pluginId>"`. An empty list means the default order.
  List<String> get navOrder => List.unmodifiable(_navOrder);

  void setNavOrder(List<String> order) {
    if (order.length == _navOrder.length && _listEquals(order, _navOrder)) {
      return;
    }
    _navOrder = List.of(order);
    _changed();
  }

  /// Country codes marked as visited on the travel map (Account -> Stats),
  /// matching the codes in `assets/world/world_countries.json`. Kept sorted
  /// so the persisted file and the sync payload don't churn on reordering.
  List<String> get visitedCountries => List.unmodifiable(_visitedCountries);

  /// Marks [code] visited, or unmarks it if it already was.
  void toggleVisitedCountry(String code) {
    final next = List.of(_visitedCountries);
    if (!next.remove(code)) next.add(code);
    setVisitedCountries(next);
  }

  /// Ids of the "Luma Shooting Star" models this device has already
  /// greeted with the arrival animation. Local to this device, so each one
  /// gets its moment here once.
  List<String> get seenPromoModels => List.unmodifiable(_seenPromoModels);

  void markPromoModelsSeen(Iterable<String> ids) {
    final fresh = ids.where((id) => !_seenPromoModels.contains(id)).toSet();
    if (fresh.isEmpty) return;
    final next = [..._seenPromoModels, ...fresh];
    _seenPromoModels = next.length > 50 ? next.sublist(next.length - 50) : next;
    _changed();
  }

  void setVisitedCountries(Iterable<String> codes) {
    final next = codes.toSet().toList()..sort();
    if (next.length == _visitedCountries.length &&
        _listEquals(next, _visitedCountries)) {
      return;
    }
    _visitedCountries = next;
    _changed();
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  /// The accent seed to feed the theme, or null for the default lavender.
  Color? get accentSeed => kAccentPresets[_accentIndex].seed;

  /// The daily cap [aiCallsRemainingToday] counts down from.
  int get aiDailyCallLimit => _aiDailyCallLimit;

  /// How many AI assistant messages remain today, out of [_aiDailyCallLimit].
  /// Resets the counter as a side effect if the stored date has rolled over.
  int get aiCallsRemainingToday {
    _rolloverAiCallsIfNeeded();
    return (_aiDailyCallLimit - _aiCallsToday).clamp(0, _aiDailyCallLimit);
  }

  /// BYOK calls have no Luma-side quota. Kept for older callers.
  bool get canSendAiMessage {
    return true;
  }

  /// Records that an AI assistant message was successfully sent. Call this
  /// only after a successful send — a failed/errored call shouldn't burn the
  /// user's daily budget.
  void recordAiCall() {
    _rolloverAiCallsIfNeeded();
    _aiCallsToday++;
    _changed();
  }

  void _rolloverAiCallsIfNeeded() {
    final today = _todayIso();
    if (_aiCallsResetDate != today) {
      _aiCallsResetDate = today;
      _aiCallsToday = 0;
    }
  }

  static String _todayIso() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  // ---- Mutations ------------------------------------------------------------

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) return;
    _themeMode = mode;
    _changed();
  }

  /// Switches to [style]. Refuses (returning false) when the current plan
  /// doesn't cover it — the picker checks first and shows an upgrade prompt
  /// instead, so this is the backstop rather than the message to the user.
  bool setThemeStyle(LumaThemeStyle style) {
    if (!canUseThemeStyle(style)) return false;
    if (style == _themeStyle) return true;
    _themeStyle = style;
    _changed();
    return true;
  }

  void setAccentIndex(int index) {
    if (index < 0 || index >= kAccentPresets.length || index == _accentIndex) {
      return;
    }
    _accentIndex = index;
    _changed();
  }

  void setStartScreen(StartScreen screen) {
    if (screen == _startScreen) return;
    _startScreen = screen;
    _changed();
  }

  void setAppLanguage(AppLanguage lang) {
    if (lang == _appLanguage) return;
    _appLanguage = lang;
    _changed();
  }

  void setHideAmounts(bool value) {
    if (value == _hideAmounts) return;
    _hideAmounts = value;
    _changed();
  }

  void setLockPasswordHash(String? hash) {
    if (hash == _lockPasswordHash) return;
    _lockPasswordHash = hash;
    _changed();
  }

  void setAvatarPath(String? path) {
    if (path == _avatarPath) return;
    _avatarPath = path;
    _changed();
  }

  /// Stores [png] as the profile picture and points [avatarPath] at it. The
  /// picture itself travels in the always-on "settings" sync collection, so
  /// every device signed in to the account shows the same one.
  Future<void> setAvatarImage(Uint8List png) async {
    setAvatarPath(await storeAvatarFile(png));
  }

  /// Copies [png] into luma's own folder, so moving or deleting the original
  /// doesn't take the profile picture with it. Each photo gets a fresh name
  /// so the image cache never shows the previous one.
  static Future<String> storeAvatarFile(Uint8List png) async {
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'profile'),
    );
    await dir.create(recursive: true);
    final file = File(
      p.join(dir.path, 'avatar_${DateTime.now().millisecondsSinceEpoch}.png'),
    );
    await file.writeAsBytes(png, flush: true);
    await for (final old in dir.list()) {
      if (old is File && old.path != file.path) {
        try {
          await old.delete();
        } on FileSystemException {
          continue;
        }
      }
    }
    return file.path;
  }

  String? _avatarPngBase64() {
    final path = _avatarPath;
    if (path == null) return null;
    try {
      return base64Encode(File(path).readAsBytesSync());
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _importAvatar(Object? encoded) async {
    if (encoded is! String || encoded.isEmpty) {
      _avatarPath = null;
      return;
    }
    final Uint8List png;
    try {
      png = base64Decode(encoded);
    } on FormatException {
      return;
    }
    if (encoded == _avatarPngBase64()) return;
    try {
      _avatarPath = await storeAvatarFile(png);
    } on FileSystemException {
      return;
    } on MissingPlatformDirectoryException {
      return;
    }
  }

  void setUseAmericanGpaScale(bool value) {
    if (value == _useAmericanGpaScale) return;
    _useAmericanGpaScale = value;
    _changed();
  }

  void setNoAi(bool value) {
    if (value == _noAi) return;
    _noAi = value;
    _changed();
  }

  void setIncludeCs2InInvestments(bool value) {
    if (value == _includeCs2InInvestments) return;
    _includeCs2InInvestments = value;
    _changed();
  }

  /// Switches directly to a plan that doesn't require a code (only Core
  /// today). Orbit/Nova must go through [redeemPlanCode].
  void setSelectedPlanId(String id) {
    if (id == _selectedPlanId && _planExpiresAt == null) return;
    _selectedPlanId = id;
    _planExpiresAt = null;
    _changed();
  }

  void resetToDefaults() {
    _themeMode = ThemeMode.dark;
    _themeStyle = LumaThemeStyle.standard;
    _accentIndex = 0;
    _startScreen = StartScreen.home;
    _appLanguage = AppLanguage.system;
    _hideAmounts = false;
    _pricingCurrency = null;
    _monthlySpendCapCents = null;
    _lockPasswordHash = null;
    _avatarPath = null;
    _selectedPlanId = 'core';
    _planExpiresAt = null;
    _aiCallsToday = 0;
    _aiCallsResetDate = null;
    _aiProviderId = 'google';
    _aiMode = 'normal';
    _pictureTier = 'standard';
    _assistantEffort = 'medium';
    _ultraReasoning = false;
    _assistantSpeaks = true;
    _aiModels = const {};
    _savedAiModels = const {};
    _modelUsage = const {};
    _navOrder = const [];
    _visitedCountries = const [];
    _seenPromoModels = const [];
    _useAmericanGpaScale = false;
    _noAi = false;
    _removedBuiltIns = const {};
    _fullScreenPlugins = FullScreenPlugins.off;
    _fullScreenPluginIds = const {};
    _includeCs2InInvestments = true;
    _trackBackendAiUsage = false;
    _noteView = const {};
    _changed();
  }

  void _changed() {
    _trackPaidSince();
    notifyListeners();
    // Persist in the background; a storage hiccup must not block the UI.
    _persist();
  }

  // ---- Sync (always-on collection — see SyncService/main.dart) --------------

  /// Snapshot for the "settings" sync collection. Same shape as [_persist]'s
  /// local file so nothing is lost translating between the two.
  Map<String, Object?> exportData() => {
    'themeMode': _themeMode.name,
    'themeStyle': _themeStyle.name,
    'accentIndex': _accentIndex,
    'startScreen': _startScreen.name,
    'appLanguage': _appLanguage.name,
    'hideAmounts': _hideAmounts,
    'pricingCurrency': _pricingCurrency?.code,
    'monthlySpendCapCents': _monthlySpendCapCents,
    'avatarPng': _avatarPngBase64(),
    'selectedPlanId': _selectedPlanId,
    'planExpiresAt': _planExpiresAt,
    'paidSince': _paidSince,
    'navOrder': _navOrder,
    'visitedCountries': _visitedCountries,
    'useAmericanGpaScale': _useAmericanGpaScale,
    'noAi': _noAi,
    'includeCs2InInvestments': _includeCs2InInvestments,
    'trackBackendAiUsage': _trackBackendAiUsage,
  };

  /// Replaces every preference with a previously exported snapshot.
  Future<void> importData(Object? data) async {
    if (data is! Map<String, dynamic>) return;
    _themeMode = _parseEnum(ThemeMode.values, data['themeMode'], _themeMode);
    _themeStyle = themeStyleFromId(data['themeStyle']);
    _accentIndex = _parseAccentIndex(data['accentIndex']);
    _startScreen = _parseEnum(
      StartScreen.values,
      data['startScreen'],
      _startScreen,
    );
    _appLanguage = _parseEnum(
      AppLanguage.values,
      data['appLanguage'],
      _appLanguage,
    );
    _hideAmounts = data['hideAmounts'] == true;
    final oldCurrency = _pricingCurrency;
    if (data.containsKey('pricingCurrency')) {
      _pricingCurrency = PricingCurrency.fromCode(data['pricingCurrency']);
    }
    if (data.containsKey('monthlySpendCapCents')) {
      _monthlySpendCapCents = _positiveCents(data['monthlySpendCapCents']);
    }
    if (data.containsKey('avatarPng')) {
      await _importAvatar(data['avatarPng']);
    }
    _selectedPlanId = data['selectedPlanId'] as String? ?? 'core';
    _planExpiresAt = data['planExpiresAt'] as String?;
    _paidSince = _earlierTimestamp(_paidSince, data['paidSince'] as String?);
    _trackPaidSince();
    _navOrder = _parseNavOrder(data['navOrder']);
    _visitedCountries = _parseStringList(data['visitedCountries']);
    _useAmericanGpaScale = data['useAmericanGpaScale'] == true;
    _noAi = data['noAi'] == true;
    _includeCs2InInvestments = data['includeCs2InInvestments'] != false;
    _trackBackendAiUsage = data['trackBackendAiUsage'] == true;
    notifyListeners();
    if (oldCurrency != _pricingCurrency) unawaited(_refreshPricingRate());
    await _persist();
  }

  // ---- Persistence ----------------------------------------------------------

  Future<void> _pendingWrite = Future.value();

  Future<void> _persist() {
    if (_file == null) return Future.value();
    return _pendingWrite = _pendingWrite.then((_) => _writeSettings());
  }

  Future<void> _writeSettings() async {
    final file = _file;
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode({
          'themeMode': _themeMode.name,
          'themeStyle': _themeStyle.name,
          'accentIndex': _accentIndex,
          'startScreen': _startScreen.name,
          'appLanguage': _appLanguage.name,
          'hideAmounts': _hideAmounts,
          'pricingCurrency': _pricingCurrency?.code,
          'monthlySpendCapCents': _monthlySpendCapCents,
          'pricingRates': {
            for (final entry in _pricingRates.entries)
              entry.key.code: entry.value,
          },
          'lockPasswordHash': _lockPasswordHash,
          'avatarPath': _avatarPath,
          'selectedPlanId': _selectedPlanId,
          'planExpiresAt': _planExpiresAt,
          // Local-device-only — deliberately not part of exportData/importData
          // (sync): each device learns its admin-granted plan from /account.
          'adminPlanId': _adminPlanId,
          'paidSince': _paidSince,
          'aiCallsToday': _aiCallsToday,
          'aiCallsResetDate': _aiCallsResetDate,
          'aiProviderId': _aiProviderId,
          'aiMode': _aiMode,
          'pictureTier': _pictureTier,
          'assistantEffort': _assistantEffort,
          'ultraReasoning': _ultraReasoning,
          'assistantSpeaks': _assistantSpeaks,
          'aiModels': _aiModels,
          'savedAiModels': _savedAiModels,
          'modelUsage': _modelUsage,
          'trackBackendAiUsage': _trackBackendAiUsage,
          'noteView': _noteView,
          'navOrder': _navOrder,
          'visitedCountries': _visitedCountries,
          'seenPromoModels': _seenPromoModels,
          'useAmericanGpaScale': _useAmericanGpaScale,
          'noAi': _noAi,
          'removedBuiltIns': _removedBuiltIns.toList(),
          'fullScreenPlugins': _fullScreenPlugins.name,
          'fullScreenPluginIds': _fullScreenPluginIds.toList(),
          'includeCs2InInvestments': _includeCs2InInvestments,
        }),
      );
    } catch (_) {
      // Ignore — preferences just won't survive a restart.
    }
  }

  /// Loads saved preferences, falling back to defaults if anything is missing
  /// or the platform has no writable support directory.
  static Future<SettingsController> load() async {
    File? file;
    Map<String, dynamic> data = const {};
    try {
      final dir = await getApplicationSupportDirectory();
      file = File('${dir.path}/luma_settings.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) data = decoded;
      }
    } catch (_) {
      file = null;
    }

    final controller = SettingsController._(
      themeMode: _parseEnum(
        ThemeMode.values,
        data['themeMode'],
        ThemeMode.dark,
      ),
      themeStyle: themeStyleFromId(data['themeStyle']),
      accentIndex: _parseAccentIndex(data['accentIndex']),
      startScreen: _parseEnum(
        StartScreen.values,
        data['startScreen'],
        StartScreen.home,
      ),
      appLanguage: _parseEnum(
        AppLanguage.values,
        data['appLanguage'],
        AppLanguage.system,
      ),
      hideAmounts: data['hideAmounts'] == true,
      pricingCurrency: PricingCurrency.fromCode(data['pricingCurrency']),
      monthlySpendCapCents: _positiveCents(data['monthlySpendCapCents']),
      pricingRates: _parsePricingRates(data['pricingRates']),
      lockPasswordHash: data['lockPasswordHash'] as String?,
      avatarPath: data['avatarPath'] as String?,
      selectedPlanId: data['selectedPlanId'] as String? ?? 'core',
      planExpiresAt: data['planExpiresAt'] as String?,
      adminPlanId: data['adminPlanId'] as String? ?? 'core',
      paidSince: data['paidSince'] as String?,
      aiCallsToday: data['aiCallsToday'] as int? ?? 0,
      aiCallsResetDate: data['aiCallsResetDate'] as String?,
      // Luma Support (mistral) was retired from the pickers; land its
      // former users on Luma AI rather than a provider they can't see.
      aiProviderId: switch (data['aiProviderId'] as String? ?? 'google') {
        'mistral' => 'google',
        final id => id,
      },
      aiMode: data['aiMode'] as String? ?? 'normal',
      pictureTier: data['pictureTier'] == 'pro' ? 'pro' : 'standard',
      assistantEffort: data['assistantEffort'] as String? ?? 'medium',
      ultraReasoning: data['ultraReasoning'] == true,
      assistantSpeaks: data['assistantSpeaks'] != false,
      aiModels: _parseStringMap(data['aiModels']),
      savedAiModels: _parseSavedAiModels(data['savedAiModels']),
      modelUsage: _parseModelUsage(data['modelUsage']),
      navOrder: _parseNavOrder(data['navOrder']),
      visitedCountries: _parseStringList(data['visitedCountries']),
      seenPromoModels: _parseStringList(data['seenPromoModels']),
      useAmericanGpaScale: data['useAmericanGpaScale'] == true,
      noAi: data['noAi'] == true,
      removedBuiltIns: Set.unmodifiable(
        _parseStringList(data['removedBuiltIns']),
      ),
      fullScreenPlugins: _parseEnum(
        FullScreenPlugins.values,
        data['fullScreenPlugins'],
        FullScreenPlugins.off,
      ),
      fullScreenPluginIds: Set.unmodifiable(
        _parseStringList(data['fullScreenPluginIds']),
      ),
      includeCs2InInvestments: data['includeCs2InInvestments'] != false,
      trackBackendAiUsage: data['trackBackendAiUsage'] == true,
      noteView: data['noteView'] is Map
          ? Map<String, Object?>.unmodifiable(
              (data['noteView'] as Map).map((k, v) => MapEntry('$k', v)),
            )
          : const {},
      file: file,
    );
    // An account already on a paid plan before streaks were tracked starts
    // its streak now rather than never.
    if (controller._trackPaidSince()) await controller._persist();
    unawaited(controller._refreshPricingRate());
    return controller;
  }

  /// The earlier of two ISO-8601 timestamps, so merging a synced snapshot
  /// never shortens a paid streak another device has been counting longer.
  static String? _earlierTimestamp(String? a, String? b) {
    final pa = a == null ? null : DateTime.tryParse(a);
    final pb = b == null ? null : DateTime.tryParse(b);
    if (pa == null) return pb == null ? null : b;
    if (pb == null) return a;
    return pb.isBefore(pa) ? b : a;
  }

  static T _parseEnum<T extends Enum>(List<T> values, Object? raw, T fallback) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return fallback;
  }

  static int _parseAccentIndex(Object? raw) {
    if (raw is int && raw >= 0 && raw < kAccentPresets.length) return raw;
    return 0;
  }

  static Map<String, String> _parseStringMap(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  }

  static Map<String, List<String>> _parseSavedAiModels(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is List)
          entry.key as String: {
            for (final model in _parseStringList(entry.value))
              if (model.trim().isNotEmpty) model.trim(),
          }.toList(),
    };
  }

  static Map<String, int> _parseModelUsage(Object? raw) {
    if (raw is Map) {
      final result = <String, int>{};
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is int) {
          result[entry.key as String] = entry.value as int;
        }
      }
      return result;
    }
    return const {};
  }

  static List<String> _parseNavOrder(Object? raw) => _parseStringList(raw);

  static List<String> _parseStringList(Object? raw) {
    if (raw is List) {
      return raw.whereType<String>().toList(growable: true);
    }
    return const [];
  }
}
