// Tells strategy from luck, by playing a finished match again with something
// changed. Nobody is asked anything new: a model's orders are repeated, and
// everything that follows rules decides again each time.
import { MONTHS } from './world.js';
import { Match, playMatch } from './match.js';
import { equityOf } from './game.js';
import { HOUSE } from './house.js';

export const LUCK_RUNS = 200;
export const MARKET_RUNS = 60;
export const SWAP_RUNS = 60;
export const IMPACT_RUNS = 8;

/// Plays the recorded orders again. `swap` lets the baseline fly one seat, and
/// `skip` leaves out one decision. `counted[seat]` is false when the orders no
/// longer say what that airline would have done.
export function replay(result, { luck, market = 0, swap = null, skip = null } = {}) {
  const { config } = result;
  const match = new Match({ ...config, luck: luck ?? config.luck, market });
  const counted = config.names.map(() => true);
  for (let q = 0; !match.over; q++) {
    const answers = config.names.map((_, seat) => {
      if (!match.alive(seat)) return null;
      if (seat === swap) return { decision: HOUSE.baseline.decide(match.view(seat)) };
      const row = result.decisions[q]?.[seat];
      if (!row) { counted[seat] = false; return null; }
      if (skip && skip.seat === seat && skip.quarter === row.quarter) return null;
      return row.decision ? { decision: row.decision } : null;
    });
    match.play(answers);
    if (!skip) {
      match.decisions.at(-1).forEach((row, seat) => {
        if (seat < counted.length && seat !== swap && row && answers[seat] && !row.decision) counted[seat] = false;
      });
    }
  }
  return {
    luck: match.config.luck, market,
    equity: match.game.airlines.map((a) => Math.round(equityOf(a, MONTHS))),
    died: match.game.airlines.map((a) => a.died), counted: [...counted, ...match.game.airlines.slice(counted.length).map(() => true)],
  };
}

const mean = (list) => (list.length ? list.reduce((s, v) => s + v, 0) / list.length : 0);
export function quantile(list, q) {
  if (!list.length) return 0;
  const s = [...list].sort((a, b) => a - b);
  const at = (s.length - 1) * q;
  const low = Math.floor(at);
  return s[low] + (s[Math.min(s.length - 1, low + 1)] - s[low]) * (at - low);
}
/// The mean with the range it lies in with 95% confidence.
export function estimate(list) {
  const m = mean(list);
  const sd = Math.sqrt(list.reduce((s, v) => s + (v - m) ** 2, 0) / Math.max(1, list.length - 1));
  const half = list.length > 1 ? 1.96 * sd / Math.sqrt(list.length) : 0;
  return { mean: Math.round(m), low: Math.round(m - half), high: Math.round(m + half), n: list.length };
}

/// What a set of runs says about each airline.
export function summarise(runs, actual) {
  const seats = runs[0]?.equity.length ?? 0;
  return Array.from({ length: seats }, (_, seat) => {
    const mine = runs.filter((r) => r.counted[seat]);
    const values = mine.map((r) => r.equity[seat]);
    const full = runs.filter((r) => r.counted.every(Boolean));
    const best = (r) => Math.max(...r.equity.slice(0, -1));
    return {
      n: mine.length, notCounted: runs.length - mine.length,
      bankrupt: mine.filter((r) => r.died[seat] !== null).length,
      ...estimate(values),
      p10: Math.round(quantile(values, 0.1)), median: Math.round(quantile(values, 0.5)), p90: Math.round(quantile(values, 0.9)),
      wins: full.filter((r) => r.equity[seat] > 0 && r.equity[seat] === best(r)).length, matches: full.length,
      beatsBaseline: mine.filter((r) => r.equity[seat] > r.equity.at(-1)).length,
      ...(actual ? { luckier: values.length ? values.filter((v) => v <= actual[seat]).length / values.length : null } : {}),
    };
  });
}

export function analyseOrders(result, { lucks = LUCK_RUNS, markets = MARKET_RUNS, swaps = SWAP_RUNS, impacts = IMPACT_RUNS } = {}) {
  const other = (i) => `${result.config.luck}/${i}`;
  const runs = Array.from({ length: lucks }, (_, i) => replay(result, { luck: other(i) }));
  const market = Array.from({ length: markets }, (_, i) => replay(result, { luck: other(i), market: i + 1 }));
  const seats = result.config.names.map((_, i) => i);
  const actual = result.airlines.map((a) => a.equity);
  const swap = seats.map((seat) => {
    const pairs = [];
    for (let i = 0; i < Math.min(swaps, lucks); i++) {
      if (!runs[i].counted[seat]) continue;
      pairs.push(runs[i].equity[seat] - replay(result, { luck: other(i), swap: seat }).equity[seat]);
    }
    return { ...estimate(pairs), better: pairs.filter((d) => d > 0).length };
  });
  const impact = [];
  for (const seat of seats) {
    for (const quarter of result.decisions) {
      const row = quarter[seat];
      if (!row?.done.length) continue;
      const diffs = [];
      for (let i = -1; i < impacts; i++) {
        const luck = i < 0 ? result.config.luck : other(i);
        const base = i < 0 ? actual[seat] : runs[i]?.equity[seat];
        if (base === undefined || (i >= 0 && !runs[i].counted[seat])) continue;
        diffs.push(base - replay(result, { luck, skip: { seat, quarter: row.quarter } }).equity[seat]);
      }
      if (diffs.length > 1) impact.push({ seat, quarter: row.quarter, ...estimate(diffs) });
    }
  }
  return { mode: 'orders', luck: summarise(runs, actual), market: summarise(market, actual), swap, impact, runs };
}

/// Lets algorithms play the whole match again under other luck, and under
/// other markets. They decide anew each time, so this measures them directly.
export async function analyseAgents(result, makeAgents, { lucks = 40, markets = 20, onRun } = {}) {
  const actual = result.airlines.map((a) => a.equity);
  const play = async (luck, market) => {
    const agents = await makeAgents();
    try {
      const r = await playMatch({ ...result.config, luck, market }, agents);
      onRun?.();
      return { luck, market, equity: r.airlines.map((a) => a.equity), died: r.airlines.map((a) => a.died), counted: r.airlines.map(() => true) };
    } finally {
      for (const a of agents) a.dispose?.();
    }
  };
  const runs = [];
  const market = [];
  for (let i = 0; i < lucks; i++) runs.push(await play(`${result.config.luck}/${i}`, 0));
  for (let i = 0; i < markets; i++) market.push(await play(`${result.config.luck}/${i}`, i + 1));
  const seats = result.config.names.map((_, i) => i);
  const all = [...runs, ...market];
  return {
    mode: 'agents', luck: summarise(runs, actual), market: summarise(market, actual), impact: [], runs,
    swap: seats.map((seat) => {
      const pairs = all.map((r) => r.equity[seat] - r.equity.at(-1));
      return { ...estimate(pairs), better: pairs.filter((d) => d > 0).length };
    }),
  };
}

/// The fingerprint of a match: changes when anything in its log does.
export async function fingerprint(result) {
  const text = JSON.stringify([result.config, result.decisions, result.months]);
  const hash = await globalThis.crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, '0')).join('');
}
