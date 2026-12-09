import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../logic/holding_value.dart';
import '../../settings/settings_scope.dart';
import '../logic/money.dart';
import '../logic/portfolio_stats.dart';
import 'stocks_chart.dart' show formatPct;

NumberFormat get _plain => NumberFormat.decimalPatternDigits(decimalDigits: 2);

/// A price in the holding's own quote currency.
String formatNativeCents(Holding h, int cents) => h.isEuro
    ? formatCents(cents)
    : '${_plain.format(cents / 100)} ${h.currency}';

String trimShares(double shares) {
  if (shares == shares.roundToDouble()) return shares.toInt().toString();
  return shares.toString();
}

/// A distinct, theme-matched color for the [i]th allocation slice: the
/// accent rotated round the color wheel by the golden angle.
Color allocationColor(LumaPalette luma, int i) {
  final base = HSLColor.fromColor(luma.accent);
  return base
      .withHue((base.hue + i * 137.508) % 360)
      .withSaturation(math.max(base.saturation, 0.45))
      .toColor();
}

Color _signColor(LumaPalette luma, num v) =>
    v >= 0 ? luma.success : luma.danger;

const _dash = '—';

// ---------------------------------------------------------------------------
// Summary tiles

class StocksSummaryTiles extends StatelessWidget {
  const StocksSummaryTiles({
    super.key,
    required this.stats,
    required this.dividendsThisYear,
    required this.dividendsAllTime,
  });

  final PortfolioStats stats;
  final int dividendsThisYear;
  final int dividendsAllTime;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final day = stats.dayChangeCents;
    final dayPct = stats.dayChangePct;
    final ret = stats.returnPct;
    final tiles = [
      _Tile(
        label: t.financeStocksMarketValue,
        value: context.financeMoney.formatCents(stats.valueCents),
        sub: t.financeStocksHoldingsCount(stats.holdings.length),
      ),
      _Tile(
        label: t.financeStocksToday,
        value: day == null
            ? _dash
            : context.financeMoney.formatSignedCents(day),
        valueColor: day == null ? null : _signColor(luma, day),
        sub: dayPct == null ? null : formatPct(dayPct),
        subColor: dayPct == null ? null : _signColor(luma, dayPct),
      ),
      _Tile(
        label: t.financeStocksTotalReturn,
        value: context.financeMoney.formatSignedCents(stats.gainCents),
        valueColor: _signColor(luma, stats.gainCents),
        sub: ret == null ? null : formatPct(ret),
        subColor: ret == null ? null : _signColor(luma, ret),
      ),
      _Tile(
        label: t.financeStocksInvested,
        value: context.financeMoney.formatCents(stats.costCents),
      ),
      _Tile(
        label: t.financeStocksDividendsTitle,
        value: context.financeMoney.formatCents(dividendsThisYear),
        sub: t.financeStocksAllTime(
          context.financeMoney.formatCents(dividendsAllTime),
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 1000
            ? 5
            : c.maxWidth >= 560
            ? 3
            : 2;
        const gap = 12.0;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final tile in tiles) SizedBox(width: w, child: tile)],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    this.valueColor,
    this.sub,
    this.subColor,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? sub;
  final Color? subColor;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? luma.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: subColor ?? luma.textMuted,
              fontSize: 12,
              fontWeight: subColor == null ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Holdings table

class StocksHoldingsTable extends StatelessWidget {
  const StocksHoldingsTable({
    super.key,
    required this.holdings,
    required this.selectedId,
    required this.onSelect,
    required this.onDividend,
    required this.onDelete,
  });

  final List<HoldingStats> holdings;
  final int? selectedId;
  final ValueChanged<int> onSelect;
  final ValueChanged<Holding> onDividend;
  final ValueChanged<Holding> onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 760;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide) ...[
                const _TableHeader(),
                Divider(height: 1, color: luma.border),
                const SizedBox(height: 4),
              ],
              for (var i = 0; i < holdings.length; i++) ...[
                if (i > 0) const SizedBox(height: 2),
                _HoverRow(
                  selected: holdings[i].holding.id == selectedId,
                  onTap: () => onSelect(holdings[i].holding.id),
                  child: wide
                      ? _WideRow(
                          stats: holdings[i],
                          menu: _menu(context, holdings[i].holding),
                        )
                      : _NarrowRow(
                          stats: holdings[i],
                          menu: _menu(context, holdings[i].holding),
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _menu(BuildContext context, Holding h) {
    final luma = context.luma;
    final t = L.of(context);
    return SizedBox(
      width: 36,
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        icon: Icon(Icons.more_vert_rounded, size: 18, color: luma.textMuted),
        color: luma.surface,
        onSelected: (v) => v == 'dividend' ? onDividend(h) : onDelete(h),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'dividend',
            child: Row(
              children: [
                Icon(
                  Icons.payments_rounded,
                  size: 18,
                  color: luma.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  t.financeStocksLogDividend,
                  style: TextStyle(color: luma.textPrimary),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: luma.danger,
                ),
                const SizedBox(width: 8),
                Text(t.commonDelete, style: TextStyle(color: luma.textPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _flexHolding = 30;
const _flexShares = 9;
const _flexAvg = 12;
const _flexPrice = 12;
const _flexDay = 11;
const _flexValue = 13;
const _flexReturn = 13;
const _flexWeight = 12;

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    Widget cell(String s, int flex, {bool left = false}) => Expanded(
      flex: flex,
      child: Text(
        s.toUpperCase(),
        textAlign: left ? TextAlign.left : TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: luma.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Row(
        children: [
          cell(t.financeStocksColHolding, _flexHolding, left: true),
          cell(t.financeStocksShares, _flexShares),
          cell(t.financeStocksColAvgCost, _flexAvg),
          cell(t.financeStocksColPrice, _flexPrice),
          cell(t.financeStocksColDay, _flexDay),
          cell(t.financeStocksColValue, _flexValue),
          cell(t.financeStocksColReturn, _flexReturn),
          cell(t.financeStocksColWeight, _flexWeight),
          const SizedBox(width: 36),
        ],
      ),
    );
  }
}

class _HoverRow extends StatefulWidget {
  const _HoverRow({
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? luma.accentSubtle
                : _hover
                ? luma.surfaceHover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.selected ? luma.accent : Colors.transparent,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _TickerBadge extends StatelessWidget {
  const _TickerBadge({required this.ticker, this.size = 40});
  final String ticker;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final symbol = ticker.toUpperCase().split('.').first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          symbol,
          style: TextStyle(
            color: luma.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _HoldingName extends StatelessWidget {
  const _HoldingName({required this.holding});
  final Holding holding;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final extras = [
      holding.ticker.toUpperCase(),
      if (holding.lastPriceCents == null) t.financeStocksAtCost,
      if (holding.missingFxRate) t.financeStocksNoFxRate,
    ];
    return Row(
      children: [
        _TickerBadge(ticker: holding.ticker),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                holding.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                extras.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: holding.missingFxRate ? luma.warning : luma.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Two right-aligned lines: a main figure and a smaller one under it.
class _NumCell extends StatelessWidget {
  const _NumCell({
    required this.top,
    this.bottom,
    this.topColor,
    this.bottomColor,
  });
  final String top;
  final String? bottom;
  final Color? topColor;
  final Color? bottomColor;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            top,
            style: TextStyle(
              color: topColor ?? luma.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        if (bottom != null) ...[
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              bottom!,
              style: TextStyle(
                color: bottomColor ?? luma.textMuted,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeightBar extends StatelessWidget {
  const _WeightBar({required this.weight, this.width});
  final double weight;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: width,
        height: 5,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: luma.border)),
            FractionallySizedBox(
              widthFactor: weight.clamp(0.0, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: luma.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _WideRow extends StatelessWidget {
  const _WideRow({required this.stats, required this.menu});
  final HoldingStats stats;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final h = stats.holding;
    final price = h.lastPriceCents ?? h.avgCostCents;
    final day = stats.dayChangeCents;
    final dayPct = stats.dayChangePct;
    final ret = stats.returnPct;
    const gap = SizedBox(width: 8);
    return Row(
      children: [
        Expanded(
          flex: _flexHolding,
          child: _HoldingName(holding: h),
        ),
        Expanded(
          flex: _flexShares,
          child: _NumCell(top: trimShares(h.shares)),
        ),
        gap,
        Expanded(
          flex: _flexAvg,
          child: _NumCell(top: formatNativeCents(h, h.avgCostCents)),
        ),
        gap,
        Expanded(
          flex: _flexPrice,
          child: _NumCell(top: formatNativeCents(h, price)),
        ),
        gap,
        Expanded(
          flex: _flexDay,
          child: dayPct == null
              ? _NumCell(top: _dash, topColor: luma.textMuted)
              : _NumCell(
                  top: formatPct(dayPct),
                  topColor: _signColor(luma, dayPct),
                  bottom: day == null
                      ? null
                      : context.financeMoney.formatSignedCents(day),
                ),
        ),
        gap,
        Expanded(
          flex: _flexValue,
          child: _NumCell(
            top: context.financeMoney.formatCents(stats.valueCents),
          ),
        ),
        gap,
        Expanded(
          flex: _flexReturn,
          child: _NumCell(
            top: context.financeMoney.formatSignedCents(stats.gainCents),
            topColor: _signColor(luma, stats.gainCents),
            bottom: ret == null ? null : formatPct(ret),
            bottomColor: ret == null ? null : _signColor(luma, ret),
          ),
        ),
        gap,
        Expanded(
          flex: _flexWeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(stats.weight * 100).toStringAsFixed(1)}%',
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 5),
              _WeightBar(weight: stats.weight, width: 64),
            ],
          ),
        ),
        menu,
      ],
    );
  }
}

class _NarrowRow extends StatelessWidget {
  const _NarrowRow({required this.stats, required this.menu});
  final HoldingStats stats;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final h = stats.holding;
    final price = h.lastPriceCents ?? h.avgCostCents;
    final dayPct = stats.dayChangePct;
    final ret = stats.returnPct;
    final small = TextStyle(color: luma.textMuted, fontSize: 11.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _HoldingName(holding: h)),
            const SizedBox(width: 8),
            _NumCell(
              top: context.financeMoney.formatCents(stats.valueCents),
              bottom: context.financeMoney.formatSignedCents(stats.gainCents),
              bottomColor: _signColor(luma, stats.gainCents),
            ),
            menu,
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 52, right: 12),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${trimShares(h.shares)} @ ${formatNativeCents(h, price)}',
                      style: small,
                    ),
                    if (dayPct != null)
                      Text(
                        '${L.of(context).financeStocksColDay} ${formatPct(dayPct)}',
                        style: small.copyWith(color: _signColor(luma, dayPct)),
                      ),
                    if (ret != null)
                      Text(
                        '${L.of(context).financeStocksColReturn} ${formatPct(ret)}',
                        style: small.copyWith(color: _signColor(luma, ret)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('${(stats.weight * 100).toStringAsFixed(1)}%', style: small),
              const SizedBox(width: 6),
              _WeightBar(weight: stats.weight, width: 44),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Side cards

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Text(
      text,
      style: TextStyle(
        color: luma.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({
    required this.label,
    required this.value,
    this.valueColor,
    this.below,
  });
  final String label;
  final String value;
  final Color? valueColor;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: valueColor ?? luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (below != null) ...[const SizedBox(height: 6), below!],
        ],
      ),
    );
  }
}

/// Where [value] sits between [low] and [high], drawn as a dot on a track.
class _RangeBar extends StatelessWidget {
  const _RangeBar({required this.low, required this.high, required this.value});
  final int low;
  final int high;
  final int value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final span = high - low;
    final f = span <= 0 ? 0.5 : ((value - low) / span).clamp(0.0, 1.0);
    return SizedBox(
      height: 10,
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 3.5,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [luma.danger, luma.warning, luma.success],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Positioned(
              left: (c.maxWidth - 10) * f,
              top: 0,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: luma.textPrimary,
                  shape: BoxShape.circle,
                  border: Border.all(color: luma.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Market and position stats for the selected holding.
class StocksKeyStatsCard extends StatelessWidget {
  const StocksKeyStatsCard({
    super.key,
    required this.stats,
    required this.detailsPending,
  });

  final HoldingStats stats;
  final bool detailsPending;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final h = stats.holding;
    final d = stats.details;
    final price = d?.priceCents ?? h.lastPriceCents ?? h.avgCostCents;
    final dayNative = d?.dayChangeCents;
    final dayPct = d?.dayChangePct;
    final ret = stats.returnPct;
    final yoc = stats.yieldOnCostPct;
    final subtitle = [h.ticker.toUpperCase(), ?d?.exchange].join(' · ');

    final market = <Widget>[];
    if (d != null) {
      final prev = d.previousCloseCents;
      final dl = d.dayLowCents, dh = d.dayHighCents;
      final yl = d.yearLowCents, yh = d.yearHighCents;
      if (prev != null) {
        market.add(
          _StatLine(
            label: t.financeStocksPrevClose,
            value: formatNativeCents(h, prev),
          ),
        );
      }
      if (dl != null && dh != null) {
        market.add(
          _StatLine(
            label: t.financeStocksDayRange,
            value: '${formatNativeCents(h, dl)} – ${formatNativeCents(h, dh)}',
            below: _RangeBar(low: dl, high: dh, value: d.priceCents),
          ),
        );
      }
      if (yl != null && yh != null) {
        market.add(
          _StatLine(
            label: t.financeStocksYearRange,
            value: '${formatNativeCents(h, yl)} – ${formatNativeCents(h, yh)}',
            below: _RangeBar(low: yl, high: yh, value: d.priceCents),
          ),
        );
      }
      final vol = d.volume;
      if (vol != null) {
        market.add(
          _StatLine(
            label: t.financeStocksVolume,
            value: NumberFormat.compact().format(vol),
          ),
        );
      }
    }

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _TickerBadge(ticker: h.ticker, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                formatNativeCents(h, price),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (dayNative != null && dayPct != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${dayNative >= 0 ? '+' : '-'}${formatNativeCents(h, dayNative.abs())}  (${formatPct(dayPct)})',
                    style: TextStyle(
                      color: _signColor(luma, dayNative),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _CardTitle(t.financeStocksKeyStats),
          const SizedBox(height: 4),
          if (market.isNotEmpty)
            ...market
          else if (detailsPending)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(luma.accent),
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                t.financeStocksLiveStatsUnavailable,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
            ),
          Divider(height: 18, color: luma.border),
          _StatLine(label: t.financeStocksShares, value: trimShares(h.shares)),
          _StatLine(
            label: t.financeStocksColAvgCost,
            value: formatNativeCents(h, h.avgCostCents),
          ),
          _StatLine(
            label: t.financeStocksCostBasis,
            value: context.financeMoney.formatCents(stats.costCents),
          ),
          _StatLine(
            label: t.financeStocksMarketValue,
            value: context.financeMoney.formatCents(stats.valueCents),
          ),
          _StatLine(
            label: t.financeStocksUnrealized,
            value:
                '${context.financeMoney.formatSignedCents(stats.gainCents)}${ret == null ? '' : '  (${formatPct(ret)})'}',
            valueColor: _signColor(luma, stats.gainCents),
          ),
          _StatLine(
            label: t.financeStocksColWeight,
            value: '${(stats.weight * 100).toStringAsFixed(1)}%',
          ),
          _StatLine(
            label: t.financeStocksDividendsReceived,
            value: context.financeMoney.formatCents(stats.dividendCents),
          ),
          if (yoc != null)
            _StatLine(
              label: t.financeStocksYieldOnCost,
              value: '${yoc.toStringAsFixed(2)}%',
            ),
          if (!h.isEuro && h.eurPerUnit != null)
            _StatLine(
              label: t.financeStocksFxRate,
              value: '1 ${h.currency} = €${h.eurPerUnit!.toStringAsFixed(4)}',
            ),
        ],
      ),
    );
  }
}

/// Largest position and best/worst performer, shown when nothing is selected.
class StocksInsightsCard extends StatelessWidget {
  const StocksInsightsCard({
    super.key,
    required this.stats,
    required this.onSelect,
  });

  final PortfolioStats stats;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final largest = stats.largest;
    final best = stats.best;
    final worst = stats.worst;
    final many = stats.holdings.length > 1;

    Widget row(String label, HoldingStats s, String value, Color color) =>
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(s.holding.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  _TickerBadge(ticker: s.holding.ticker, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: luma.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        Text(
                          s.holding.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(t.financeStocksInsights),
          const SizedBox(height: 6),
          if (largest != null)
            row(
              t.financeStocksLargestPosition,
              largest,
              '${(largest.weight * 100).toStringAsFixed(1)}%',
              luma.textPrimary,
            ),
          if (best != null && best.returnPct != null)
            row(
              t.financeStocksBestPerformer,
              best,
              formatPct(best.returnPct!),
              _signColor(luma, best.returnPct!),
            ),
          if (many && worst != null && worst != best && worst.returnPct != null)
            row(
              t.financeStocksWorstPerformer,
              worst,
              formatPct(worst.returnPct!),
              _signColor(luma, worst.returnPct!),
            ),
          const SizedBox(height: 6),
          Text(
            t.financeStocksSelectHint,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// How the portfolio's market value splits across holdings.
class StocksAllocationCard extends StatelessWidget {
  const StocksAllocationCard({
    super.key,
    required this.stats,
    required this.selectedId,
    required this.onSelect,
  });

  final PortfolioStats stats;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final sorted = [...stats.holdings]
      ..sort((a, b) => b.valueCents.compareTo(a.valueCents));
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(t.financeStocksAllocation),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (var i = 0; i < sorted.length; i++)
                    if (sorted[i].weight > 0)
                      Expanded(
                        flex: math.max(1, (sorted[i].weight * 1000).round()),
                        child: Container(
                          margin: EdgeInsets.only(
                            right: i == sorted.length - 1 ? 0 : 2,
                          ),
                          color: allocationColor(luma, i),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < sorted.length; i++)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(sorted[i].holding.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: allocationColor(luma, i),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        sorted[i].holding.ticker.toUpperCase(),
                        style: TextStyle(
                          color: sorted[i].holding.id == selectedId
                              ? luma.accent
                              : luma.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sorted[i].holding.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: luma.textMuted, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.financeMoney.formatCents(sorted[i].valueCents),
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${(sorted[i].weight * 100).toStringAsFixed(1)}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
