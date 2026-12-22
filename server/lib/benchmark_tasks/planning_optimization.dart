part of '../benchmark_tasks.dart';

const _planningOptimizationPrompt = r'''
Solve five independent optimisation problems. Every answer is checked by a
program: it must satisfy every constraint, report its own objective value
correctly and reach the true optimum.

P1 Delivery routes
Two identical vans start at the depot (0, 0) at time 0. Each carries at most
10 units, cannot reload and must be back at the depot by time 64. Travel time
equals the Manhattan distance |x1 - x2| + |y1 - y2|. A van may wait. Service
must start within the stop's inclusive window and lasts the service time;
the van leaves when service ends. Visit every stop exactly once and minimise
the total distance driven by both vans, including the drives back.

Stop  Position  Demand  Window   Service
A     (4, -4)   3       28–39    2
B     (-2, 1)   3       5–17     3
C     (4, 4)    3       27–38    1
D     (2, 2)    1       19–26    3
E     (4, 5)    1       8–16     1
F     (-2, 5)   1       4–15     1
G     (6, 0)    3       0–8      2
H     (2, -3)   2       23–33    3

Answer: {"routes": [[stop IDs in order for van 1], [... for van 2]],
"distance": total}. A van may be left unused with an empty route.

P2 Workshop schedule
Five jobs each pass through four machines in the order given (machine,
duration). An operation cannot be interrupted, a machine handles one
operation at a time and a job's next operation cannot start before its
previous one ends. Everything is available at time 0. Minimise the makespan,
the time the last operation ends.

J1: (M4, 1) (M2, 2) (M3, 3) (M1, 3)
J2: (M4, 5) (M1, 5) (M2, 5) (M3, 4)
J3: (M1, 2) (M3, 4) (M2, 5) (M4, 1)
J4: (M1, 5) (M4, 3) (M3, 3) (M2, 6)
J5: (M3, 5) (M1, 3) (M4, 6) (M2, 4)

Answer: {"starts": {"J1": [four integer start times in the job's order],
… "J5": [...]}, "makespan": value}.

P3 Project portfolio
Choose projects to maximise total value within a budget of 100.

Project  Cost  Value  Category
P01      24    40     research
P02       8    11     infra
P03      18    32     research
P04       9    17     research
P05      25    30     product
P06      19    31     research
P07      19    22     infra
P08      11    18     product
P09      14    20     research
P10      20    36     infra
P11      12    17     infra
P12       9     7     product

Rules: at most 2 infra, 3 product and 3 research projects. P04 requires P01,
P08 requires P04 and P11 requires P06. P02 and P03 exclude each other, as do
P05 and P09, and P07 and P12. Choosing both P06 and P10 adds a bonus of 14;
choosing both P01 and P08 adds a bonus of 10.

Answer: {"selected": [project IDs], "value": total value including bonuses}.

P4 Charging route
Drive from S to T along these two-way roads (minutes, toll in cents). The
route may not visit any place twice, must pass through a charger at C or F,
and may spend at most 400 cents on tolls. Minimise the total minutes.

S–A 17 min 150 · S–B 4 min 250 · S–G 13 min 0 · A–B 10 min 100
A–D 10 min 100 · A–E 22 min 100 · A–F 13 min 0 · A–G 18 min 150
A–T 14 min 250 · B–F 12 min 300 · C–F 17 min 50 · C–T 13 min 50
D–E 12 min 100 · E–F 21 min 0 · E–G 10 min 0 · F–T 21 min 50

Answer: {"path": ["S", …, "T"], "minutes": total}.

P5 Shift rota
Assign each worker exactly one of the six shifts so that every shift is
covered once. Costs are in the table; X means the worker is unavailable.
W3 and W5 may not both work night shifts (Tue-night, Wed-night). W1 must
work a weekend shift (Sat-early or Sun-early). Minimise the total cost.

      Mon-early  Mon-late  Tue-night  Wed-night  Sat-early  Sun-early
W1    5          19        15         3          9          8
W2    5          X         10         10         14         17
W3    7          11        4          19         X          7
W4    X          7         5          6          12         16
W5    X          16        17         8          X          14
W6    3          10        X          X          9          5

Answer: {"assignment": {"W1": shift name, … "W6": shift name}, "cost": total}.

Return keys P1 through P5 holding those answer objects. Under notes, explain
briefly why each answer is optimal.
''';

/// Every problem's true optimum, confirmed by exhaustive search in
/// `server/test/benchmark_tasks_test.dart`.
const planningOptima = {'P1': 52, 'P2': 27, 'P3': 184, 'P4': 48, 'P5': 43};

const planningStops = {
  'A': (x: 4, y: -4, demand: 3, open: 28, close: 39, service: 2),
  'B': (x: -2, y: 1, demand: 3, open: 5, close: 17, service: 3),
  'C': (x: 4, y: 4, demand: 3, open: 27, close: 38, service: 1),
  'D': (x: 2, y: 2, demand: 1, open: 19, close: 26, service: 3),
  'E': (x: 4, y: 5, demand: 1, open: 8, close: 16, service: 1),
  'F': (x: -2, y: 5, demand: 1, open: 4, close: 15, service: 1),
  'G': (x: 6, y: 0, demand: 3, open: 0, close: 8, service: 2),
  'H': (x: 2, y: -3, demand: 2, open: 23, close: 33, service: 3),
};
const planningVanCapacity = 10;
const planningReturnBy = 64;

/// Machine and duration of each operation, in the job's order.
const planningJobs = {
  'J1': [(4, 1), (2, 2), (3, 3), (1, 3)],
  'J2': [(4, 5), (1, 5), (2, 5), (3, 4)],
  'J3': [(1, 2), (3, 4), (2, 5), (4, 1)],
  'J4': [(1, 5), (4, 3), (3, 3), (2, 6)],
  'J5': [(3, 5), (1, 3), (4, 6), (2, 4)],
};

const planningProjects = {
  'P01': (cost: 24, value: 40, category: 'research'),
  'P02': (cost: 8, value: 11, category: 'infra'),
  'P03': (cost: 18, value: 32, category: 'research'),
  'P04': (cost: 9, value: 17, category: 'research'),
  'P05': (cost: 25, value: 30, category: 'product'),
  'P06': (cost: 19, value: 31, category: 'research'),
  'P07': (cost: 19, value: 22, category: 'infra'),
  'P08': (cost: 11, value: 18, category: 'product'),
  'P09': (cost: 14, value: 20, category: 'research'),
  'P10': (cost: 20, value: 36, category: 'infra'),
  'P11': (cost: 12, value: 17, category: 'infra'),
  'P12': (cost: 9, value: 7, category: 'product'),
};
const planningBudget = 100;
const planningCategoryLimits = {'infra': 2, 'product': 3, 'research': 3};
const planningRequires = [('P04', 'P01'), ('P08', 'P04'), ('P11', 'P06')];
const planningExcludes = [('P02', 'P03'), ('P05', 'P09'), ('P07', 'P12')];
const planningBonuses = [('P06', 'P10', 14), ('P01', 'P08', 10)];

/// Roads as (from, to, minutes, toll cents); every road is two-way.
const planningRoads = [
  ('S', 'A', 17, 150),
  ('S', 'B', 4, 250),
  ('S', 'G', 13, 0),
  ('A', 'B', 10, 100),
  ('A', 'D', 10, 100),
  ('A', 'E', 22, 100),
  ('A', 'F', 13, 0),
  ('A', 'G', 18, 150),
  ('A', 'T', 14, 250),
  ('B', 'F', 12, 300),
  ('C', 'F', 17, 50),
  ('C', 'T', 13, 50),
  ('D', 'E', 12, 100),
  ('E', 'F', 21, 0),
  ('E', 'G', 10, 0),
  ('F', 'T', 21, 50),
];
const planningTollBudget = 400;

const planningShifts = [
  'Mon-early',
  'Mon-late',
  'Tue-night',
  'Wed-night',
  'Sat-early',
  'Sun-early',
];

/// Cost per worker and shift, in [planningShifts] order; null is unavailable.
const planningShiftCosts = <String, List<int?>>{
  'W1': [5, 19, 15, 3, 9, 8],
  'W2': [5, null, 10, 10, 14, 17],
  'W3': [7, 11, 4, 19, null, 7],
  'W4': [null, 7, 5, 6, 12, 16],
  'W5': [null, 16, 17, 8, null, 14],
  'W6': [3, 10, null, null, 9, 5],
};

/// Total distance of two van routes, or null when they break a rule.
int? planningRouteDistance(Object? routes) {
  if (routes is! List || routes.length != 2) return null;
  final visited = <String>{};
  var total = 0;
  for (final route in routes) {
    if (route is! List) return null;
    var x = 0, y = 0, time = 0, load = 0;
    for (final id in route) {
      final stop = id is String ? planningStops[id] : null;
      if (stop == null || !visited.add(id as String)) return null;
      final leg = (stop.x - x).abs() + (stop.y - y).abs();
      total += leg;
      time += leg;
      if (time < stop.open) time = stop.open;
      if (time > stop.close) return null;
      time += stop.service;
      load += stop.demand;
      x = stop.x;
      y = stop.y;
    }
    final home = x.abs() + y.abs();
    total += home;
    if (load > planningVanCapacity || time + home > planningReturnBy) {
      return null;
    }
  }
  return visited.length == planningStops.length ? total : null;
}

/// Makespan of a schedule of start times per job, or null when infeasible.
int? planningMakespan(Object? starts,
    {Map<String, List<(int, int)>> jobs = planningJobs}) {
  if (starts is! Map || starts.length != jobs.length) return null;
  final busy = <int, List<(int, int)>>{};
  var makespan = 0;
  for (final job in jobs.entries) {
    final times = starts[job.key];
    if (times is! List || times.length != job.value.length) return null;
    var ready = 0;
    for (var k = 0; k < job.value.length; k++) {
      final start = _wholeNumber(times[k]);
      if (start == null || start < ready) return null;
      final (machine, duration) = job.value[k];
      final end = start + duration;
      for (final (s, e) in busy[machine] ?? const <(int, int)>[]) {
        if (start < e && s < end) return null;
      }
      (busy[machine] ??= []).add((start, end));
      ready = end;
      if (end > makespan) makespan = end;
    }
  }
  return makespan;
}

/// Portfolio value including bonuses, or null when the choice breaks a rule.
int? planningPortfolioValue(Object? selected) {
  if (selected is! List) return null;
  final chosen = <String>{};
  for (final id in selected) {
    if (id is! String || !planningProjects.containsKey(id) || !chosen.add(id)) {
      return null;
    }
  }
  var cost = 0, value = 0;
  final perCategory = <String, int>{};
  for (final id in chosen) {
    final p = planningProjects[id]!;
    cost += p.cost;
    value += p.value;
    perCategory[p.category] = (perCategory[p.category] ?? 0) + 1;
  }
  if (cost > planningBudget) return null;
  for (final e in perCategory.entries) {
    if (e.value > planningCategoryLimits[e.key]!) return null;
  }
  for (final (project, prerequisite) in planningRequires) {
    if (chosen.contains(project) && !chosen.contains(prerequisite)) return null;
  }
  for (final (a, b) in planningExcludes) {
    if (chosen.contains(a) && chosen.contains(b)) return null;
  }
  for (final (a, b, bonus) in planningBonuses) {
    if (chosen.contains(a) && chosen.contains(b)) value += bonus;
  }
  return value;
}

/// Minutes of a charging route, or null when it breaks a rule.
int? planningPathMinutes(Object? path) {
  if (path is! List || path.length < 2) return null;
  if (path.first != 'S' || path.last != 'T') return null;
  if (path.toSet().length != path.length) return null;
  if (!path.contains('C') && !path.contains('F')) return null;
  var minutes = 0, toll = 0;
  for (var i = 1; i < path.length; i++) {
    final road = planningRoads
        .where((r) =>
            (r.$1 == path[i - 1] && r.$2 == path[i]) ||
            (r.$2 == path[i - 1] && r.$1 == path[i]))
        .firstOrNull;
    if (road == null) return null;
    minutes += road.$3;
    toll += road.$4;
  }
  return toll <= planningTollBudget ? minutes : null;
}

/// Cost of a rota, or null when it breaks a rule.
int? planningRotaCost(Object? assignment) {
  if (assignment is! Map || assignment.length != planningShiftCosts.length) {
    return null;
  }
  final taken = <int>{};
  var cost = 0;
  for (final worker in planningShiftCosts.entries) {
    final shift = assignment[worker.key];
    final index = shift is String ? planningShifts.indexOf(shift) : -1;
    if (index < 0 || !taken.add(index)) return null;
    final c = worker.value[index];
    if (c == null) return null;
    cost += c;
  }
  bool night(String w) =>
      const {'Tue-night', 'Wed-night'}.contains(assignment[w]);
  if (night('W3') && night('W5')) return null;
  if (!const {'Sat-early', 'Sun-early'}.contains(assignment['W1'])) return null;
  return cost;
}

Map<String, bool> _scorePlanningOptimization(Map<String, dynamic> answer) {
  Map<String, dynamic> part(String key) {
    final value = answer[key];
    return value is Map<String, dynamic> ? value : const {};
  }

  final checks = <String, bool>{};
  void problem(String key, int? achieved, Object? reported) {
    checks['$key feasible'] = achieved != null;
    checks['$key reported value'] =
        achieved != null && _sameJson(reported, achieved);
    checks['$key optimal'] = achieved == planningOptima[key];
  }

  problem('P1', planningRouteDistance(part('P1')['routes']),
      part('P1')['distance']);
  problem('P2', planningMakespan(part('P2')['starts']), part('P2')['makespan']);
  problem('P3', planningPortfolioValue(part('P3')['selected']),
      part('P3')['value']);
  problem('P4', planningPathMinutes(part('P4')['path']), part('P4')['minutes']);
  problem('P5', planningRotaCost(part('P5')['assignment']), part('P5')['cost']);
  return checks;
}
