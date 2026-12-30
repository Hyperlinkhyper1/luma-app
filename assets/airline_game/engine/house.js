// Airlines without an AI: a few fixed rules that only read the same view a
// model gets. Maple, the baseline, is in every match. The others are opponents.
const STYLES = {
  baseline: { label: 'Maple', about: 'Fixed rules: fills its planes, grows only with six months of bills in the bank, never advertises.', type: 'A320neo', reserve: 6, most: 1, full: 0.86, start: 1, marketing: 0, service: 'standard', share: 0.10, hurdle: 1.25, bases: [] },
  cautious: { label: 'The Saver', about: 'Keeps ten months of bills in the bank and adds a plane only when it is sure to pay.', type: 'A320neo', reserve: 10, most: 1, full: 0.84, start: 1.02, marketing: 0, service: 'standard', share: 0.09, hurdle: 1.5, bases: [] },
  expander: { label: 'The Expander', about: 'Opens a second base early and orders as many large planes as it can pay for.', type: 'A321neo', reserve: 2.2, most: 4, full: 0.85, start: 0.97, marketing: 60000, service: 'standard', share: 0.13, hurdle: 1.02, bases: ['WAW', 'ATH'] },
  discounter: { label: 'The Discounter', about: 'Budget service and low tickets, and grows steadily.', type: 'A321neo', reserve: 4, most: 2, full: 0.93, start: 0.90, marketing: 30000, service: 'budget', share: 0.12, hurdle: 1.15, bases: ['ATH'] },
};
export const HOUSE = Object.fromEntries(Object.entries(STYLES).map(([id, s]) => [id, { id, label: s.label, about: s.about, decide: (view) => plan(view, s) }]));

function plan(v, s) {
  const { rules } = v;
  const routes = Object.fromEntries(v.routes.map((r) => [r.id, r]));
  const season = (r, month) => {
    let sum = 0;
    for (let i = 0; i < 3; i++) sum += rules.kinds[r.kind].season[(month - 1 + i) % 12];
    return sum / 3;
  };
  const yearly = (r) => rules.kinds[r.kind].season.reduce((a, b) => a + b, 0) / 12;
  const care = rules.service[s.service];
  const loadGuess = (r, when) => Math.min(0.9, 0.74 * (when ? 0.4 + 0.6 * season(r, when) : yearly(r)));
  const perTrip = (r, type, ticket, load) => 2 * rules.aircraft[type].seats * load * ((ticket + care.extras) * 0.96 - r.airportFee - care.cost) - r.flightCost[type];
  const priceOf = (r) => {
    let ticket = r.mine?.ticket ?? r.usualTicket * s.start;
    if (r.lastQuarter) {
      const seasonal = 1 + (season(r, v.month) - season(r, Math.max(1, v.month - 3))) * 0.10;
      ticket *= Math.min(1.06, Math.max(0.94, 1 + (r.lastQuarter.load - s.full) * 0.45)) * seasonal;
    }
    return Math.round(Math.min(r.usualTicket * 1.5, Math.max(r.usualTicket * 0.7, ticket)) * 100) / 100;
  };
  // How much an hour in the air earns on a route.
  const worth = (r, type, when) => {
    if (r.mine && r.lastQuarter && r.lastQuarter.passengers > 0) {
      const now = r.lastQuarter.load * (0.4 + 0.6 * season(r, when)) / (0.4 + 0.6 * season(r, Math.max(1, v.month - 3)));
      return perTrip(r, type, priceOf(r), Math.min(0.95, now)) / r.hours * 1.12;
    }
    return perTrip(r, type, r.usualTicket * s.start, loadGuess(r, when)) / r.hours;
  };
  const cap = (r, type) => Math.max(3, Math.min(28, Math.floor(r.travellersPerYear / 52 * s.share / rules.aircraft[type].seats)));

  const out = { service: s.service, marketing: v.month > 3 ? s.marketing : 0, orders: [], routes: [], fleet: [] };
  const bill = v.fixedCosts[2];
  let cash = v.cash;
  const bases = Object.fromEntries(v.bases.map((b) => [b.id, b.readyFrom]));
  const next = s.bases.find((b) => bases[b] === undefined);
  const left = v.months - v.month;
  if (next && v.month > 1 && left > 24 && cash > rules.openBase + (s.reserve + 2) * bill) {
    out.open_base = next;
    bases[next] = v.month + 3;
    cash -= rules.openBase;
  }
  const fleet = v.aircraft.filter((p) => p.leaves === null);
  const profit = v.months3.reduce((sum, m) => sum + m.operating, 0) / Math.max(1, v.months3.length);
  if (left > 12) {
    const cost = rules.aircraft[s.type];
    for (const base of Object.keys(bases).reverse()) {
      if (bases[base] > v.month + 3) continue;
      const here = fleet.filter((p) => p.base === base);
      const hours = here.length * rules.hoursPerWeek;
      const options = v.routes.filter((r) => r.base === base).map((r) => ({ hours: cap(r, s.type) * r.hours, worth: worth({ ...r, mine: null }, s.type, 0) })).sort((a, b) => b.worth - a.worth);
      let used = 0;
      for (const o of options) {
        used += o.hours;
        o.spare = used > hours;
      }
      const best = options.find((o) => o.spare);
      while (best && best.worth * rules.hoursPerWeek * 4.35 > (cost.rent * v.leasePriceFactor + cost.crew) * s.hurdle
        && (profit > 0 || base !== rules.home) && out.orders.length < Math.min(s.most, rules.maxOrders) && fleet.length + out.orders.length < 26) {
        const deposit = cost.rent * v.leasePriceFactor * rules.depositMonths + (v.trainedFor.includes(s.type) || out.orders.length ? 0 : rules.training);
        const after = bill + (out.orders.length + 1) * (cost.rent * v.leasePriceFactor + cost.crew);
        if (cash - deposit < s.reserve * after) break;
        cash -= deposit;
        out.orders.push({ type: s.type, how: 'lease', count: 1, base });
      }
    }
  }
  // An airline that keeps losing money hands back what it can.
  if (profit < -300000 && v.month > 12 && fleet.length > 1) {
    const free = fleet.filter((p) => p.how === 'lease' && p.arrived && p.contractEnds - v.month < 9);
    if (free.length) out.fleet.push({ aircraft: free[0].id, action: 'end_lease' });
  }

  // What each route flies now, then in three months when the orders arrive.
  const flying = Object.fromEntries(v.routes.map((r) => [r.id, r.mine ? { type: r.mine.type, weekly: r.mine.weekly } : null]));
  let news = 0;
  for (const when of [v.month, v.month + 3]) {
    if (when > v.months || (when > v.month && !v.aircraft.some((p) => p.arrives === when) && !out.orders.length)) continue;
    for (const base of Object.keys(bases)) {
      for (const type of Object.keys(rules.aircraft)) {
        const there = v.aircraft.filter((p) => p.type === type && (p.movingTo ?? p.base) === base && p.arrives <= when && (p.leaves === null || p.leaves > when + 3)).length
          + (when > v.month ? out.orders.filter((o) => o.type === type && o.base === base).length : 0);
        let hours = there * rules.hoursPerWeek;
        const list = v.routes.filter((r) => r.base === base && (!flying[r.id] || flying[r.id].type === type))
          .map((r) => ({ r, worth: worth(r, type, when) })).sort((x, y) => y.worth - x.worth);
        for (const { r, worth: w } of list) {
          const now = flying[r.id];
          let weekly = Math.min(cap(r, type), Math.floor(hours / r.hours + 1e-9));
          if (!now && (weekly < 3 || w < 0 || news >= rules.maxNewRoutes || cash < rules.openRoute)) weekly = 0;
          if (!now && !weekly) continue;
          if (!now) { news++; cash -= rules.openRoute; }
          hours -= weekly * r.hours;
          const month = when === v.month && (!now || !weekly) ? v.month + 1 : when;
          if (month > v.months) continue;
          flying[r.id] = weekly ? { type, weekly } : null;
          out.routes.push(weekly ? { route: r.id, type, weekly, ticket: priceOf(r), month } : { route: r.id, weekly: 0, month });
        }
      }
    }
  }
  fit(out, v, routes);
  out.note = `Reserve ${s.reserve} months. ${out.orders.length ? `Ordered ${out.orders.length}.` : 'No order.'}`;
  return out;
}

// A route that closes flies until the end of this month, so what takes its
// place must fit next to it. Plans that would not fit are made smaller.
function fit(out, v, routes) {
  const { hoursPerWeek } = v.rules;
  for (let round = 0; round < 400; round++) {
    let worst = null;
    for (let m = v.month; m <= Math.min(v.months, v.month + 9) && !worst; m++) {
      const need = {};
      for (const r of v.routes) {
        const mine = out.routes.filter((p) => p.route === r.id && p.month <= m).at(-1);
        const now = mine ?? (r.mine && { route: r.id, type: r.mine.type, weekly: r.mine.weekly });
        if (!now?.weekly) continue;
        const k = `${r.base} ${now.type}`;
        (need[k] ??= { hours: 0, plans: [] }).hours += now.weekly * r.hours;
        if (mine) need[k].plans.push(mine);
      }
      for (const [k, n] of Object.entries(need)) {
        const [base, type] = k.split(' ');
        const gone = (p) => out.fleet.some((f) => f.aircraft === p.id) && m > p.contractEnds;
        const planes = v.aircraft.filter((p) => p.type === type && (p.movingTo ?? p.base) === base && p.arrives <= m && (p.leaves === null || m < p.leaves) && !gone(p)).length
          + (m >= v.month + 3 ? out.orders.filter((o) => o.type === type && o.base === base).length : 0);
        if (n.hours > planes * hoursPerWeek && n.plans.length) worst = n.plans.sort((a, b) => b.weekly * routes[b.route].hours - a.weekly * routes[a.route].hours)[0];
      }
    }
    if (!worst) return tidy(out, routes);
    worst.weekly--;
    if (worst.weekly === 0) worst.month = Math.max(worst.month, v.month + 1);
  }
}

// Leaves out closing what is not flown, and flights that were made too small.
function tidy(out, routes) {
  const running = {};
  out.routes = out.routes.filter((p) => {
    const was = running[p.route] ?? Boolean(routes[p.route].mine);
    running[p.route] = p.weekly > 0;
    return was || p.weekly > 0;
  });
}
