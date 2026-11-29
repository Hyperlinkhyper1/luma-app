import 'package:flutter_test/flutter_test.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/logic/portfolio_stats.dart';
import 'package:luma/finance/stock_service.dart';

Holding _holding(
  int id,
  String ticker, {
  double shares = 1,
  required int avgCostCents,
  int? lastPriceCents,
  String? currency,
  double? eurPerUnit,
}) => Holding(
  id: id,
  ticker: ticker,
  name: ticker,
  shares: shares,
  avgCostCents: avgCostCents,
  lastPriceCents: lastPriceCents,
  currency: currency,
  eurPerUnit: eurPerUnit,
);

void main() {
  group('StockDetails.fromChartMeta', () {
    test('reads price, ranges, volume and previous close', () {
      final d = StockDetails.fromChartMeta({
        'regularMarketPrice': 35.99,
        'chartPreviousClose': 35.80,
        'regularMarketDayHigh': 36.2,
        'regularMarketDayLow': 35.5,
        'fiftyTwoWeekHigh': 38.0,
        'fiftyTwoWeekLow': 29.1,
        'regularMarketVolume': 1234567,
        'fullExchangeName': 'Amsterdam',
        'currency': 'EUR',
        'shortName': 'AHOLD DEL',
      })!;
      expect(d.priceCents, 3599);
      expect(d.previousCloseCents, 3580);
      expect(d.dayHighCents, 3620);
      expect(d.dayLowCents, 3550);
      expect(d.yearHighCents, 3800);
      expect(d.yearLowCents, 2910);
      expect(d.volume, 1234567);
      expect(d.exchange, 'Amsterdam');
      expect(d.name, 'AHOLD DEL');
      expect(d.dayChangeCents, 19);
      expect(d.dayChangePct, closeTo(0.5307, 0.001));
    });

    test('prefers previousClose and tolerates missing fields', () {
      final d = StockDetails.fromChartMeta({
        'regularMarketPrice': 10,
        'previousClose': 9,
        'chartPreviousClose': 8,
      })!;
      expect(d.previousCloseCents, 900);
      expect(d.dayHighCents, isNull);
      expect(d.volume, isNull);
    });

    test('returns null without a price', () {
      expect(StockDetails.fromChartMeta({'currency': 'USD'}), isNull);
      expect(StockDetails.fromChartMeta(null), isNull);
    });
  });

  group('computePortfolio', () {
    test('weights, returns and dividends per holding', () {
      final stats = computePortfolio(
        [
          _holding(
            1,
            'AAA',
            shares: 2,
            avgCostCents: 1000,
            lastPriceCents: 1500,
          ),
          _holding(
            2,
            'BBB',
            shares: 1,
            avgCostCents: 1000,
            lastPriceCents: 1000,
          ),
        ],
        dividendsByHolding: {1: 100},
      );
      expect(stats.valueCents, 4000);
      expect(stats.costCents, 3000);
      expect(stats.gainCents, 1000);
      expect(stats.returnPct, closeTo(33.33, 0.01));
      expect(stats.dayChangeCents, isNull);
      expect(stats.dayChangePct, isNull);

      final a = stats.holdings.first;
      expect(a.weight, 0.75);
      expect(a.returnPct, 50);
      expect(a.yieldOnCostPct, 5);
      expect(stats.largest!.holding.ticker, 'AAA');
      expect(stats.best!.holding.ticker, 'AAA');
      expect(stats.worst!.holding.ticker, 'BBB');
    });

    test('day change converts to euros and sums known holdings only', () {
      final stats = computePortfolio(
        [
          _holding(
            1,
            'usd',
            shares: 10,
            avgCostCents: 1000,
            lastPriceCents: 1100,
            currency: 'USD',
            eurPerUnit: 0.5,
          ),
          _holding(2, 'EUR1', avgCostCents: 1000, lastPriceCents: 1000),
        ],
        details: {
          'USD': const StockDetails(priceCents: 1100, previousCloseCents: 1000),
        },
      );
      final usd = stats.holdings.first;
      expect(usd.valueCents, 5500);
      expect(usd.dayChangeCents, 500);
      expect(stats.holdings.last.dayChangeCents, isNull);
      expect(stats.dayChangeCents, 500);
      expect(stats.dayChangePct, closeTo(10, 0.001));
    });
  });
}
