import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'ai_usage_store.dart' show AiCallUsage;
import 'asset_models.dart';
import 'document_benchmarks.dart';

part 'tool_benchmarks/brief.dart';
part 'tool_benchmarks/checkpoint.dart';
part 'tool_benchmarks/checks.dart';
part 'tool_benchmarks/recorder.dart';
part 'tool_benchmarks/replay_page.dart';
part 'tool_benchmarks/responses.dart';
part 'tool_benchmarks/review.dart';
part 'tool_benchmarks/run.dart';
part 'tool_benchmarks/tools.dart';

/// The model calls luma's tools itself.
const kTransitLaunch = 'transit_launch';

/// The model writes each step, ScaleDown's Toolcall makes the call.
const kScaleDownTransit = 'scaledown_transit';

/// The tool-calling tests: one brief, five files made with luma's own tools,
/// and the whole run kept as a replay of an Assistant chat. The two kinds
/// differ only in who makes the calls, so their results stay apart.
///
/// The tools really build the files: Word, Excel and PowerPoint in the
/// document runner (`server/document_runner/luma_tools.py`), the film in the
/// renderer (`server/tool/film_render.mjs`).
const toolBenchmarks = <String, ({String label, bool scaleDown})>{
  kTransitLaunch: (label: 'Longitude Launch Package', scaleDown: false),
  kScaleDownTransit: (
    label: 'Longitude Launch Package (ScaleDown tools)',
    scaleDown: true
  ),
};

/// ScaleDown's free models on OpenRouter. Both only return a tool call, never
/// text. The fast one (100k tokens of context) turns each step into its call.
/// The other (1M) sees the whole desk: it has a second go at a call that went
/// to the wrong place, and reviews every file before the job may end.
///
/// Neither is taken at its word. A call that says something its step doesn't
/// is refused ([scaleDownMismatch]), and a review's finding only reaches the
/// model when what it quotes is really there ([reviewNotes]). The replay shows
/// the file checks before and after the review.
const kToolcallFast = 'scaledown/toolcall-fast:free';
const kToolcall = 'scaledown/toolcall:free';

/// What one run is expected to use, for the dashboard's cost estimate: about
/// 40 turns that each read the conversation so far, and five files' worth of
/// calls. An estimate from the size of the brief and the tools; no real run
/// has been measured yet.
const kToolBenchmarkTokens = (input: 1600000, output: 55000);

/// What a generated page must start its data with to count as a replay.
const _replayMarker = 'id="luma-replay"';

/// Whether [page] is a replay this server made: the only thing that can be
/// uploaded to these tests by hand, since a page of a model's own would
/// prove nothing about its tool calls.
bool isToolReplay(String page) => page.contains(_replayMarker);
