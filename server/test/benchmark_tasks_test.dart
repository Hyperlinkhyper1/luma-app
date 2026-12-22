import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_tasks.dart';
import 'package:test/test.dart';

import 'benchmark_task_answers.dart';

String _envelope(Map<String, Object> answer) => '<!DOCTYPE html><html><body>'
    '<script type="application/json" id="benchmark-answer">'
    '${jsonEncode(answer)}'
    '</script></body></html>';

int _passed(Map<String, bool> checks) => checks.values.where((v) => v).length;

/// Every ordering of [items].
Iterable<List<T>> _permutations<T>(List<T> items) sync* {
  if (items.length <= 1) {
    yield [...items];
    return;
  }
  for (var i = 0; i < items.length; i++) {
    final rest = [...items]..removeAt(i);
    for (final p in _permutations(rest)) {
      yield [items[i], ...p];
    }
  }
}

void main() {
  group('scored benchmark tasks', () {
    test('every task set is many checks, and the reference answer gets all',
        () {
      const sizes = {
        'bug_fixing': (24, 41),
        'data_analysis': (18, 25),
        'document_understanding': (27, 41),
        'planning_optimization': (15, 18),
        'security_review': (33, 38),
      };
      expect(benchmarkTaskReferenceAnswers.keys,
          unorderedEquals(benchmarkTasks.keys));
      for (final kind in benchmarkTasks.keys) {
        final checks =
            scoreBenchmarkTask(kind, benchmarkTaskReferenceAnswers[kind]!);
        final (partOne, partTwo) = sizes[kind]!;
        expect(checks, hasLength(partOne + partTwo), reason: kind);
        expect(checks.entries.where((e) => !e.value).map((e) => e.key), isEmpty,
            reason: kind);
        // Part one alone is worth less than half.
        expect(
            _passed(
                scoreBenchmarkTask(kind, benchmarkTaskPartOneAnswers[kind]!)),
            partOne,
            reason: kind);
        expect(partTwo, greaterThan(partOne), reason: kind);
      }
    });

    test('answers to the old one-question tasks score nothing', () {
      final old = {
        'bug_fixing': {
          'L1': 'Math.max(0, subtotal - discount)',
          'L2': 'net >= 5000 ? 0 : shipping'
        },
        'data_analysis': {'jan': 5300, 'feb': 5700, 'mar': 5800},
        'document_understanding': {'days': 3, 'rule': 'M5'},
        'planning_optimization': {
          'routes': [
            ['C', 'D'],
            ['A', 'B']
          ],
          'distance': 16
        },
        'security_review': {'L1': 'missing ownership check'},
      };
      for (final e in old.entries) {
        expect(_passed(scoreBenchmarkTask(e.key, e.value)), 0, reason: e.key);
      }
    });

    test('a reviewer who flags everything, or nothing, is far from passing',
        () {
      final nothing = {
        for (var i = 1; i <= 57; i++)
          'R${i.toString().padLeft(2, '0')}': 'no finding',
      };
      final everything = {
        for (final k in nothing.keys) k: 'broken access control',
      };
      expect(_passed(scoreBenchmarkTask('security_review', nothing)), 23);
      expect(_passed(scoreBenchmarkTask('security_review', everything)), 4);
    });

    test('a buggy-line list must be exact and outputs must match deeply', () {
      final answer =
          jsonDecode(jsonEncode(benchmarkTaskReferenceAnswers['bug_fixing']))
              as Map<String, dynamic>;
      (answer['F1'] as Map)['buggyLines'] = ['L1', 'L5', 'L6', 'L8'];
      (answer['F2'] as Map)['buggyLines'] = ['L1', 'L1', 'L3'];
      ((answer['F3'] as Map)['outputs'] as List)[0] = [67, 67, 67];
      (answer['F4'] as Map)['outputs'] = [
        [true, true, true, true, false, false, false, false, true],
      ];
      final checks = scoreBenchmarkTask('bug_fixing', answer);
      expect(checks['F1 buggy lines'], isFalse);
      expect(checks['F2 buggy lines'], isFalse);
      expect(checks['F3 call 1'], isFalse);
      expect(checks['F4 call 1'], isFalse);
      expect(checks['F4 call 2'], isFalse);
      expect(checks['F3 call 2'], isTrue);
      expect(checks['F5 buggy lines'], isTrue);
    });

    test('each planning optimum is the true optimum (exhaustive search)', () {
      // P1: the best single route for every subset of stops, then the best
      // split of all stops over the two vans.
      final stops = planningStops.keys.toList();
      final bestRoute = <int, int>{};
      for (var mask = 0; mask < 1 << stops.length; mask++) {
        final subset = [
          for (var i = 0; i < stops.length; i++)
            if (mask >> i & 1 == 1) stops[i],
        ];
        int? best;
        for (final order in _permutations(subset)) {
          final d = planningRouteDistanceOf(order);
          if (d != null && (best == null || d < best)) best = d;
        }
        if (best != null) bestRoute[mask] = best;
      }
      final full = (1 << stops.length) - 1;
      int? p1;
      for (final e in bestRoute.entries) {
        final other = bestRoute[full ^ e.key];
        if (other == null) continue;
        final total = e.value + other;
        if (p1 == null || total < p1) p1 = total;
      }
      expect(p1, planningOptima['P1']);

      // P2: Giffler–Thompson branching enumerates every active schedule,
      // and an optimal schedule is always among them.
      final jobs = planningJobs.values.toList();
      var p2 = 1 << 30;
      void branch(List<int> next, List<int> jobReady, Map<int, int> machine,
          int makespan) {
        if (makespan >= p2) return;
        var bound = makespan;
        for (var j = 0; j < jobs.length; j++) {
          var t = jobReady[j];
          for (var k = next[j]; k < jobs[j].length; k++) {
            t += jobs[j][k].$2;
          }
          if (t > bound) bound = t;
        }
        if (bound >= p2) return;
        var earliestEnd = 1 << 30, onMachine = -1;
        for (var j = 0; j < jobs.length; j++) {
          if (next[j] == jobs[j].length) continue;
          final (m, d) = jobs[j][next[j]];
          final end = math.max(jobReady[j], machine[m] ?? 0) + d;
          if (end < earliestEnd) {
            earliestEnd = end;
            onMachine = m;
          }
        }
        if (onMachine < 0) {
          p2 = makespan;
          return;
        }
        for (var j = 0; j < jobs.length; j++) {
          if (next[j] == jobs[j].length) continue;
          final (m, d) = jobs[j][next[j]];
          if (m != onMachine) continue;
          final start = math.max(jobReady[j], machine[m] ?? 0);
          if (start >= earliestEnd) continue;
          branch([...next]..[j] += 1, [...jobReady]..[j] = start + d,
              {...machine, m: start + d}, math.max(makespan, start + d));
        }
      }

      branch(List.filled(jobs.length, 0), List.filled(jobs.length, 0), {}, 0);
      expect(p2, planningOptima['P2']);

      // P3: every subset of the twelve projects.
      final ids = planningProjects.keys.toList();
      var p3 = 0;
      for (var mask = 0; mask < 1 << ids.length; mask++) {
        final value = planningPortfolioValue([
          for (var i = 0; i < ids.length; i++)
            if (mask >> i & 1 == 1) ids[i],
        ]);
        if (value != null && value > p3) p3 = value;
      }
      expect(p3, planningOptima['P3']);

      // P4: every simple path from S to T.
      final neighbours = <String, Set<String>>{};
      for (final (a, b, _, _) in planningRoads) {
        (neighbours[a] ??= {}).add(b);
        (neighbours[b] ??= {}).add(a);
      }
      int? p4;
      void walk(List<String> path) {
        if (path.last == 'T') {
          final minutes = planningPathMinutes(path);
          if (minutes != null && (p4 == null || minutes < p4!)) p4 = minutes;
          return;
        }
        for (final n in neighbours[path.last]!) {
          if (!path.contains(n)) walk([...path, n]);
        }
      }

      walk(['S']);
      expect(p4, planningOptima['P4']);

      // P5: every rota.
      int? p5;
      final workers = planningShiftCosts.keys.toList();
      for (final order in _permutations(planningShifts)) {
        final cost = planningRotaCost({
          for (var i = 0; i < workers.length; i++) workers[i]: order[i],
        });
        if (cost != null && (p5 == null || cost < p5)) p5 = cost;
      }
      expect(p5, planningOptima['P5']);
    });

    test('planning answers that break a rule are not feasible', () {
      // A late stop, an overfull van, a skipped stop.
      expect(
          planningRouteDistance([
            ['B', 'F', 'D', 'H', 'A'],
            ['E', 'G', 'C']
          ]),
          isNull);
      expect(
          planningRouteDistance([
            ['G', 'E', 'C', 'A', 'H'],
            ['B', 'F', 'D']
          ]),
          isNull);
      expect(
          planningRouteDistance([
            ['G', 'E'],
            ['B', 'F', 'D', 'H', 'A']
          ]),
          isNull);
      // Two operations on M1 at once.
      final starts = jsonDecode(jsonEncode(
          (benchmarkTaskReferenceAnswers['planning_optimization']!['P2']
              as Map)['starts'])) as Map<String, dynamic>;
      (starts['J4'] as List)[0] = 1;
      expect(planningMakespan(starts), isNull);
      // Over budget (106); P08 without its prerequisite P04.
      expect(
          planningPortfolioValue(['P01', 'P03', 'P05', 'P06', 'P10']), isNull);
      expect(planningPortfolioValue(['P01', 'P08']), isNull);
      // No charger; tolls over budget; a place visited twice.
      expect(planningPathMinutes(['S', 'A', 'T']), isNull);
      expect(planningPathMinutes(['S', 'B', 'F', 'T']), isNull);
      expect(planningPathMinutes(['S', 'A', 'F', 'A', 'T']), isNull);
      // W5 cannot work Mon-early.
      expect(
          planningRotaCost({
            'W1': 'Sat-early',
            'W2': 'Tue-night',
            'W3': 'Mon-late',
            'W4': 'Wed-night',
            'W5': 'Mon-early',
            'W6': 'Sun-early',
          }),
          isNull);
    });

    test('the data analysis key follows from the export in the prompt', () {
      final lines = benchmarkTasks['data_analysis']!
          .prompt
          .replaceAll(String.fromCharCode(13), '')
          .split('\n');
      final header =
          lines.indexOf('id,ts_utc,customer,status,currency,amount,ref');
      final rows = <Map<String, Object?>>[];
      for (var i = header + 1; lines[i].trim().isNotEmpty; i++) {
        final f = lines[i].split(',');
        rows.add({
          'line': i,
          'id': f[0].trim().toUpperCase(),
          'ts': DateTime.parse(f[1]).add(const Duration(hours: 1)),
          'customer': f[2],
          'status': f[3],
          'currency': f[4],
          'amount': f[5].isEmpty ? null : int.parse(f[5]),
          'ref': f[6].trim().toUpperCase(),
        });
      }
      expect(rows, hasLength(43));
      final lastLine = {for (final r in rows) r['id']: r['line']};
      const rate = {1: 9200, 2: 9000, 3: 9500};
      final excluded = <String, int>{};
      void exclude(String why) => excluded[why] = (excluded[why] ?? 0) + 1;
      final kept = <Map<String, Object?>>[];
      for (final r in rows) {
        final ts = r['ts'] as DateTime;
        if (lastLine[r['id']] != r['line']) {
          exclude('duplicateRows');
        } else if (ts.year != 2026 || ts.month > 3) {
          exclude('outOfRangeRows');
        } else if (r['customer'] == 'internal@shop') {
          exclude('testRows');
        } else if (r['amount'] == null) {
          exclude('missingAmountRows');
        } else if (r['status'] == 'pending' || r['status'] == 'void') {
          exclude('pendingOrVoidRows');
        } else {
          final amount = r['amount'] as int;
          r['eur'] = r['currency'] == 'USD'
              ? (amount * rate[ts.month]! * 2 + 10000) ~/ 20000
              : amount;
          r['month'] = ts.month;
          kept.add(r);
        }
      }
      final sales = {
        for (final r in kept)
          if (r['status'] == 'paid') r['id']: r,
      };
      final refunds = <Map<String, Object?>>[];
      for (final r in kept.where((r) => r['status'] == 'refund')) {
        sales.containsKey(r['ref'])
            ? refunds.add(r)
            : exclude('invalidRefunds');
      }
      final net = {1: 0, 2: 0, 3: 0};
      final byCustomer = <String, int>{};
      final count = <String, int>{};
      for (final s in sales.values) {
        net[s['month'] as int] = net[s['month']]! + (s['eur'] as int);
        final c = s['customer'] as String;
        byCustomer[c] = (byCustomer[c] ?? 0) + (s['eur'] as int);
        count[c] = (count[c] ?? 0) + 1;
      }
      for (final r in refunds) {
        net[r['month'] as int] = net[r['month']]! - (r['eur'] as int);
        final c = sales[r['ref']]!['customer'] as String;
        byCustomer[c] = byCustomer[c]! - (r['eur'] as int);
      }
      int halfUp(num x) => (x + 0.5).floor();
      final gross = sales.values.fold<int>(0, (a, s) => a + (s['eur'] as int));
      final refunded = refunds.fold<int>(0, (a, r) => a + (r['eur'] as int));
      final march = [
        for (final s in sales.values)
          if (s['month'] == 3) s['eur'] as int,
      ];
      final feb = [
        for (final s in sales.values)
          if (s['month'] == 2) s['eur'] as int,
      ]..sort();
      final top =
          byCustomer.entries.reduce((a, b) => b.value > a.value ? b : a);
      final growth = (net[3]! - net[2]!) / net[2]! * 10000;
      expect(benchmarkTaskPartOneAnswers['data_analysis'], {
        'jan': net[1],
        'feb': net[2],
        'mar': net[3],
        'grossQ1': gross,
        'refundsQ1': refunded,
        'refundRateBp': halfUp(refunded / gross * 10000),
        'topCustomer': top.key,
        'topCustomerNet': top.value,
        'aovMar': halfUp(march.reduce((a, b) => a + b) / march.length),
        'medianFeb': feb.length.isOdd
            ? feb[feb.length ~/ 2]
            : halfUp((feb[feb.length ~/ 2 - 1] + feb[feb.length ~/ 2]) / 2),
        'repeatCustomers': count.values.where((c) => c >= 2).length,
        'growthFebToMarBp':
            (growth.sign * (growth.abs() + 0.5).floor()).toInt(),
        ...excluded,
      });
    });

    test('a report carries its score for the current task set only', () {
      final answer = benchmarkTaskReferenceAnswers['security_review']!;
      final half = {
        for (final (i, e) in answer.entries.indexed)
          e.key: i.isEven ? e.value : 'injection',
      };
      final report = renderBenchmarkTask('security_review', half);
      final passed = _passed(scoreBenchmarkTask('security_review', half));
      expect(benchmarkTaskScore(report), (passed: passed, total: 71));
      expect(report, contains('$passed of 71 scored checks passed'));
      expect(
          benchmarkTaskScore(report.replaceFirst(
              '&quot;set&quot;:$benchmarkTaskSet', '&quot;set&quot;:1')),
          isNull);
      expect(
          benchmarkTaskScore(report.replaceFirst(
              '&quot;passed&quot;:$passed', '&quot;passed&quot;:99')),
          isNull);
      // A report from the old, easy task sets has no score at all.
      expect(
          benchmarkTaskScore('<!DOCTYPE html><html><head><title>Security '
              'Review</title></head><body><h2>4 of 4 scored checks passed'
              '</h2></body></html>'),
          isNull);
    });

    test('the manifest charts current reports and leaves older ones out',
        () async {
      final dir = await Directory.systemTemp.createTemp('benchmark-scores-');
      addTearDown(() => dir.delete(recursive: true));
      final store = await AiBenchmarkStore.open(dir.path);
      final page =
          _envelope(benchmarkTaskReferenceAnswers['planning_optimization']!);
      await store.saveUpload(
          kind: 'planning_optimization',
          id: 'planning_optimization_new',
          model: 'New',
          vendor: '',
          description: '',
          bytes: await store.prepareScene(
              'planning_optimization', utf8.encode(page)));
      await store.saveUpload(
          kind: 'planning_optimization',
          id: 'planning_optimization_old',
          model: 'Old',
          vendor: '',
          description: '',
          bytes: utf8.encode('<!DOCTYPE html><html><body><h2>3 of 3 scored '
              'checks passed</h2></body></html>'));
      final entries = {
        for (final e in ((await store.manifest()).json['benchmarks'] as List)
            .cast<Map<String, dynamic>>())
          e['id']: e,
      };
      expect(entries['planning_optimization_new']!['score'],
          {'passed': 33, 'total': 33});
      expect(
          entries['planning_optimization_old']!.containsKey('score'), isFalse);
    });
  });
}

/// One van's distance for [route], or null when it breaks a rule: written
/// apart from the scorer's verifier, which insists on every stop.
int? planningRouteDistanceOf(List<String> route) {
  final all = planningStops.keys.toSet();
  var x = 0, y = 0, time = 0, load = 0, total = 0;
  for (final id in route) {
    if (!all.contains(id)) return null;
    final s = planningStops[id]!;
    final leg = (s.x - x).abs() + (s.y - y).abs();
    total += leg;
    time += leg;
    if (time < s.open) time = s.open;
    if (time > s.close) return null;
    time += s.service;
    load += s.demand;
    x = s.x;
    y = s.y;
  }
  final home = x.abs() + y.abs();
  if (load > planningVanCapacity || time + home > planningReturnBy) return null;
  return total + home;
}
