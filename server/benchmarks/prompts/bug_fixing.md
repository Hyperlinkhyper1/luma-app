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

PART TWO — harder tasks

F7 to F13 are longer functions that break their written specification, in the
same format as before. Body lines are labelled L1, L2, … Under buggyLines list
every line that must change for the function to meet its specification: each
bug can be fixed by editing only its own line, and a line that is correct as
written is not buggy, however odd it looks. Under outputs give what the
corrected function returns for the four listed calls, in order, as JSON values.
Array.prototype.sort is stable and inputs always match the specification.

F7 createCache(capacity, ttl)
Specification: a least-recently-used cache whose entries expire. An entry
written at time t is alive while now < t + ttl. get(key, now) returns the
value of an alive entry and makes it the most recently used one, without
prolonging its life; otherwise it removes the entry, if there is one, and
returns -1. set(key, v, now) writes the entry, makes it the most recently used
one and starts its life again. Only when set brings a new key to a full cache
is room made: first every expired entry is removed, and if the cache is still
full, the least recently used entry goes. keys() lists what is stored, expired
or not, from least to most recently used. now never decreases.
L1   const map = new Map();
L2   function get(key, now) {
L3     const e = map.get(key);
L4     if (!e) return -1;
L5     map.delete(key);
L6     if (now > e.at + ttl) return -1;
L7     map.set(key, { ...e, at: now });
L8     return e.v;
L9   }
L10  function set(key, v, now) {
L11    if (map.size >= capacity) {
L12      for (const [k, e] of map) if (e.at + ttl <= now) map.delete(k);
L13      if (map.size >= capacity) map.delete(map.keys().next().value);
L14    }
L15    map.delete(key);
L16    map.set(key, { v, at: now });
L17  }
L18  return { get, set, keys: () => [...map.keys()] };
Calls use run(capacity, ttl, ops), which creates a cache and performs the
space-separated ops in order: "a=5@3" is set("a", 5, 3) and "a@3" is
get("a", 3). It returns [the results of the gets in order, keys() at the end].
Calls:
1. run(3, 10, "a=1@0 b=2@2 c=3@4 a@5 a=4@6 b@6 d=5@7 c@8 b@11 b@12 a=6@13 d@16 e=7@16 a@17 d@17 e@18 f=8@23 a@23")
2. run(2, 6, "x=1@0 y=2@1 x@3 x=7@4 z=3@5 y@5 x@9 x@10 z@10 w=4@11 z=8@11 v=5@12 w@13 z@16 v@17")
3. run(4, 8, "p=1@0 q=2@1 r=3@2 s=4@3 p@4 q=5@6 r@7 t=6@8 p@8 r@9 q@13 u=7@13 s@13 q@14 t@15 u@16 r=9@16 v=1@16 t@16")
4. run(3, 5, "k=1@0 m=2@0 n=3@1 k@4 m=4@4 n@5 k@5 o=5@6 p=6@7 n@7 m@8 q=7@9 o@10 m@10 p@11 q@12 o@13")

F8 evaluate(src)
Specification: evaluate an expression of nonnegative integer literals,
parentheses, the binary operators + - * / % ^ and unary minus, ignoring
spaces. ^ binds tightest and is right-associative. Unary minus comes next, so
-2 ^ 2 is -4; it may also stand right after any other operator. Then come * / %
and last + -, all left-associative. a / b is the quotient rounded towards
negative infinity, and a % b is a - b * (a / b) with that same quotient.
Exponents are never negative and every value stays within ±2^53.
L1   const toks = src.match(/\d+|[-+*\/%^()]/g);
L2   const level = { '+': 1, '-': 1, '*': 2, '/': 2, '%': 2, '^': 4 };
L3   let p = 0;
L4   function primary() {
L5     const t = toks[p++];
L6     if (t === '-') return -primary();
L7     if (t !== '(') return Number(t);
L8     const inner = expr(1);
L9     p++;
L10    return inner;
L11  }
L12  function expr(min) {
L13    let left = primary();
L14    while (level[toks[p]] >= min) {
L15      const op = toks[p++];
L16      const right = expr(level[op] + 1);
L17      if (op === '+') left += right;
L18      else if (op === '-') left -= right;
L19      else if (op === '*') left *= right;
L20      else if (op === '/') left = Math.trunc(left / right);
L21      else if (op === '%') left = left % right;
L22      else left = left ** right;
L23    }
L24    return left;
L25  }
L26  return expr(1);
Calls:
1. evaluate("-3 ^ 2 * 2 - -17 / 4 % 3 + 2 ^ 3 ^ 2 % 100")
2. evaluate("(7 - 2 * 9) / 3 * -2 ^ 4 - (5 - 28) % 6 ^ 1 + -(-8 / 3) ^ 2")
3. evaluate("100 - 37 - 12 / -5 * 3 % -7 - (2 - 11) % (3 - 7) * -3 ^ 3 / 4")
4. evaluate("2 ^ 2 ^ 3 / -(3 ^ 2) % 11 - -(4 - 9) ^ 3 / 2 ^ 2 * 7 % 13 - 50 / 7 / -2")

F9 decodeDeltas(bytes)
Specification: bytes is an array of integers 0–255 holding numbers in
little-endian base 128: each byte carries 7 bits, lowest group first, and its
high bit says that another byte of the same number follows. Each decoded number
u stands for a signed delta: u / 2 when u is even and -(u + 1) / 2 when it is
odd. Return the running totals of the deltas, starting from 0. Numbers may take
up to 7 bytes and everything stays within ±2^53.
L1   const out = [];
L2   let value = 0, scale = 1, total = 0;
L3   for (const b of bytes) {
L4     value |= (b & 0x7f) * scale;
L5     if (b > 0x80) {
L6       scale *= 0x80;
L7       continue;
L8     }
L9     total += (value >> 1) ^ -(value & 1);
L10    out.push(total);
L11    value = 0;
L12    scale = 1;
L13  }
L14  return out;
Calls:
1. decodeDeltas([172, 2, 128, 1, 7, 255, 255, 3, 128, 128, 1])
2. decodeDeltas([128, 128, 128, 128, 16, 1, 131, 200, 128, 187, 21])
3. decodeDeltas([213, 170, 213, 170, 53, 254, 255, 255, 255, 15, 129, 128, 128, 8])
4. decodeDeltas([128, 157, 202, 111, 233, 128, 246, 189, 230, 8, 199, 1, 128, 128, 128, 128, 128, 2])

F10 createQueue()
Specification: a priority queue kept as a binary heap. add(id, p) inserts an
item; pop() removes the item with the lowest p and returns its id, and among
items with equal p the one added first. change(id, p) gives a waiting item
another priority, higher or lower, while it keeps the place in the adding order
it always had. pop is never called on an empty queue, change only names waiting
items, and an id may be added again after it was popped.
L1   const heap = [], pos = new Map();
L2   let added = 0;
L3   const before = (a, b) => a.p < b.p || a.n < b.n;
L4   const put = (i, x) => { heap[i] = x; pos.set(x.id, i); };
L5   function up(i, x) {
L6     while (i > 0) {
L7       const q = (i - 1) >> 1;
L8       if (!before(x, heap[q])) break;
L9       put(i, heap[q]);
L10      i = q;
L11    }
L12    put(i, x);
L13  }
L14  function down(i, x) {
L15    for (let c = 2 * i + 1; c < heap.length; c = 2 * i + 1) {
L16      if (c + 2 < heap.length && before(heap[c + 1], heap[c])) c++;
L17      if (before(x, heap[c])) break;
L18      put(i, heap[c]);
L19      i = c;
L20    }
L21    put(i, x);
L22  }
L23  function pop() {
L24    const top = heap[0], last = heap.pop();
L25    pos.delete(top.id);
L26    if (last) down(0, last);
L27    return top.id;
L28  }
L29  function change(id, p) {
L30    const i = pos.get(id), x = heap[i], old = x.p;
L31    x.p = p;
L32    if (p < x.p) up(i, x); else down(i, x);
L33  }
L34  const add = (id, p) => up(heap.length, { id, p, n: added++ });
L35  return { add, pop, change };
Calls use run(ops), which performs the space-separated ops on a new queue:
"a5" is add("a", 5), "a>2" is change("a", 2) and "." is pop(). When the ops end
it pops until the queue is empty. It returns every popped id joined into one
string.
Calls:
1. run("z4 . a4 b1 c1 d4 e6 . f1 c>7 e>2 d>1 g5 h1 i5 d>2 e>6 e>2 a>7 j6 g>4 h>6 j>4 . d>6 j>5 . k2 h>7 d>4")
2. run("a2 b2 c5 d4 e4 f2 d>4 . c>1 . g5 h2 e>2 i5 j2 . k5 . l3 i>3 m4 i>4 n1 . . . k>3 l>6")
3. run("z2 y1 . z>5 . a5 b2 c2 d4 e1 f3 e>6 g2 h6 f>4 i6 j6 h>3 c>3 k1 h>1 . k>1 i>7 . l6 m5 f>1 n1 o5 . d>2 e>2")
4. run("a1 b4 c6 d6 e1 f3 . f>6 . g6 . h1 d>6 i1 j3 k3 d>2 l2 . k>2 . l>6 d>6 j>1 m4 k>1 . .")

F11 paymentDates(start, count)
Specification: start is a date "YYYY-MM-DD". For k = 1 … count, the due date is
the same day of the month as start, k months after it, or that month's last day
when the month is too short. A due date on a Saturday or Sunday moves to the
following Monday, unless that Monday lies in the next month: then it moves to
the Friday before the weekend. Moving one date never affects another. Return
the dates in order in the same format.
L1   const [y, m, d] = start.split('-').map(Number);
L2   const out = [];
L3   for (let k = 1; k <= count; k++) {
L4     const last = new Date(Date.UTC(y, m - 1 + k, 0)).getUTCDate();
L5     const date = new Date(Date.UTC(y, m - 1 + k, Math.min(d, last)));
L6     const month = date.getUTCMonth();
L7     const weekday = date.getUTCDay();
L8     if (weekday % 6 === 0) date.setUTCDate(date.getUTCDate() + (weekday ? 1 : 2));
L9     if (date.getUTCMonth() > month) date.setUTCDate(date.getUTCDate() - 3);
L10    out.push(date.toISOString().slice(0, 10));
L11  }
L12  return out;
Calls:
1. paymentDates("2028-08-31", 9)
2. paymentDates("2027-10-30", 10)
3. paymentDates("2029-06-29", 9)
4. paymentDates("2033-03-31", 12)

F12 shuffle(seed, items)
Specification: a reproducible shuffle. The state s is a 32-bit word that starts
as seed (nonzero). Each draw replaces s by s XOR (s shifted left 13), then by s
XOR (s shifted right 17, filling with zeros), then by s XOR (s shifted left 5),
always keeping 32 bits; the drawn number is s read as an unsigned integer. For
i from the last index down to 1, draw once, take j = draw mod (i + 1) and swap
the elements at i and j. Return the result as a new array.
L1   let s = seed | 0;
L2   const draw = () => {
L3     s ^= s << 13;
L4     s ^= s >> 17;
L5     s ^= s << 5;
L6     return Math.abs(s);
L7   };
L8   const out = [...items];
L9   for (let i = out.length - 1; i > 0; i--) {
L10    const j = draw() % i;
L11    [out[i], out[j]] = [out[j], out[i]];
L12  }
L13  return out;
Calls give items as a string and the result joined into one string.
Calls:
1. shuffle(1, "ABCDEF")
2. shuffle(77, "ABCDEFG")
3. shuffle(20261, "ABCDEFGH")
4. shuffle(3735928559, "ABCDEFGH")

F13 wrap(text, width)
Specification: greedy word wrap. Words are separated by one or more spaces. A
line holds words joined by single spaces and is at most width characters long,
where a character is one Unicode code point, so every emoji below counts as
one. A word goes on the current line when it fits. Otherwise it starts a new
line, and while it is longer than width, its first width characters become a
line of their own; what remains of it is the current line, which later words
may join. Return the array of lines.
L1   const chars = s => s.split('');
L2   const lines = [];
L3   let line = '';
L4   for (let word of text.split(' ').filter(Boolean)) {
L5     if (line && chars(line).length + chars(word).length <= width) {
L6       line += ' ' + word;
L7       continue;
L8     }
L9     if (line) lines.push(line);
L10    while (chars(word).length > width) {
L11      lines.push(chars(word).slice(0, width).join(''));
L12      word = word.slice(width);
L13    }
L14    line = word;
L15  }
L16  if (line) lines.push(line);
L17  return lines;
Calls:
1. wrap("to  be 🚀🚀🚀 or nottobe 🌍🌍🌍🌍🌍🌍🌍 ok is 42", 6)
2. wrap("a bbbb cc ddd eeeee ffffff gg hhhhhhhhhhh i jjj k", 5)
3. wrap("🍎🍐🍊🍋🍌🍉🍇 x 🍓🍈 yy 🍒🍑🥭🍍 z", 4)
4. wrap("one 🧊🧊🧊🧊🧊🧊🧊🧊🧊 two three🔥four five 6 7 8", 7)

T1 to T6 are complete programs without a mistake to find. Each runs on its own
as sloppy-mode (non-strict) function body in a current version of Node.js. Give
the exact content of log once every timer and promise has finished, as
JSON.stringify(log) would write it, so undefined and NaN appear as null.

T1
const log = [];
async function inner() { log.push('i1'); await null; log.push('i2'); return Promise.resolve('i3'); }
async function outer() {
  log.push('o1');
  log.push(await inner());
  try { await Promise.reject('r'); } catch (e) { log.push(e); } finally { log.push('f'); }
  return 'o2';
}
setTimeout(() => log.push('t1'), 0);
queueMicrotask(() => { log.push('q1'); queueMicrotask(() => log.push('q2')); });
outer().then(v => log.push(v));
new Promise(r => { log.push('p1'); r({ then(f) { log.push('th'); f('p2'); } }); })
  .then(v => { log.push(v); setTimeout(() => log.push('t2'), 0); });
let chain = Promise.resolve();
for (let i = 0; i < 6; i++) chain = chain.then(() => log.push(i));
log.push('end');

T2
const log = [];
function* a(n) {
  try {
    const x = yield n;
    log.push('a' + x);
    yield* b(x);
    log.push('never?');
  } finally {
    log.push('fa');
    yield 'late';
    log.push('fa2');
  }
}
function* b(x) {
  try { while (true) { x = (yield x * 2) ?? x + 1; log.push('b' + x); } }
  finally { log.push('fb'); }
}
const g = a(3);
log.push(g.next(9).value, g.next(4).value, g.next().value, g.next(1).value);
const r = g.return(7);
log.push(r.value, r.done);
const s = g.next();
log.push(s.value, s.done);
for (const v of a(5)) { log.push(v); break; }
const [p, q = 8] = a(6);
log.push(p, q);

T3
const log = [];
var x = 1;
function f(a, b = () => a, c = x) {
  arguments[0] = 9;
  var a;
  log.push(a, b(), c);
  a = 5;
  log.push(b(), arguments[0]);
  if (true) { function x() { return 'fx'; } }
  log.push(typeof x);
  var x = 3;
  log.push(c, typeof x);
}
f(2);
function h(a, b) { arguments[0] = 7; b = 4; log.push(a, arguments.length, arguments[1]); }
h(1);
h(1, 2);
var fs = [];
for (var i = 0, j = 10; i < 3; i++, j--) { let k = i * j; fs.push(() => i + k + j); }
for (let i = 0; i < 2; i++) { fs.push(() => i); i += 0.5; }
log.push(...fs.map(f => f()));
log.push(typeof hoisted, (() => { try { return tdz; } catch (e) { return e.name; } let tdz; })());
var hoisted = () => 1;

T4
const log = [];
log.push([10, 9, 1, undefined, 2, , null].sort().map(String).join('|'));
log.push(['1', '7', '11', '3', '100'].map(parseInt).join());
log.push(JSON.stringify({ b: undefined, a: [undefined, () => 1, NaN, -0], 2: new Date(NaN), 1: { toJSON: k => k + '!' }, '01': Symbol.iterator }));
log.push(Object.keys({ z: 1, 10: 1, '-1': 1, 9: 1, '4294967295': 1, '4294967294': 1, a: 1 }).join());
log.push([, 1, , 2].reduce((a, v, i) => a + i, ''), [3, , 4].map(() => 0).indexOf(undefined), [3, , 4].includes(undefined));
log.push([] + {} + [null, [undefined, [1]]] + -0, +[[['7']]] + +'', [2] * [3], '5' - - '2', '5' + + '2', null >= 0, null > 0, undefined == 0);
log.push(Math.max(...[], ...'382'), Math.round(-2.5), Math.round(2.5), (-7 % 3), -7 >>> 28, 1 << 33, 5 & -2 | 8 ^ 3, ~~-3.7, (0.1 + 0.2).toFixed(1) * 3 === 0.9);
log.push([1, 2, 3, 4, 5].copyWithin(1, 3).join(''), [..."ab"].entries().next().value.length, 'abc'.at(-4), 'abcde'.substring(4, 1), 'abcde'.slice(4, 1), 'abcde'.substr(-3, 2));

T5
const log = [];
const t = n => (log.push(n), n);
const o = {
  get a() { log.push('ga'); return this.n++; }, set a(v) { log.push('sa' + v); this.n = v * 2; }, n: 1,
};
o.a += t(10);
o[t('n')] = o.a + o.a * o.n;
log.push(o.n);
const p = new Proxy({ x: 1 }, {
  get: (z, k, r) => { log.push('get ' + String(k)); return k === 'y' ? undefined : z[k]; },
  has: (z, k) => { log.push('has ' + k); return k !== 'x'; },
  ownKeys: () => { log.push('keys'); return ['x', 'w']; },
  getOwnPropertyDescriptor: (z, k) => { log.push('desc ' + k); return k === 'x' ? { value: 5, enumerable: true, configurable: true } : undefined; },
});
const { y = t('dy'), x: { q = t('dq') } = {}, ...rest } = p;
log.push(JSON.stringify(rest), 'x' in p, y ?? 'none');
const c = { [Symbol.toPrimitive]: h => (log.push(h), h === 'number' ? 4 : '6'), valueOf: () => 1 };
log.push(c + 1, c * 2, `${c}`, c == 6, c > 5, [c] + '');
let u = null;
u?.[t('no')];
u ??= t('yes');
u &&= t('and');
u ||= t('or');
log.push((t(0), t('l')) && t('') || t('last'));

T6
const log = [];
const re = /(a)|b(?=c)/g;
log.push(re.test('abca'), re.lastIndex, re.test('abca'), re.lastIndex, re.test('xa'), re.lastIndex, re.test('a'), re.lastIndex);
log.push('a1b22c'.split(/(\d)/).join('|'), 'aXbX'.split('X', 2).length, ''.split('').length, ''.split(',').length);
log.push('john smith'.replace(/(\w+) (\w+)/, "$2,$1$$$3$&$'"), 'aaa'.replace(/a*?/g, '-'), 'abab'.replace(/(?<n>a)(b)/g, (...m) => m.length + m.at(-1).n + m[3]));
const sticky = /\d+?/y;
sticky.lastIndex = 1;
log.push(sticky.exec('a123')[0], sticky.lastIndex, sticky.exec('a1b')?.[0] ?? 'null', sticky.lastIndex);
outer: for (let i = 0; i < 4; i++) {
  for (let j = i; ; j += 2) {
    switch ((i * j) % 5) {
      case 3: continue outer;
      default: log.push(`${i}${j}`);
      case 4: if (j > 4) break; else continue;
      case 1: log.push('one'); break outer;
    }
    break;
  }
}
log.push([...'x1y2x3'.matchAll(/x(\d)/g)].map(m => m.index + m[1]).join(), /^(?:(a)|b)*$/.exec('ab')[1] ?? 'undef', /(z)((a+)?(b+)?(c))*/.exec('zaacbbbcac').join());

Return keys F7 through F13, each holding buggyLines (an array of labels) and
outputs (an array of the four results), and keys T1 through T6, each holding
the log as an array. Every key counts on its own.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
