// Runs the airline game for luma-sync, one request from stdin to stdout. The
// engine is a copy of assets/airline_game/engine, which the renderer's image
// can't reach; airline_game_test.mjs checks that they are the same.
import vm from 'node:vm';

import { AIRLINE_NAMES, BASELINE_NAME, RULESETS } from './airline_game_engine/world.js';
import { Match, playMatch, readAnswer } from './airline_game_engine/match.js';
import { pageFor } from './airline_game_engine/view.js';
import { HOUSE } from './airline_game_engine/house.js';
import { DECIDE_MS, readReply, strategyIn, wrap } from './airline_game_engine/strategy.js';
import { analyseAgents, analyseOrders, fingerprint } from './airline_game_engine/analysis.js';
import { figures, renderReport } from './airline_game_engine/report.js';

/// A model's code gets a context with nothing of this process in it, and only
/// text goes in and out. node:vm is no security boundary: the container is.
export function nodeAgent(source) {
  const context = vm.createContext(Object.create(null), { codeGeneration: { strings: false, wasm: false }, microtaskMode: 'afterEvaluate' });
  new vm.Script(wrap(source), { filename: 'strategy.js' }).runInContext(context, { timeout: DECIDE_MS });
  let hung = 0;
  return {
    decide(view) {
      // Waiting a second for each of 1,200 decisions would take all evening.
      if (hung >= 2) throw new Error('It took too long to decide, twice.');
      const run = new vm.Script(`__run(${JSON.stringify(JSON.stringify(view))})`, { filename: 'decide.js' });
      try {
        return readReply(run.runInContext(context, { timeout: DECIDE_MS }));
      } catch (e) {
        if (e?.code === 'ERR_SCRIPT_EXECUTION_TIMEOUT') hung++;
        throw e;
      }
    },
  };
}

function matchOf({ match, decisions = [] }) {
  const game = new Match({ ruleset: match.ruleset, luck: match.luck, names: AIRLINE_NAMES });
  for (const answers of decisions) if (!game.over) game.play(answers);
  return game;
}

function turn(request) {
  const game = matchOf(request);
  const seats = AIRLINE_NAMES.map((_, i) => i);
  return {
    over: game.over, quarter: game.quarter,
    pages: game.over ? {} : Object.fromEntries(seats.filter((s) => game.alive(s)).map((s) => [s, pageFor(game.view(s))])),
    airlines: game.game.airlines.map((a, seat) => ({ name: a.name, died: a.died, equity: game.game.log.at(-1)?.airlines[seat]?.equity ?? 0, cash: a.cash })),
  };
}

function check(request) {
  const decision = readAnswer(request.answer);
  if (!decision) return { ok: false, errors: ['The answer holds no JSON object.'] };
  const { ok, errors } = matchOf(request).check(request.seat, decision);
  return { ok, errors, decision };
}

async function report({ match, decisions, players, playedAt }) {
  const game = matchOf({ match, decisions });
  if (!game.over) throw new Error('The match is not finished.');
  const result = game.result();
  const analysis = analyseOrders(result);
  const hash = await fingerprint(result);
  const html = renderReport({ result, analysis, players, playedAt, hash, firstPage: pageFor(matchOf({ match }).view(0)) });
  const own = figures(result, players);
  return {
    html, hash,
    standing: own.map((f, i) => ({
      airline: f.airline, label: i < players.length ? f.label : BASELINE_NAME, equity: f.equity, died: f.died,
      average: analysis.luck[i].n ? analysis.luck[i].mean : null, runs: analysis.luck[i].n, bankruptRuns: analysis.luck[i].bankrupt,
      ...(i < players.length && analysis.swap[i].n ? { skill: analysis.swap[i].mean, skillLow: analysis.swap[i].low, skillHigh: analysis.swap[i].high } : {}),
    })),
    values: result.airlines.map((_, seat) => result.months.filter((m) => m.month % 3 === 0).map((m) => (m.airlines[seat] ? Math.round(m.airlines[seat].equity / 1e4) / 100 : null))),
    log: { config: result.config, events: result.events, months: result.months, decisions: result.decisions },
  };
}

// An algorithm by itself: against three house strategies and the baseline.
async function algorithm({ submission }) {
  const strategy = strategyIn(submission);
  if (!strategy) return { error: 'The page has no <script type="text/plain" id="airline-strategy"> with the algorithm in it.' };
  const rivals = ['cautious', 'expander', 'discounter'];
  let agent;
  try { agent = nodeAgent(strategy.source); } catch (e) { return { error: `The algorithm can't be started: ${String(e?.message ?? e).slice(0, 300)}` }; }
  const makeAgents = () => [nodeAgent(strategy.source), ...rivals.map((id) => HOUSE[id])];
  const setup = { ruleset: 'standard', luck: 1, names: AIRLINE_NAMES };
  const result = await playMatch(setup, [agent, ...rivals.map((id) => HOUSE[id])]);
  const mine = result.decisions.map((q) => q[0]).filter(Boolean);
  if (mine.every((d) => !d.decision)) return { error: `Not one of its decisions could be used. The first: ${mine[0].errors.join(' ').slice(0, 300)}` };
  const analysis = await analyseAgents(result, makeAgents, { lucks: 40, markets: 20 });
  const name = strategy.name || 'The algorithm';
  const luck = analysis.luck[0];
  const summary = {
    name, equity: result.airlines[0].equity, average: luck.mean, bankrupt: luck.bankrupt, runs: luck.n,
    wins: luck.wins, beatsBaseline: luck.beatsBaseline, skill: analysis.swap[0].mean, unusable: mine.filter((d) => !d.decision).length,
  };
  const html = renderReport({
    result, analysis, kind: 'algorithms', hash: await fingerprint(result),
    players: [{ label: name }, ...rivals.map((id) => ({ label: HOUSE[id].label, about: HOUSE[id].about }))],
  });
  const safe = strategy.source.replace(/<\/(script)/gi, '<\\/$1');
  const attr = (v) => String(v).replace(/[&"<>]/g, (c) => `&#${c.charCodeAt(0)};`);
  return {
    summary,
    html: html.replace('<title>', `<meta name="luma-airline-game" content="${attr(JSON.stringify(summary))}"><title>`)
      .replace('</body>', () => `<script type="text/plain" id="airline-strategy" data-name="${attr(name)}">${safe}</script></body>`),
  };
}

export async function answer(request) {
  if (request.match && !Object.hasOwn(RULESETS, request.match.ruleset)) throw new Error('Unknown ruleset.');
  switch (request.op) {
    case 'turn': return turn(request);
    case 'check': return check(request);
    case 'report': return report(request);
    case 'algorithm': return algorithm(request);
    default: throw new Error('Unknown request.');
  }
}

if (process.argv[1]?.endsWith('airline_game_eval.mjs')) {
  const chunks = [];
  for await (const chunk of process.stdin) chunks.push(chunk);
  try {
    process.stdout.write(JSON.stringify(await answer(JSON.parse(Buffer.concat(chunks).toString('utf8')))));
  } catch (e) {
    console.error(String(e?.message ?? e));
    process.exit(1);
  }
}
