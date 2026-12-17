import '../../../../l10n/current_l.dart';
import 'ai_usage_pricing.dart';
import 'ai_usage_source.dart';
import 'data/ai_usage_database.dart';

/// Quick time-range presets shown in the page's filter bar. `all` has no
/// lower bound.
enum AiUsageRangePreset {
  today,
  last7Days,
  last30Days,
  all;

  String get label => switch (this) {
    AiUsageRangePreset.today => currentL.commonToday,
    AiUsageRangePreset.last7Days => currentL.aiUsageRangeLast7Days,
    AiUsageRangePreset.last30Days => currentL.aiUsageRangeLast30Days,
    AiUsageRangePreset.all => currentL.aiUsageRangeAll,
  };
}

/// Resolves [preset] to a `[start, end)` local-time window anchored at [now].
/// A null start means unbounded (used for [AiUsageRangePreset.all]).
(DateTime?, DateTime) resolveAiUsageRange(
  AiUsageRangePreset preset,
  DateTime now,
) {
  final todayStart = DateTime(now.year, now.month, now.day);
  switch (preset) {
    case AiUsageRangePreset.today:
      return (todayStart, now);
    case AiUsageRangePreset.last7Days:
      return (now.subtract(const Duration(days: 7)), now);
    case AiUsageRangePreset.last30Days:
      return (now.subtract(const Duration(days: 30)), now);
    case AiUsageRangePreset.all:
      return (null, now);
  }
}

/// Total usage for one (source, model) pair within a queried range. Keying
/// by the pair — not the model name alone — means same-named models from
/// different sources can never merge, and cost lookups always use the right
/// provider's pricing table.
class ModelUsageTotal {
  const ModelUsageTotal({
    required this.source,
    required this.model,
    required this.turnCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheCreationTokens,
    required this.cost,
    required this.billable,
  });

  final AiUsageSource source;
  final String model;
  final int turnCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;
  final bool billable;

  /// All tokens processed for this model: uncached input + output +
  /// cache reads + cache writes.
  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// One local calendar day's totals, for the daily bar chart. [day] is local
/// midnight. Carries all four token categories separately (not just a
/// combined total) so the chart can stack them and show the real
/// input/output/cache-read/cache-creation split, per day.
class AiDayUsageBucket {
  const AiDayUsageBucket({
    required this.day,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheCreationTokens,
    required this.cost,
  });

  final DateTime day;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;

  /// Same definition as [ModelUsageTotal.totalTokens] — includes
  /// [cacheReadTokens].
  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// Fallback label for turns with no derivable project (currently every
/// Antigravity turn, and any Claude Code/Codex turn with a missing/empty
/// `cwd`) — a real, visible row rather than silently dropped.
String get kUnknownProject => currentL.aiUsageUnknownProject;

/// Total usage for one project (derived from `cwd`, see
/// `ai_usage_project.dart`) within a queried range.
class ProjectUsageTotal {
  const ProjectUsageTotal({
    required this.project,
    required this.turnCount,
    required this.sessionCount,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheReadTokens = 0,
    this.cacheCreationTokens = 0,
    required this.cost,
  });

  final String project;
  final int turnCount;
  final int sessionCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;

  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// Total usage for one session (keyed by (source, sessionId) — see
/// [ModelUsageTotal] for why the pair, not the id alone) within a queried
/// range. Backs the leaderboard-style "longest/priciest session" stats.
class SessionUsageTotal {
  const SessionUsageTotal({
    required this.sessionId,
    required this.source,
    required this.project,
    required this.turnCount,
    required this.start,
    required this.end,
    required this.cost,
  });

  final String sessionId;
  final AiUsageSource source;
  final String? project;
  final int turnCount;

  /// Timestamp of this session's first and last turn — not necessarily
  /// "active" time throughout (a resumed session can have a long idle gap
  /// in the middle), so [duration] is a wall-clock span, not time-on-task.
  final DateTime start;
  final DateTime end;
  final double cost;

  Duration get duration => end.difference(start);
}

/// One local hour-of-day's average activity, for the peak-hours chart.
/// [hour] is 0-23, local time.
class AiHourlyUsageBucket {
  const AiHourlyUsageBucket({
    required this.hour,
    required this.totalTurns,
    required this.avgTurns,
    required this.avgTokens,
  });

  final int hour;
  final int totalTurns;

  /// [totalTurns] divided by the number of distinct local calendar days
  /// present anywhere in the aggregated turns (not the selected range's
  /// full length) — see `aggregateByHour`.
  final double avgTurns;

  /// This hour's average "new tokens" per day (same input + output +
  /// cache-write definition as [ModelUsageTotal.totalTokens]) — what "peak
  /// hours" is actually judged on, since a heavy hour isn't always a
  /// high-turn-count one.
  final double avgTokens;
}

/// Range-wide summary shown in the stat tiles.
class AiUsageTotals {
  const AiUsageTotals({
    required this.turnCount,
    required this.sessionCount,
    required this.totalTokens,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cost,
    required this.hasUnbillable,
  });

  final int turnCount;
  final int sessionCount;

  /// Uncached input and generated output across the range; together with
  /// cache writes they make up [totalTokens].
  final int inputTokens;
  final int outputTokens;

  /// New tokens only (input + output + cache writes) — see
  /// [ModelUsageTotal.totalTokens] for why cache reads are excluded here.
  final int totalTokens;

  /// Cached context re-read across all turns in range — shown as its own
  /// stat rather than folded into [totalTokens]; still factored into
  /// [cost] at the provider's discounted cache-read rate.
  final int cacheReadTokens;
  final double cost;

  /// Whether any turn in range has no resolvable cost at all — outside this
  /// app's pricing tables *and* without a figure from the tool itself (see
  /// [rowHasKnownCost]). Drives the cost tile's "*" footnote.
  final bool hasUnbillable;
}

// Reading year/month/day/hour off a local DateTime, or building one, asks
// the OS for the zone offset every time; on Windows that cost ~20us, which
// across 100k turns was most of a dashboard load. Offsets only change on
// the hour, so each UTC hour is looked up once, and each local day built once.
final Map<int, int> _offsetMsByUtcHour = {};
final Map<int, DateTime> _localDayByKey = {};

int _wallClockMs(DateTime timestamp) {
  final ms = timestamp.millisecondsSinceEpoch;
  final hour = ms ~/ Duration.millisecondsPerHour;
  final offset = _offsetMsByUtcHour.putIfAbsent(
    hour,
    () => DateTime.fromMillisecondsSinceEpoch(hour * Duration.millisecondsPerHour)
        .timeZoneOffset
        .inMilliseconds,
  );
  return ms + offset;
}

/// Local midnight of the calendar day [timestamp] falls on; the same value as
/// `DateTime(local.year, local.month, local.day)`, without the per-call
/// zone lookups.
DateTime localDayOf(DateTime timestamp) {
  final key = _wallClockMs(timestamp) ~/ Duration.millisecondsPerDay;
  return _localDayByKey.putIfAbsent(key, () {
    final wall = DateTime.fromMillisecondsSinceEpoch(
      key * Duration.millisecondsPerDay,
      isUtc: true,
    );
    return DateTime(wall.year, wall.month, wall.day);
  });
}

/// Local hour of day (0-23) of [timestamp].
int localHourOf(DateTime timestamp) =>
    (_wallClockMs(timestamp) % Duration.millisecondsPerDay) ~/
    Duration.millisecondsPerHour;

int _totalTokensFor(AiUsageTurn t) =>
    t.inputTokens + t.outputTokens + t.cacheReadTokens + t.cacheCreationTokens;

final _claudeModel = RegExp(r'(?:^|[/.])claude(?:$|[- .])');
final _claudeAlias = RegExp(
  r'(?:^|/)(?:opus|sonnet|haiku|fable|mythos)(?:$|[- .])',
);

extension on AiUsageTurn {
  static const _openRouterPrefix = 'openrouter/';

  bool get _hasOpenRouterPrefix =>
      model.toLowerCase().startsWith(_openRouterPrefix);

  String? get _openRouterModel {
    if (source == AiUsageSource.openRouter) return model;
    if (source == AiUsageSource.luma ||
        source == AiUsageSource.claudeCode ||
        source == AiUsageSource.opencode ||
        source == AiUsageSource.freebuff) {
      if (_hasOpenRouterPrefix) return model.substring(_openRouterPrefix.length);
    }
    if (source == AiUsageSource.luma && project == 'Add benchmark') {
      // Older imports may identify the benchmark with a different upstream.
      return splitLumaModel(model)?.$2 ?? model;
    }
    if (source == AiUsageSource.claudeCode) {
      final id = model.trim().toLowerCase();
      if (id.isNotEmpty &&
          !id.startsWith('<') &&
          !_claudeModel.hasMatch(id) &&
          !_claudeAlias.hasMatch(id)) {
        return model.trim();
      }
    }
    return null;
  }

  (AiUsageSource, String) get _dashboardModel {
    final routed = _openRouterModel;
    return routed == null ? (source, model) : (AiUsageSource.openRouter, routed);
  }

  (AiUsageSource, String) get _pricingModel {
    final key = _dashboardModel;
    if (key.$1 != AiUsageSource.openRouter ||
        source == AiUsageSource.claudeCode ||
        isBillableModel(key.$1, key.$2)) {
      return key;
    }
    return (source, model);
  }
}

/// Whether this app can put a real number on [t]'s cost — either because
/// the model is in its own pricing table, or because the source tool priced
/// the turn itself (opencode's [AiUsageTurn.reportedCost]). Anything else
/// shows as "n/a" rather than a misleading $0.00.
///
/// A stored `reportedCost` of 0 counts as known: opencode's free models
/// genuinely cost nothing, and saying so is more informative than "n/a".
bool rowHasKnownCost(AiUsageTurn t) {
  if (t.reportedCost != null) return true;
  final (source, model) = t._pricingModel;
  return isBillableModel(source, model);
}

/// This turn's cost in USD, or 0 when neither source of truth applies.
///
/// Luma replies use the provider's reported cost when available, including
/// OpenRouter models reached through the server's configurable mode routes.
/// A reported $0 gives way to [listPricingFor], so a free endpoint with a
/// fixed list price shows that price.
/// Other sources retain their API-equivalent estimates.
/// This app's own pricing table wins for those sources where it has the model, so the same
/// model costs the same whether it was run through Claude Code/Codex or
/// through opencode. The tool's own figure is the fallback, which is what
/// covers every provider outside the anthropic/openai tables — MiniMax,
/// OpenRouter, opencode's gateway and so on.
double costForRow(AiUsageTurn t) {
  final reported = t.reportedCost;
  if (t.source == AiUsageSource.luma &&
      reported != null &&
      (reported > 0 || listPricingFor(t.model) == null)) {
    return reported;
  }
  final (source, model) = t._pricingModel;
  if (isBillableModel(source, model)) {
    return costForTurn(
      source,
      model,
      t.inputTokens,
      t.outputTokens,
      t.cacheReadTokens,
      t.cacheCreationTokens,
    );
  }
  return reported ?? 0;
}

/// Running sums for one bucket of turns.
///
/// Every "totals per X" aggregation in this file needs exactly these six
/// numbers over exactly this set of fields, and the cost expression in
/// particular must not drift between them — so it is written once, here.
class _Bucket {
  int turnCount = 0;
  int inputTokens = 0;
  int outputTokens = 0;
  int cacheReadTokens = 0;
  int cacheCreationTokens = 0;
  double cost = 0;

  /// Whether any turn in this bucket had a cost this app could resolve —
  /// what [ModelUsageTotal.billable] reports, so a bucket priced only by
  /// the tool's own figure still shows its cost instead of "n/a".
  bool knownCost = false;

  void add(AiUsageTurn t) {
    turnCount++;
    inputTokens += t.inputTokens;
    outputTokens += t.outputTokens;
    cacheReadTokens += t.cacheReadTokens;
    cacheCreationTokens += t.cacheCreationTokens;
    cost += costForRow(t);
    if (rowHasKnownCost(t)) knownCost = true;
  }
}

/// Groups [turns] by [keyOf] and sums each group in a single pass, skipping
/// anything [where] rejects.
Map<K, _Bucket> _bucketBy<K>(
  Iterable<AiUsageTurn> turns,
  K Function(AiUsageTurn) keyOf, {
  bool Function(AiUsageTurn)? where,
}) {
  final byKey = <K, _Bucket>{};
  for (final t in turns) {
    if (where != null && !where(t)) continue;
    (byKey[keyOf(t)] ??= _Bucket()).add(t);
  }
  return byKey;
}

/// Totals per (source, model) pair across [turns], sorted by descending
/// token count.
List<ModelUsageTotal> aggregateByModel(Iterable<AiUsageTurn> turns) {
  final totals = [
    for (final e in _bucketBy(turns, (t) => t._dashboardModel).entries)
      ModelUsageTotal(
        source: e.key.$1,
        model: e.key.$2,
        turnCount: e.value.turnCount,
        inputTokens: e.value.inputTokens,
        outputTokens: e.value.outputTokens,
        cacheReadTokens: e.value.cacheReadTokens,
        cacheCreationTokens: e.value.cacheCreationTokens,
        cost: e.value.cost,
        billable: e.value.knownCost,
      ),
  ];
  totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
  return totals;
}

/// Fallback label for an opencode turn whose record carried no provider id.
String get kUnknownProvider => currentL.aiUsageUnknownProvider;

/// Total usage routed through one underlying provider, for opencode turns.
class ProviderUsageTotal {
  const ProviderUsageTotal({
    required this.provider,
    required this.turnCount,
    required this.modelCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheCreationTokens,
    required this.cost,
    required this.billable,
  });

  /// The `providerID` half of the stored model string — `anthropic`,
  /// `minimax`, `opencode`, … — or [kUnknownProvider].
  final String provider;
  final int turnCount;

  /// How many distinct models were used through this provider.
  final int modelCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;

  /// Whether this app could resolve a cost for this provider's turns at all
  /// — see [rowHasKnownCost].
  final bool billable;

  /// Same definition as [ModelUsageTotal.totalTokens] — includes
  /// [cacheReadTokens].
  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// Totals per underlying provider across the opencode turns in [turns],
/// sorted by descending token count. Non-opencode turns are ignored.
///
/// This grouping only means something for opencode: it is the one source
/// where a single tool fans out across providers, so "which provider did my
/// spend actually go to" is a question the other three can't even ask.
List<ProviderUsageTotal> aggregateOpencodeByProvider(
  Iterable<AiUsageTurn> turns,
) {
  String providerOf(AiUsageTurn t) {
    final provider = splitOpencodeModel(t.model)?.$1.trim() ?? '';
    return provider.isEmpty ? kUnknownProvider : provider;
  }

  bool isOpencode(AiUsageTurn t) => t.source == AiUsageSource.opencode;

  final buckets = _bucketBy(turns, providerOf, where: isOpencode);

  final modelsByProvider = <String, Set<String>>{};
  for (final t in turns.where(isOpencode)) {
    (modelsByProvider[providerOf(t)] ??= <String>{}).add(t.model);
  }

  final totals = [
    for (final e in buckets.entries)
      ProviderUsageTotal(
        provider: e.key,
        turnCount: e.value.turnCount,
        modelCount: modelsByProvider[e.key]?.length ?? 0,
        inputTokens: e.value.inputTokens,
        outputTokens: e.value.outputTokens,
        cacheReadTokens: e.value.cacheReadTokens,
        cacheCreationTokens: e.value.cacheCreationTokens,
        cost: e.value.cost,
        billable: e.value.knownCost,
      ),
  ];
  totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
  return totals;
}

typedef ProviderTokenTotal = ({
  String? provider,
  bool viaOpenRouter,
  int totalTokens,
});

/// Token totals by the service that ran the request. For OpenRouter traffic,
/// keep the router visible when the response identifies the serving host.
List<ProviderTokenTotal> aggregateProviderTokens(Iterable<AiUsageTurn> turns) {
  final tokensByRoute = <(String?, bool), int>{};
  for (final turn in turns) {
    final routed = turn._openRouterModel != null;
    final gateway = routed ? 'OpenRouter' : _usageGateway(turn);
    final serving = routed && !turn._hasOpenRouterPrefix
        ? null
        : _providerName(turn.servingProvider);
    final provider = serving ?? gateway;
    final viaOpenRouter = gateway == 'OpenRouter' && provider != 'OpenRouter';
    final key = (provider, viaOpenRouter);
    tokensByRoute[key] = (tokensByRoute[key] ?? 0) + _totalTokensFor(turn);
  }
  return [
    for (final entry in tokensByRoute.entries)
      (
        provider: entry.key.$1,
        viaOpenRouter: entry.key.$2,
        totalTokens: entry.value,
      ),
  ]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
}

String? _usageGateway(AiUsageTurn turn) => switch (turn.source) {
  AiUsageSource.claudeCode => 'Anthropic',
  AiUsageSource.codexCli => 'OpenAI',
  AiUsageSource.antigravity => 'Antigravity',
  AiUsageSource.opencode => _providerName(splitOpencodeModel(turn.model)?.$1),
  AiUsageSource.freebuff => _freebuffGateway(turn.model),
  AiUsageSource.luma => _providerName(splitLumaModel(turn.model)?.$1),
  AiUsageSource.openRouter => 'OpenRouter',
};

String _freebuffGateway(String model) {
  final provider = _providerName(splitFreebuffModel(model)?.$1);
  if (provider != null) return provider;
  final slug = model.toLowerCase();
  if (slug.startsWith('claude-')) return 'Anthropic';
  if (slug.startsWith('gpt-') ||
      slug.startsWith('codex-') ||
      _openAiReasoningModel.hasMatch(slug)) {
    return 'OpenAI';
  }
  return 'Freebuff';
}

String? _providerName(String? value) {
  final name = value?.trim();
  return switch (name?.toLowerCase()) {
    null || '' => null,
    'anthropic' || 'fbc' => 'Anthropic',
    'openai' => 'OpenAI',
    'openrouter' => 'OpenRouter',
    'opencode' => 'OpenCode',
    'novita' || 'novita ai' || 'novita-ai' => 'Novita',
    'google' || 'gemini' || 'google ai studio' => 'Google AI Studio',
    'google-vertex' || 'vertex' || 'google vertex' => 'Google Vertex AI',
    'mistral' || 'mistralai' => 'Mistral',
    'azure' || 'azure ai foundry' => 'Azure AI Foundry',
    'amazon-bedrock' || 'bedrock' || 'amazon bedrock' => 'Amazon Bedrock',
    'github-copilot' || 'copilot' || 'github copilot' => 'GitHub Copilot',
    'deepseek' => 'DeepSeek',
    'minimax' => 'MiniMax',
    'xai' || 'x-ai' => 'xAI',
    'zai' || 'z-ai' || 'z.ai' => 'Z.ai',
    'backend' => 'Luma AI',
    'local' => currentL.aiUsageCompanyLocal,
    _ => name,
  };
}

/// Total usage for one (model, effort) pair within a queried range — Claude
/// Code only, since it's the only source that records a reasoning-effort
/// tier per turn.
class ModelEffortUsageTotal {
  const ModelEffortUsageTotal({
    required this.model,
    required this.effort,
    required this.turnCount,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheReadTokens = 0,
    required this.cacheCreationTokens,
    required this.cost,
  });

  final String model;

  /// Null when the source didn't record a tier, or recorded one this app
  /// doesn't know — shown as "Unspecified" rather than dropped.
  final AiEffort? effort;
  final int turnCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;

  /// Same definition as [ModelUsageTotal.totalTokens] — includes
  /// [cacheReadTokens].
  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// Totals per (model, effort) pair, Claude Code turns only, sorted by
/// descending token count. Powers the effort-level breakdown at the bottom
/// of the Usage tab.
List<ModelEffortUsageTotal> aggregateByModelAndEffort(
  Iterable<AiUsageTurn> turns,
) {
  final totals = [
    for (final e in _bucketBy(
      turns,
      (t) => (t.model, t.effort),
      where: (t) => t.source == AiUsageSource.claudeCode,
    ).entries)
      ModelEffortUsageTotal(
        model: e.key.$1,
        effort: e.key.$2,
        turnCount: e.value.turnCount,
        inputTokens: e.value.inputTokens,
        outputTokens: e.value.outputTokens,
        cacheReadTokens: e.value.cacheReadTokens,
        cacheCreationTokens: e.value.cacheCreationTokens,
        cost: e.value.cost,
      ),
  ];
  totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
  return totals;
}

/// Buckets [turns] by local calendar day, for the daily bar chart. Days with
/// no turns are omitted; callers wanting a continuous axis fill gaps
/// themselves.
List<AiDayUsageBucket> aggregateByDay(Iterable<AiUsageTurn> turns) {
  final inputByDay = <DateTime, int>{};
  final outputByDay = <DateTime, int>{};
  final cacheReadByDay = <DateTime, int>{};
  final cacheCreationByDay = <DateTime, int>{};
  final costByDay = <DateTime, double>{};

  for (final t in turns) {
    final day = localDayOf(t.timestamp);
    inputByDay.update(
      day,
      (v) => v + t.inputTokens,
      ifAbsent: () => t.inputTokens,
    );
    outputByDay.update(
      day,
      (v) => v + t.outputTokens,
      ifAbsent: () => t.outputTokens,
    );
    cacheReadByDay.update(
      day,
      (v) => v + t.cacheReadTokens,
      ifAbsent: () => t.cacheReadTokens,
    );
    cacheCreationByDay.update(
      day,
      (v) => v + t.cacheCreationTokens,
      ifAbsent: () => t.cacheCreationTokens,
    );
    final cost = costForRow(t);
    costByDay.update(day, (v) => v + cost, ifAbsent: () => cost);
  }

  final buckets = [
    for (final day in inputByDay.keys)
      AiDayUsageBucket(
        day: day,
        inputTokens: inputByDay[day]!,
        outputTokens: outputByDay[day]!,
        cacheReadTokens: cacheReadByDay[day]!,
        cacheCreationTokens: cacheCreationByDay[day]!,
        cost: costByDay[day]!,
      ),
  ];
  buckets.sort((a, b) => a.day.compareTo(b.day));
  return buckets;
}

/// Totals per project (derived from `cwd`; see `ai_usage_project.dart`)
/// across [turns], sorted by descending token count. Turns with no
/// derivable project (`t.project == null`) fold into [kUnknownProject]
/// rather than being dropped.
List<ProjectUsageTotal> aggregateByProject(Iterable<AiUsageTurn> turns) {
  final byProject = <String, List<AiUsageTurn>>{};
  for (final t in turns) {
    byProject.putIfAbsent(t.project ?? kUnknownProject, () => []).add(t);
  }

  final totals = [
    for (final entry in byProject.entries)
      ProjectUsageTotal(
        project: entry.key,
        turnCount: entry.value.length,
        sessionCount: entry.value.map((t) => t.sessionId).toSet().length,
        inputTokens: entry.value.fold(0, (a, t) => a + t.inputTokens),
        outputTokens: entry.value.fold(0, (a, t) => a + t.outputTokens),
        cacheReadTokens: entry.value.fold(0, (a, t) => a + t.cacheReadTokens),
        cacheCreationTokens:
            entry.value.fold(0, (a, t) => a + t.cacheCreationTokens),
        cost: entry.value.fold(0.0, (a, t) => a + costForRow(t)),
      ),
  ];
  totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
  return totals;
}

/// Totals per session (keyed by (source, sessionId)) across [turns], sorted
/// by descending cost. Backs the "longest session" / "priciest session"
/// leaderboard stats.
List<SessionUsageTotal> aggregateBySession(Iterable<AiUsageTurn> turns) {
  final byKey = <(AiUsageSource, String), List<AiUsageTurn>>{};
  for (final t in turns) {
    byKey.putIfAbsent((t.source, t.sessionId), () => []).add(t);
  }

  final sessions = [
    for (final entry in byKey.entries)
      SessionUsageTotal(
        sessionId: entry.key.$2,
        source: entry.key.$1,
        project: entry.value.first.project,
        turnCount: entry.value.length,
        start: entry.value
            .map((t) => t.timestamp)
            .reduce((a, b) => a.isBefore(b) ? a : b),
        end: entry.value
            .map((t) => t.timestamp)
            .reduce((a, b) => a.isAfter(b) ? a : b),
        cost: entry.value.fold(0.0, (a, t) => a + costForRow(t)),
      ),
  ];
  sessions.sort((a, b) => b.cost.compareTo(a.cost));
  return sessions;
}

/// The longest run of consecutive local calendar days with at least one
/// turn anywhere in [turns]. [days] is 0 when [turns] is empty, in which
/// case [start]/[end] are null.
({int days, DateTime? start, DateTime? end}) longestActiveDayStreak(
  Iterable<AiUsageTurn> turns,
) {
  final activeDays = <DateTime>{};
  for (final t in turns) {
    activeDays.add(localDayOf(t.timestamp));
  }
  if (activeDays.isEmpty) return (days: 0, start: null, end: null);

  final sorted = activeDays.toList()..sort();
  var bestLen = 1, bestStart = 0;
  var curLen = 1, curStart = 0;
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].difference(sorted[i - 1]).inDays == 1) {
      curLen++;
    } else {
      curLen = 1;
      curStart = i;
    }
    if (curLen > bestLen) {
      bestLen = curLen;
      bestStart = curStart;
    }
  }
  return (
    days: bestLen,
    start: sorted[bestStart],
    end: sorted[bestStart + bestLen - 1],
  );
}

/// Averages [turns] by local hour-of-day (0-23, always all 24 returned,
/// empty hours included as 0). Each hour's average divides by the number of
/// distinct local calendar days present anywhere in [turns] — not the
/// selected range's full length — so a hand-picked range with mostly-empty
/// days doesn't dilute the average toward zero. Today counts the moment it
/// has any turn, the same as any other day; hours later than the current
/// time-of-day are correctly 0 for today (they haven't happened yet) but
/// still share that day's place in the denominator — a small, inherent
/// downward skew for whichever hours haven't happened yet today that
/// shrinks as more days accumulate in the range.
List<AiHourlyUsageBucket> aggregateByHour(Iterable<AiUsageTurn> turns) {
  final turnsByHour = List<int>.filled(24, 0);
  final tokensByHour = List<int>.filled(24, 0);
  final days = <DateTime>{};

  for (final t in turns) {
    final hour = localHourOf(t.timestamp);
    turnsByHour[hour]++;
    tokensByHour[hour] += _totalTokensFor(t);
    days.add(localDayOf(t.timestamp));
  }

  final dayCount = days.isEmpty ? 1 : days.length;
  return [
    for (var hour = 0; hour < 24; hour++)
      AiHourlyUsageBucket(
        hour: hour,
        totalTurns: turnsByHour[hour],
        avgTurns: turnsByHour[hour] / dayCount,
        avgTokens: tokensByHour[hour] / dayCount,
      ),
  ];
}

/// Which metric a Usage table/graph orders its rows by. Tokens is the
/// default everywhere — it matches the historical ordering — while turns
/// and cost are the two other totals every breakdown already computes.
enum AiUsageSortMetric {
  tokens,
  turns,
  cost;

  String get label => switch (this) {
    AiUsageSortMetric.tokens => currentL.aiUsageSortTokens,
    AiUsageSortMetric.turns => currentL.aiUsageSortTurns,
    AiUsageSortMetric.cost => currentL.aiUsageSortCost,
  };
}

/// The developer of a model recorded by a usage source.
String companyForModel(AiUsageSource source, String model) => _companyByModel
    .putIfAbsent((source, model), () => _resolveCompany(source, model));

final Map<(AiUsageSource, String), String> _companyByModel = {};

const _companyByNamespace = {
  'ai21': 'AI21 Labs',
  'alibaba': 'Alibaba',
  'allenai': 'Allen Institute for AI',
  'amazon': 'Amazon',
  'anthropic': 'Anthropic',
  'baidu': 'Baidu',
  'bytedance': 'ByteDance',
  'cohere': 'Cohere',
  'deepseek': 'DeepSeek',
  'gemini': 'Google',
  'google': 'Google',
  'google-vertex': 'Google',
  'ibm-granite': 'IBM',
  'inclusionai': 'inclusionAI',
  'inception': 'Inception Labs',
  'meta': 'Meta',
  'meta-llama': 'Meta',
  'microsoft': 'Microsoft',
  'mimo': 'Xiaomi',
  'minimax': 'MiniMax',
  'mistral': 'Mistral',
  'mistralai': 'Mistral',
  'moonshotai': 'Moonshot AI',
  'nvidia': 'NVIDIA',
  'openai': 'OpenAI',
  'poolside': 'Poolside',
  'qwen': 'Alibaba',
  'stepfun': 'StepFun',
  'tencent': 'Tencent',
  'upstage': 'Upstage',
  'vertex': 'Google',
  'x-ai': 'xAI',
  'xai': 'xAI',
  'xiaomi': 'Xiaomi',
  'z-ai': 'Zhipu AI',
  'zai': 'Zhipu AI',
};

const _companyByModelFamily = {
  'claude': 'Anthropic',
  'codestral': 'Mistral',
  'codex': 'OpenAI',
  'gemma': 'Google',
  'glm': 'Zhipu AI',
  'gpt': 'OpenAI',
  'grok': 'xAI',
  'kimi': 'Moonshot AI',
  'llama': 'Meta',
  'magistral': 'Mistral',
  'ministral': 'Mistral',
  'muse': 'Meta',
  'nemotron': 'NVIDIA',
  'phi': 'Microsoft',
  'solar': 'Upstage',
};

final _modelFamily = RegExp(r'^[a-z]+');
final _openAiReasoningModel = RegExp(r'^o[134](?:$|[- .])');

String _resolveCompany(AiUsageSource source, String model) {
  if (source == AiUsageSource.claudeCode) return 'Anthropic';
  if (source == AiUsageSource.codexCli) return 'OpenAI';

  final normalized = model.trim().toLowerCase();
  final (provider, id) = splitOpencodeModel(normalized) ?? ('', normalized);
  final parts = id.split('/');
  final slug = parts.last;
  if (slug.isEmpty) return currentL.commonOther;

  // Routers can carry a developer namespace inside the stored provider prefix.
  // For bare IDs, a model family can identify the developer on hosted routes.
  final namespace = parts.length > 1 ? parts[parts.length - 2] : '';
  final family = _modelFamily.stringMatch(slug);
  return _companyByNamespace[namespace] ??
      _companyByModelFamily[family] ??
      _companyByNamespace[family] ??
      (_openAiReasoningModel.hasMatch(slug) ? 'OpenAI' : null) ??
      _companyByNamespace[provider] ??
      currentL.commonOther;
}

/// Total usage for one company across [turns], for the combined view.
/// Same token/cost definitions as [ModelUsageTotal] so the two are
/// interchangeable for sorting and display.
class CompanyUsageTotal {
  const CompanyUsageTotal({
    required this.company,
    required this.turnCount,
    required this.modelCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheCreationTokens,
    required this.cost,
    required this.billable,
    required this.estimated,
  });

  final String company;
  final int turnCount;
  final int modelCount;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final double cost;
  final bool billable;

  /// True when every turn in this company came from Antigravity, whose
  /// token counts are length-based estimates rather than metered counts.
  final bool estimated;

  int get totalTokens =>
      inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens;
}

/// Totals per company across [turns], sorted by [sort].
List<CompanyUsageTotal> aggregateByCompany(
  Iterable<AiUsageTurn> turns, {
  AiUsageSortMetric sort = AiUsageSortMetric.tokens,
}) {
  String companyOf(AiUsageTurn turn) {
    final (source, model) = turn._dashboardModel;
    return companyForModel(source, model);
  }

  final buckets = _bucketBy(turns, companyOf);
  final modelsByCompany = <String, Set<(AiUsageSource, String)>>{};
  final nonAntigravity = <String>{};
  for (final t in turns) {
    final company = companyOf(t);
    (modelsByCompany[company] ??= {}).add(t._dashboardModel);
    if (t.source != AiUsageSource.antigravity) nonAntigravity.add(company);
  }
  final totals = [
    for (final e in buckets.entries)
      CompanyUsageTotal(
        company: e.key,
        turnCount: e.value.turnCount,
        modelCount: modelsByCompany[e.key]?.length ?? 0,
        inputTokens: e.value.inputTokens,
        outputTokens: e.value.outputTokens,
        cacheReadTokens: e.value.cacheReadTokens,
        cacheCreationTokens: e.value.cacheCreationTokens,
        cost: e.value.cost,
        billable: e.value.knownCost,
        estimated: !nonAntigravity.contains(e.key),
      ),
  ];
  sortCompanyTotals(totals, sort);
  return totals;
}

/// Sorts model rows in place by [sort], tokens descending by default.
void sortModelTotals(List<ModelUsageTotal> totals, AiUsageSortMetric sort) {
  switch (sort) {
    case AiUsageSortMetric.tokens:
      totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
    case AiUsageSortMetric.turns:
      totals.sort((a, b) => b.turnCount.compareTo(a.turnCount));
    case AiUsageSortMetric.cost:
      totals.sort((a, b) => b.cost.compareTo(a.cost));
  }
}

/// Sorts company rows in place by [sort].
void sortCompanyTotals(List<CompanyUsageTotal> totals, AiUsageSortMetric sort) {
  switch (sort) {
    case AiUsageSortMetric.tokens:
      totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
    case AiUsageSortMetric.turns:
      totals.sort((a, b) => b.turnCount.compareTo(a.turnCount));
    case AiUsageSortMetric.cost:
      totals.sort((a, b) => b.cost.compareTo(a.cost));
  }
}

/// Sorts project rows in place by [sort].
void sortProjectTotals(List<ProjectUsageTotal> totals, AiUsageSortMetric sort) {
  switch (sort) {
    case AiUsageSortMetric.tokens:
      totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
    case AiUsageSortMetric.turns:
      totals.sort((a, b) => b.turnCount.compareTo(a.turnCount));
    case AiUsageSortMetric.cost:
      totals.sort((a, b) => b.cost.compareTo(a.cost));
  }
}

/// Sorts provider rows in place by [sort].
void sortProviderTotals(
  List<ProviderUsageTotal> totals,
  AiUsageSortMetric sort,
) {
  switch (sort) {
    case AiUsageSortMetric.tokens:
      totals.sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
    case AiUsageSortMetric.turns:
      totals.sort((a, b) => b.turnCount.compareTo(a.turnCount));
    case AiUsageSortMetric.cost:
      totals.sort((a, b) => b.cost.compareTo(a.cost));
  }
}

/// Range-wide summary across [turns].
AiUsageTotals totals(Iterable<AiUsageTurn> turns) {
  var turnCount = 0;
  var totalTokens = 0;
  var inputTokens = 0;
  var outputTokens = 0;
  var cacheReadTokens = 0;
  var cost = 0.0;
  var hasUnbillable = false;
  final sessions = <String>{};

  for (final t in turns) {
    turnCount++;
    totalTokens += _totalTokensFor(t);
    inputTokens += t.inputTokens;
    outputTokens += t.outputTokens;
    cacheReadTokens += t.cacheReadTokens;
    cost += costForRow(t);
    if (!rowHasKnownCost(t)) hasUnbillable = true;
    sessions.add(t.sessionId);
  }

  return AiUsageTotals(
    turnCount: turnCount,
    sessionCount: sessions.length,
    totalTokens: totalTokens,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    cacheReadTokens: cacheReadTokens,
    cost: cost,
    hasUnbillable: hasUnbillable,
  );
}

/// Everything the Usage dashboard draws for one range, computed in one go
/// from that range's turns. Built off the UI isolate (see
/// `AiUsageRepository.loadDashboard`): "All" is 100k+ turns on a busy
/// machine, and reading and summing them in `build` froze the page on every
/// range switch. Lists come in their default (tokens-descending) order; the
/// page re-sorts copies to the user's chosen metric.
class AiUsageDashboardSnapshot {
  const AiUsageDashboardSnapshot({
    required this.summary,
    required this.modelTotals,
    required this.companyTotals,
    required this.providerTokens,
    required this.dayBuckets,
    required this.effortTiers,
    required this.projectTotals,
    required this.providerTotals,
    required this.hourly,
    required this.longestSession,
    required this.priciestSession,
    required this.streak,
    required this.hasAntigravity,
    required this.availableSources,
  });

  factory AiUsageDashboardSnapshot.fromTurns(
    List<AiUsageTurn> rangeTurns, {
    AiUsageSource? source,
  }) {
    final availableSources = <AiUsageSource>{};
    final matchingTurns = <AiUsageTurn>[];
    for (final turn in rangeTurns) {
      final effectiveSource = turn._dashboardModel.$1;
      availableSources.add(effectiveSource);
      if (effectiveSource == source) matchingTurns.add(turn);
    }
    final turns = availableSources.contains(source)
        ? matchingTurns
        : rangeTurns;
    // Antigravity turns whose model couldn't be detected are real usage
    // (counted in the totals and charts) but not worth an uninformative
    // "Unknown model" row in the model breakdown.
    final displayTurns = turns
        .where((t) => !(t.source == AiUsageSource.antigravity && t.model == 'Unknown model'))
        .toList();

    SessionUsageTotal? longest;
    SessionUsageTotal? priciest;
    for (final s in aggregateBySession(turns)) {
      if (longest == null || s.duration > longest.duration) longest = s;
      if (priciest == null || s.cost > priciest.cost) priciest = s;
    }

    return AiUsageDashboardSnapshot(
      summary: totals(turns),
      modelTotals: aggregateByModel(displayTurns),
      companyTotals: aggregateByCompany(turns),
      providerTokens: aggregateProviderTokens(turns),
      dayBuckets: aggregateByDay(turns),
      effortTiers: aggregateByModelAndEffort(turns),
      projectTotals: aggregateByProject(turns),
      providerTotals: aggregateOpencodeByProvider(turns),
      hourly: aggregateByHour(turns),
      longestSession: longest,
      priciestSession: priciest,
      streak: longestActiveDayStreak(turns),
      hasAntigravity: turns.any((t) => t.source == AiUsageSource.antigravity),
      availableSources: availableSources,
    );
  }

  final AiUsageTotals summary;
  final List<ModelUsageTotal> modelTotals;
  final List<CompanyUsageTotal> companyTotals;
  final List<ProviderTokenTotal> providerTokens;
  final List<AiDayUsageBucket> dayBuckets;
  final List<ModelEffortUsageTotal> effortTiers;
  final List<ProjectUsageTotal> projectTotals;
  final List<ProviderUsageTotal> providerTotals;
  final List<AiHourlyUsageBucket> hourly;
  final SessionUsageTotal? longestSession;
  final SessionUsageTotal? priciestSession;
  final ({int days, DateTime? start, DateTime? end}) streak;
  final bool hasAntigravity;
  final Set<AiUsageSource> availableSources;
}

/// Splits [totals] for the Companies chart: companies with more than 5% of
/// the tokens keep their own slice and the rest are pooled. A company named
/// in [otherNames] is the unidentified bucket and is always pooled.
({List<CompanyUsageTotal> major, int otherTokens}) splitMajorCompanies(
  List<CompanyUsageTotal> totals, {
  Set<String> otherNames = const {},
}) {
  final allTokens = totals.fold(0, (sum, total) => sum + total.totalTokens);
  final major = [
    for (final total in totals)
      if (total.totalTokens * 20 > allTokens &&
          !otherNames.contains(total.company))
        total,
  ];
  final majorTokens = major.fold(0, (sum, total) => sum + total.totalTokens);
  return (major: major, otherTokens: allTokens - majorTokens);
}
