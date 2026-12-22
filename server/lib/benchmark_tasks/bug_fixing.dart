part of '../benchmark_tasks.dart';

const _bugFixingPrompt = r'''
Six JavaScript functions from a fictional app each break their written
specification. Body lines are labelled L1, L2, … For each function:

1. List under buggyLines every line that must change for the function to
   meet its specification. Each bug can be fixed by editing only its own
   line, and a line that is correct as written is not buggy.
2. Under outputs, give the results that the corrected function returns for
   the listed calls, in order, as JSON values.

Array.prototype.sort is stable. Inputs always match the specification.

F1 mergeBookings(list)
Specification: list holds bookings [start, end] in minutes, start < end,
treated as half-open intervals. Return a new array of merged bookings sorted
by start. Bookings that overlap or touch (one ends exactly when another
starts) merge into one. Neither list nor its inner arrays may be modified.
L1   const sorted = list.sort((a, b) => a[0] - b[0]);
L2   const out = [];
L3   for (const [s, e] of sorted) {
L4     const last = out[out.length - 1];
L5     if (last && s < last[1]) {
L6       last[1] = e;
L7     } else {
L8       out.push([s, e]);
L9     }
L10  }
L11  return out;
Calls:
1. mergeBookings([[60, 90], [0, 30], [30, 45], [50, 70], [65, 80]])
2. mergeBookings([[10, 20], [20, 30], [40, 50], [45, 46]])
3. const a = [[5, 9], [1, 3]]; mergeBookings(a); — give the value of a afterwards

F2 medianCents(values)
Specification: values holds integer cents (zero or more) and nulls. Ignore
only the nulls; 0 is a real value. Return null when nothing remains.
Otherwise return the median; for an even count, return the mean of the two
middle values rounded half up to an integer. values must not be modified.
L1   const xs = values.filter(v => v);
L2   if (xs.length === 0) return null;
L3   xs.sort();
L4   const mid = xs.length >> 1;
L5   if (xs.length % 2 === 1) return xs[mid];
L6   return Math.round((xs[mid] + xs[mid + 1]) / 2);
Calls:
1. medianCents([1200, null, 0, 950, 80])
2. medianCents([9, 10, 100])
3. medianCents([null, 0])

F3 allocate(total, weights)
Specification: split total cents (a nonnegative integer) across positive
integer weights in proportion. Each share starts as the floor of its exact
proportional amount. The cents left over go one each to the shares with the
largest fractional remainders, ties going to the lower index. Return the
array of shares.
L1   const sum = weights.reduce((a, w) => a + w, 0);
L2   const shares = weights.map(w => Math.round(total * w / sum));
L3   let left = total - shares.reduce((a, s) => a + s, 0);
L4   const order = weights
L5     .map((w, i) => ({ i, r: (total * w) % sum }))
L6     .sort((a, b) => a.r - b.r || a.i - b.i);
L7   for (let k = 0; k < left; k++) shares[order[k].i]++;
L8   return shares;
Calls:
1. allocate(200, [1, 1, 1])
2. allocate(100, [2, 3, 4])
3. allocate(11, [1, 1, 1, 1])

F4 makeLimiter(limit, windowSec)
Specification: returns allow(t), which is called with nondecreasing integer
times in seconds. allow accepts a request when fewer than limit accepted
requests have timestamps in the half-open window (t - windowSec, t]. It
returns whether it accepted the request and records only accepted requests.
L1   const log = [];
L2   return function allow(t) {
L3     while (log.length > 0 && log[0] < t - windowSec) log.shift();
L4     const allowed = log.length <= limit;
L5     log.push(t);
L6     return allowed;
L7   };
Calls (give the array of booleans that allow returns, in order):
1. const allow = makeLimiter(3, 60); [0, 10, 20, 30, 60, 61, 79, 80, 121].map(allow)
2. const allow = makeLimiter(2, 10); [5, 5, 5, 15, 16, 25, 26].map(allow)
3. const allow = makeLimiter(1, 30); [0, 29, 30, 31, 59, 60].map(allow)

F5 compareVersions(a, b)
Specification: a and b are dotted versions of nonnegative integers. Compare
them segment by segment as numbers; a missing segment counts as 0, so "1.2"
equals "1.2.0". Return -1 when a is lower, 1 when a is higher and 0 when
they are equal. It is used as sortVersions = list => [...list].sort(compareVersions),
which is correct and sorts from lowest to highest.
L1   const pa = a.split('.').map(Number);
L2   const pb = b.split('.').map(Number);
L3   const n = Math.min(pa.length, pb.length);
L4   for (let i = 0; i < n; i++) {
L5     const x = pa[i] ?? 0;
L6     const y = pb[i] ?? 0;
L7     if (x !== y) return x > y ? -1 : 1;
L8   }
L9   return 0;
Calls:
1. sortVersions(["1.10", "1.9", "1.2.1", "1.2", "0.9.9", "1.2.0"])
2. compareVersions("2.0", "10.0")
3. compareVersions("3.0.0.1", "3")

F6 tally(orders)
Specification: orders holds objects { customer, cents }. Total each
customer's order count and cents, and return one string
"customer:count:cents" per customer, sorted by cents from highest to lowest,
then by customer name in ascending order. DEFAULT_ROW is a module-level
constant { count: 0, cents: 0 } that other code also reads; it is not part
of this function and must stay unchanged.
L1   const byCustomer = {};
L2   for (const o of orders) {
L3     const row = byCustomer[o.customer] || DEFAULT_ROW;
L4     row.count += 1;
L5     row.cents += o.cents;
L6     byCustomer[o.customer] = row;
L7   }
L8   return Object.entries(byCustomer)
L9     .sort((a, b) => b[1].cents - a[1].cents)
L10    .map(([c, r]) => `${c}:${r.count}:${r.cents}`);
Calls (each on a fresh module, so DEFAULT_ROW starts as { count: 0, cents: 0 }):
1. tally([{ customer: "bo", cents: 500 }, { customer: "al", cents: 300 }, { customer: "cy", cents: 200 }, { customer: "al", cents: 200 }])
2. tally([{ customer: "zed", cents: 120 }, { customer: "amy", cents: 120 }])
3. tally([{ customer: "kim", cents: 50 }, { customer: "kim", cents: 25 }, { customer: "lee", cents: 80 }, { customer: "ann", cents: 75 }])

Return keys F1 through F6. Each holds buggyLines (an array of labels such as
"L3") and outputs (an array of the three results). Under notes, describe
each fix in one line.
''';

const _bugFixingKey = <String, ({Set<String> lines, List<Object?> outputs})>{
  'F1': (
    lines: {'L1', 'L5', 'L6'},
    outputs: [
      [
        [0, 45],
        [50, 90]
      ],
      [
        [10, 30],
        [40, 50]
      ],
      [
        [5, 9],
        [1, 3]
      ],
    ],
  ),
  'F2': (lines: {'L1', 'L3', 'L6'}, outputs: [515, 10, 0]),
  'F3': (
    lines: {'L2', 'L6'},
    outputs: [
      [67, 67, 66],
      [22, 33, 45],
      [3, 3, 3, 2],
    ],
  ),
  'F4': (
    lines: {'L3', 'L4', 'L5'},
    outputs: [
      [true, true, true, false, true, false, true, true, true],
      [true, true, false, true, true, true, true],
      [true, false, true, false, false, true],
    ],
  ),
  'F5': (
    lines: {'L3', 'L7'},
    outputs: [
      ['0.9.9', '1.2', '1.2.0', '1.2.1', '1.9', '1.10'],
      -1,
      1,
    ],
  ),
  'F6': (
    lines: {'L3', 'L9'},
    outputs: [
      ['al:2:500', 'bo:1:500', 'cy:1:200'],
      ['amy:1:120', 'zed:1:120'],
      ['lee:1:80', 'ann:1:75', 'kim:2:75'],
    ],
  ),
};

Map<String, bool> _scoreBugFixing(Map<String, dynamic> answer) =>
    _scoreFunctions(_bugFixingKey, answer);

Map<String, bool> _scoreFunctions(
    Map<String, ({Set<String> lines, List<Object?> outputs})> key,
    Map<String, dynamic> answer) {
  final checks = <String, bool>{};
  for (final e in key.entries) {
    final given = answer[e.key];
    final fn = given is Map ? given : const {};
    final lines = fn['buggyLines'];
    checks['${e.key} buggy lines'] = lines is List &&
        lines.length == e.value.lines.length &&
        lines
            .map(_label)
            .map((l) => l.toUpperCase())
            .toSet()
            .containsAll(e.value.lines);
    final outputs = fn['outputs'];
    for (var i = 0; i < e.value.outputs.length; i++) {
      checks['${e.key} call ${i + 1}'] = outputs is List &&
          i < outputs.length &&
          _sameJson(outputs[i], e.value.outputs[i]);
    }
  }
  return checks;
}
