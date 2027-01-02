import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../spotify_models.dart';
import '../spotify_scope.dart';
import '../spotify_stats.dart';
import 'account_shared.dart';
import 'spotify_widgets.dart';

/// Opens the story of one artist, track or album. Without an imported
/// history there is none to tell, so Spotify itself opens instead.
Future<void> showSpotifyDetail(
  BuildContext context,
  SpotifyKind kind,
  SpotifyItem item,
) async {
  final repository = SpotifyScope.of(context);
  final detail = repository.history?.detail(kind, item);
  if (detail == null) {
    await openExternal(spotifyLink(kind, item));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => SpotifyScope(
      repository: repository,
      child: _DetailDialog(kind: kind, item: item, detail: detail),
    ),
  );
}

String spotifyLink(SpotifyKind kind, SpotifyItem item) =>
    item.url ??
    Uri(
      scheme: 'https',
      host: 'open.spotify.com',
      pathSegments: [
        'search',
        [item.name, if (item.subtitle.isNotEmpty) item.subtitle].join(' '),
        switch (kind) {
          SpotifyKind.artist => 'artists',
          SpotifyKind.track => 'tracks',
          SpotifyKind.album => 'albums',
        },
      ],
    ).toString();

/// Opens the long version of a ranking, with a search field.
Future<void> showSpotifyRanking(
  BuildContext context, {
  required String title,
  required SpotifyKind kind,
  required List<SpotifyItem> items,
  required SpotifySort sort,
  required bool showChange,
}) {
  final repository = SpotifyScope.of(context);
  return showDialog<void>(
    context: context,
    builder: (_) => SpotifyScope(
      repository: repository,
      child: _RankingDialog(
        title: title,
        kind: kind,
        items: items,
        sort: sort,
        showChange: showChange,
      ),
    ),
  );
}

class _DetailDialog extends StatelessWidget {
  const _DetailDialog({
    required this.kind,
    required this.item,
    required this.detail,
  });

  final SpotifyKind kind;
  final SpotifyItem item;
  final SpotifyDetail detail;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final mostPlayed = detail.tracks.firstOrNull?.milliseconds ?? 0;
    final phone = MediaQuery.sizeOf(context).width < 700;
    return Dialog(
      backgroundColor: luma.surface,
      insetPadding: EdgeInsets.symmetric(
        horizontal: phone ? 16 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            phone ? 16 : 22,
            phone ? 18 : 22,
            phone ? 16 : 22,
            14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SpotifyCover(
                    item: item,
                    kind: kind,
                    size: phone ? 68 : 104,
                    radius: 12,
                  ),
                  SizedBox(width: phone ? 12 : 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 20,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (item.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                        const SizedBox(height: 3),
                        Text(
                          t.spotifyRangeAll,
                          style: TextStyle(color: luma.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SpotifyTileGrid(
                minWidth: 120,
                maxColumns: 2,
                children: [
                  AccountStatTile(
                    icon: Icons.timer_outlined,
                    label: t.spotifyHistoryMinutes,
                    value: spotifyMinutes(t, detail.milliseconds),
                  ),
                  AccountStatTile(
                    icon: Icons.play_arrow_rounded,
                    label: t.spotifyHistoryPlays,
                    value: formatCount(detail.plays),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Line(
                label: t.spotifyFirstPlayed,
                value: formatDate(detail.first.toLocal()),
              ),
              _Line(
                label: t.spotifyLastPlayed,
                value: formatDate(detail.last.toLocal()),
              ),
              if (detail.timeline.length > 1) ...[
                const SizedBox(height: 16),
                SpotifyBarChart(
                  height: 96,
                  bars: spotifyTimelineBars(
                    t,
                    detail.timeline,
                    SpotifyBucketSize.month,
                    SpotifySort.time,
                  ),
                ),
              ],
              if (detail.tracks.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  t.spotifyTopTracks,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                for (final (index, track) in detail.tracks.indexed)
                  SpotifyRow(
                    item: track,
                    kind: SpotifyKind.track,
                    rank: index + 1,
                    share: mostPlayed == 0
                        ? null
                        : track.milliseconds! / mostPlayed,
                    onTap: () =>
                        openExternal(spotifyLink(SpotifyKind.track, track)),
                  ),
              ],
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  AccountLinkButton(
                    label: t.spotifyOpen,
                    icon: Icons.open_in_new_rounded,
                    onTap: () => openExternal(spotifyLink(kind, item)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(t.commonClose),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
          ),
          Text(value, style: TextStyle(color: luma.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }
}

class _RankingDialog extends StatefulWidget {
  const _RankingDialog({
    required this.title,
    required this.kind,
    required this.items,
    required this.sort,
    required this.showChange,
  });

  final String title;
  final SpotifyKind kind;
  final List<SpotifyItem> items;
  final SpotifySort sort;
  final bool showChange;

  @override
  State<_RankingDialog> createState() => _RankingDialogState();
}

class _RankingDialogState extends State<_RankingDialog> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final matches = [
      for (final (index, item) in widget.items.indexed)
        if ('${item.name} ${item.subtitle}'.toLowerCase().contains(_query))
          (index + 1, item),
    ];
    return Dialog(
      backgroundColor: luma.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t.commonClose,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    color: luma.textSecondary,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
              child: TextField(
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                style: TextStyle(color: luma.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: t.commonSearch,
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                ),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        t.commonNoResults,
                        style: TextStyle(color: luma.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final (rank, item) = matches[index];
                        return SpotifyRow(
                          item: item,
                          kind: widget.kind,
                          rank: rank,
                          sort: widget.sort,
                          showChange: widget.showChange,
                          share: spotifyShare(
                            item,
                            widget.items.first,
                            widget.sort,
                          ),
                          onTap: () =>
                              showSpotifyDetail(context, widget.kind, item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How [item] compares with the [top] of its list. Null without numbers.
double? spotifyShare(SpotifyItem item, SpotifyItem top, SpotifySort sort) {
  final (value, most) = sort == SpotifySort.time
      ? (item.milliseconds, top.milliseconds)
      : (item.plays, top.plays);
  return value == null || most == null || most == 0 ? null : value / most;
}

/// Equal tiles, as many to a row as fit.
class SpotifyTileGrid extends StatelessWidget {
  const SpotifyTileGrid({
    super.key,
    required this.children,
    this.minWidth = 165,
    this.spacing = 10,
    this.maxColumns = 6,
  });

  final List<Widget> children;
  final double minWidth;
  final double spacing;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = ((constraints.maxWidth + spacing) / (minWidth + spacing))
          .floor()
          .clamp(2, maxColumns);
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) SizedBox(height: spacing),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = start; i < start + columns; i++) ...[
                    if (i > start) SizedBox(width: spacing),
                    Expanded(
                      child: i < children.length
                          ? children[i]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}
