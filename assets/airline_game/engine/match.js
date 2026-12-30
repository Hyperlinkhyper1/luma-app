// Plays a match: asks every airline for its decision, all at the same time,
// and keeps a log that is enough to play it again.
import { BASELINE_NAME, MONTHS, WORLD_VERSION } from './world.js';
import { createGame, decide, equityOf, runQuarter } from './game.js';
import { describe, viewFor } from './view.js';
import { HOUSE } from './house.js';

const NOTE = 1500;
export const cleanNote = (note) => (typeof note === 'string' ? note.trim().slice(0, NOTE) : '');

/// The JSON object in a model's reply, or null.
export function readAnswer(text) {
  const s = String(text ?? '');
  for (let from = s.lastIndexOf('}'); from >= 0; from = s.lastIndexOf('}', from - 1)) {
    let depth = 0;
    // Walk forward from each candidate start; strings may hold braces.
    for (let start = s.indexOf('{'); start >= 0 && start < from; start = s.indexOf('{', start + 1)) {
      try {
        const value = JSON.parse(s.slice(start, from + 1));
        if (value && typeof value === 'object' && !Array.isArray(value)) return value;
      } catch { if (++depth > 40) break; }
    }
    if (s.length - from > 4000) break;
  }
  return null;
}

export class Match {
  /// `players`: the four contenders' airline names. The baseline is added.
  constructor({ ruleset = 'standard', luck = 1, market = 0, names, baseline = true }) {
    this.config = { version: WORLD_VERSION, ruleset, luck, market, names: [...names], baseline };
    this.contenders = names.length;
    this.game = createGame({ ruleset, luck, market, names: baseline ? [...names, BASELINE_NAME] : names });
    this.history = this.game.airlines.map(() => []);
    this.memory = this.game.airlines.map(() => null);
    this.decisions = [];
  }

  get over() { return this.game.month > MONTHS || !this.game.airlines.some((a) => a.alive); }
  get quarter() { return Math.ceil(this.game.month / 3); }
  alive(seat) { return this.game.airlines[seat].alive; }
  view(seat) { return viewFor(this.game, seat, this.history[seat], this.memory[seat]); }

  /// Whether `decision` could be carried out, without doing it.
  check(seat, decision) {
    const before = this.game.airlines[seat];
    const result = decide(this.game, seat, decision);
    this.game.airlines[seat] = before;
    return result;
  }

  /// `answers[seat]` is `{ decision, ...meta }` or null for no change.
  play(answers) {
    const { game } = this;
    const quarter = this.quarter;
    const all = answers.slice(0, this.contenders);
    const seats = game.airlines.map((a, seat) => {
      if (!a.alive) return null;
      const answer = seat < this.contenders ? all[seat] ?? { decision: null } : { decision: HOUSE.baseline.decide(this.view(seat)) };
      const at = { quarter, month: game.month, cash: a.cash, equity: Math.round(equityOf(a, game.month)), planes: a.fleet.filter((p) => p.arrives <= game.month).length };
      const result = answer.decision ? decide(game, seat, answer.decision) : { ok: false, errors: answer.errors ?? ['No usable answer.'], done: [] };
      const note = result.ok ? cleanNote(answer.decision.note) : '';
      if (result.ok && answer.decision.memory !== undefined) this.memory[seat] = answer.decision.memory;
      const orders = result.ok ? describe(result.done) : 'Your answer could not be used, so nothing changed.';
      this.history[seat].push({ quarter, month: at.month, equity: at.equity, cash: at.cash, orders, note });
      const { decision, ...meta } = answer;
      return { ...meta, ...at, decision: result.ok ? decision : null, errors: result.errors, done: result.done, note };
    });
    this.decisions.push(seats);
    return runQuarter(game);
  }

  result() {
    return {
      config: this.config,
      months: this.game.log,
      decisions: this.decisions,
      events: this.game.chance.events,
      airlines: this.game.airlines.map((a) => ({ name: a.name, alive: a.alive, died: a.died, equity: Math.round(equityOf(a, MONTHS)) })),
    };
  }
}

/// Plays a whole match. An agent is `{ decide(view) }`, which may be async.
export async function playMatch(config, agents, { onQuarter } = {}) {
  const match = new Match(config);
  while (!match.over) {
    const answers = await Promise.all(agents.map(async (agent, seat) => {
      if (!match.alive(seat)) return null;
      try {
        const decision = await agent.decide(match.view(seat));
        return { decision: decision && typeof decision === 'object' ? decision : null, ...(decision ? {} : { errors: ['It decided nothing.'] }) };
      } catch (e) {
        return { decision: null, errors: [String(e?.message ?? e).slice(0, 300)] };
      }
    }));
    match.play(answers);
    if (onQuarter) await onQuarter(match);
  }
  return match.result();
}

/// Plays four agents that answer at once, much faster than [playMatch].
export function playNow(config, agents) {
  const match = new Match(config);
  while (!match.over) match.play(agents.map((agent, seat) => (match.alive(seat) ? { decision: agent.decide(match.view(seat)) } : null)));
  return match.result();
}
