// One game: the airlines, what they may do, and what a month brings them.
// Deterministic: the same luck and the same decisions always give the same game.
import {
  AIRCRAFT, BASES, HOME, HOURS_PER_WEEK, KINDS, MONTHS, REBATE, ROUTES, RULESETS, SERVICE, START_ROUTES,
  daysIn, flightCost, seasonOf, tripsInMonth,
} from './world.js';
import { eventsIn, makeLuck } from './luck.js';

const round = Math.round;
const clamp = (v, low, high) => Math.min(high, Math.max(low, v));
const euro = (n) => round(n).toLocaleString('en-US');

export function createGame({ ruleset = 'standard', luck = 1, market = 0, names }) {
  const rules = RULESETS[ruleset];
  if (!rules) throw new Error(`Unknown ruleset "${ruleset}".`);
  const chance = makeLuck(rules, luck, market);
  const airlines = names.map((name, seat) => {
    const deposit = AIRCRAFT.A320neo.rent * rules.depositMonths;
    return {
      seat, name, alive: true, died: null,
      cash: rules.startCash, reputation: 0.6, awareness: 0.5, service: 'standard', marketing: 0,
      bases: { [HOME]: 1 },
      fleet: Array.from({ length: rules.startAircraft }, (_, i) => ({
        id: `P${i + 1}`, type: 'A320neo', base: HOME, how: 'lease', rent: AIRCRAFT.A320neo.rent, deposit,
        arrives: 1, contractEnds: rules.leaseMonths, leaves: null, moves: null,
      })),
      loans: [],
      // Each route is a list of plans; the last one that has begun counts.
      routes: Object.fromEntries(START_ROUTES.map((id) => [id, [{ month: 1, type: 'A320neo', weekly: 6, ticket: ROUTES[id].ticket }]])),
      trained: ['A320neo'], planes: rules.startAircraft, loanCount: 0,
      losses: 0, yearProfit: 0, yearDeparted: 0, operating: [],
    };
  });
  const rest = {};
  for (const id of Object.keys(ROUTES)) {
    const own = START_ROUTES.includes(id) ? names.length * 6 * 180 : 0;
    rest[id] = Math.max(0, ROUTES[id].travellers / 52 / 0.84 - own * 0.8);
  }
  return { ruleset, rules, chance, month: 1, airlines, rest, rentIndex: 1, log: [], last: null };
}

export function planAt(plans, month) {
  let now = null;
  for (const p of plans ?? []) if (p.month <= month) now = p;
  return now && now.weekly > 0 ? now : null;
}
export const activeAt = (p, month) => p.arrives <= month && (p.leaves === null || month < p.leaves);
export const baseAt = (p, month) => (p.moves && month >= p.moves.month ? p.moves.to : p.base);
const bookValue = (p, month) => (p.how === 'lease' || p.arrives > month ? 0 : p.value);

export function equityOf(a, month) {
  if (!a.alive) return 0;
  let sum = a.cash;
  for (const p of a.fleet) sum += p.how === 'lease' ? p.deposit : 0.97 * bookValue(p, month);
  for (const l of a.loans) sum -= l.left;
  return sum;
}
export const depositsOf = (a) => a.fleet.reduce((s, p) => s + (p.how === 'lease' ? p.deposit : 0), 0);
export const debtOf = (a) => a.loans.reduce((s, l) => s + l.left, 0);

/// What the airline pays this month before anybody has flown.
export function fixedCosts(game, a, month) {
  let sum = game.rules.headOffice;
  for (const from of Object.values(a.bases)) if (from <= month) sum += game.rules.baseCost + a.marketing;
  for (const p of a.fleet) if (activeAt(p, month)) sum += AIRCRAFT[p.type].crew + (p.how === 'lease' ? p.rent : 0);
  for (const l of a.loans) if (l.starts <= month) sum += l.payment;
  return sum;
}

export function borrowLimit(game, a) {
  const recent = a.operating.slice(-12);
  if (recent.length < 3) return 0;
  const yearly = recent.reduce((s, v) => s + v, 0) / recent.length * 12;
  const open = a.loans.filter((l) => !l.aircraft).reduce((s, l) => s + l.left, 0);
  return Math.max(0, round(Math.min(game.rules.maxLoan, 1.5 * yearly) - open));
}

function payment(principal, rate, months) {
  const r = rate / 12;
  return round(principal * r / (1 - (1 + r) ** -months));
}
const early = (game, p, month) => {
  const until = p.contractEnds;
  return p.rent * clamp(until - month, 0, game.rules.earlyReturnMonths);
};

const each = (list) => list.map((x) => ({ ...x }));
// A decision only adds to what is listed here, so a copy this deep is enough.
const copyOf = (a) => ({
  ...a, bases: { ...a.bases }, fleet: each(a.fleet), loans: each(a.loans), trained: [...a.trained],
  routes: Object.fromEntries(Object.entries(a.routes).map(([id, plans]) => [id, [...plans]])), operating: [...a.operating],
});

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const FIELDS = ['service', 'marketing', 'open_base', 'close_base', 'orders', 'cancel_orders', 'moves', 'fleet', 'routes', 'borrow', 'repay', 'note', 'memory'];

/// Tries a decision on a copy of the airline. A decision counts as a whole:
/// with one error nothing of it happens.
export function decide(game, seat, decision) {
  const before = game.airlines[seat];
  const errors = [];
  const done = [];
  if (!before.alive) return { ok: false, errors: ['This airline is bankrupt.'], done };
  if (!isObject(decision)) return { ok: false, errors: ['The answer has to be one JSON object.'], done };
  const a = copyOf(before);
  const { rules, month } = game;
  const fail = (text) => { if (errors.length < 12) errors.push(text); };
  const list = (key) => {
    const v = decision[key];
    if (v === undefined || v === null) return [];
    if (!Array.isArray(v)) { fail(`"${key}" has to be a list.`); return []; }
    if (v.length > 120) { fail(`"${key}" is too long.`); return []; }
    return v.filter((x) => (isObject(x) || key === 'cancel_orders') || (fail(`Every item of "${key}" has to be an object.`), false));
  };
  const pay = (amount, what) => {
    a.cash -= round(amount);
    a.yearProfit -= what === 'cost' ? round(amount) : 0;
    spent[what] += round(amount);
  };
  const spent = { cost: 0, capital: 0 };
  for (const key of Object.keys(decision)) if (!FIELDS.includes(key)) fail(`"${key}" is not something you can decide.`);

  if (decision.borrow !== undefined && decision.borrow !== null && decision.borrow !== 0) {
    const n = decision.borrow;
    const most = borrowLimit(game, a);
    if (!Number.isFinite(n) || n < 0) fail('"borrow" has to be a positive amount.');
    else if (n > most) fail(`You can borrow at most ${euro(most)}.`);
    else {
      a.cash += round(n);
      a.loans.push({ id: `L${++a.loanCount}`, rate: rules.loanRate, left: round(n), payment: payment(n, rules.loanRate, 36), starts: month, aircraft: null });
      done.push({ kind: 'borrow', amount: round(n) });
    }
  }
  if (decision.service !== undefined && decision.service !== null) {
    if (!Object.hasOwn(SERVICE, decision.service)) fail('"service" is budget, standard or premium.');
    else if (decision.service !== a.service) { done.push({ kind: 'service', from: a.service, to: decision.service }); a.service = decision.service; }
  }
  if (decision.marketing !== undefined && decision.marketing !== null) {
    const n = decision.marketing;
    if (!Number.isFinite(n) || n < 0 || n > 500000) fail('"marketing" goes from 0 to 500,000.');
    else if (round(n) !== a.marketing) { done.push({ kind: 'marketing', from: a.marketing, to: round(n) }); a.marketing = round(n); }
  }
  if (decision.open_base) {
    const b = decision.open_base;
    if (!Object.hasOwn(BASES, b)) fail(`There is no airport "${b}" to open a base at.`);
    else if (a.bases[b] !== undefined) fail(`You already have a base at ${b}.`);
    else { a.bases[b] = month + 3; pay(rules.openBase, 'cost'); done.push({ kind: 'open_base', base: b }); }
  }

  const plane = (id) => {
    const p = a.fleet.find((x) => x.id === id);
    if (!p) fail(`You have no aircraft "${id}".`);
    return p;
  };
  for (const id of list('cancel_orders')) {
    const p = plane(typeof id === 'string' ? id : id?.aircraft);
    if (!p) continue;
    if (p.arrives <= month) { fail(`${p.id} has already arrived.`); continue; }
    if (p.how !== 'lease') { fail(`${p.id} was bought; only a lease that has not begun can be cancelled.`); continue; }
    a.fleet.splice(a.fleet.indexOf(p), 1);
    a.yearProfit -= p.deposit;
    spent.cost += p.deposit;
    done.push({ kind: 'cancel', aircraft: p.id, lost: p.deposit });
  }
  for (const { aircraft, action } of list('fleet')) {
    const p = plane(aircraft);
    if (!p) continue;
    if (p.arrives > month) { fail(`${p.id} has not arrived yet.`); continue; }
    if (p.leaves !== null) { fail(`${p.id} is already leaving.`); continue; }
    if (action === 'sell') {
      if (p.how === 'lease') { fail(`${p.id} is leased, so it can't be sold.`); continue; }
      p.leaves = month + 1;
      done.push({ kind: 'sell', aircraft: p.id });
    } else if (action === 'return_early') {
      if (p.how !== 'lease') { fail(`${p.id} is yours; use "sell".`); continue; }
      const penalty = early(game, p, month);
      p.leaves = month + 1;
      pay(penalty, 'cost');
      done.push({ kind: 'return_early', aircraft: p.id, penalty });
    } else if (action === 'end_lease') {
      if (p.how !== 'lease') { fail(`${p.id} is yours; use "sell".`); continue; }
      let ends = p.contractEnds;
      while (ends + 1 < month + 3) ends += 12;
      p.contractEnds = ends;
      p.leaves = ends + 1;
      done.push({ kind: 'end_lease', aircraft: p.id, month: ends });
    } else fail(`"action" for ${p.id} is end_lease, return_early or sell.`);
  }
  for (const { aircraft, to } of list('moves')) {
    const p = plane(aircraft);
    if (!p) continue;
    if (a.bases[to] === undefined) { fail(`You have no base at "${to}".`); continue; }
    if (p.arrives > month) { fail(`${p.id} has not arrived yet, so it can't move.`); continue; }
    if (baseAt(p, month + 1) === to) { fail(`${p.id} is already at ${to}.`); continue; }
    const when = Math.max(month + 1, a.bases[to]);
    p.moves = { to, month: when };
    pay(35000, 'cost');
    done.push({ kind: 'move', aircraft: p.id, to, month: when });
  }
  let ordered = 0;
  for (const { type, how = 'lease', count = 1, base = HOME } of list('orders')) {
    if (!Object.hasOwn(AIRCRAFT, type)) { fail(`There is no aircraft type "${type}".`); continue; }
    if (!['lease', 'cash', 'financed'].includes(how)) { fail('"how" is lease, cash or financed.'); continue; }
    if (!Number.isInteger(count) || count < 1) { fail('"count" has to be a whole number from 1.'); continue; }
    const arrives = month + (how === 'lease' ? 3 : 6);
    if (a.bases[base] === undefined) { fail(`You have no base at "${base}".`); continue; }
    if (a.bases[base] > arrives) { fail(`The base at ${base} is not ready in month ${arrives}.`); continue; }
    if (arrives > MONTHS) { fail(`Aircraft ordered now (${how}) would arrive after month ${MONTHS}.`); continue; }
    ordered += count;
    if (ordered > rules.maxOrders) { fail(`At most ${rules.maxOrders} aircraft can be ordered in a quarter.`); break; }
    if (!a.trained.includes(type)) { a.trained.push(type); pay(rules.training, 'cost'); }
    const spec = AIRCRAFT[type];
    const rent = round(spec.rent * game.rentIndex);
    for (let i = 0; i < count; i++) {
      const p = { id: `P${++a.planes}`, type, base, how, arrives, leaves: null, moves: null };
      if (how === 'lease') {
        p.rent = rent;
        p.deposit = rent * rules.depositMonths;
        p.contractEnds = arrives + rules.leaseMonths - 1;
        pay(p.deposit, 'capital');
      } else {
        p.value = spec.price;
        p.owed = how === 'financed' ? round(spec.price * 0.7) : 0;
        pay(spec.price - p.owed, 'capital');
      }
      a.fleet.push(p);
    }
    done.push({ kind: 'order', type, how, count, base, month: arrives });
  }
  if (a.fleet.filter((p) => p.arrives > month).length > rules.maxWaiting) fail(`At most ${rules.maxWaiting} aircraft can be on their way.`);

  let opened = 0;
  const touched = new Set();
  const plans = list('routes').map((r) => ({ ...r }));
  for (const r of plans) {
    if (!Object.hasOwn(ROUTES, r.route)) { fail(`There is no route "${r.route}".`); r.bad = true; continue; }
    const flying = planAt(a.routes[r.route], month);
    r.month ??= flying && r.weekly !== 0 ? month : month + 1;
    if (!Number.isInteger(r.month) || r.month > MONTHS) { fail(`${r.route}: "month" has to be a month of the game.`); r.bad = true; }
  }
  plans.sort((x, y) => (x.month ?? 0) - (y.month ?? 0));
  for (const r of plans) {
    if (r.bad) continue;
    const id = r.route;
    const has = (a.routes[id] ??= []);
    if (!touched.has(id)) {
      touched.add(id);
      a.routes[id] = has.filter((p) => p.month <= month);
    }
    const mine = a.routes[id];
    const running = planAt(mine, r.month);
    const now = planAt(mine, month);
    const weekly = r.weekly ?? running?.weekly;
    const first = now && weekly !== 0 ? month : month + 1;
    if (r.month < first) { fail(`${id}: this can begin in month ${first} at the earliest.`); continue; }
    if (weekly === 0) {
      if (!running) { fail(`${id}: you don't fly this route.`); continue; }
      mine.push({ month: r.month, type: running.type, weekly: 0, ticket: running.ticket });
      done.push({ kind: 'route', route: id, closed: true, month: r.month });
      continue;
    }
    const type = r.type ?? running?.type;
    const ticket = r.ticket ?? running?.ticket ?? ROUTES[id].ticket;
    if (!Object.hasOwn(AIRCRAFT, type ?? '')) { fail(`${id}: "type" has to be one of ${Object.keys(AIRCRAFT).join(', ')}.`); continue; }
    if (!Number.isInteger(weekly) || weekly < 1 || weekly > 28) { fail(`${id}: "weekly" goes from 1 to 28, or 0 to close the route.`); continue; }
    const usual = ROUTES[id].ticket;
    if (!Number.isFinite(ticket) || ticket < usual * 0.55 || ticket > usual * 2.2) {
      fail(`${id}: the ticket goes from ${(usual * 0.55).toFixed(2)} to ${(usual * 2.2).toFixed(2)}.`);
      continue;
    }
    if (!running) {
      opened++;
      pay(rules.openRoute, 'cost');
    }
    const plan = { month: r.month, type, weekly, ticket: round(ticket * 100) / 100 };
    const same = mine.findIndex((p) => p.month === r.month);
    if (same >= 0) mine.splice(same, 1, plan); else mine.push(plan);
    if (!running || running.type !== type || running.weekly !== weekly || running.ticket !== plan.ticket) {
      done.push({ kind: 'route', route: id, month: r.month, type, weekly, ticket: plan.ticket, before: running && { type: running.type, weekly: running.weekly, ticket: running.ticket } });
    }
  }
  if (opened > rules.maxNewRoutes) fail(`At most ${rules.maxNewRoutes} new routes can be opened in a quarter.`);

  if (decision.close_base) {
    const b = decision.close_base;
    if (a.bases[b] === undefined || b === HOME) fail(`You can't close a base at "${b}".`);
    else if (a.fleet.some((p) => (p.leaves === null || p.leaves > month + 1) && baseAt(p, MONTHS) === b)
      || Object.keys(a.routes).some((id) => ROUTES[id].base === b && a.routes[id].some((p, i, all) => p.weekly > 0 && (all[i + 1]?.month ?? MONTHS) > month + 1))) {
      fail(`${b} still has routes or aircraft.`);
    } else { a.closing = { base: b, month: month + 1 }; done.push({ kind: 'close_base', base: b }); }
  }
  for (const { loan, amount } of list('repay')) {
    const l = a.loans.find((x) => x.id === loan);
    if (!l) { fail(`You have no loan "${loan}".`); continue; }
    if (!Number.isFinite(amount) || amount <= 0) { fail(`${loan}: "amount" has to be positive.`); continue; }
    const n = Math.min(l.left, round(amount));
    l.payment = round(l.payment * (l.left - n) / l.left);
    l.left -= n;
    a.cash -= n;
    done.push({ kind: 'repay', loan, amount: n });
  }
  a.loans = a.loans.filter((l) => l.left > 0);
  if (a.cash < 0 && !errors.length) fail(`This has to be paid at once and you are ${euro(-a.cash)} short.`);
  if (!errors.length) for (const text of hoursShort(a, month)) fail(text);
  if (errors.length) return { ok: false, errors, done: [] };
  game.airlines[seat] = a;
  a.paidNow = spent.cost;
  return { ok: true, errors, done };
}

/// Which bases have more flying planned than their aircraft can do, and when.
function hoursShort(a, month) {
  const out = [];
  const told = new Set();
  // Only a month in which something changes can be the first that is short.
  const changes = new Set([month]);
  for (const plans of Object.values(a.routes)) for (const p of plans) if (p.month > month) changes.add(p.month);
  for (const p of a.fleet) for (const m of [p.arrives, p.leaves, p.moves?.month]) if (m > month && m <= MONTHS) changes.add(m);
  for (const m of [...changes].sort((x, y) => x - y)) {
    const need = {};
    for (const [id, plans] of Object.entries(a.routes)) {
      const p = planAt(plans, m);
      if (!p) continue;
      const key = `${ROUTES[id].base} ${p.type}`;
      need[key] = (need[key] ?? 0) + p.weekly * ROUTES[id].hours;
    }
    for (const [key, hours] of Object.entries(need)) {
      if (told.has(key)) continue;
      const [base, type] = key.split(' ');
      const planes = a.fleet.filter((p) => p.type === type && activeAt(p, m) && baseAt(p, m) === base).length;
      if (hours > planes * HOURS_PER_WEEK + 1e-6) {
        told.add(key);
        out.push(`Month ${m}: the ${type} flights from ${base} take ${hours.toFixed(1)} hours a week, and your ${planes} aircraft there can fly ${planes * HOURS_PER_WEEK}.`);
      }
    }
  }
  return out;
}

/// Shares one route's travellers of one month among everybody with seats.
function shareOut(game, id, month, flyers, fuel) {
  const r = ROUTES[id];
  const kind = KINDS[r.kind];
  const { chance, rules } = game;
  const usual = r.ticket + SERVICE.standard.extras;
  const restPrice = r.ticket * (1 + 0.12 * (fuel - 1)) + SERVICE.standard.extras;
  const weeks = daysIn(month) / 7;
  const offers = flyers.map((f) => ({
    seats: tripsInMonth(f.plan.weekly, month) * AIRCRAFT[f.plan.type].seats * 2,
    trips: tripsInMonth(f.plan.weekly, month), price: f.plan.ticket + SERVICE[f.a.service].extras,
    known: (0.45 + f.a.awareness) / 1.35, appeal: SERVICE[f.a.service].appeal, reputation: f.a.reputation, got: 0,
  }));
  const restSeats = game.rest[id] * 2 * weeks * (0.45 + 0.55 * seasonOf(r.kind, month));
  offers.push({ seats: restSeats, trips: restSeats / 340, price: restPrice, known: 1, appeal: { business: 0, leisure: 0 }, reputation: 0.64, got: 0 });
  const people = r.travellers * 2 / 365 * daysIn(month) * chance.size[id] * seasonOf(r.kind, month)
    * 1.02 ** ((month - 1) / 12) * chance.demand[month - 1];
  const seats = offers.reduce((s, o) => s + o.seats, 0);
  if (seats <= 0) return { offers, people: 0, seats, average: r.ticket };
  const average = offers.reduce((s, o) => s + o.seats * o.price, 0) / seats;
  const segments = [
    { name: 'business', share: kind.business, look: 1.7, total: 0.5 },
    { name: 'leisure', share: 1 - kind.business, look: 4.4, total: 1.2 },
  ].map((s) => {
    const react = chance.reaction * rules.priceReaction;
    return { ...s, look: s.look * react, left: people * s.share * (average / usual) ** (-s.total * react) };
  });
  for (let round_ = 0; round_ < 4; round_++) {
    for (const s of segments) {
      if (s.left < 0.5) continue;
      let sum = 0;
      const open = offers.map((o) => {
        const room = o.seats * 0.985 - o.got;
        if (room <= 0.5) return 0;
        const w = o.seats ** 0.92 * o.trips ** 0.08 * o.known
          * Math.exp(-s.look * (o.price - usual) / usual + o.appeal[s.name] + (s.name === 'business' ? 2.2 : 1.1) * (o.reputation - 0.62));
        sum += w;
        return w;
      });
      if (sum <= 0) { s.left = 0; continue; }
      let spill = 0;
      offers.forEach((o, i) => {
        if (!open[i]) return;
        const want = s.left * open[i] / sum;
        const takes = Math.min(want, o.seats * 0.985 - o.got);
        o.got += takes;
        spill += want - takes;
      });
      s.left = spill * 0.75;
    }
  }
  return { offers, people, seats, average };
}

/// Runs the three months after the decisions. Returns their log rows.
export function runQuarter(game) {
  const rows = [];
  const wanted = game.airlines.reduce((s, a) => s + a.fleet.filter((p) => p.how === 'lease' && p.arrives === game.month + 3).length, 0);
  const results = game.airlines.map(() => ({ months: 0, routes: {} }));
  const flown = {};
  for (let i = 0; i < 3 && game.month <= MONTHS; i++) rows.push(runMonth(game, results, flown, i === 0));
  // The airlines share one market for leased aircraft: many orders make the
  // next contracts dearer, and it calms down when nobody orders.
  game.rentIndex = clamp(1 + (game.rentIndex - 1) * 0.6 + Math.max(0, wanted - 4) * 0.015, 1, 1.35);
  game.last = { flown, results };
  game.log.push(...rows);
  return rows;
}

function runMonth(game, results, flown, first) {
  const { month, rules, chance } = game;
  const fuel = chance.fuel[month - 1];
  const flying = game.airlines.filter((a) => a.alive);
  const books = new Map(flying.map((a) => [a, {
    tickets: 0, extras: 0, flights: 0, fees: 0, service: 0, sales: 0, aircraft: 0, crew: 0, bases: 0, marketing: 0,
    interest: 0, oneOff: first ? a.paidNow ?? 0 : 0, tax: 0, rebate: 0, pax: 0, seats: 0,
  }]));
  for (const a of flying) {
    if (a.closing && month >= a.closing.month) { delete a.bases[a.closing.base]; a.closing = null; }
    for (const p of [...a.fleet]) {
      if (p.moves && month >= p.moves.month) { p.base = p.moves.to; p.moves = null; }
      if (p.how === 'lease' && p.leaves === null && month > p.contractEnds) p.contractEnds += 12;
      if (p.arrives === month && p.owed) {
        a.loans.push({ id: `L${++a.loanCount}`, rate: rules.aircraftLoanRate, left: p.owed, payment: payment(p.owed, rules.aircraftLoanRate, 60), starts: month, aircraft: p.id });
        p.owed = 0;
      }
      if (p.leaves !== null && month >= p.leaves) {
        a.fleet.splice(a.fleet.indexOf(p), 1);
        if (p.how === 'lease') a.cash += p.deposit;
        else {
          a.cash += round(p.value * 0.97);
          a.yearProfit -= round(p.value * 0.03);
          const l = a.loans.find((x) => x.aircraft === p.id);
          if (l) { a.cash -= l.left; a.loans.splice(a.loans.indexOf(l), 1); }
        }
      }
    }
  }
  const restLoad = {};
  for (const id of Object.keys(ROUTES)) {
    const r = ROUTES[id];
    const flyers = [];
    for (const a of flying) {
      const plan = planAt(a.routes[id], month);
      if (plan) flyers.push({ a, plan });
    }
    const { offers } = shareOut(game, id, month, flyers, fuel);
    flyers.forEach(({ a, plan }, i) => {
      const o = offers[i];
      const b = books.get(a);
      const service = SERVICE[a.service];
      const tickets = o.got * plan.ticket;
      const extras = o.got * service.extras;
      const flights = o.trips * flightCost(plan.type, id, fuel);
      const fees = o.got * r.fee;
      const care = o.got * service.cost;
      const sales = (tickets + extras) * 0.04;
      b.tickets += tickets; b.extras += extras; b.flights += flights; b.fees += fees; b.service += care; b.sales += sales;
      b.pax += o.got; b.seats += o.seats;
      if (r.base === HOME) a.yearDeparted += o.got / 2;
      const mine = (results[a.seat].routes[id] ??= { pax: 0, seats: 0, result: 0 });
      mine.pax += o.got; mine.seats += o.seats; mine.result += tickets + extras - flights - fees - care - sales;
      (flown[id] ??= {})[a.seat] = { type: plan.type, weekly: plan.weekly, ticket: plan.ticket };
    });
    const rest = offers.at(-1);
    const load = rest.seats > 0 ? rest.got / rest.seats : 0;
    restLoad[id] = load;
    const pace = rules.restReaction;
    if (load > 0.88) game.rest[id] *= 1 + 0.02 * pace;
    else if (load < 0.70) game.rest[id] *= 1 - 0.02 * pace;
  }
  const row = { month, demand: chance.demand[month - 1], fuel, events: eventsIn(chance, month).map((e) => e.kind), rentIndex: game.rentIndex, airlines: [] };
  for (const a of game.airlines) {
    const b = books.get(a);
    if (!b) { row.airlines.push(null); continue; }
    results[a.seat].months++;
    let depreciation = 0;
    for (const p of a.fleet) {
      if (!activeAt(p, month)) continue;
      b.crew += AIRCRAFT[p.type].crew;
      if (p.how === 'lease') b.aircraft += p.rent;
      else {
        const loss = round(p.value * (1 - 0.94 ** (1 / 12)));
        p.value -= loss;
        depreciation += loss;
      }
    }
    const open = Object.values(a.bases).filter((from) => from <= month).length;
    b.bases = rules.headOffice + open * rules.baseCost;
    b.marketing = open * a.marketing;
    let principal = 0;
    for (const l of [...a.loans]) {
      const interest = l.left * l.rate / 12;
      const part = Math.min(l.left, l.payment - interest);
      b.interest += interest;
      principal += part;
      l.left = round(l.left - part);
      if (l.left <= 0) a.loans.splice(a.loans.indexOf(l), 1);
    }
    for (const key of Object.keys(b)) b[key] = round(b[key]);
    const operating = b.tickets + b.extras - b.flights - b.fees - b.service - b.sales - b.aircraft - b.crew - b.bases - b.marketing;
    a.operating.push(operating);
    a.yearProfit += operating - b.interest - depreciation;
    a.cash += operating - b.interest - round(principal);
    if (month % 12 === 0) {
      const tier = REBATE.find(([least]) => a.yearDeparted >= least);
      if (tier) b.rebate = round(a.yearDeparted * tier[1]);
      a.cash += b.rebate;
      const profit = a.yearProfit + b.rebate - a.losses;
      if (profit > 0) { b.tax = round(profit * 0.25); a.losses = 0; } else a.losses = -profit;
      a.cash -= b.tax;
      a.yearProfit = 0;
      a.yearDeparted = 0;
    }
    const service = SERVICE[a.service];
    a.reputation += (service.reputation - a.reputation) * 0.1;
    const routes = Object.values(a.routes).filter((plans) => planAt(plans, month)).length;
    const M = a.marketing * open;
    a.awareness += (0.5 + (M > 0 ? 0.4 * M / (M + 50000 * Math.max(1, routes)) : 0) - a.awareness) * 0.2;
    const cash = a.cash;
    const deposits = depositsOf(a);
    if (a.cash < 0) { a.alive = false; a.died = month; }
    a.paidNow = 0;
    row.airlines.push({
      cash, deposits, debt: debtOf(a), equity: a.alive ? equityOf(a, month) : 0,
      planes: a.fleet.filter((p) => activeAt(p, month)).length, routes,
      operating, reputation: a.reputation, awareness: a.awareness, ...b,
    });
  }
  game.month++;
  return row;
}
