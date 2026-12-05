import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_catalog_repository.dart';
import 'ai_catalog_scope.dart';
import 'ai_leaderboard_format.dart';
import 'ai_leaderboard_sort.dart';
import 'ai_model.dart';
import 'ai_model_detail_page.dart';
import 'vendor_logos.dart';

/// The Leaderboard's **Table** view: every model the luma server knows
/// about, ranked, with the ratings and the running costs side by side.
///
/// The catalogue lives on the server: devices with an approved account
/// download it and cache it (see [AiCatalogRepository]), and devices without
/// one get an empty state pointing at sign-in instead of numbers.
class AiLeaderboardTableView extends StatefulWidget {
  const AiLeaderboardTableView({super.key});

  @override
  State<AiLeaderboardTableView> createState() => _AiLeaderboardTableViewState();
}

class _AiLeaderboardTableViewState extends State<AiLeaderboardTableView> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _vertical = ScrollController();
  final ScrollController _horizontal = ScrollController();

  AiLeaderboardColumn _sortBy = AiLeaderboardColumn.llmStats;
  bool _descending = true;
  bool _openOnly = false;

  /// One row per model-and-effort pair instead of one per model — Artificial
  /// Analysis' layout, where "Opus (max)" and "Opus (high)" rank separately.
  bool _detailed = false;
  String? _vendor;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The scope isn't reachable from initState, and the first load has to wait
    // for it. Only ever kicked off once per tab lifetime.
    if (_started) return;
    _started = true;
    AiCatalogScope.of(context).load();
  }

  @override
  void dispose() {
    _search.dispose();
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _sort(AiLeaderboardColumn column) {
    setState(() {
      if (_sortBy == column) {
        _descending = !_descending;
      } else {
        _sortBy = column;
        // Ratings read best-first, names read A–Z: default each column to the
        // direction someone actually wants when they first click it.
        _descending = column.defaultDescending;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiCatalogScope.of(context);
    final t = L.of(context);

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (repo.loading) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }

        if (repo.catalog.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: LumaEmptyState(
              icon: Icons.leaderboard_outlined,
              title: t.aiLeaderboardTableEmptyTitle,
              subtitle: repo.canRefresh
                  ? t.aiLeaderboardTableLoadFailed
                  : t.aiLeaderboardTableSignInHint,
              action: LumaGhostButton(
                label: repo.refreshing
                    ? t.aiLeaderboardTableRefreshing
                    : t.commonRetry,
                icon: Icons.refresh_rounded,
                onTap: repo.refreshing
                    ? null
                    : () => repo.refreshFromServer(force: true),
              ),
            ),
          );
        }

        final models = _detailed
            ? expandEffortTiers(repo.catalog.models)
            : repo.catalog.models;
        final rows = filterAndSortModels(
          models,
          query: _search.text,
          vendor: _vendor,
          openWeightsOnly: _openOnly,
          sortBy: _sortBy,
          descending: _descending,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            // Below this the table would be mostly off-screen: ten columns
            // don't fit a phone, and a sideways-scrolling grid costs you the
            // model name the moment you look at a number. Cards instead.
            final narrow = constraints.maxWidth < _cardListBreakpoint;
            return Padding(
              padding: narrow
                  ? const EdgeInsets.fromLTRB(12, 12, 12, 12)
                  : const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FilterBar(
                    search: _search,
                    onSearchChanged: (_) => setState(() {}),
                    vendors: vendorsOf(repo.catalog.models),
                    vendor: _vendor,
                    onVendor: (v) => setState(() => _vendor = v),
                    openOnly: _openOnly,
                    onOpenOnly: (v) => setState(() => _openOnly = v),
                    detailed: _detailed,
                    onDetailed: (v) => setState(() => _detailed = v),
                    shown: rows.length,
                    total: models.length,
                    repo: repo,
                    // The header row is the only way to sort a table; the
                    // card list has no header, so it gets its own control.
                    sortBy: narrow ? _sortBy : null,
                    descending: _descending,
                    onSort: _sort,
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(
                              t.aiLeaderboardTableNoMatch,
                              style: TextStyle(color: context.luma.textMuted),
                            ),
                          )
                        : narrow
                        ? _LeaderboardCards(rows: rows, vertical: _vertical)
                        : _LeaderboardTable(
                            rows: rows,
                            sortBy: _sortBy,
                            descending: _descending,
                            onSort: _sort,
                            vertical: _vertical,
                            horizontal: _horizontal,
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ─── Filter bar ─────────────────────────────────────────────────────────────

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.search,
    required this.onSearchChanged,
    required this.vendors,
    required this.vendor,
    required this.onVendor,
    required this.openOnly,
    required this.onOpenOnly,
    required this.detailed,
    required this.onDetailed,
    required this.shown,
    required this.total,
    required this.repo,
    required this.sortBy,
    required this.descending,
    required this.onSort,
  });

  final TextEditingController search;
  final ValueChanged<String> onSearchChanged;
  final List<({String key, String name})> vendors;
  final String? vendor;
  final ValueChanged<String?> onVendor;
  final bool openOnly;
  final ValueChanged<bool> onOpenOnly;
  final bool detailed;
  final ValueChanged<bool> onDetailed;
  final int shown;
  final int total;
  final AiCatalogRepository repo;

  /// Non-null only in the card layout, where there is no header row to click.
  final AiLeaderboardColumn? sortBy;
  final bool descending;
  final ValueChanged<AiLeaderboardColumn> onSort;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    // Wrap, not Row: the controls flow onto a second line on a narrow window
    // rather than overflowing off the right edge.
    return LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            // Never wider than the pane it sits in. On a phone it takes the
            // whole line rather than leaving a stub of dead space beside it.
            width: constraints.maxWidth.isFinite && constraints.maxWidth < 240
                ? constraints.maxWidth
                : 240,
            height: 38,
            child: TextField(
              controller: search,
              onChanged: onSearchChanged,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                hintText: t.aiLeaderboardTableSearchHint,
                hintStyle: TextStyle(color: luma.textMuted, fontSize: 13),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: luma.textMuted,
                ),
                filled: true,
                fillColor: luma.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: luma.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: luma.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: luma.accent),
                ),
              ),
            ),
          ),
          _VendorMenu(vendors: vendors, selected: vendor, onSelect: onVendor),
          if (sortBy != null)
            _SortMenu(
              selected: sortBy!,
              descending: descending,
              onSort: onSort,
            ),
          _ToggleChip(
            value: openOnly,
            onChanged: onOpenOnly,
            icon: Icons.lock_open_rounded,
            label: t.aiLeaderboardTableOpenWeights,
            tooltip: t.aiLeaderboardTableOpenWeightsTooltip,
          ),
          _ToggleChip(
            value: detailed,
            onChanged: onDetailed,
            icon: Icons.tune_rounded,
            label: t.aiLeaderboardTableDetailed,
            tooltip: t.aiLeaderboardTableDetailedTooltip,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: luma.accentSubtle,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              shown == total
                  ? (detailed
                        ? t.aiLeaderboardTableVariantsCount(total)
                        : t.aiLeaderboardTableModelsCount(total))
                  : (detailed
                        ? t.aiLeaderboardTableShownOfVariants(shown, total)
                        : t.aiLeaderboardTableShownOfModels(shown, total)),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          // Refreshing is an operator action (the admin dashboard's
          // Maintenance tab), not something every client re-triggers — this
          // just states how current the data already is.
          _FreshnessLabel(repo: repo),
        ],
      ),
    );
  }
}

/// Says how old the numbers are and where they came from — a leaderboard that
/// doesn't date itself invites people to trust a stale price.
class _FreshnessLabel extends StatelessWidget {
  const _FreshnessLabel({required this.repo});

  final AiCatalogRepository repo;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final origin = switch (repo.source) {
      AiCatalogSource.none => t.aiLeaderboardOriginNotLoaded,
      AiCatalogSource.cached => t.aiLeaderboardOriginCached,
      AiCatalogSource.server => t.aiLeaderboardOriginServer,
    };
    final at = repo.refreshedAt;
    final text = at == null
        ? origin
        : t.aiLeaderboardFreshnessText(relativeDay(at), origin);
    return Tooltip(
      message: repo.error ?? t.aiLeaderboardFreshnessTooltip(text),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (repo.error != null) ...[
            Icon(Icons.cloud_off_rounded, size: 14, color: luma.textMuted),
            const SizedBox(width: 5),
          ],
          Text(text, style: TextStyle(color: luma.textMuted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _VendorMenu extends StatelessWidget {
  const _VendorMenu({
    required this.vendors,
    required this.selected,
    required this.onSelect,
  });

  final List<({String key, String name})> vendors;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final label = selected == null
        ? t.aiLeaderboardTableAllProviders
        : vendors.firstWhere((v) => v.key == selected).name;
    return PopupMenuButton<String?>(
      tooltip: t.aiLeaderboardTableFilterProvider,
      onSelected: (v) => onSelect(v == '' ? null : v),
      color: luma.surface,
      itemBuilder: (context) => [
        PopupMenuItem(value: '', child: Text(t.aiLeaderboardTableAllProviders)),
        for (final v in vendors)
          PopupMenuItem(value: v.key, child: Text(v.name)),
      ],
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: luma.surface,
          border: Border.all(color: luma.border),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
            const SizedBox(width: 6),
            Icon(Icons.expand_more_rounded, size: 18, color: luma.textMuted),
          ],
        ),
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  const _ToggleChip({
    required this.value,
    required this.onChanged,
    required this.icon,
    required this.label,
    required this.tooltip,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData icon;
  final String label;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: value ? luma.accentSubtle : luma.surface,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(!value),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: value ? luma.accent : luma.border),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: value ? luma.accent : luma.textMuted,
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    color: value ? luma.textPrimary : luma.textSecondary,
                    fontSize: 13,
                    fontWeight: value ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sort picker for the card layout. The table sorts by clicking a header;
/// cards have no headers, so the same set of columns is offered as a menu,
/// with a second tap on the current one flipping the direction.
class _SortMenu extends StatelessWidget {
  const _SortMenu({
    required this.selected,
    required this.descending,
    required this.onSort,
  });

  final AiLeaderboardColumn selected;
  final bool descending;
  final ValueChanged<AiLeaderboardColumn> onSort;

  static const _sortable = [
    AiLeaderboardColumn.llmStats,
    AiLeaderboardColumn.codeArena,
    AiLeaderboardColumn.params,
    AiLeaderboardColumn.context,
    AiLeaderboardColumn.price,
    AiLeaderboardColumn.name,
  ];

  static String _title(AiLeaderboardColumn c) {
    final label = c.label.toLowerCase();
    return label[0].toUpperCase() + label.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return PopupMenuButton<AiLeaderboardColumn>(
      tooltip: t.aiLeaderboardTableSortBy,
      onSelected: onSort,
      color: luma.surface,
      itemBuilder: (context) => [
        for (final c in _sortable)
          PopupMenuItem(
            value: c,
            child: Row(
              children: [
                Expanded(child: Text(_title(c))),
                if (c == selected)
                  Icon(
                    descending
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 15,
                    color: luma.accent,
                  ),
              ],
            ),
          ),
      ],
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: luma.surface,
          border: Border.all(color: luma.border),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 16, color: luma.textMuted),
            const SizedBox(width: 6),
            Text(
              _title(selected),
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
            const SizedBox(width: 4),
            Icon(
              descending
                  ? Icons.arrow_drop_down_rounded
                  : Icons.arrow_drop_up_rounded,
              size: 18,
              color: luma.accent,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Table ──────────────────────────────────────────────────────────────────

/// Use cards on phones so the model name stays alongside its stats.
const double _cardListBreakpoint = 640;

/// Column widths, in the order the table renders them. Fixed rather than
/// flexible so the header and every row line up while the whole table scrolls
/// sideways on a narrow window. Each is sized to its own header *label*, not
/// just its data — "INTELLIGENCE" and "CODE ARENA" are the longest words in
/// the row and set the floor other columns don't need.
///
/// These are the *minimums*; on a wide pane [_ColumnWidths.forWidth] grows
/// them — see there for how the extra space is split.
const double _wRank = 68;
const double _wModel = 220;
const double _wScore = 134;
const double _wArena = 112;
const double _wParams = 90;
const double _wContext = 98;
const double _wPrice = 96;
const double _wLicense = 88;
const double _cellInset = 12;
const double _tableWidth =
    _wRank +
    _wModel +
    _wScore +
    _wArena +
    _wParams +
    _wContext +
    _wPrice +
    _wLicense;

/// How much wider than its minimum the model name column is allowed to grow.
/// Long names still get a little more room on a wide pane, but the column
/// isn't the thing that should soak up most of the window — the data
/// columns are, so they stay legible instead of pinned at their minimum.
const double _wModelMaxGrowth = 140;

/// The widths actually used for one layout pass: the minimums above on a
/// narrow window, grown to fill a wide one. The model column takes a capped
/// share of the extra space ([_wModelMaxGrowth]); everything past that is
/// split across the data columns in proportion to their own minimum width,
/// so a wide pane reads more comfortably everywhere rather than just growing
/// the name column into empty space.
class _ColumnWidths {
  const _ColumnWidths({
    required this.model,
    required this.score,
    required this.arena,
    required this.params,
    required this.context,
    required this.price,
  });

  factory _ColumnWidths.forWidth(double maxWidth) {
    final slack = maxWidth - _tableWidth;
    if (slack <= 0) {
      return const _ColumnWidths(
        model: _wModel,
        score: _wScore,
        arena: _wArena,
        params: _wParams,
        context: _wContext,
        price: _wPrice,
      );
    }
    final modelGrowth = (slack * 0.38).clamp(0.0, _wModelMaxGrowth);
    final remaining = slack - modelGrowth;
    const flexBase = _wScore + _wArena + _wParams + _wContext + _wPrice;
    final scale = 1 + remaining / flexBase;
    return _ColumnWidths(
      model: _wModel + modelGrowth,
      score: _wScore * scale,
      arena: _wArena * scale,
      params: _wParams * scale,
      context: _wContext * scale,
      price: _wPrice * scale,
    );
  }

  final double model;
  final double score;
  final double arena;
  final double params;
  final double context;
  final double price;
}

class _LeaderboardTable extends StatelessWidget {
  const _LeaderboardTable({
    required this.rows,
    required this.sortBy,
    required this.descending,
    required this.onSort,
    required this.vertical,
    required this.horizontal,
  });

  final List<AiModel> rows;
  final AiLeaderboardColumn sortBy;
  final bool descending;
  final ValueChanged<AiLeaderboardColumn> onSort;
  final ScrollController vertical;
  final ScrollController horizontal;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LayoutBuilder(
      builder: (context, constraints) {
        // On a window wider than the table's minimum width, the columns grow
        // to fill the pane instead of leaving a blank strip of card
        // background past the License column. On a narrower window
        // everything stays at its minimum and the table scrolls sideways as
        // usual — nothing here changes that.
        final fills = constraints.maxWidth > _tableWidth;
        final widths = _ColumnWidths.forWidth(constraints.maxWidth);
        final contentWidth = fills ? constraints.maxWidth : _tableWidth;

        return Container(
          decoration: BoxDecoration(
            color: luma.surface,
            border: Border.all(color: luma.border),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Scrollbar(
            controller: horizontal,
            // Nothing to scroll once the columns have absorbed the slack — a
            // full-width thumb representing 100% coverage would just be
            // visual noise.
            thumbVisibility: !fills,
            child: SingleChildScrollView(
              controller: horizontal,
              scrollDirection: Axis.horizontal,
              physics: fills ? const NeverScrollableScrollPhysics() : null,
              child: SizedBox(
                width: contentWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeaderRow(
                      sortBy: sortBy,
                      descending: descending,
                      onSort: onSort,
                      widths: widths,
                    ),
                    Container(height: 1, color: luma.border),
                    Expanded(
                      child: Scrollbar(
                        controller: vertical,
                        thumbVisibility: true,
                        child: ListView.builder(
                          controller: vertical,
                          // 324 rows today and growing with every model
                          // release — built lazily so scrolling stays smooth.
                          itemCount: rows.length,
                          itemExtent: 54,
                          itemBuilder: (context, i) => _ModelRow(
                            model: rows[i],
                            rank: i + 1,
                            widths: widths,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The phone layout: one card per model, everything the table's ten columns
/// carry laid out down the card instead of across the screen. No horizontal
/// scroll, so a flick never takes the model's name off the edge, and the
/// whole card is the tap target for the detail page.
class _LeaderboardCards extends StatelessWidget {
  const _LeaderboardCards({required this.rows, required this.vertical});

  final List<AiModel> rows;
  final ScrollController vertical;

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: vertical,
      child: ListView.separated(
        controller: vertical,
        padding: EdgeInsets.zero,
        itemCount: rows.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _ModelCard(model: rows[i], rank: i + 1),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({required this.model, required this.rank});

  final AiModel model;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final open = model.openWeights;
    final licence = _licenceText(t, model);

    return Material(
      color: luma.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AiModelDetailPage(modelId: model.id),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            border: Border.all(color: luma.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color: luma.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  _ModelVendorLogo(model: model),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          model.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        Text(
                          model.vendorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: licence,
                    child: Semantics(
                      label: licence,
                      child: Icon(
                        open ? Icons.lock_open_rounded : Icons.lock_rounded,
                        size: 17,
                        color: open ? luma.success : luma.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Ratings first, tinted the same way the table tints them, then
              // the plain facts. Wrap so a narrow phone reflows instead of
              // clipping the last one.
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _CardScore(
                    label: t.aiLeaderboardDetailRatingIntelligence,
                    value: model.llmStatsIndex,
                  ),
                  _CardScore(
                    label: t.aiLeaderboardTableArena,
                    value: model.codeArena,
                    tinted: false,
                    format: (v) => v.round().toString(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [
                  if (formatPrice(model.avgPricePerM) case final p?)
                    t.aiLeaderboardCardPricePerM(p),
                  if (formatTokens(model.contextTokens) case final c?)
                    t.aiLeaderboardCardContext(c),
                  if (formatParams(model.parametersB) case final p?)
                    t.aiLeaderboardCardParams(p),
                ].join('  ·  '),
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelVendorLogo extends StatelessWidget {
  const _ModelVendorLogo({required this.model});

  final AiModel model;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: VendorLogo(
      vendor: model.vendor,
      vendorName: model.vendorName,
      size: 28,
    ),
  );
}

/// One rating on a card: the label spelled out, since there is no column
/// header above it to say what the number means.
class _CardScore extends StatelessWidget {
  const _CardScore({
    required this.label,
    required this.value,
    this.tinted = true,
    this.format,
  });

  final String label;
  final double? value;
  final bool tinted;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final v = value;
    // Same 30–80 stretch as the table's cells, so a model reads the same on
    // both layouts.
    final t = v == null ? 0.0 : ((v - 30) / 50).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: v == null || !tinted
            ? luma.background
            : luma.accent.withValues(alpha: 0.10 + 0.22 * t),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            v == null ? '–' : (format ?? (double x) => x.toStringAsFixed(1))(v),
            style: TextStyle(
              color: v == null ? luma.textMuted : luma.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.sortBy,
    required this.descending,
    required this.onSort,
    required this.widths,
  });

  final AiLeaderboardColumn sortBy;
  final bool descending;
  final ValueChanged<AiLeaderboardColumn> onSort;
  final _ColumnWidths widths;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.rail,
      child: SizedBox(
        height: 46,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeaderCell(
              column: AiLeaderboardColumn.rank,
              width: _wRank,
              align: MainAxisAlignment.center,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.name,
              width: widths.model,
              align: MainAxisAlignment.start,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.llmStats,
              width: widths.score,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.codeArena,
              width: widths.arena,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.params,
              width: widths.params,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.context,
              width: widths.context,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.price,
              width: widths.price,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
            _HeaderCell(
              column: AiLeaderboardColumn.license,
              width: _wLicense,
              align: MainAxisAlignment.center,
              sortBy: sortBy,
              descending: descending,
              onSort: onSort,
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.column,
    required this.width,
    required this.sortBy,
    required this.descending,
    required this.onSort,
    this.align = MainAxisAlignment.end,
  });

  final AiLeaderboardColumn column;
  final double width;
  final AiLeaderboardColumn sortBy;
  final bool descending;
  final ValueChanged<AiLeaderboardColumn> onSort;
  final MainAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final active = sortBy == column;
    final indicator = Icon(
      descending ? Icons.south_rounded : Icons.north_rounded,
      size: 11,
      color: luma.accent,
    );
    return SizedBox(
      width: width,
      child: Tooltip(
        message: column.help,
        waitDuration: const Duration(milliseconds: 300),
        child: Semantics(
          // The sort state has to be announced, not just drawn as an arrow.
          label: active
              ? (descending
                    ? t.aiLeaderboardTableSortedDescending(column.label)
                    : t.aiLeaderboardTableSortedAscending(column.label))
              : t.aiLeaderboardTableNotSorted(column.label),
          button: true,
          child: Ink(
            color: active ? luma.accentSubtle : null,
            child: InkWell(
              onTap: () => onSort(column),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _cellInset),
                child: Row(
                  mainAxisAlignment: align,
                  children: [
                    if (active && align == MainAxisAlignment.end) ...[
                      indicator,
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        column.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? luma.textPrimary : luma.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    if (active && align != MainAxisAlignment.end) ...[
                      const SizedBox(width: 4),
                      indicator,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.model,
    required this.rank,
    required this.widths,
  });

  final AiModel model;
  final int rank;
  final _ColumnWidths widths;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: rank.isOdd
          ? luma.surface
          : Color.alphaBlend(
              luma.surfaceHover.withValues(alpha: 0.28),
              luma.surface,
            ),
      child: InkWell(
        hoverColor: luma.accent.withValues(alpha: 0.11),
        focusColor: luma.accentSubtle,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AiModelDetailPage(modelId: model.id),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: luma.border.withValues(alpha: 0.5)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: _wRank,
                child: Text(
                  '$rank',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              SizedBox(
                width: widths.model,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _cellInset),
                  child: Row(
                    children: [
                      _ModelVendorLogo(model: model),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              model.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              model.vendorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _ScoreCell(value: model.llmStatsIndex, width: widths.score),
              _NumberCell(
                width: widths.arena,
                text: model.codeArena?.round().toString(),
              ),
              _NumberCell(
                width: widths.params,
                text: formatParams(model.parametersB),
              ),
              _NumberCell(
                width: widths.context,
                text: formatTokens(model.contextTokens),
              ),
              _NumberCell(
                width: widths.price,
                text: formatPrice(model.avgPricePerM),
                emphasized: true,
              ),
              _LicenseCell(model: model),
            ],
          ),
        ),
      ),
    );
  }
}

/// The intelligence score with a proportional visual indicator.
class _ScoreCell extends StatelessWidget {
  const _ScoreCell({required this.value, required this.width});

  final double? value;
  final double width;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    if (value == null) {
      return SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _cellInset),
          child: Text(
            '–',
            textAlign: TextAlign.right,
            style: TextStyle(color: luma.textMuted, fontSize: 13),
          ),
        ),
      );
    }
    final progress = (value! / 100).clamp(0.0, 1.0);
    return SizedBox(
      width: width,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: _cellInset),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: luma.accentSubtle,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 30,
                  child: ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(3),
                      color: luma.accent,
                      backgroundColor: luma.accent.withValues(alpha: 0.20),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  value!.toStringAsFixed(1),
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NumberCell extends StatelessWidget {
  const _NumberCell({
    required this.width,
    required this.text,
    this.emphasized = false,
  });

  final double width;
  final String? text;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _cellInset),
        child: Text(
          text ?? '–',
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: text == null
                ? luma.textMuted
                : emphasized
                ? luma.textPrimary
                : luma.textSecondary,
            fontWeight: emphasized ? FontWeight.w600 : FontWeight.w400,
            fontSize: 12.5,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

String _licenceText(L t, AiModel model) => !model.openWeights
    ? t.aiLeaderboardDetailProprietary
    : model.licenseName == null
    ? t.aiLeaderboardDetailOpenWeights
    : t.aiLeaderboardDetailOpenWeightsLicensed(model.licenseName!);

/// Open padlock = the weights are downloadable. Icon plus a tooltip naming
/// the licence, so the meaning never rests on the glyph alone.
class _LicenseCell extends StatelessWidget {
  const _LicenseCell({required this.model});

  final AiModel model;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final open = model.openWeights;
    final label = _licenceText(L.of(context), model);
    return SizedBox(
      width: _wLicense,
      child: Center(
        child: Tooltip(
          message: label,
          child: Semantics(
            label: label,
            child: Icon(
              open ? Icons.lock_open_rounded : Icons.lock_rounded,
              size: 17,
              color: open ? luma.success : luma.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
