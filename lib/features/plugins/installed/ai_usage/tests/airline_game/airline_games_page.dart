import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../ai_benchmark_repository.dart';
import '../ai_benchmark_scope.dart';
import '../benchmark_webview.dart';
import 'airline_match_server.dart';

/// The airlines' colors in the report (`COLORS` in `report.js`), stepped for a
/// dark surface where the theme is dark.
List<Color> airlineColors(Brightness brightness) =>
    brightness == Brightness.dark
    ? const [
        Color(0xFF338CED),
        Color(0xFFE76624),
        Color(0xFF00A888),
        Color(0xFFD28E05),
        Color(0xFF9C9C9C),
      ]
    : const [
        Color(0xFF257DE0),
        Color(0xFFF47230),
        Color(0xFF00B894),
        Color(0xFFF2A600),
        Color(0xFF777777),
      ];

String _million(Object? v) =>
    v is num ? '${(v / 1e6).toStringAsFixed(1)}m' : '–';

/// Matches in which four models ran an airline each, deciding live.
class AirlineGamesPage extends StatefulWidget {
  const AirlineGamesPage({super.key});

  @override
  State<AirlineGamesPage> createState() => _AirlineGamesPageState();
}

class _AirlineGamesPageState extends State<AirlineGamesPage> {
  Future<Map<String, dynamic>>? _matches;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = AiBenchmarkScope.of(context);
    if (_matches == null && repo.canRefresh) _load(repo);
  }

  void _load(AiBenchmarkRepository repo) {
    _matches = repo.arenaBoard((api) => api.fetchAirlineMatches());
  }

  static List<Map<String, dynamic>> _list(Object? v) =>
      v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.airlineLiveTitle),
      ),
      body: !repo.canRefresh
          ? LumaEmptyState(
              icon: Icons.flight_takeoff_rounded,
              title: t.airlineNoMatches,
              subtitle: t.airlineSignIn,
            )
          : FutureBuilder(
              future: _matches,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final data = snapshot.data;
                final matches = _list(data?['matches']);
                if (data == null || matches.isEmpty) {
                  return LumaEmptyState(
                    icon: Icons.flight_takeoff_rounded,
                    title: t.airlineNoMatches,
                    subtitle: snapshot.hasError
                        ? '${snapshot.error}'
                        : t.airlineNoMatchesBody,
                  );
                }
                return _content(t, luma, matches, _list(data['board']));
              },
            ),
    );
  }

  Widget _content(
    L t,
    LumaPalette luma,
    List<Map<String, dynamic>> matches,
    List<Map<String, dynamic>> board,
  ) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
    children: [
      Text(
        t.airlineLiveBlurb,
        style: TextStyle(color: luma.textSecondary, fontSize: 13),
      ),
      const SizedBox(height: 18),
      for (final match in matches) ...[
        _MatchCard(match: match, standing: _list(match['standing'])),
        const SizedBox(height: 14),
      ],
      if (board.isNotEmpty) _Board(rows: board),
    ],
  );
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match, required this.standing});

  final Map<String, dynamic> match;
  final List<Map<String, dynamic>> standing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final colors = airlineColors(Theme.of(context).brightness);
    final order = List.generate(min(standing.length, colors.length), (i) => i)
      ..sort(
        (a, b) => ((standing[b]['equity'] as num?) ?? 0).compareTo(
          (standing[a]['equity'] as num?) ?? 0,
        ),
      );
    final started = match['startedAtMs'];
    final ruleset = AirlineRuleset.values
        .where((r) => r.id == match['ruleset'])
        .firstOrNull;
    final values = match['values'];
    final lines = [
      if (values is List)
        for (final line in values)
          if (line is List)
            [for (final v in line) v is num ? v.toDouble() : null],
    ];
    final table = Column(
      children: [
        for (final i in order)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors[i],
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    i == colors.length - 1
                        ? t.airlineFixedRules
                        : '${standing[i]['label']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  standing[i]['died'] == null
                      ? _million(standing[i]['equity'])
                      : t.airlineBankrupt,
                  style: TextStyle(
                    color: standing[i]['died'] == null
                        ? luma.textPrimary
                        : luma.textMuted,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    final chart = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.airlineWorth,
          style: TextStyle(color: luma.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 150,
          child: ExcludeSemantics(
            child: CustomPaint(
              painter: _WorthPainter(
                lines: lines,
                colors: colors,
                axis: luma.border,
                ink: luma.textMuted,
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ],
    );
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                [
                  if (started is int)
                    DateFormat.yMMMMd(
                      t.localeName,
                    ).format(DateTime.fromMillisecondsSinceEpoch(started)),
                  ruleset?.label(t) ?? '${match['rulesetLabel'] ?? ''}',
                ].join(' · '),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (BenchmarkWebview.supported)
                IntrinsicWidth(
                  child: LumaGhostButton(
                    label: t.airlineOpenReport,
                    icon: Icons.article_outlined,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AirlineReportPage(id: '${match['id']}'),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth < 620
                ? Column(children: [chart, const SizedBox(height: 12), table])
                : Row(
                    children: [
                      Expanded(flex: 3, child: chart),
                      const SizedBox(width: 28),
                      Expanded(flex: 2, child: table),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// What each airline was worth at the end of every quarter, in million euros.
class _WorthPainter extends CustomPainter {
  _WorthPainter({
    required this.lines,
    required this.colors,
    required this.axis,
    required this.ink,
  });

  final List<List<double?>> lines;
  final List<Color> colors;
  final Color axis;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0;
    const pad = 6.0;
    final most = lines
        .expand((l) => l)
        .whereType<double>()
        .fold<double>(1, max);
    final rough = most / 3;
    final power = pow(10, (log(rough) / ln10).floor()).toDouble();
    final step = [
      1,
      2,
      5,
      10,
    ].map((k) => k * power).firstWhere((k) => k >= rough);
    final top = (most / step).ceil() * step;
    double y(double v) => pad + (1 - v / top) * (size.height - 2 * pad);
    for (var v = 0.0; v <= top + step / 2; v += step) {
      canvas.drawLine(
        Offset(left, y(v)),
        Offset(size.width, y(v)),
        Paint()..color = axis,
      );
      final text = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(step < 1 ? 1 : 0),
          style: TextStyle(color: ink, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(left - 8 - text.width, y(v) - text.height / 2));
      text.dispose();
    }
    for (final (i, line) in lines.indexed.take(colors.length)) {
      if (line.length < 2) continue;
      final path = Path();
      Offset? last;
      for (final (q, v) in line.indexed) {
        if (v == null) continue;
        final at = Offset(
          left + (size.width - left - pad) * q / (line.length - 1),
          y(max(0, v)),
        );
        last == null ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
        last = at;
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      if (last case final end?) {
        canvas.drawCircle(end, 4, Paint()..color = colors[i]);
      }
    }
  }

  @override
  bool shouldRepaint(_WorthPainter old) =>
      old.lines != lines || old.colors != colors || old.axis != axis;
}

class _Board extends StatelessWidget {
  const _Board({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.airlineBoardTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t.airlineBoardNote,
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 28,
              horizontalMargin: 0,
              columns: [
                DataColumn(label: Text(t.airlineBoardModel)),
                for (final name in [
                  t.airlineBoardMatches,
                  t.airlineBoardWins,
                  t.airlineBoardSurvived,
                  t.airlineBoardAverage,
                  t.airlineBoardSkill,
                ])
                  DataColumn(label: Text(name), numeric: true),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    cells: [
                      DataCell(Text('${r['label']}')),
                      DataCell(Text('${r['matches']}')),
                      DataCell(Text('${r['wins']}')),
                      DataCell(Text('${r['survived']}')),
                      DataCell(Text(_million(r['average']))),
                      DataCell(
                        Text(
                          '${(r['skill'] as num? ?? 0) > 0 ? '+' : ''}'
                          '${_million(r['skill'])}',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The report the server wrote of one match.
class AirlineReportPage extends StatefulWidget {
  const AirlineReportPage({super.key, required this.id});

  final String id;

  @override
  State<AirlineReportPage> createState() => _AirlineReportPageState();
}

class _AirlineReportPageState extends State<AirlineReportPage> {
  Future<String>? _html;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _html ??= AiBenchmarkScope.of(
      context,
    ).arenaBoard((api) => api.fetchAirlineReport(widget.id));
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.airlineReportTitle),
      ),
      body: FutureBuilder(
        future: _html,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return LumaEmptyState(
              icon: Icons.cloud_off_rounded,
              title: t.airlineReportTitle,
              subtitle: '${snapshot.error}',
            );
          }
          final html = snapshot.data;
          return html == null
              ? const Center(child: CircularProgressIndicator())
              : BenchmarkWebview(html: html);
        },
      ),
    );
  }
}
