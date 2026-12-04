import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../sync/sync_scope.dart';
import '../../../../sync/sync_service.dart';
import '../../../../theme/luma_theme.dart';
import '../../../converter/file_saver.dart';
import 'cs2_dataset_repository.dart';
import 'cs2_heatmap_card.dart';

/// A map's overall odds plus the odds after each outcome, so every
/// "previous round" choice and the round-to-round table come from one load.
class Cs2MapOdds {
  const Cs2MapOdds(this.overall, this.after);

  final Cs2Prediction overall;

  /// Indexed by [Cs2Outcome.index]. A row with `conditioned: false` has no
  /// transitions of its own.
  final List<Cs2Prediction> after;

  Cs2Prediction select(Cs2Outcome? previous) {
    if (previous == null) return overall;
    final row = after[previous.index];
    return row.conditioned ? row : overall;
  }

  /// Of the rounds that followed an A or B round, the share where T went
  /// back to that same site. Null with no such rounds yet.
  double? get repeatRate {
    var same = 0, total = 0;
    for (final site in [Cs2Outcome.a, Cs2Outcome.b]) {
      final row = after[site.index];
      if (!row.conditioned) continue;
      same += row.counts[site.index];
      total += row.sampleSize;
    }
    return total == 0 ? null : same / total;
  }

  static Cs2MapOdds fromDataset(Cs2Dataset dataset, String map) => Cs2MapOdds(
    dataset.predict(map),
    [for (final outcome in Cs2Outcome.values) dataset.predict(map, outcome)],
  );
}

class Cs2DatasetView extends StatefulWidget {
  const Cs2DatasetView({super.key});

  @override
  State<Cs2DatasetView> createState() => _Cs2DatasetViewState();
}

class _Cs2DatasetViewState extends State<Cs2DatasetView> {
  SyncService? _sync;
  (String, bool)? _account;
  Cs2DatasetRepository? _repo;
  var _publishedMaps = <String, int>{};
  var _canDownload = false;
  var _personal = false;
  var _busy = false;
  var _loading = true;
  var _offline = false;
  var _map = 'de_mirage';
  var _revision = 0;
  Cs2Outcome? _previous;
  Cs2MapOdds? _odds;
  Cs2Heatmap? _heat;
  var _heatLoading = false;
  (Cs2DatasetRepository, String)? _heatFor;
  String? _error;

  Cs2Prediction? get _prediction => _odds?.select(_previous);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = SyncScope.maybeOf(context);
    if (_sync != sync) {
      _sync?.removeListener(_accountChanged);
      _sync = sync;
      _sync?.addListener(_accountChanged);
    }
    _accountChanged();
  }

  @override
  void dispose() {
    _sync?.removeListener(_accountChanged);
    super.dispose();
  }

  void _accountChanged() {
    final account = (
      Cs2DatasetRepository.identity(_sync),
      _sync?.serverReady == true,
    );
    if (account == _account) return;
    _account = account;
    _load();
  }

  Future<void> _load() async {
    final l = L.of(context);
    final revision = ++_revision;
    setState(() {
      _repo = null;
      _loading = true;
      _busy = false;
      _odds = null;
      _publishedMaps = {};
      _canDownload = false;
      _error = null;
    });
    try {
      final repo = await Cs2DatasetRepository.open(_sync);
      if (!mounted || revision != _revision) return;
      _repo = repo;
      if (repo.online) unawaited(_loadCatalog(repo));
      await _refresh();
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _error = l.cs2DatasetOpenFailed;
        _loading = false;
      });
    }
  }

  Future<void> _loadCatalog(Cs2DatasetRepository repo) async {
    try {
      final catalog = await repo.catalog();
      if (!mounted || _repo != repo) return;
      setState(() {
        _publishedMaps = catalog.maps;
        _canDownload = catalog.canDownload;
      });
    } catch (_) {
      // Local databases and predictions load independently of the catalog.
    }
  }

  Future<void> _refresh() async {
    final repo = _repo;
    if (repo == null) return;
    final revision = ++_revision;
    final map = _map;
    final l = L.of(context);
    setState(() {
      _loading = true;
      _offline = false;
      _odds = null;
      _error = null;
    });
    unawaited(_refreshHeat(repo, map));
    Cs2MapOdds? odds;
    var offline = false;
    String? error;
    if (cs2BombMapId(map) != null) {
      if (_personal) {
        odds = Cs2MapOdds.fromDataset(repo.personal, map);
      } else {
        if (repo.online) {
          try {
            final results = await Future.wait([
              repo.prediction(map, null),
              for (final outcome in Cs2Outcome.values)
                repo.prediction(map, outcome),
            ]);
            odds = Cs2MapOdds(results.first, results.sublist(1));
          } catch (_) {
            error = l.cs2DatasetLoadFailed;
          }
        } else {
          error = l.cs2DatasetSignIn;
        }
        final downloaded = repo.downloaded;
        if (odds == null && downloaded != null) {
          odds = Cs2MapOdds.fromDataset(downloaded, map);
          offline = true;
          error = null;
        }
      }
    }
    if (!mounted || revision != _revision) return;
    setState(() {
      _loading = false;
      _offline = offline;
      _odds = odds;
      _error = error;
    });
  }

  /// The heatmap does not depend on the previous round, so it reloads only
  /// when the map or database changes.
  Future<void> _refreshHeat(Cs2DatasetRepository repo, String map) async {
    final personal = _personal;
    if (cs2BombMapId(map) == null) {
      _heatFor = null;
      setState(() {
        _heat = null;
        _heatLoading = false;
      });
      return;
    }
    if (personal) {
      _heatFor = null;
      setState(() {
        _heat = repo.personalHeatmaps[map];
        _heatLoading = false;
      });
      return;
    }
    if (_heatFor == (repo, map) && (_heat != null || _heatLoading)) return;
    _heatFor = (repo, map);
    setState(() {
      _heat = null;
      _heatLoading = true;
    });
    Cs2Heatmap? heat;
    if (repo.online) {
      try {
        heat = await repo.heatmap(map);
      } catch (_) {
        heat = null;
      }
    }
    heat ??= repo.downloadedHeatmaps[map];
    if (!mounted || _repo != repo || _map != map || _personal != personal) {
      if (_heatFor == (repo, map)) _heatFor = null;
      return;
    }
    setState(() {
      _heat = heat;
      _heatLoading = false;
    });
  }

  void _notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(
    Future<void> Function(Cs2DatasetRepository repo) action,
  ) async {
    final repo = _repo;
    if (repo == null || _busy) return;
    final l = L.of(context);
    setState(() => _busy = true);
    try {
      await action(repo);
    } on Cs2DatasetRequestException catch (error) {
      if (mounted && _repo == repo) _notice(error.message);
    } catch (_) {
      if (mounted && _repo == repo) _notice(l.cs2DatasetActionFailed);
    } finally {
      if (mounted && _repo == repo) setState(() => _busy = false);
    }
  }

  void _save(Cs2DatasetRepository repo, Cs2MatchInput input) {
    if (!mounted || _repo != repo) return;
    final l = L.of(context);
    final added = repo.save(input);
    setState(() {
      _map = input.match.map;
      _previous = null;
      _personal = true;
    });
    _refresh();
    _notice(added ? l.cs2DatasetRoundsSaved : l.cs2DatasetReplayDuplicate);
  }

  Future<void> _addManually() async {
    final repo = _repo;
    if (repo == null || _busy) return;
    final match = await showDialog<Cs2Match>(
      context: context,
      builder: (context) => _Cs2RoundEntry(initialMap: _map),
    );
    if (match == null || !mounted || _repo != repo) return;
    await _run((repo) async => _save(repo, Cs2MatchInput(match)));
  }

  Future<void> _upload() => _run((repo) async {
    final l = L.of(context);
    final pick = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['dem', 'bz2'],
      withData: false,
      withReadStream: true,
    );
    final file = pick?.files.single;
    if (file == null || !mounted || _repo != repo) return;
    final name = file.name.toLowerCase();
    if ((!name.endsWith('.dem') && !name.endsWith('.dem.bz2')) ||
        file.size > cs2MaxReplayBytes) {
      _notice(l.cs2DatasetReplayFormats);
      return;
    }
    final stream = file.readStream ?? File(file.path!).openRead();
    final match = await repo.importReplay(
      name: name.endsWith('.bz2') ? 'replay.dem.bz2' : 'replay.dem',
      size: file.size,
      data: stream,
    );
    _save(repo, match);
  });

  Future<void> _download() => _run((repo) async {
    await repo.download();
    if (mounted && _repo == repo) _notice(L.of(context).cs2DatasetDownloaded);
  });

  Future<void> _export() => _run((repo) async {
    final result = await saveConvertedFile(
      bytes: repo.downloadedBytes(),
      suggestedName: 'luma-cs2-database.json',
      mimeType: 'application/json',
      extensions: const ['json'],
    );
    if (mounted && _repo == repo && result.saved) _notice(result.summary);
  });

  List<String> get _maps => ({
    ...cs2Maps.keys,
    ..._publishedMaps.keys,
    ...?_repo?.downloaded?.maps,
    ...?_repo?.personal.maps,
    _map,
  }.toList()..sort((a, b) => cs2MapName(a).compareTo(cs2MapName(b))));

  /// Rounds per map in the database being shown, busiest first.
  List<(String, int)> get _coverage {
    final repo = _repo;
    if (repo == null) return const [];
    final Map<String, int> rounds;
    if (_personal) {
      rounds = {
        for (final map in repo.personal.maps)
          map: repo.personal.predict(map).sampleSize,
      };
    } else if (_publishedMaps.isNotEmpty) {
      rounds = _publishedMaps;
    } else if (repo.downloaded case final downloaded?) {
      rounds = {
        for (final map in downloaded.maps)
          map: downloaded.predict(map).sampleSize,
      };
    } else {
      rounds = const {};
    }
    return [
      for (final MapEntry(:key, :value) in rounds.entries)
        if (value > 0) (key, value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
  }

  void _selectMap(String map) {
    if (map == _map) return;
    setState(() {
      _map = map;
      _previous = null;
    });
    _refresh();
  }

  void _selectSource(bool personal) {
    if (personal == _personal) return;
    setState(() => _personal = personal);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final inset = context.isPhoneWidth ? 16.0 : 28.0;
    final hasSites = cs2BombMapId(_map) != null;

    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        surfaceTintColor: Colors.transparent,
        title: Text('CS2 · ${l.aiUsageSectionDatasets}'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(inset, 8, inset, 32),
        children: [
          Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 860;
                  Widget pair(Widget a, Widget b) => wide
                      ? IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: a),
                              const SizedBox(width: 16),
                              Expanded(child: b),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [a, const SizedBox(height: 16), b],
                        );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(context, wide),
                      const SizedBox(height: 20),
                      _filters(context, wide),
                      const SizedBox(height: 16),
                      _stats(context, wide),
                      const SizedBox(height: 16),
                      pair(_predictionCard(context), _matrixCard(context)),
                      if (hasSites) ...[
                        const SizedBox(height: 16),
                        Cs2HeatmapCard(
                          map: _map,
                          heatmap: _heat,
                          loading: _heatLoading,
                          prediction: _loading ? null : _prediction,
                        ),
                      ],
                      const SizedBox(height: 16),
                      pair(_coverageCard(context), _dataCard(context)),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final l = L.of(context);
    final luma = context.luma;
    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LumaIconBadge(
          icon: Icons.sports_esports_outlined,
          color: luma.accent,
          size: 46,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.cs2DatasetSubtitle,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l.cs2DatasetDescription,
                style: TextStyle(color: luma.textSecondary, fontSize: 13.5),
              ),
            ],
          ),
        ),
      ],
    );
    final source = LumaSegmentedTabs(
      tabs: [l.cs2DatasetPublished, l.cs2DatasetPrivate],
      selectedIndex: _personal ? 1 : 0,
      onSelect: (index) => _selectSource(index == 1),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [title, const SizedBox(height: 16), source],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: title),
        const SizedBox(width: 24),
        source,
      ],
    );
  }

  Widget _filters(BuildContext context, bool wide) {
    final l = L.of(context);
    final map = DropdownButtonFormField<String>(
      key: ValueKey(_map),
      initialValue: _map,
      isExpanded: true,
      menuMaxHeight: 420,
      decoration: InputDecoration(
        labelText: l.cs2DatasetMap,
        prefixIcon: const Icon(Icons.map_outlined, size: 20),
      ),
      items: [
        for (final map in _maps)
          DropdownMenuItem(
            value: map,
            child: Text(cs2MapName(map), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) {
        if (value != null) _selectMap(value);
      },
    );
    final previous = DropdownButtonFormField<int>(
      key: ValueKey(_previous),
      initialValue: _previous?.index ?? -1,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.cs2DatasetPrevious,
        prefixIcon: const Icon(Icons.history, size: 20),
      ),
      items: [
        DropdownMenuItem(value: -1, child: Text(l.cs2DatasetAny)),
        for (final outcome in Cs2Outcome.values)
          DropdownMenuItem(
            value: outcome.index,
            child: Text(_outcomeLabel(l, outcome)),
          ),
      ],
      onChanged: cs2BombMapId(_map) == null
          ? null
          : (value) => setState(
              () => _previous = value == null || value < 0
                  ? null
                  : Cs2Outcome.values[value],
            ),
    );
    return LumaCard(
      child: wide
          ? Row(
              children: [
                Expanded(child: map),
                const SizedBox(width: 16),
                Expanded(child: previous),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [map, const SizedBox(height: 12), previous],
            ),
    );
  }

  Widget _stats(BuildContext context, bool wide) {
    final l = L.of(context);
    final luma = context.luma;
    final number = MaterialLocalizations.of(context).formatDecimal;
    final odds = _odds;
    final overall = odds?.overall;
    final hasRounds = overall != null && overall.sampleSize > 0;
    final top = hasRounds ? _prediction!.ranking.first : null;
    final repeat = odds?.repeatRate;
    final heat = _heat;
    String percent(double value) => '${(value * 100).round()}%';
    final tiles = [
      _StatTile(
        icon: Icons.flag_outlined,
        color: luma.accent,
        label: l.cs2DatasetStatRounds,
        value: hasRounds ? number(overall.sampleSize) : '—',
        caption: cs2MapName(_map),
      ),
      _StatTile(
        icon: Icons.trending_up,
        color: luma.success,
        label: l.cs2DatasetStatLikely,
        value: top == null ? '—' : _outcomeShort(l, top),
        caption: top == null
            ? ''
            : percent(_prediction!.counts[top.index] / _prediction!.sampleSize),
      ),
      _StatTile(
        icon: Icons.repeat,
        color: luma.warning,
        label: l.cs2DatasetStatRepeat,
        value: repeat == null ? '—' : percent(repeat),
        caption: l.cs2DatasetStatRepeatHint,
      ),
      _StatTile(
        icon: Icons.movie_outlined,
        color: cs2CtColor,
        label: l.cs2DatasetStatReplays,
        value: heat == null || heat.replays == 0 ? '—' : number(heat.replays),
        caption: heat == null || heat.samples == 0
            ? ''
            : l.cs2DatasetStatPositions(number(heat.samples)),
      ),
    ];
    if (wide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: tiles[i]),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < tiles.length; row += 2) ...[
          if (row > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[row]),
                const SizedBox(width: 12),
                Expanded(child: tiles[row + 1]),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _predictionCard(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final prediction = _prediction;
    final note = TextStyle(color: luma.textSecondary, fontSize: 12.5);
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(icon: Icons.insights, title: l.cs2DatasetNext),
          const SizedBox(height: 14),
          if (_loading)
            LinearProgressIndicator(
              color: luma.accent,
              backgroundColor: luma.border,
            )
          else if (_error case final error?) ...[
            Text(error, style: TextStyle(color: luma.textSecondary)),
            if (_repo?.online == true || _repo == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _load,
                  child: Text(l.cs2DatasetRetry),
                ),
              ),
          ] else if (cs2BombMapId(_map) == null)
            Text(l.cs2DatasetNoSites, style: note)
          else if (prediction == null || prediction.sampleSize == 0)
            Text(l.cs2DatasetNoRounds, style: note)
          else ...[
            if (_offline)
              _Note(icon: Icons.cloud_off, text: l.cs2DatasetOffline),
            if (_previous != null && !prediction.conditioned)
              _Note(icon: Icons.info_outline, text: l.cs2DatasetFallback),
            Text(l.cs2DatasetSample(prediction.sampleSize), style: note),
            const SizedBox(height: 6),
            for (final outcome in prediction.ranking)
              _ProbabilityRow(
                label: _outcomeLabel(l, outcome),
                color: _outcomeColor(luma, outcome),
                chance:
                    prediction.counts[outcome.index] / prediction.sampleSize,
                count: prediction.counts[outcome.index],
                leading: outcome == prediction.ranking.first,
              ),
          ],
        ],
      ),
    );
  }

  Widget _matrixCard(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final odds = _loading ? null : _odds;
    final ready = odds != null && odds.overall.sampleSize > 0;
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            icon: Icons.grid_view_rounded,
            title: l.cs2DatasetMatrix,
            subtitle: l.cs2DatasetMatrixHelp,
          ),
          const SizedBox(height: 14),
          if (!ready)
            Text(
              _loading ? '' : l.cs2DatasetCoverageNone,
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            )
          else
            _TransitionTable(
              odds: odds,
              highlight: _previous,
              labels: [
                for (final outcome in Cs2Outcome.values)
                  _outcomeShort(l, outcome),
              ],
              colors: [
                for (final outcome in Cs2Outcome.values)
                  _outcomeColor(luma, outcome),
              ],
              onRow: (outcome) => setState(
                () => _previous = _previous == outcome ? null : outcome,
              ),
            ),
        ],
      ),
    );
  }

  Widget _coverageCard(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final coverage = _coverage.take(8).toList();
    final peak = coverage.isEmpty ? 1 : coverage.first.$2;
    final number = MaterialLocalizations.of(context).formatDecimal;
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            icon: Icons.leaderboard_outlined,
            title: l.cs2DatasetCoverage,
            subtitle: coverage.isEmpty ? null : l.cs2DatasetCoverageHelp,
          ),
          const SizedBox(height: 12),
          if (coverage.isEmpty)
            Text(
              l.cs2DatasetCoverageNone,
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            )
          else
            for (final (map, rounds) in coverage)
              _CoverageRow(
                name: cs2MapName(map),
                rounds: number(rounds),
                share: rounds / peak,
                selected: map == _map,
                onTap: () => _selectMap(map),
              ),
        ],
      ),
    );
  }

  Widget _dataCard(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final canEdit = _repo != null && !_busy;
    final note = TextStyle(color: luma.textSecondary, fontSize: 12.5);
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            icon: _personal ? Icons.lock_outline : Icons.public,
            title: _personal ? l.cs2DatasetPrivate : l.cs2DatasetPublished,
          ),
          const SizedBox(height: 14),
          if (_personal) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: canEdit ? _addManually : null,
                  icon: const Icon(Icons.add),
                  label: Text(l.cs2DatasetManual),
                ),
                OutlinedButton.icon(
                  onPressed: canEdit && _repo!.online ? _upload : null,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(l.cs2DatasetUpload),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Note(icon: Icons.shield_outlined, text: l.cs2DatasetReplayPrivacy),
            if (_repo?.online == false)
              _Note(icon: Icons.login, text: l.cs2DatasetReplaySignIn),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_canDownload && _publishedMaps.isNotEmpty)
                  FilledButton.icon(
                    onPressed: canEdit ? _download : null,
                    icon: const Icon(Icons.download),
                    label: Text(l.cs2DatasetDownload),
                  ),
                if (_repo?.downloaded != null)
                  OutlinedButton.icon(
                    onPressed: canEdit ? _export : null,
                    icon: const Icon(Icons.save_alt),
                    label: Text(l.cs2DatasetExport),
                  ),
              ],
            ),
            if (!_canDownload && _publishedMaps.isNotEmpty)
              _Note(
                icon: Icons.workspace_premium_outlined,
                text: l.cs2DatasetPaidDownload,
              ),
            if (_repo?.online == false) Text(l.cs2DatasetSignIn, style: note),
          ],
          if (_busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              color: luma.accent,
              backgroundColor: luma.border,
            ),
          ],
        ],
      ),
    );
  }
}

String _outcomeLabel(L l, Cs2Outcome outcome) => switch (outcome) {
  Cs2Outcome.a => l.cs2DatasetSiteA,
  Cs2Outcome.b => l.cs2DatasetSiteB,
  Cs2Outcome.other => l.cs2DatasetOther,
};

String _outcomeShort(L l, Cs2Outcome outcome) => switch (outcome) {
  Cs2Outcome.a => 'A',
  Cs2Outcome.b => 'B',
  Cs2Outcome.other => l.cs2DatasetOtherShort,
};

Color _outcomeColor(LumaPalette luma, Cs2Outcome outcome) => switch (outcome) {
  Cs2Outcome.a => luma.accent,
  Cs2Outcome.b => luma.warning,
  Cs2Outcome.other => luma.textMuted,
};

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LumaIconBadge(icon: icon, color: luma.accent, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: luma.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.caption,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LumaIconBadge(icon: icon, color: color, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProbabilityRow extends StatelessWidget {
  const _ProbabilityRow({
    required this.label,
    required this.color,
    required this.chance,
    required this.count,
    required this.leading,
  });

  final String label;
  final Color color;
  final double chance;
  final int count;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final percent = '${(chance * 100).toStringAsFixed(1)}%';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: leading ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              Text(
                MaterialLocalizations.of(context).formatDecimal(count),
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                child: Text(
                  percent,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: chance,
              minHeight: 8,
              color: color,
              backgroundColor: luma.border,
            ),
          ),
        ],
      ),
    );
  }
}

/// Last round down the side, next round across the top: each cell is how
/// often T went from one to the other. Tapping a row picks it as the
/// previous round.
class _TransitionTable extends StatelessWidget {
  const _TransitionTable({
    required this.odds,
    required this.highlight,
    required this.labels,
    required this.colors,
    required this.onRow,
  });

  final Cs2MapOdds odds;
  final Cs2Outcome? highlight;
  final List<String> labels;
  final List<Color> colors;
  final ValueChanged<Cs2Outcome> onRow;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final head = TextStyle(
      color: luma.textMuted,
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
    );
    Widget headCell(String text, {Color? dot}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(text, style: head, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${l.cs2DatasetMatrixLast} ↓',
                style: head,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final (i, label) in labels.indexed)
              Expanded(child: headCell(label, dot: colors[i])),
          ],
        ),
        for (final outcome in Cs2Outcome.values)
          _row(context, outcome, headCell),
        const SizedBox(height: 8),
        Text(
          '${l.cs2DatasetMatrixNext} →',
          textAlign: TextAlign.end,
          style: head,
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    Cs2Outcome outcome,
    Widget Function(String, {Color? dot}) headCell,
  ) {
    final luma = context.luma;
    final row = odds.after[outcome.index];
    final selected = highlight == outcome;
    final peak = row.conditioned ? row.counts.reduce(math.max) : 0;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        onTap: () => onRow(outcome),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? luma.accent : Colors.transparent,
            ),
          ),
          padding: const EdgeInsets.all(3),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: headCell(
                    labels[outcome.index],
                    dot: colors[outcome.index],
                  ),
                ),
              ),
              for (final next in Cs2Outcome.values)
                Expanded(
                  child: _cell(
                    context,
                    row.conditioned ? row.counts[next.index] : null,
                    row.sampleSize,
                    colors[next.index],
                    strongest:
                        row.conditioned &&
                        peak > 0 &&
                        row.counts[next.index] == peak,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    int? count,
    int total,
    Color color, {
    required bool strongest,
  }) {
    final luma = context.luma;
    final share = count == null || total == 0 ? null : count / total;
    return Container(
      height: 48,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: share == null
            ? luma.background.withValues(alpha: 0.5)
            : Color.lerp(luma.background, color, 0.12 + 0.55 * share),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: strongest ? color : luma.border,
          width: strongest ? 1.5 : 1,
        ),
      ),
      alignment: Alignment.center,
      child: share == null
          ? Text('—', style: TextStyle(color: luma.textMuted))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${(share * 100).round()}%',
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '$count',
                  style: TextStyle(color: luma.textSecondary, fontSize: 10.5),
                ),
              ],
            ),
    );
  }
}

class _CoverageRow extends StatelessWidget {
  const _CoverageRow({
    required this.name,
    required this.rounds,
    required this.share,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String rounds;
  final double share;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? luma.accentSubtle : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 110,
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? luma.accent : luma.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: share.clamp(0.0, 1.0),
                  minHeight: 8,
                  color: selected
                      ? luma.accent
                      : luma.accent.withValues(alpha: 0.55),
                  backgroundColor: luma.border,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 52,
              child: Text(
                rounds,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cs2RoundEntry extends StatefulWidget {
  const _Cs2RoundEntry({required this.initialMap});

  final String initialMap;

  @override
  State<_Cs2RoundEntry> createState() => _Cs2RoundEntryState();
}

class _Cs2RoundEntryState extends State<_Cs2RoundEntry> {
  final _form = GlobalKey<FormState>();
  late final _map = TextEditingController(
    text: cs2BombMapId(widget.initialMap) ?? '',
  );
  final _rounds = TextEditingController();

  @override
  void dispose() {
    _map.dispose();
    _rounds.dispose();
    super.dispose();
  }

  List<Cs2Outcome?> _outcomes(String raw) => raw
      .toLowerCase()
      .split(RegExp(r'[\s,]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => Cs2Outcome.values.asNameMap()[part])
      .toList();

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return AlertDialog(
      title: Text(l.cs2DatasetManual),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.cs2DatasetManualHelp),
            const SizedBox(height: 12),
            TextFormField(
              controller: _map,
              decoration: InputDecoration(
                labelText: l.cs2DatasetMapId,
                hintText: 'de_mirage',
              ),
              validator: (value) => cs2BombMapId(value ?? '') == null
                  ? l.cs2DatasetInvalidMap
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _rounds,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: l.cs2DatasetRounds,
                hintText: 'A, B, Other, A',
              ),
              validator: (value) {
                final outcomes = _outcomes(value ?? '');
                return outcomes.isEmpty ||
                        outcomes.length > cs2MaxManualRounds ||
                        outcomes.contains(null)
                    ? l.cs2DatasetInvalidRounds
                    : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.of(context).pop(
              Cs2Match(cs2BombMapId(_map.text)!, [
                _outcomes(_rounds.text).cast<Cs2Outcome>(),
              ]),
            );
          },
          child: Text(l.cs2DatasetSave),
        ),
      ],
    );
  }
}
