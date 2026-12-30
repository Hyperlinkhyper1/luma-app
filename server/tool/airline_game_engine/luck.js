// Everything that chance decides, worked out before the first decision. Each
// kind of chance has a stream of its own, so nothing an airline does can change
// what the others get.
import { MONTHS, ROUTES } from './world.js';

export function random(seed) {
  let h = 2166136261;
  for (const c of String(seed)) h = Math.imul(h ^ c.charCodeAt(0), 16777619);
  let a = h >>> 0;
  const next = () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  for (let i = 0; i < 8; i++) next();
  return next;
}

const normal = (next) => Math.sqrt(-2 * Math.log(1 - next())) * Math.cos(2 * Math.PI * next());
const clamp = (v, low, high) => Math.min(high, Math.max(low, v));

/// Months 1 to 60 of demand, fuel and events. `market` other than 0 also
/// changes the market itself: how big each route is and how much travellers
/// look at the price.
export function makeLuck(rules, luck, market = 0) {
  const demandRng = random(`demand:${luck}`);
  const fuelRng = random(`fuel:${luck}`);
  const eventRng = random(`events:${luck}`);
  const events = [];
  for (const e of rules.fixedEvents) {
    events.push({ kind: e.kind, size: e.size, start: e.from + Math.floor(eventRng() * (e.to - e.from + 1)), months: e.months });
  }
  for (let year = 0; year < MONTHS / 12; year++) {
    for (const kind of ['downturn', 'fuelShock', 'boom']) {
      const { chance, size, months } = rules[kind];
      const hit = eventRng() < chance;
      const start = year * 12 + 1 + Math.floor(eventRng() * 12);
      if (hit && !rules.fixedEvents.some((f) => f.kind === kind)) events.push({ kind, size, start, months });
    }
  }
  const demand = [];
  const fuel = [];
  let mood = 0;
  let price = 0;
  for (let m = 1; m <= MONTHS; m++) {
    mood = mood * 0.6 + normal(demandRng) * 0.02;
    price = price * 0.93 + normal(fuelRng) * 0.035;
    let d = 1 + mood;
    let f = clamp(1 + price, 0.7, 1.4);
    for (const e of events) {
      if (m < e.start || m >= e.start + e.months) continue;
      if (e.kind === 'fuelShock') f *= 1 + e.size; else d *= 1 + e.size;
    }
    demand.push(d);
    fuel.push(f);
  }
  const size = {};
  let reaction = 1;
  const marketRng = random(`market:${market}`);
  if (market) reaction = clamp(1 + normal(marketRng) * 0.15, 0.65, 1.4);
  for (const id of Object.keys(ROUTES)) size[id] = market ? clamp(1 + normal(marketRng) * 0.12, 0.65, 1.4) : 1;
  return { demand, fuel, events, size, reaction };
}

export const eventsIn = (luck, m) => luck.events.filter((e) => m >= e.start && m < e.start + e.months);
