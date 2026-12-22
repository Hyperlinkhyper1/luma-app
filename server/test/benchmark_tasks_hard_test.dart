import 'dart:convert';
import 'dart:math' as math;

import 'package:luma_sync_server/api.dart' show benchmarkMadeBy;
import 'package:luma_sync_server/benchmark_tasks.dart';
import 'package:test/test.dart';

import 'benchmark_task_answers.dart';
import 'benchmark_task_hard_answers.dart';

List<String> _promptLines(String kind) =>
    benchmarkTasks[kind]!.prompt.replaceAll('\r', '').split('\n');

int _halfUp(num x) => (x + 0.5 + 1e-9).floor();

void main() {
  group('part two optima are true optima (exhaustive search)', () {
    test('P6: three vans', () {
      final stops = planningFleetStops.values.toList();
      final n = stops.length, full = (1 << n) - 1;
      int gap(int ax, int ay, int bx, int by) =>
          (ax - bx).abs() + (ay - by).abs();
      const none = 1 << 28;
      // The cheapest round trip that serves exactly this set of stops. States
      // are extended stop by stop; one that is later and longer than another
      // at the same stop with the same set can't end up better.
      final trip = List.filled(full + 1, none)..[0] = 0;
      final states = <int, List<(int, int)>>{};
      void reach(int set, int at, int time, int dist) {
        final list = states[set * n + at] ??= [];
        if (list.any((s) => s.$1 <= time && s.$2 <= dist)) return;
        list
          ..removeWhere((s) => s.$1 >= time && s.$2 >= dist)
          ..add((time, dist));
      }

      final load = List.filled(full + 1, 0);
      for (var set = 1; set <= full; set++) {
        for (var i = 0; i < n; i++) {
          if (set >> i & 1 == 1) load[set] += stops[i].demand;
        }
      }
      for (var set = 0; set <= full; set++) {
        if (load[set] > planningFleetCapacity) continue;
        for (var at = 0; at < (set == 0 ? 1 : n); at++) {
          final from = set == 0
              ? [(0, 0)]
              : [...states[set * n + at] ?? const <(int, int)>[]];
          final x = set == 0 ? 0 : stops[at].x, y = set == 0 ? 0 : stops[at].y;
          for (final (time, dist) in from) {
            final home = gap(x, y, 0, 0);
            if (set != 0 && time + home <= planningFleetReturnBy) {
              trip[set] = math.min(trip[set], dist + home);
            }
            for (var j = 0; j < n; j++) {
              if (set >> j & 1 == 1) continue;
              final s = stops[j], leg = gap(x, y, s.x, s.y);
              final start = math.max(time + leg, s.open);
              if (start <= s.close) {
                reach(set | 1 << j, j, start + s.service, dist + leg);
              }
            }
          }
        }
      }
      var best = none;
      final pair = List.filled(full + 1, none);
      for (var set = 0; set <= full; set++) {
        for (var a = set;; a = (a - 1) & set) {
          pair[set] = math.min(pair[set], trip[a] + trip[set ^ a]);
          if (a == 0) break;
        }
      }
      for (var a = 0; a <= full; a++) {
        best = math.min(best, trip[a] + pair[full ^ a]);
      }
      expect(best, planningHardOptima['P6']);
    });

    test('P7: six jobs on five machines', () {
      final jobs = planningFloorJobs.values.toList();
      final tail = [
        for (final j in jobs)
          [
            for (var k = 0; k <= j.length; k++)
              j.skip(k).fold(0, (a, o) => a + o.$2),
          ],
      ];
      final next = List.filled(jobs.length, 0);
      final ready = List.filled(jobs.length, 0);
      final machine = List.filled(6, 0);
      var best = 1 << 28;
      void branch() {
        for (var j = 0; j < jobs.length; j++) {
          if (ready[j] + tail[j][next[j]] >= best) return;
        }
        // What a machine still has to do, from its earliest start, plus the
        // shortest work after it.
        for (var m = 1; m <= 5; m++) {
          var from = 1 << 28, work = 0, after = 1 << 28;
          for (var j = 0; j < jobs.length; j++) {
            var t = ready[j];
            for (var k = next[j]; k < jobs[j].length; k++) {
              if (jobs[j][k].$1 == m) {
                from = math.min(from, math.max(t, machine[m]));
                work += jobs[j][k].$2;
                after = math.min(after, tail[j][k + 1]);
              }
              t += jobs[j][k].$2;
            }
          }
          if (work > 0 && from + work + after >= best) return;
        }
        var end = 1 << 28, on = 0;
        for (var j = 0; j < jobs.length; j++) {
          if (next[j] == jobs[j].length) continue;
          final (m, d) = jobs[j][next[j]];
          final e = math.max(ready[j], machine[m]) + d;
          if (e < end) (end, on) = (e, m);
        }
        if (on == 0) {
          best = ready.reduce(math.max);
          return;
        }
        for (var j = 0; j < jobs.length; j++) {
          if (next[j] == jobs[j].length || jobs[j][next[j]].$1 != on) continue;
          final start = math.max(ready[j], machine[on]);
          if (start >= end) continue;
          final (wasReady, wasFree) = (ready[j], machine[on]);
          ready[j] = machine[on] = start + jobs[j][next[j]].$2;
          next[j]++;
          branch();
          next[j]--;
          ready[j] = wasReady;
          machine[on] = wasFree;
        }
      }

      branch();
      expect(best, planningHardOptima['P7']);
    });

    test('P8: ten printing jobs', () {
      final jobs = planningPressJobs.values.toList();
      var best = 1 << 28;
      final left = {for (var i = 0; i < jobs.length; i++) i};
      void place(int time, int cost, String colour) {
        var bound = cost;
        for (final i in left) {
          bound += math.max(0, time + jobs[i].duration - jobs[i].due) *
              jobs[i].weight;
        }
        if (bound >= best) return;
        if (left.isEmpty) {
          best = cost;
          return;
        }
        for (final i in left.toList()) {
          final j = jobs[i];
          final end =
              time + planningPressSetup[colour]![j.colour]! + j.duration;
          left.remove(i);
          place(end, cost + math.max(0, end - j.due) * j.weight, j.colour);
          left.add(i);
        }
      }

      place(0, 0, 'clean');
      expect(best, planningHardOptima['P8']);
    });

    test('P9: every choice of twenty items', () {
      final ids = planningItems.keys.toList();
      final items = planningItems.values.toList();
      final effect = {
        for (final (a, b, v) in planningItemPairs)
          (ids.indexOf(a), ids.indexOf(b)): v,
      };
      final excluded = {
        for (final (a, b) in planningItemExcludes)
          (ids.indexOf(a), ids.indexOf(b)),
      };
      var best = 0;
      final chosen = <int>[];
      void pick(int i, int cost, int staff, int value) {
        if (i == items.length) {
          best = math.max(best, value);
          return;
        }
        pick(i + 1, cost, staff, value);
        final item = items[i];
        if (cost + item.cost > planningItemBudget ||
            staff + item.staff > planningItemStaff ||
            chosen.any((c) => excluded.contains((c, i)))) {
          return;
        }
        final extra = chosen.fold(0, (a, c) => a + (effect[(c, i)] ?? 0));
        chosen.add(i);
        pick(i + 1, cost + item.cost, staff + item.staff,
            value + item.value + extra);
        chosen.removeLast();
      }

      pick(0, 0, 0, 0);
      expect(best, planningHardOptima['P9']);
    });

    test('P10: every crew assignment', () {
      final ids = planningCrewTasks.keys.toList();
      final tasks = planningCrewTasks.values.toList();
      final hours = planningCrewHours.values.toList();
      final least = [
        for (var i = 0; i <= tasks.length; i++)
          tasks
              .skip(i)
              .fold(0, (a, t) => a + t.map((c) => c.$1).reduce(math.min)),
      ];
      final crew = <String, int>{};
      var best = 1 << 28;
      void give(int i, int cost) {
        if (cost + least[i] >= best) return;
        if (i == tasks.length) {
          best = cost;
          return;
        }
        for (var c = 0; c < hours.length; c++) {
          final (price, time) = tasks[i][c];
          bool clash(List<(String, String)> pairs, bool same) =>
              pairs.any((p) => p.$2 == ids[i] && (crew[p.$1] == c) == same);
          if (time > hours[c] ||
              clash(planningCrewApart, true) ||
              clash(planningCrewTogether, false)) {
            continue;
          }
          crew[ids[i]] = c;
          hours[c] -= time;
          give(i + 1, cost + price);
          hours[c] += time;
          crew.remove(ids[i]);
        }
      }

      give(0, 0);
      expect(best, planningHardOptima['P10']);
    });

    test('P11: every floor plan', () {
      final n = planningSites.length;
      final trips = List.generate(n, (_) => List.filled(n, 0));
      for (final (a, b, t) in planningTrips) {
        final i = int.parse(a.substring(1)) - 1,
            j = int.parse(b.substring(1)) - 1;
        trips[i][j] = trips[j][i] = t;
      }
      final site = <int>[];
      var best = 1 << 28;
      void place(int cost) {
        if (cost >= best) return;
        if (site.length == n) {
          best = cost;
          return;
        }
        for (var s = 0; s < n; s++) {
          if (site.contains(s)) continue;
          var more = 0;
          for (var d = 0; d < site.length; d++) {
            final (ax, ay) = planningSites[s];
            final (bx, by) = planningSites[site[d]];
            more += trips[d][site.length] * ((ax - bx).abs() + (ay - by).abs());
          }
          site.add(s);
          place(cost + more);
          site.removeLast();
        }
      }

      place(0);
      expect(best, planningHardOptima['P11']);
    });
  });

  test('a near miss earns the near checks, a wrong claim earns nothing', () {
    Map<String, bool> score(List<String> order, int cost) =>
        scoreBenchmarkTask('planning_optimization', {
          'P8': {'order': order, 'cost': cost},
        })
          ..removeWhere((k, _) => !k.startsWith('P8'));
    final ideal = [
      ...((benchmarkTaskHardReferenceAnswers['planning_optimization']!['P8']!
              as Map)['order'] as List)
          .cast<String>(),
    ];
    final best = planningHardOptima['P8']!;
    expect(score(ideal, best).values, everyElement(isTrue));
    expect(score(ideal, best - 1).values, everyElement(isFalse));
    expect(score(ideal.sublist(1), best).values, everyElement(isFalse));
    final far = ideal.reversed.toList();
    expect(score(far, planningPressCost(far)!).values, everyElement(isFalse));
  });

  test('the stock ledger key follows from the rows and rules', () {
    final lines = _promptLines('data_analysis');
    final at = lines
        .indexOf('id,local_time,site,type,product,qty,unit_price,currency,ref');
    final rows = <Map<String, String>>[];
    for (var i = at + 1; lines[i].trim().isNotEmpty; i++) {
      final f = lines[i].split(',');
      rows.add({
        for (final (k, name) in lines[at].split(',').indexed) name: f[k].trim(),
      });
    }
    expect(rows, hasLength(83));
    final counted = <String, Map<String, String>>{};
    for (final r in rows) {
      counted[r['id']!.toUpperCase()] = r;
    }
    bool stands(String id) => !counted.entries.any((v) =>
        v.value['type'] == 'VOID' &&
        v.value['ref']!.toUpperCase() == id &&
        stands(v.key));
    const zone = {'AMS': 1, 'NYC': -5, 'SIN': 8};
    DateTime utc(Map<String, String> r) =>
        DateTime.parse('${r['local_time']!.replaceFirst(' ', 'T')}:00Z')
            .subtract(Duration(hours: zone[r['site']]!));
    const rates = {
      'EUR': [10000, 10000, 10000],
      'USD': [9100, 9250, 8900],
      'SGD': [6800, 6750, 6900],
    };
    final cancelled = [
      for (final id in counted.keys)
        if (!stands(id)) id
    ];
    final order = [
      for (final e in counted.entries)
        if (e.value['type'] != 'VOID' && !cancelled.contains(e.key)) e,
    ]..sort((a, b) => utc(a.value).compareTo(utc(b.value)));
    expect({for (final e in order) utc(e.value)}, hasLength(order.length),
        reason: 'no two rows at once, so their order is never in doubt');

    // Every unit is one record, so there is no lot arithmetic to get wrong.
    final units = <({
      String site,
      String product,
      DateTime lot,
      int cost,
      String from
    })>[];
    final sold = <String,
        List<
            ({
              String site,
              String product,
              DateTime lot,
              int cost,
              String from
            })>>{};
    final price = <String, int>{};
    final revenue = {'BOLT': 0, 'CLAMP': 0, 'DRILL': 0};
    final cogs = {...revenue};
    final margin = [0, 0, 0];
    final rejected = <String>[], buys = <String>[];
    var refunded = 0, shrinkage = 0, surplus = 0, peak = -1, peakAfter = '';
    for (final MapEntry(key: id, value: r) in order) {
      final site = r['site']!, product = r['product']!;
      final qty = int.parse(r['qty']!), when = utc(r), month = when.month - 1;
      final here = [
        for (final u in units)
          if (u.site == site && u.product == product) u,
      ]..sort((a, b) => a.lot.compareTo(b.lot));
      final cents = r['unit_price']!.isEmpty
          ? 0
          : _halfUp(int.parse(r['unit_price']!) *
              rates[r['currency']]![month] /
              10000);
      void leave(Iterable<Object> gone) => gone.forEach(units.remove);
      switch (r['type']) {
        case 'BUY':
          buys.add(id);
          for (var i = 0; i < qty; i++) {
            units.add((
              site: site,
              product: product,
              lot: when,
              cost: cents,
              from: id
            ));
          }
        case 'SELL' when here.length >= qty:
          final gone = here.take(qty).toList();
          leave(gone);
          sold[id] = gone;
          price[id] = cents;
          final cost = gone.fold(0, (a, u) => a + u.cost);
          revenue[product] = revenue[product]! + cents * qty;
          cogs[product] = cogs[product]! + cost;
          margin[month] += cents * qty - cost;
        case 'MOVE' when here.length >= qty:
          final gone = here.take(qty).toList();
          leave(gone);
          for (final u in gone) {
            units.add((
              site: r['ref']!,
              product: product,
              lot: u.lot,
              cost: u.cost,
              from: u.from
            ));
          }
        case 'RET' when (sold[r['ref']!.toUpperCase()]?.length ?? 0) >= qty:
          final sale = r['ref']!.toUpperCase(), out = sold[sale]!;
          var cost = 0;
          for (var i = 0; i < qty; i++) {
            final u = out.removeLast();
            expect(u.product, product);
            cost += u.cost;
            units.add((
              site: site,
              product: product,
              lot: u.lot,
              cost: u.cost,
              from: u.from
            ));
          }
          final back = price[sale]! * qty;
          refunded += back;
          revenue[product] = revenue[product]! - back;
          cogs[product] = cogs[product]! - cost;
          margin[month] -= back - cost;
        case 'COUNT' when here.length >= qty:
          final gone = here.take(here.length - qty).toList();
          leave(gone);
          shrinkage += gone.fold(0, (a, u) => a + u.cost);
        case 'COUNT' when here.isNotEmpty:
          final cost = here.last.cost;
          for (var i = here.length; i < qty; i++) {
            surplus += cost;
            units.add((
              site: site,
              product: product,
              lot: when,
              cost: cost,
              from: id
            ));
          }
        default:
          rejected.add(id);
      }
      final value = units.fold(0, (a, u) => a + u.cost);
      if (value > peak) (peak, peakAfter) = (value, id);
    }
    Iterable<
        ({
          String site,
          String product,
          DateTime lot,
          int cost,
          String from
        })> on(String site) => units.where((u) => u.site == site);
    final income = revenue.values.reduce((a, b) => a + b);
    final profit = margin.reduce((a, b) => a + b);
    expect(benchmarkTaskHardReferenceAnswers['data_analysis'], {
      for (final s in zone.keys) 'units$s': on(s).length,
      for (final s in zone.keys) 'value$s': on(s).fold(0, (a, u) => a + u.cost),
      for (final e in revenue.entries) 'revenue${e.key}': e.value,
      for (final e in cogs.entries) 'cogs${e.key}': e.value,
      for (final (i, m) in ['Jan', 'Feb', 'Mar'].indexed) 'margin$m': margin[i],
      'marginBp': _halfUp(profit / income * 10000),
      'refunded': refunded,
      'shrinkage': shrinkage,
      'surplusValue': surplus,
      'peakValue': peak,
      'peakAfter': peakAfter,
      'lotsUsedUp': buys.where((b) => !units.any((u) => u.from == b)).length,
      'duplicateCopies': rows.length - counted.length,
      'cancelledRows': cancelled.length,
      'rejected': unorderedEquals(rejected),
    });
  });

  test('the freight answers follow from the terms', () {
    const holidays = {
      'Rotterdam': {'04-06', '04-27', '05-14', '05-25'},
      'Lisbon': {'04-03', '05-01', '06-04', '06-10'},
      'Athens': {'03-25', '04-10', '04-13', '05-01', '06-01'},
    };
    const depots = {
      'Madeira': 'Lisbon',
      'Crete': 'Athens',
      'Texel': 'Rotterdam'
    };
    const offsets = {'Rotterdam': 1, 'Lisbon': 0, 'Athens': 2};
    const events = {
      'Lisbon': ('2026-04-08T10:00', '2026-04-09T12:00'),
      'Athens': ('2026-05-20T08:00', '2026-05-21T13:00'),
      'Rotterdam': ('2026-05-28T14:00', '2026-05-29T10:30'),
    };
    const rates = {
      'Economy': [110, 95, 80],
      'Standard': [160, 140, 118],
      'Express': [290, 250, 215],
    };
    DateTime at(String s) => DateTime.parse('$s:00Z');
    String moment(DateTime t) => t.toIso8601String().substring(0, 16);
    bool works(DateTime t, String depot) =>
        t.weekday <= 5 &&
        !holidays[depot]!.contains(moment(t).substring(5, 10));
    // Working minutes are walked one by one: slow, but nothing to get wrong.
    bool open(DateTime t, String depot) =>
        t.hour >= 8 && t.hour < 18 && works(t, depot);
    DateTime dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
    DateTime laterDay(DateTime t, int count, String depot) {
      var d = dayOf(t);
      for (var left = count; left > 0;) {
        d = d.add(const Duration(days: 1));
        if (works(d, depot)) left--;
      }
      return d;
    }

    final text = _promptLines('document_understanding').join('\n');
    final pattern = RegExp(
        r'^(H\d+): (\w+), (contract|private) customer, (\w+) to (\w+), booked (\S+)\. '
        r'Parcels: (.*?)\.(?: Declared value (\d+)\.)? Delivered (\S+)\.$');
    final shipments = [
      for (final block in text.split('\n\n'))
        if (pattern.firstMatch(block.trim().replaceAll('\n', ' '))
            case final m?)
          m,
    ];
    expect(shipments, hasLength(12));
    final key = benchmarkTaskHardReferenceAnswers['document_understanding']!;
    for (final m in shipments) {
      final service = m[2]!, contract = m[3] == 'contract';
      final from = depots[m[4]] ?? m[4]!, to = depots[m[5]] ?? m[5]!;
      final island = depots.containsKey(m[5]);
      final booked = at(m[6]!), delivered = at(m[9]!);
      final lastHour =
          contract && !booked.isBefore(at('2026-06-01T00:00')) ? 16 : 15;
      final minutes = booked.hour * 60 + booked.minute;
      final DateTime accepted;
      if (works(booked, from) && minutes < 8 * 60) {
        accepted = dayOf(booked).add(const Duration(hours: 8));
      } else if (works(booked, from) && minutes <= lastHour * 60) {
        accepted = booked;
      } else {
        accepted = laterDay(booked, 1, from).add(const Duration(hours: 8));
      }
      bool since(String date) => !accepted.isBefore(at('${date}T00:00'));
      // Both depots change to summer time at the same instant.
      var arrives =
          accepted.add(Duration(hours: offsets[to]! - offsets[from]!));
      DateTime promised;
      if (service == 'Express') {
        for (var left = (island ? 17 : 12) * 60; left > 0;) {
          if (open(arrives, to)) left--;
          arrives = arrives.add(const Duration(minutes: 1));
        }
        promised = arrives;
      } else {
        final days = (service == 'Standard' ? 3 : 6) + (island ? 1 : 0);
        promised = laterDay(arrives, days, to).add(const Duration(hours: 18));
      }
      final parcels = [
        for (final p in m[7]!.split('; '))
          RegExp(r'^([\d.]+) kg (\d+)×(\d+)×(\d+)$').firstMatch(p)!,
      ];
      final divisor = service == 'Express' && since('2026-04-01') ? 4000 : 5000;
      final halves = parcels.fold(0, (a, p) {
        final volume =
            [2, 3, 4].map((g) => int.parse(p[g]!)).reduce((x, y) => x * y);
        final actual = (double.parse(p[1]!) * 10).round();
        // In half kilograms, as exact fractions.
        return a +
            math.max((actual + 4) ~/ 5, (2 * volume + divisor - 1) ~/ divisor);
      });
      final weight = halves / 2, rate = rates[service]!;
      num freight;
      if (service == 'Economy' && since('2026-04-15')) {
        freight = 0;
        for (var h = 1; h <= halves; h++) {
          freight += rate[h <= 40
                  ? 0
                  : h <= 120
                      ? 1
                      : 2] /
              2;
        }
      } else {
        num whole(num kg) =>
            kg *
            rate[kg <= 20
                ? 0
                : kg <= 60
                    ? 1
                    : 2];
        freight = whole(weight);
        for (final heavier in [20.5, 60.5]) {
          if (heavier > weight) freight = math.min(freight, whole(heavier));
        }
      }
      final gross = math.max(2000, _halfUp(freight));
      final net = contract ? gross - _halfUp(gross * 0.12) : gross;
      const fuel = {3: 14, 4: 15.5, 5: 13, 6: 16};
      final declared = int.parse(m[8] ?? '0');
      final invoice = net +
          _halfUp(net * fuel[accepted.month]! / 100) +
          (island ? math.min(2500, 900 * parcels.length) : 0) +
          (declared == 0 ? 0 : math.max(150, _halfUp(declared / 100)));
      final event = events[to]!;
      var late = 0;
      for (var t = promised;
          t.isBefore(delivered);
          t = t.add(const Duration(minutes: 1))) {
        final excused = !t.isBefore(at(event.$1)) && t.isBefore(at(event.$2));
        if (open(t, to) && !excused) late++;
      }
      final hours = (late + 59) ~/ 60;
      final a3 = since('2026-05-01'), express = service == 'Express';
      final perHour = express ? (a3 ? 8 : 6) : (service == 'Standard' ? 2 : 1);
      final most = !a3
          ? 50
          : contract
              ? 60
              : express
                  ? 75
                  : 50;
      final credit = !express && hours <= 1
          ? 0
          : _halfUp(net * math.min(most, perHour * hours) / 100);
      var claimBy = dayOf(delivered).add(const Duration(days: 10));
      if (!delivered.isBefore(at('2026-06-01T00:00'))) {
        claimBy = laterDay(delivered, 7, to);
      } else if (!works(claimBy, to)) {
        claimBy = laterDay(claimBy, 1, to);
      }
      expect(
          key[m[1]],
          {
            'accepted': moment(accepted),
            'promised': moment(promised),
            'invoice': invoice,
            'credit': credit,
            'claimBy': moment(claimBy).substring(0, 10),
          },
          reason: m[1]);
    }
    expect(key['H15'],
        containsPair('invoiceRefund', (key['H2']! as Map)['invoice']));
  });

  group('a model that already did part one', () {
    test('is asked part two alone, with everything it needs in the prompt', () {
      for (final kind in benchmarkTasks.keys) {
        final whole = benchmarkTasks[kind]!.prompt;
        final rest = benchmarkTaskPartTwoPrompt(kind);
        expect(rest, contains('PART TWO — harder tasks'), reason: kind);
        expect(rest, endsWith(benchmarkTaskOutputContract), reason: kind);
        expect(rest.length, lessThan(whole.length), reason: kind);
        expect(
            rest, contains(whole.substring(whole.indexOf('PART TWO')).trim()),
            reason: kind);
      }
      final security = benchmarkTaskPartTwoPrompt('security_review');
      expect(security, contains('- "race condition":'));
      expect(security, contains('SameSite=Lax'));
      expect(security, isNot(contains('\nR01\n')));
      expect(security, isNot(contains('33 code excerpts')));
    });

    test('keeps its old score and its old answer', () {
      for (final kind in benchmarkTasks.keys) {
        final partOne = {
          ...benchmarkTaskPartOneAnswers[kind]!,
          'notes': 'a < b & "c" isn\'t </pre> d/e &amp; done',
        };
        // A report exactly as set 2 stored it.
        final old = renderBenchmarkTask(kind, partOne).replaceFirst(
            RegExp('&quot;set&quot;:$benchmarkTaskSet,'), '&quot;set&quot;:2,');
        expect(benchmarkTaskScore(old), isNull);
        expect(benchmarkTaskPartOneScore(old), isNotNull);
        expect(benchmarkTaskPartOneAnswer(old), partOne, reason: kind);
        final joined = parseBenchmarkTaskAnswer(benchmarkTaskAnswerPage(
            joinBenchmarkTaskAnswers(benchmarkTaskPartOneAnswer(old)!, {
          ...benchmarkTaskHardReferenceAnswers[kind]!,
          'notes': 'second',
        })));
        expect(scoreBenchmarkTask(kind, joined).values, everyElement(isTrue),
            reason: kind);
        expect(joined['notes'], partOne['notes']);
        expect(joined['notesPartTwo'], 'second');
        final now = renderBenchmarkTask(kind, joined);
        expect(benchmarkTaskPartOneScore(now), isNull);
        expect(benchmarkTaskPartOneAnswer(now), isNull);
      }
    });

    test('a new answer cannot change part one', () {
      final joined = joinBenchmarkTaskAnswers(
          {'R01': 'no finding'}, {'R01': 'broken access control', 'R34': 'x'});
      expect(joined, {'R01': 'no finding', 'R34': 'x'});
    });

    test('only counts as the same model at the same effort', () {
      const made = 'API · Generated from the admin dashboard: OpenRouter · '
          'openai/gpt-5.5 · high reasoning · via Azure.';
      expect(benchmarkMadeBy(made, 'openai/gpt-5.5', 'high'), isTrue);
      expect(benchmarkMadeBy(made, 'openai/gpt-5.5', 'low'), isFalse);
      expect(benchmarkMadeBy(made, 'openai/gpt-5', 'high'), isFalse);
      expect(benchmarkMadeBy(made, 'gpt-5.5', 'high'), isFalse);
      expect(
          benchmarkMadeBy(
              'API · Regenerated from the admin dashboard: Mistral · nemo.',
              'nemo',
              ''),
          isTrue);
      expect(benchmarkMadeBy('Uploaded by hand', 'nemo', ''), isFalse);
    });
  });

  test('guards need the exact letters, in any order', () {
    final right =
        (benchmarkTaskHardReferenceAnswers['security_review']!['G01']! as List)
            .cast<String>();
    bool passes(Object? letters) =>
        scoreBenchmarkTask('security_review', {'G01': letters})['Guards G01']!;
    expect(passes(right.reversed.map((l) => l.toLowerCase()).toList()), isTrue);
    expect(passes(right.sublist(1)), isFalse);
    expect(passes([...right, 'J']), isFalse);
    expect(
        passes(
            [right.first, ...right.sublist(1, right.length - 1), right.first]),
        isFalse);
    expect(passes(jsonEncode(right)), isFalse);
  });
}
