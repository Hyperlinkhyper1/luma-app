// The match page: four algorithms play here, on this computer, and then the
// report of their match is written. The app puts the match in #match-config.
import { AIRLINE_NAMES, BASELINE_NAME, MONTHS, RULESETS, monthName, yearOf } from './engine/world.js';
import { playMatch } from './engine/match.js';
import { HOUSE } from './engine/house.js';
import { browserAgent } from './engine/strategy.js';
import { analyseAgents, fingerprint } from './engine/analysis.js';
import { COLORS, renderReport } from './engine/report.js';
import { drawLines, wireReport } from './engine/chart.js';

const $ = (id) => document.getElementById(id);
const config = JSON.parse($('match-config').textContent);
const t = config.labels ?? {};
const fill = (text, values) => Object.entries(values).reduce((s, [k, v]) => s.replace(`{${k}}`, v), text ?? '');
const names = AIRLINE_NAMES;
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
document.documentElement.lang = config.lang ?? 'en';

const health = config.players.map(() => ({ hung: 0 }));
const makeAgents = () => config.players.map((p, i) => (p.house ? HOUSE[p.house] : browserAgent(p.source, { health: health[i] })));
const labels = config.players.map((p) => p.label ?? HOUSE[p.house].label);
const all = [...labels, BASELINE_NAME];

function progress(part) {
  $('progress').setAttribute('aria-valuenow', Math.round(part * 100));
  $('progress').firstElementChild.style.width = `${part * 100}%`;
}

function show(match) {
  const months = match.game.log;
  const m = Math.min(MONTHS, months.length);
  $('when').textContent = fill(t.year, { month: monthName(m), year: yearOf(m) });
  $('chart').innerHTML = drawLines({
    title: t.worth,
    series: all.map((name, seat) => ({ name, color: COLORS[seat] ?? '#777777', dash: seat === 4, values: Array.from({ length: MONTHS }, (_, i) => (months[i]?.airlines[seat] ? months[i].airlines[seat].equity / 1e6 : null)) })),
  });
  $('standing').replaceChildren(...all.map((name, seat) => ({ name, seat, a: match.game.airlines[seat], row: months.at(-1).airlines[seat] }))
    .sort((x, y) => (y.row?.equity ?? 0) - (x.row?.equity ?? 0)).map(({ name, seat, a, row }) => {
      const li = document.createElement('li');
      const dot = document.createElement('i');
      dot.style.background = COLORS[seat] ?? '#777777';
      const who = document.createElement('b');
      who.textContent = name;
      const planes = document.createElement('span');
      planes.textContent = a.alive ? fill(t.planes, { count: row.planes }) : '';
      const worth = document.createElement('em');
      worth.textContent = a.alive ? `${(row.equity / 1e6).toFixed(1)}m` : t.bankrupt;
      li.append(dot, who, planes, worth);
      return li;
    }));
}

async function main() {
  const rules = RULESETS[config.ruleset];
  $('ruleset').textContent = config.rulesetLabel ?? rules.label;
  $('status').textContent = t.playing;
  const agents = makeAgents();
  const setup = { ruleset: config.ruleset, luck: config.luck, names };
  let result;
  try {
    result = await playMatch(setup, agents, {
      onQuarter: async (match) => {
        show(match);
        progress(Math.min(1, match.game.log.length / MONTHS));
        if (!calm) await wait(260);
      },
    });
  } finally {
    for (const a of agents) a.dispose?.();
  }
  const total = config.lucks + config.markets;
  let done = 0;
  progress(0);
  const analysis = total ? await analyseAgents(result, makeAgents, {
    lucks: config.lucks, markets: config.markets,
    onRun: () => { progress(++done / total); $('status').textContent = fill(t.again, { done, total }); },
  }) : null;
  const { css, body, title } = renderReport({
    result, analysis, kind: 'algorithms', hash: await fingerprint(result), standalone: false,
    players: config.players.map((p, i) => ({ label: labels[i], about: p.house ? HOUSE[p.house].about : '' })),
    playedAt: new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' }),
  });
  const style = document.createElement('style');
  style.textContent = css;
  document.head.append(style);
  document.title = title;
  $('report').innerHTML = body;
  $('play').hidden = true;
  $('report').hidden = false;
  wireReport(document, drawLines);
  scrollTo(0, 0);
}

main().catch((e) => {
  console.error(e);
  $('status').textContent = t.failed;
});
