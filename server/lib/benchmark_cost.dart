/// What one "Add benchmark" run is likely to cost, before it starts.
///
/// The estimate is tokens actually billed, not a guess from the page's size:
///
///   output = typical output of the test × reasoning level × the model
///
/// Fitted on 2,210 runs the server was billed for up to 2026-12-18, each
/// matched to the scene it produced. What they show:
///
/// * The model matters most. On the same tests Phi-4 Mini writes a twentieth
///   of the usual amount and DeepSeek V4.1 Flash almost three times it.
/// * The reasoning level matters little: the same model on the same test used
///   1.3 times as much at xhigh as at low, not several times.
///
/// Predicting each of those runs from the ones before it lands within double
/// or half 73% of the time. The earlier estimate, page size times a thinking
/// multiple, managed 45% and read about 2.5 times too high at high and xhigh.
///
/// [kBenchmarkModelSeed] carries what those runs say about each model, and
/// every run since is kept in a [BenchmarkRunLog], so the figures follow what
/// the server is really billed.
library;

import 'dart:math' as math;

import 'benchmark_cost_seed.dart';

/// Prompt characters per input token, the median over the billed prompts.
const double kBenchmarkPromptCharsPerToken = 4.0;

/// The output of a test nobody has run yet: the median over the scene tests.
const int kBenchmarkDefaultOutputTokens = 17000;

/// Median output tokens of one run, thinking included, over every model and
/// level that was run. The document tests and Cathedral count the fix rounds most
/// of their runs need. The five scored text tests are assumed: they were
/// measured at 9400 to 32700 before part two made them much longer.
const Map<String, int> kBenchmarkTypicalOutput = {
  'pagoda': 22500,
  'engine': 18900,
  'pc': 14800,
  'cruise_ship': 13100,
  'keyboard': 14000,
  'server_rack': 22200,
  'cathedral': 19700,
  'sports_car': 17100,
  'train_world': 16000,
  'world_timeline': 16600,
  'fluid_sim': 16300,
  'galaxy': 15700,
  'cruise_port': 17100,
  'butterfly_knife': 19100,
  'weapon_skin': 6300,
  'deagle_skin': 5300,
  'm4a1s_skin': 6400,
  'xm1014_skin': 5900,
  'motherboard_pcb': 23500,
  'lego_scene': 17100,
  'minecraft_models': 21500,
  'minecraft_clone': 24000,
  'fighter_jet': 17400,
  'weather_sim': 17100,
  'medieval_battle_film': 16800,
  'space_battle_film': 17500,
  'cyberpunk_svg': 22700,
  'excel_workbook': 34000,
  'powerpoint_deck': 27900,
  'word_document': 31000,
  'transit_launch': 47600,
  'scaledown_transit': 72500,
  'bug_fixing': 45000,
  'data_analysis': 45000,
  'document_understanding': 40000,
  'planning_optimization': 90000,
  'security_review': 35000,
  'website_landing_page': 20100,
  'website_3d_showcase': 20800,
  'website_luma': 15700,
};

/// Input tokens on top of the prompt: the fix round of a script that failed
/// sends the brief again with the script and its error.
const Map<String, int> kBenchmarkExtraInput = {
  'excel_workbook': 7800,
  'powerpoint_deck': 7300,
  'word_document': 9300,
  'cathedral': 6100,
};

/// What a tool-calling run reads over all its turns: new text, and the
/// conversation so far, which providers bill at their cache price.
const Map<String, ({int fresh, int cached})> kBenchmarkLoopInput = {
  'transit_launch': (fresh: 205000, cached: 3400000),
  'scaledown_transit': (fresh: 208000, cached: 2800000),
};

/// Output relative to low effort, same model and same test. `high` and
/// `xhigh` are pooled (1.6 and 1.3 measured, on 221 and 684 pairs) and spread
/// so a higher level never reads cheaper. `none` and `max` are assumed.
const Map<String, double> kBenchmarkEffortFactor = {
  'none': 0.5,
  'minimal': 0.8,
  'low': 1.0,
  'medium': 1.15,
  'high': 1.35,
  'xhigh': 1.4,
  'max': 1.5,
  'ultra': 1.5,
};

/// A model that doesn't reason and has no runs yet: the runs made without a
/// reasoning level used a third of the test's median.
const double kBenchmarkPlainScale = 0.33;

/// Where eight in ten runs end up relative to the estimate, for a model with
/// earlier runs and for one without.
const kBenchmarkKnownSpread = (low: 0.45, high: 2.1);
const kBenchmarkUnknownSpread = (low: 0.3, high: 2.7);

/// The long runs outweigh the short ones, so a sum of typical runs comes out
/// this much too low.
const double kBenchmarkMeanOverTypical = 1.15;

/// How many runs a model's seed counts for, at most, against new ones.
const int _seedWeight = 6;

/// How many of a model's latest runs are looked at.
const int _recentRuns = 40;

/// One finished run, retries included. [model] is its `benchmarkModelKey`.
typedef BenchmarkRunUsage = ({
  String kind,
  String model,
  String effort,
  int output,
});

/// What one run relative to [kBenchmarkTypicalOutput] says about its model.
double _wordiness(BenchmarkRunUsage run, int typical) =>
    run.output / typical / (kBenchmarkEffortFactor[run.effort] ?? 1);

/// The typical output of [kind]: the table's, or for a test that isn't in it
/// yet the median of its own [runs] once there are three.
int benchmarkTypicalOutput(String kind,
    [Iterable<BenchmarkRunUsage> runs = const []]) {
  final known = kBenchmarkTypicalOutput[kind];
  if (known != null) return known;
  final own = [
    for (final r in runs)
      if (r.kind == kind && r.output > 0)
        r.output / (kBenchmarkEffortFactor[r.effort] ?? 1),
  ]..sort();
  if (own.length < 3) return kBenchmarkDefaultOutputTokens;
  return own[own.length ~/ 2].round();
}

/// How much each model writes relative to the typical run, by model key: the
/// geometric mean of its seed and its [runs] (oldest first), held towards 1
/// by one imaginary typical run so a single odd run can't set it.
Map<String, double> benchmarkModelFactors(List<BenchmarkRunUsage> runs,
    {Map<String, (double, int)> seed = kBenchmarkModelSeed}) {
  final byModel = <String, List<double>>{};
  for (final run in runs) {
    if (run.output <= 0) continue;
    (byModel[run.model] ??= [])
        .add(math.log(_wordiness(run, benchmarkTypicalOutput(run.kind, runs))));
  }
  final factors = <String, double>{};
  for (final model in {...seed.keys, ...byModel.keys}) {
    var sum = 0.0, weight = 1.0;
    if (seed[model] case (final factor, final count)) {
      final w = math.min(count, _seedWeight);
      sum += w * math.log(factor);
      weight += w;
    }
    final own = byModel[model] ?? const [];
    for (final x in own.skip(math.max(0, own.length - _recentRuns))) {
      sum += x;
      weight++;
    }
    factors[model] = double.parse(math.exp(sum / weight).toStringAsFixed(3));
  }
  return factors;
}

/// Output tokens one run is expected to use. [factor] is the model's from
/// [benchmarkModelFactors], null for one never run. [reasons] is false only
/// for a model known not to think, where [effort] changes nothing.
int estimateBenchmarkOutputTokens({
  required int typical,
  required String effort,
  double? factor,
  bool reasons = true,
  String? defaultEffort,
}) {
  final level = effort.isEmpty ? (defaultEffort ?? 'medium') : effort;
  final out = typical *
      (reasons ? kBenchmarkEffortFactor[level] ?? 1.15 : 1) *
      (factor ?? (reasons ? 1 : kBenchmarkPlainScale));
  return (out / 100).round() * 100;
}

/// The figures above, for the dashboard script that redoes the sum live as
/// the admin changes model, effort and test.
Map<String, Object> benchmarkCostModelJson(List<BenchmarkRunUsage> runs) => {
      'promptCharsPerToken': kBenchmarkPromptCharsPerToken,
      'efforts': kBenchmarkEffortFactor,
      'plainScale': kBenchmarkPlainScale,
      'meanOverTypical': kBenchmarkMeanOverTypical,
      'known': [kBenchmarkKnownSpread.low, kBenchmarkKnownSpread.high],
      'unknown': [kBenchmarkUnknownSpread.low, kBenchmarkUnknownSpread.high],
      'models': benchmarkModelFactors(runs),
    };
