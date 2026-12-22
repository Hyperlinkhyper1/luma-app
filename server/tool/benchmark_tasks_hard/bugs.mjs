import vm from 'node:vm';
import fs from 'node:fs';
// Each function: correct lines, plus the buggy text of the lines that are wrong.
export const FNS = [
{ id:'F7', sig:'createCache(capacity, ttl)', call:'runCache',
 spec:`Specification: a least-recently-used cache whose entries expire. An entry
written at time t is alive while now < t + ttl. get(key, now) returns the
value of an alive entry and makes it the most recently used one, without
prolonging its life; otherwise it removes the entry, if there is one, and
returns -1. set(key, v, now) writes the entry, makes it the most recently used
one and starts its life again. Only when set brings a new key to a full cache
is room made: first every expired entry is removed, and if the cache is still
full, the least recently used entry goes. keys() lists what is stored, expired
or not, from least to most recently used. now never decreases.`,
 params:'capacity, ttl',
 lines:[
"const map = new Map();",
"function get(key, now) {",
"  const e = map.get(key);",
"  if (!e) return -1;",
"  map.delete(key);",
"  if (now >= e.at + ttl) return -1;",
"  map.set(key, e);",
"  return e.v;",
"}",
"function set(key, v, now) {",
"  if (map.size >= capacity && !map.has(key)) {",
"    for (const [k, e] of map) if (e.at + ttl <= now) map.delete(k);",
"    if (map.size >= capacity) map.delete(map.keys().next().value);",
"  }",
"  map.delete(key);",
"  map.set(key, { v, at: now });",
"}",
"return { get, set, keys: () => [...map.keys()] };"],
 bugs:{6:"  if (now > e.at + ttl) return -1;",7:"  map.set(key, { ...e, at: now });",11:"  if (map.size >= capacity) {"},
 helper:`Calls use run(capacity, ttl, ops), which creates a cache and performs the
space-separated ops in order: "a=5@3" is set("a", 5, 3) and "a@3" is
get("a", 3). It returns [the results of the gets in order, keys() at the end].`,
 pre:`const run=(c,t,ops)=>{const x=FN(c,t),g=[];for(const o of ops.split(' ')){const [l,n]=o.split('@');if(l.includes('=')){const [k,v]=l.split('=');x.set(k,+v,+n)}else g.push(x.get(l,+n))}return [g,x.keys()]};`,
 calls:[
 'run(3, 10, "a=1@0 b=2@2 c=3@4 a@5 a=4@6 b@6 d=5@7 c@8 b@11 b@12 a=6@13 d@16 e=7@16 a@17 d@17 e@18 f=8@23 a@23")',
 'run(2, 6, "x=1@0 y=2@1 x@3 x=7@4 z=3@5 y@5 x@9 x@10 z@10 w=4@11 z=8@11 v=5@12 w@13 z@16 v@17")',
 'run(4, 8, "p=1@0 q=2@1 r=3@2 s=4@3 p@4 q=5@6 r@7 t=6@8 p@8 r@9 q@13 u=7@13 s@13 q@14 t@15 u@16 r=9@16 v=1@16 t@16")',
 'run(3, 5, "k=1@0 m=2@0 n=3@1 k@4 m=4@4 n@5 k@5 o=5@6 p=6@7 n@7 m@8 q=7@9 o@10 m@10 p@11 q@12 o@13")'],
},
{ id:'F8', sig:'evaluate(src)', params:'src',
 spec:`Specification: evaluate an expression of nonnegative integer literals,
parentheses, the binary operators + - * / % ^ and unary minus, ignoring
spaces. ^ binds tightest and is right-associative. Unary minus comes next, so
-2 ^ 2 is -4; it may also stand right after any other operator. Then come * / %
and last + -, all left-associative. a / b is the quotient rounded towards
negative infinity, and a % b is a - b * (a / b) with that same quotient.
Exponents are never negative and every value stays within ±2^53.`,
 lines:[
"const toks = src.match(/\\d+|[-+*\\/%^()]/g);",
"const level = { '+': 1, '-': 1, '*': 2, '/': 2, '%': 2, '^': 4 };",
"let p = 0;",
"function primary() {",
"  const t = toks[p++];",
"  if (t === '-') return -expr(3);",
"  if (t !== '(') return Number(t);",
"  const inner = expr(1);",
"  p++;",
"  return inner;",
"}",
"function expr(min) {",
"  let left = primary();",
"  while (level[toks[p]] >= min) {",
"    const op = toks[p++];",
"    const right = expr(op === '^' ? 4 : level[op] + 1);",
"    if (op === '+') left += right;",
"    else if (op === '-') left -= right;",
"    else if (op === '*') left *= right;",
"    else if (op === '/') left = Math.floor(left / right);",
"    else if (op === '%') left = ((left % right) + right) % right;",
"    else left = left ** right;",
"  }",
"  return left;",
"}",
"return expr(1);"],
 bugs:{6:"  if (t === '-') return -primary();",16:"    const right = expr(level[op] + 1);",20:"    else if (op === '/') left = Math.trunc(left / right);",21:"    else if (op === '%') left = left % right;"},
 pre:'const evaluate=FN;',
 calls:[
 'evaluate("-3 ^ 2 * 2 - -17 / 4 % 3 + 2 ^ 3 ^ 2 % 100")',
 'evaluate("(7 - 2 * 9) / 3 * -2 ^ 4 - (5 - 28) % 6 ^ 1 + -(-8 / 3) ^ 2")',
 'evaluate("100 - 37 - 12 / -5 * 3 % -7 - (2 - 11) % (3 - 7) * -3 ^ 3 / 4")',
 'evaluate("2 ^ 2 ^ 3 / -(3 ^ 2) % 11 - -(4 - 9) ^ 3 / 2 ^ 2 * 7 % 13 - 50 / 7 / -2")'],
},
{ id:'F9', sig:'decodeDeltas(bytes)', params:'bytes',
 spec:`Specification: bytes is an array of integers 0–255 holding numbers in
little-endian base 128: each byte carries 7 bits, lowest group first, and its
high bit says that another byte of the same number follows. Each decoded number
u stands for a signed delta: u / 2 when u is even and -(u + 1) / 2 when it is
odd. Return the running totals of the deltas, starting from 0. Numbers may take
up to 7 bytes and everything stays within ±2^53.`,
 lines:[
"const out = [];",
"let value = 0, scale = 1, total = 0;",
"for (const b of bytes) {",
"  value += (b & 0x7f) * scale;",
"  if (b >= 0x80) {",
"    scale *= 0x80;",
"    continue;",
"  }",
"  total += value % 2 ? -(value + 1) / 2 : value / 2;",
"  out.push(total);",
"  value = 0;",
"  scale = 1;",
"}",
"return out;"],
 bugs:{4:"  value |= (b & 0x7f) * scale;",5:"  if (b > 0x80) {",9:"  total += (value >> 1) ^ -(value & 1);"},
 pre:'const decodeDeltas=FN;',
 calls:[
 'decodeDeltas([172, 2, 128, 1, 7, 255, 255, 3, 128, 128, 1])',
 'decodeDeltas([128, 128, 128, 128, 16, 1, 131, 200, 128, 187, 21])',
 'decodeDeltas([213, 170, 213, 170, 53, 254, 255, 255, 255, 15, 129, 128, 128, 8])',
 'decodeDeltas([128, 157, 202, 111, 233, 128, 246, 189, 230, 8, 199, 1, 128, 128, 128, 128, 128, 2])'],
},
{ id:'F10', sig:'createQueue()', params:'',
 spec:`Specification: a priority queue kept as a binary heap. add(id, p) inserts an
item; pop() removes the item with the lowest p and returns its id, and among
items with equal p the one added first. change(id, p) gives a waiting item
another priority, higher or lower, while it keeps the place in the adding order
it always had. pop is never called on an empty queue, change only names waiting
items, and an id may be added again after it was popped.`,
 lines:[
"const heap = [], pos = new Map();",
"let added = 0;",
"const before = (a, b) => a.p < b.p || (a.p === b.p && a.n < b.n);",
"const put = (i, x) => { heap[i] = x; pos.set(x.id, i); };",
"function up(i, x) {",
"  while (i > 0) {",
"    const q = (i - 1) >> 1;",
"    if (!before(x, heap[q])) break;",
"    put(i, heap[q]);",
"    i = q;",
"  }",
"  put(i, x);",
"}",
"function down(i, x) {",
"  for (let c = 2 * i + 1; c < heap.length; c = 2 * i + 1) {",
"    if (c + 1 < heap.length && before(heap[c + 1], heap[c])) c++;",
"    if (before(x, heap[c])) break;",
"    put(i, heap[c]);",
"    i = c;",
"  }",
"  put(i, x);",
"}",
"function pop() {",
"  const top = heap[0], last = heap.pop();",
"  pos.delete(top.id);",
"  if (last !== top) down(0, last);",
"  return top.id;",
"}",
"function change(id, p) {",
"  const i = pos.get(id), x = heap[i], old = x.p;",
"  x.p = p;",
"  if (p < old) up(i, x); else down(i, x);",
"}",
"const add = (id, p) => up(heap.length, { id, p, n: added++ });",
"return { add, pop, change };"],
 bugs:{3:"const before = (a, b) => a.p < b.p || a.n < b.n;",16:"    if (c + 2 < heap.length && before(heap[c + 1], heap[c])) c++;",26:"  if (last) down(0, last);",32:"  if (p < x.p) up(i, x); else down(i, x);"},
 helper:`Calls use run(ops), which performs the space-separated ops on a new queue:
"a5" is add("a", 5), "a>2" is change("a", 2) and "." is pop(). When the ops end
it pops until the queue is empty. It returns every popped id joined into one
string.`,
 pre:`const run=(ops)=>{const q=FN();let n=0,s='';for(const o of ops.split(' ')){if(o==='.'){s+=q.pop();n--}else if(o.includes('>')){const [i,p]=o.split('>');q.change(i,+p)}else{q.add(o[0],+o.slice(1));n++}}let g=0;while(n-->0&&g++<99)s+=q.pop();return s};`,
 calls:[
 'run("z4 . a4 b1 c1 d4 e6 . f1 c>7 e>2 d>1 g5 h1 i5 d>2 e>6 e>2 a>7 j6 g>4 h>6 j>4 . d>6 j>5 . k2 h>7 d>4")',
 'run("a2 b2 c5 d4 e4 f2 d>4 . c>1 . g5 h2 e>2 i5 j2 . k5 . l3 i>3 m4 i>4 n1 . . . k>3 l>6")',
 'run("z2 y1 . z>5 . a5 b2 c2 d4 e1 f3 e>6 g2 h6 f>4 i6 j6 h>3 c>3 k1 h>1 . k>1 i>7 . l6 m5 f>1 n1 o5 . d>2 e>2")',
 'run("a1 b4 c6 d6 e1 f3 . f>6 . g6 . h1 d>6 i1 j3 k3 d>2 l2 . k>2 . l>6 d>6 j>1 m4 k>1 . .")'],
},
{ id:'F11', sig:'paymentDates(start, count)', params:'start, count',
 spec:`Specification: start is a date "YYYY-MM-DD". For k = 1 … count, the due date is
the same day of the month as start, k months after it, or that month's last day
when the month is too short. A due date on a Saturday or Sunday moves to the
following Monday, unless that Monday lies in the next month: then it moves to
the Friday before the weekend. Moving one date never affects another. Return
the dates in order in the same format.`,
 lines:[
"const [y, m, d] = start.split('-').map(Number);",
"const out = [];",
"for (let k = 1; k <= count; k++) {",
"  const last = new Date(Date.UTC(y, m + k, 0)).getUTCDate();",
"  const date = new Date(Date.UTC(y, m - 1 + k, Math.min(d, last)));",
"  const month = date.getUTCMonth();",
"  const weekday = date.getUTCDay();",
"  if (weekday % 6 === 0) date.setUTCDate(date.getUTCDate() + (weekday ? 2 : 1));",
"  if (date.getUTCMonth() !== month) date.setUTCDate(date.getUTCDate() - 3);",
"  out.push(date.toISOString().slice(0, 10));",
"}",
"return out;"],
 bugs:{4:"  const last = new Date(Date.UTC(y, m - 1 + k, 0)).getUTCDate();",8:"  if (weekday % 6 === 0) date.setUTCDate(date.getUTCDate() + (weekday ? 1 : 2));",9:"  if (date.getUTCMonth() > month) date.setUTCDate(date.getUTCDate() - 3);"},
 pre:'const paymentDates=FN;',
 calls:['paymentDates("2028-08-31", 9)','paymentDates("2027-10-30", 10)','paymentDates("2029-06-29", 9)','paymentDates("2033-03-31", 12)'],
},
{ id:'F12', sig:'shuffle(seed, items)', params:'seed, items',
 spec:`Specification: a reproducible shuffle. The state s is a 32-bit word that starts
as seed (nonzero). Each draw replaces s by s XOR (s shifted left 13), then by s
XOR (s shifted right 17, filling with zeros), then by s XOR (s shifted left 5),
always keeping 32 bits; the drawn number is s read as an unsigned integer. For
i from the last index down to 1, draw once, take j = draw mod (i + 1) and swap
the elements at i and j. Return the result as a new array.`,
 lines:[
"let s = seed | 0;",
"const draw = () => {",
"  s ^= s << 13;",
"  s ^= s >>> 17;",
"  s ^= s << 5;",
"  return s >>> 0;",
"};",
"const out = [...items];",
"for (let i = out.length - 1; i > 0; i--) {",
"  const j = draw() % (i + 1);",
"  [out[i], out[j]] = [out[j], out[i]];",
"}",
"return out;"],
 bugs:{4:"  s ^= s >> 17;",6:"  return Math.abs(s);",10:"  const j = draw() % i;"},
 helper:`Calls give items as a string and the result joined into one string.`,
 pre:`const shuffle=(s,t)=>FN(s,[...t]).join('');`,
 calls:['shuffle(1, "ABCDEF")','shuffle(77, "ABCDEFG")','shuffle(20261, "ABCDEFGH")','shuffle(3735928559, "ABCDEFGH")'],
},
{ id:'F13', sig:'wrap(text, width)', params:'text, width',
 spec:`Specification: greedy word wrap. Words are separated by one or more spaces. A
line holds words joined by single spaces and is at most width characters long,
where a character is one Unicode code point, so every emoji below counts as
one. A word goes on the current line when it fits. Otherwise it starts a new
line, and while it is longer than width, its first width characters become a
line of their own; what remains of it is the current line, which later words
may join. Return the array of lines.`,
 lines:[
"const chars = s => [...s];",
"const lines = [];",
"let line = '';",
"for (let word of text.split(' ').filter(Boolean)) {",
"  if (line && chars(line).length + chars(word).length < width) {",
"    line += ' ' + word;",
"    continue;",
"  }",
"  if (line) lines.push(line);",
"  while (chars(word).length > width) {",
"    lines.push(chars(word).slice(0, width).join(''));",
"    word = chars(word).slice(width).join('');",
"  }",
"  line = word;",
"}",
"if (line) lines.push(line);",
"return lines;"],
 bugs:{1:"const chars = s => s.split('');",5:"  if (line && chars(line).length + chars(word).length <= width) {",12:"    word = word.slice(width);"},
 pre:'const wrap=FN;',
 calls:['wrap("to  be 🚀🚀🚀 or nottobe 🌍🌍🌍🌍🌍🌍🌍 ok is 42", 6)','wrap("a bbbb cc ddd eeeee ffffff gg hhhhhhhhhhh i jjj k", 5)','wrap("🍎🍐🍊🍋🍌🍉🍇 x 🍓🍈 yy 🍒🍑🥭🍍 z", 4)','wrap("one 🧊🧊🧊🧊🧊🧊🧊🧊🧊 two three🔥four five 6 7 8", 7)'],
},
];
const TRACES = {
T1:`const log = [];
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
log.push('end');`,
T2:`const log = [];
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
log.push(p, q);`,
T3:`const log = [];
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
var hoisted = () => 1;`,
T4:`const log = [];
log.push([10, 9, 1, undefined, 2, , null].sort().map(String).join('|'));
log.push(['1', '7', '11', '3', '100'].map(parseInt).join());
log.push(JSON.stringify({ b: undefined, a: [undefined, () => 1, NaN, -0], 2: new Date(NaN), 1: { toJSON: k => k + '!' }, '01': Symbol.iterator }));
log.push(Object.keys({ z: 1, 10: 1, '-1': 1, 9: 1, '4294967295': 1, '4294967294': 1, a: 1 }).join());
log.push([, 1, , 2].reduce((a, v, i) => a + i, ''), [3, , 4].map(() => 0).indexOf(undefined), [3, , 4].includes(undefined));
log.push([] + {} + [null, [undefined, [1]]] + -0, +[[['7']]] + +'', [2] * [3], '5' - - '2', '5' + + '2', null >= 0, null > 0, undefined == 0);
log.push(Math.max(...[], ...'382'), Math.round(-2.5), Math.round(2.5), (-7 % 3), -7 >>> 28, 1 << 33, 5 & -2 | 8 ^ 3, ~~-3.7, (0.1 + 0.2).toFixed(1) * 3 === 0.9);
log.push([1, 2, 3, 4, 5].copyWithin(1, 3).join(''), [..."ab"].entries().next().value.length, 'abc'.at(-4), 'abcde'.substring(4, 1), 'abcde'.slice(4, 1), 'abcde'.substr(-3, 2));`,
T5:`const log = [];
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
log.push(c + 1, c * 2, \`\${c}\`, c == 6, c > 5, [c] + '');
let u = null;
u?.[t('no')];
u ??= t('yes');
u &&= t('and');
u ||= t('or');
log.push((t(0), t('l')) && t('') || t('last'));`,
T6:`const log = [];
const re = /(a)|b(?=c)/g;
log.push(re.test('abca'), re.lastIndex, re.test('abca'), re.lastIndex, re.test('xa'), re.lastIndex, re.test('a'), re.lastIndex);
log.push('a1b22c'.split(/(\\d)/).join('|'), 'aXbX'.split('X', 2).length, ''.split('').length, ''.split(',').length);
log.push('john smith'.replace(/(\\w+) (\\w+)/, "$2,$1$$$3$&$'"), 'aaa'.replace(/a*?/g, '-'), 'abab'.replace(/(?<n>a)(b)/g, (...m) => m.length + m.at(-1).n + m[3]));
const sticky = /\\d+?/y;
sticky.lastIndex = 1;
log.push(sticky.exec('a123')[0], sticky.lastIndex, sticky.exec('a1b')?.[0] ?? 'null', sticky.lastIndex);
outer: for (let i = 0; i < 4; i++) {
  for (let j = i; ; j += 2) {
    switch ((i * j) % 5) {
      case 3: continue outer;
      default: log.push(\`\${i}\${j}\`);
      case 4: if (j > 4) break; else continue;
      case 1: log.push('one'); break outer;
    }
    break;
  }
}
log.push([...'x1y2x3'.matchAll(/x(\\d)/g)].map(m => m.index + m[1]).join(), /^(?:(a)|b)*$/.exec('ab')[1] ?? 'undef', /(z)((a+)?(b+)?(c))*/.exec('zaacbbbcac').join());`,
};
const labelled = (f, buggy) => f.lines.map((l,i)=>(`L${i+1}`.padEnd(5))+((buggy&&f.bugs[i+1])||l)).join('\n');
const evalFn = (f, lines) => c => {
  const src = `(()=>{const FN=function(${f.params}){${lines.join('\n')}};${f.pre}; return JSON.stringify(${c});})()`;
  try { return vm.runInNewContext(src, {}, {timeout: 300}); } catch(e){ return 'ERR '+e.message.slice(0,60); }
};
export function key(){
  const out={}; let bad=0;
  for (const f of FNS) {
    const fixed=evalFn(f,f.lines);
    const buggyAll=f.lines.map((l,i)=>f.bugs[i+1]??l);
    const outputs=f.calls.map(c=>fixed(c));
    if(outputs.some(o=>!o||o.startsWith('ERR'))){bad++;console.log(f.id,'ERR',outputs)}
    // every bug, on its own, must show in some call; and leaving any one unfixed must too
    for(const n of Object.keys(f.bugs)){
      const one=evalFn(f,f.lines.map((l,i)=>i+1==n?f.bugs[n]:l));
      const seen=f.calls.map((c,i)=>one(c)!==outputs[i]);
      if(!seen.some(Boolean)){bad++;console.log(f.id,'L'+n,'bug is invisible')}
    }
    const all=evalFn(f,buggyAll), diff=f.calls.map((c,i)=>all(c)!==outputs[i]);
    if(!diff.every(Boolean)) console.log(f.id,'buggy version agrees on calls',diff);
    out[f.id]={lines:Object.keys(f.bugs).map(n=>'L'+n),outputs:outputs.map(o=>o.startsWith('ERR')?o:JSON.parse(o))};
  }
  return {out,bad};
}
export async function traces(){
  const out={};
  for(const [k,src] of Object.entries(TRACES)){
    out[k]=await new Promise((res,rej)=>{ try{ const log=new Function(src+'\nreturn log;')(); setTimeout(()=>res(JSON.parse(JSON.stringify(log))),30);}catch(e){rej(new Error(k+' '+e.message))}});
  }
  return out;
}
export {TRACES, labelled};
if (process.argv[1].endsWith('bugs.mjs')) {
  const {out,bad}=key();
  for(const [k,v] of Object.entries(out)) console.log(k,v.lines.join(),'\n  '+v.outputs.map(o=>JSON.stringify(o)).join('\n  '));
  console.log('problems',bad);
  for(const [k,v] of Object.entries(await traces())) console.log(k,JSON.stringify(v));
}
