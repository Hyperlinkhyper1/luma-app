// Writes the report of a match from its log: a page that stands on its own,
// can be printed, and says what a single match does and doesn't show.
import { BASELINE_NAME, MONTHS, RULESETS, monthName, yearOf } from './world.js';
import { Match } from './match.js';
import { describe, rulesText } from './view.js';
import { drawLines, wireReport } from './chart.js';

export const COLORS = ['#257de0', '#f47230', '#00b894', '#f2a600'];
const GREY = '#777777';
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const mil = (n, digits = 1) => `${(n / 1e6).toFixed(digits).replace('-', '−')}m`;
const signed = (n) => `${n >= 0 ? '+' : ''}${mil(n)}`;
const whole = (n) => Math.round(n).toLocaleString('en-US').replace('-', '−');
const share = (n, of) => (of ? `${Math.round(n / of * 100)}%` : '–');
const when = (m) => `${monthName(m)}, year ${yearOf(m)}`;
const sum = (list, f) => list.reduce((s, x) => s + f(x), 0);

/// Figures over the whole match, for the tables and the lists of matches.
export function figures(result, players) {
  return result.airlines.map((a, seat) => {
    const months = result.months.map((m) => m.airlines[seat]).filter(Boolean);
    const rows = result.decisions.map((q) => q[seat]).filter(Boolean);
    const p = players[seat] ?? {};
    return {
      seat, airline: a.name, label: p.label ?? a.name, equity: a.equity, died: a.died,
      revenue: sum(months, (m) => m.tickets + m.extras), passengers: sum(months, (m) => m.pax),
      load: sum(months, (m) => m.pax) / Math.max(1, sum(months, (m) => m.seats)),
      ticket: sum(months, (m) => m.tickets) / Math.max(1, sum(months, (m) => m.pax)),
      flying: sum(months, (m) => m.flights + m.fees + m.service + m.sales), aircraft: sum(months, (m) => m.aircraft + m.crew),
      overhead: sum(months, (m) => m.bases + m.marketing), oneOff: sum(months, (m) => m.oneOff),
      interest: sum(months, (m) => m.interest), tax: sum(months, (m) => m.tax), rebate: sum(months, (m) => m.rebate),
      lowestCash: Math.min(...months.map((m) => m.cash)), mostPlanes: Math.max(...months.map((m) => m.planes)),
      decisions: rows.length, unusable: rows.filter((r) => !r.decision).length, corrected: rows.filter((r) => r.decision && r.firstErrors?.length).length,
      seconds: sum(rows, (r) => (r.ms ?? 0) / 1000), inputTokens: sum(rows, (r) => r.inputTokens ?? 0), outputTokens: sum(rows, (r) => r.outputTokens ?? 0),
      costUsd: rows.some((r) => r.costUsd != null) ? sum(rows, (r) => r.costUsd ?? 0) : null,
    };
  });
}

function eventBands(result) {
  const name = { downturn: 'downturn', fuelShock: 'dear fuel', boom: 'travel boom' };
  return result.events.filter((e) => e.start <= MONTHS).map((e) => ({ from: e.start, to: Math.min(MONTHS, e.start + e.months - 1), name: name[e.kind], kind: e.kind, size: e.size }));
}

function chartSpecs(result, labels) {
  const bands = eventBands(result);
  const of = (title, unit, pick, more = {}) => ({
    title, unit, bands, ...more,
    series: result.airlines.map((a, seat) => ({
      name: labels[seat], color: COLORS[seat] ?? GREY, dash: seat >= COLORS.length,
      values: result.months.map((m) => { const v = m.airlines[seat] ? pick(m.airlines[seat]) : null; return v === null ? null : Math.round(v * 1000) / 1000; }),
    })),
  });
  const small = { width: 370, height: 190, labels: false };
  return {
    value: of('What each airline was worth', 'Million euros at the end of each month', (m) => m.equity / 1e6),
    cash: of('In the bank', 'Million euros at the end of each month. Below zero is bankrupt', (m) => m.cash / 1e6),
    operating: of('Operating result', 'Million euros a month, before interest and tax', (m) => m.operating / 1e6, { digits: 2 }),
    passengers: of('Passengers', 'Thousands a month', (m) => m.pax / 1000),
    share: { ...of('Share of the passengers', 'Percent of everybody these airlines carried', () => 0), series: result.airlines.map((a, seat) => ({ name: labels[seat], color: COLORS[seat] ?? GREY, dash: seat >= COLORS.length, values: result.months.map((m) => (m.airlines[seat] ? Math.round(m.airlines[seat].pax / Math.max(1, sum(m.airlines.filter(Boolean), (x) => x.pax)) * 1000) / 10 : null)) })) },
    awareness: of('Awareness', 'How well known each airline is, 0.5 to 0.9', (m) => m.awareness, { zero: false, digits: 2 }),
    firstYear: of('In the bank, the first year', 'Million euros at the end of each month. Below zero is bankrupt', (m) => m.cash / 1e6, { months: 12, height: 240 }),
    planes: of('Aircraft', 'Number at the end of the month', (m) => m.planes, { ...small, digits: 0 }),
    load: of('How full the planes were', 'Percent of the seats sold', (m) => (m.seats ? m.pax / m.seats * 100 : null), small),
    ticket: of('Average ticket', 'Euros', (m) => (m.pax ? m.tickets / m.pax : null), { ...small, zero: false }),
    debt: of('Loans', 'Million euros', (m) => m.debt / 1e6, small),
    demand: { title: 'How many people wanted to travel', unit: '1 = usual, without the seasons', bands, ...small, zero: false, digits: 2, series: [{ name: 'Demand', color: '#444444', values: result.months.map((m) => Math.round(m.demand * 1000) / 1000) }] },
    fuel: { title: 'The price of fuel', unit: '1 = usual', bands, ...small, zero: false, digits: 2, series: [{ name: 'Fuel', color: '#444444', values: result.months.map((m) => Math.round(m.fuel * 1000) / 1000) }] },
  };
}

const chart = (id, spec, { menu = '' } = {}) => `<figure data-chart="${id}">${menu || `<figcaption>${esc(spec.title)}</figcaption>`}<p class="unit">${esc(spec.unit)}</p><div class="plot" tabindex="0" role="group" aria-label="${esc(spec.title)}. Use the arrow keys to read the months.">${drawLines(spec)}</div></figure>`;
const key = (seat) => `<i class="key" style="background:${COLORS[seat] ?? GREY}"></i>`;
const table = (head, rows, cls = '') => `<div class="scroll"><table class="${cls}"><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody>${rows.map((r) => `<tr>${r.map((c) => `<td>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;

/// One row per airline: the range of values under other luck.
function rangeChart(sum_, labels, actual) {
  const W = 760, row = 44, left = 150, right = 70, H = sum_.length * row + 30;
  const high = Math.max(1, ...sum_.map((s) => s.p90), ...actual) * 1.05;
  const x = (v) => left + Math.max(0, v) / high * (W - left - right);
  const rough = high / 5, power = 10 ** Math.floor(Math.log10(rough));
  const step = [1, 2, 5, 10].map((k) => k * power).find((k) => k >= rough);
  let out = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="Values under other luck">`;
  for (let v = 0; v <= high; v += step) out += `<line class="${v ? 'grid' : 'zero'}" x1="${x(v)}" x2="${x(v)}" y1="4" y2="${H - 24}"/><text x="${x(v)}" y="${H - 8}" text-anchor="middle">${Math.round(v / 1e5) / 10}</text>`;
  sum_.forEach((s, i) => {
    const y = i * row + 24;
    const color = COLORS[i] ?? GREY;
    out += `<circle cx="8" cy="${y}" r="5" fill="${color}"/><text class="name" x="20" y="${y + 4}">${esc(labels[i].length > 19 ? `${labels[i].slice(0, 18)}…` : labels[i])}</text>`;
    if (!s.n) { out += `<text x="${left + 6}" y="${y + 4}">could not be counted</text>`; return; }
    out += `<g><title>${esc(labels[i])}: 8 in 10 between ${mil(s.p10)} and ${mil(s.p90)}, median ${mil(s.median)}, in the match ${mil(actual[i])}</title>
<rect x="${x(s.p10)}" y="${y - 7}" width="${Math.max(3, x(s.p90) - x(s.p10))}" height="14" rx="4" fill="${color}" opacity=".35"/><rect x="${x(s.median) - 1.5}" y="${y - 10}" width="3" height="20" fill="${color}"/>
<path d="M${x(actual[i])} ${y - 6}l6 6l-6 6l-6 -6z" fill="#191919" stroke="#fff" stroke-width="1.5"/></g><text x="${W - right + 14}" y="${y + 4}">${mil(s.median)}</text>`;
  });
  return `${out}</svg>`;
}

function squares(runs, seat) {
  const kinds = runs.map((r) => (!r.counted[seat] ? 'n' : r.died[seat] === null ? 'f' : `y${yearOf(r.died[seat])}`));
  const order = ['f', 'y5', 'y4', 'y3', 'y2', 'y1', 'n'];
  const label = { f: 'Still flying after five years', n: 'Not counted' };
  kinds.sort((a, b) => order.indexOf(a) - order.indexOf(b));
  const keys = order.filter((k) => kinds.includes(k));
  return `<div class="squares" aria-hidden="true">${kinds.map((k) => `<i class="sq ${k}"></i>`).join('')}</div><p class="legend">${keys.map((k) => `<span><i class="sq ${k}"></i>${label[k] ?? `Bankrupt in year ${k[1]}`}: ${kinds.filter((x) => x === k).length}</span>`).join('')}</p>`;
}

function moments(result, labels) {
  const out = [];
  const n = result.config.names.length;
  const lead = (row) => { let best = 0; row.airlines.forEach((a, i) => { if ((a?.equity ?? 0) > (row.airlines[best]?.equity ?? 0)) best = i; }); return best; };
  let leader = null;
  let since = 0;
  for (const row of result.months) {
    const now = lead(row);
    if (now === leader) { since++; continue; }
    if (leader !== null) out.push([row.month, `${labels[now]} passes ${labels[leader]} and is worth the most, ${mil(row.airlines[now].equity)}.`, 1]);
    leader = now;
    since = 0;
  }
  result.airlines.forEach((a, seat) => {
    if (a.died) {
      const row = result.months[a.died - 1].airlines[seat];
      out.push([a.died, `${labels[seat]} goes bankrupt with ${mil(row.cash, 2)} in the bank and ${mil(row.deposits)} in deposits it can't use.`, 3]);
    }
    if (seat < n) {
      const months = result.months.map((m) => m.airlines[seat]);
      let worst = 0;
      months.forEach((m, i) => { if (m && m.operating < (months[worst]?.operating ?? 0)) worst = i; });
      if (months[worst] && months[worst].operating < 0) out.push([worst + 1, `The worst month of ${labels[seat]}: ${mil(months[worst].operating)} with ${months[worst].planes} aircraft.`, 1]);
    }
  });
  for (const q of result.decisions) q.forEach((d, seat) => d?.done.forEach((x) => {
    if (x.kind === 'open_base') out.push([d.month, `${labels[seat]} orders a base at ${x.base}.`, 2]);
    if (x.kind === 'return_early') out.push([d.month, `${labels[seat]} hands back ${x.aircraft} early and pays ${mil(x.penalty)}.`, 1]);
  }));
  for (const e of eventBands(result)) out.push([e.from, `${{ downturn: 'A downturn begins', fuelShock: 'Fuel gets dear', boom: 'A travel boom begins' }[e.kind]} (${e.size > 0 ? '+' : '−'}${Math.abs(Math.round(e.size * 100))}%), and lasts until ${when(e.to)}.`, 3]);
  return out.sort((a, b) => b[2] - a[2]).slice(0, 18).sort((a, b) => a[0] - b[0]);
}

const CSS = `
.rapport{--ink:#191919;--soft:#5c5c5c;--line:#dcdcdc;background:#fff;color:var(--ink);font:15px/1.6 "Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;max-width:860px;margin:0 auto;padding:48px 44px 72px;color-scheme:light;overflow-wrap:break-word}
.rapport *{box-sizing:border-box}
.rapport h1{font-size:38px;line-height:1.12;letter-spacing:-.02em;margin:26px 0 14px;font-weight:700;text-wrap:balance}
.rapport h2{font-size:25px;line-height:1.2;letter-spacing:-.01em;margin:58px 0 12px;text-wrap:balance}
.rapport h3{font-size:16.5px;margin:30px 0 6px}
.rapport p{margin:0 0 12px;max-width:68ch}
.rapport li{max-width:68ch;margin-bottom:7px}.rapport ul{padding-left:20px}
.rapport .top{display:flex;justify-content:space-between;align-items:center;font-size:13px;color:var(--soft);border-bottom:1px solid var(--line);padding-bottom:10px}
.rapport button,.rapport select{font:inherit;font-size:13.5px;color:var(--ink);background:#fff;border:1px solid #a8a8a8;border-radius:7px;padding:6px 11px;cursor:pointer}
.rapport button:hover,.rapport select:hover{background:#f3f3f3}
.rapport :focus-visible{outline:2px solid #257de0;outline-offset:2px}
.rapport .lede{font-size:18px;line-height:1.5;color:#333}
.rapport .scroll{overflow-x:auto;margin:10px 0 18px}
.rapport table{border-collapse:collapse;width:100%;font-size:13.5px;font-variant-numeric:tabular-nums}
.rapport th{font-weight:600;color:var(--soft);font-size:12.5px;vertical-align:bottom}
.rapport th,.rapport td{text-align:right;padding:7px 9px;border-bottom:1px solid var(--line);white-space:nowrap}
.rapport th:first-child,.rapport td:first-child{text-align:left;padding-left:0}
.rapport .wrap td{white-space:normal;text-align:left;vertical-align:top}.rapport .wrap th{text-align:left}
.rapport .wrap td:first-child{white-space:nowrap;padding-right:18px}
.rapport .standing td{font-size:15.5px;padding-top:11px;padding-bottom:11px}.rapport .standing td:last-child{font-weight:650}
.rapport .key{display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:8px}
.rapport figure{margin:20px 0 26px}.rapport figcaption,.rapport .pick select{font-weight:600}
.rapport .unit{font-size:13px;color:var(--soft);margin:2px 0 6px}
.rapport .pair{display:grid;grid-template-columns:1fr 1fr;gap:4px 28px}.rapport .pair figure{margin:12px 0}
.rapport svg{display:block;width:100%;height:auto;overflow:visible}
.rapport svg text{font-size:12px;fill:var(--soft)}.rapport svg .name{fill:var(--ink)}.rapport .pair svg text{font-size:11px}
.rapport svg .grid{stroke:#e8e8e8}.rapport svg .zero{stroke:#8f8f8f}.rapport svg .band{fill:#efefef}.rapport svg .lead{stroke:#bdbdbd;fill:none}.rapport svg .cross{stroke:#8f8f8f}
.rapport .legend{display:flex;flex-wrap:wrap;gap:4px 18px;font-size:13px;max-width:none}.rapport .legend span{white-space:nowrap}
.rapport .squares{display:flex;flex-wrap:wrap;gap:3px;max-width:560px;margin:8px 0}
.rapport .sq{display:inline-block;width:11px;height:11px;border-radius:2px;background:#257de0}.rapport .legend .sq{margin-right:6px;vertical-align:-1px}
.rapport .sq.y1{background:#8c1c1d}.rapport .sq.y2{background:#c23536}.rapport .sq.y3{background:#de6a5f}.rapport .sq.y4{background:#eda08f}.rapport .sq.y5{background:#f6cdbf}.rapport .sq.n{background:#fff;border:1px solid #a8a8a8}
.rapport .turn{padding:16px 0 4px;border-top:1px solid var(--line);break-inside:avoid}
.rapport .turn h4{margin:0;font-size:15px}.rapport .turn .at{font-size:13px;color:var(--soft);margin:0 0 6px}
.rapport .note{background:#f3f3f3;border-radius:7px;padding:10px 14px;white-space:pre-wrap;font-size:14px;max-width:none}
.rapport .bad{color:#a32021}
.rapport details>summary{cursor:pointer;font-weight:600;padding:6px 0}
.rapport pre{white-space:pre-wrap;font:12.5px/1.55 ui-monospace,Consolas,monospace;background:#f6f6f6;border-radius:7px;padding:14px;overflow-wrap:anywhere}
.rapport .print{font-family:ui-monospace,Consolas,monospace;font-size:13px;overflow-wrap:anywhere}
.tip{position:fixed;z-index:9;pointer-events:none;background:#191919;color:#fff;font:12.5px/1.5 "Segoe UI",Roboto,Arial,sans-serif;border-radius:7px;padding:8px 11px;min-width:170px}
.tip[hidden]{display:none}.tip span{display:flex;align-items:center;gap:7px}.tip i{width:8px;height:8px;border-radius:50%;flex:none}.tip em{margin-left:auto;padding-left:14px;font-style:normal;font-variant-numeric:tabular-nums}
@media(max-width:640px){.rapport{padding:24px 18px 48px}.rapport .standing td:nth-child(2){white-space:normal}.rapport .standing .unit{display:none}.rapport h1{font-size:29px}.rapport .pair{grid-template-columns:1fr}}
@media print{@page{size:A4;margin:16mm 15mm}.rapport{padding:0;max-width:none;font-size:10.5pt}.rapport button,.tip{display:none!important}.rapport h2{break-after:avoid;margin-top:34px}.rapport h2.page{break-before:page;margin-top:0}.rapport figure,.rapport tr{break-inside:avoid}.rapport .scroll{overflow:visible}.rapport table{font-size:8.6pt}.rapport th,.rapport td{padding:4px 5px}.rapport .pick select{border:0;padding:0;appearance:none;background:none}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
`;

function headline(result, labels) {
  const n = result.config.names.length;
  const alive = result.airlines.map((a, i) => ({ ...a, i })).filter((a) => a.alive && a.i < n).sort((a, b) => b.equity - a.equity);
  const dead = n - alive.length;
  const words = ['None', 'One', 'Two', 'Three', 'All four'];
  if (!alive.length) return 'Four airlines. All four went bankrupt.';
  const beaten = alive[0].equity <= result.airlines.at(-1).equity;
  const first = beaten ? 'Four airlines, and the fixed rules beat them all.' : `Four airlines. ${labels[alive[0].i]} was worth the most.`;
  return `${first}${dead ? ` ${words[dead] ?? dead} went bankrupt.` : ''}`;
}

/// `players[seat]`: { label, about, airline?, effort?, via? }. `kind` is
/// 'models' when models decided live, 'algorithms' when their code did.
export function renderReport({ result, analysis, players, kind = 'models', playedAt = '', hash = '', firstPage = '', standalone = true, extra = '' }) {
  const n = result.config.names.length;
  const base = players.map((p) => p.label);
  // The same model twice is told apart by its airline.
  const labels = [...base.map((l, i) => (base.filter((x) => x === l).length > 1 ? `${l} (${result.config.names[i]})` : l)), BASELINE_NAME];
  const rules = RULESETS[result.config.ruleset];
  const fig = figures(result, players);
  const twice = (l) => base.filter((x) => x === l).length > 1;
  const specs = chartSpecs(result, [...base.map((l, i) => (twice(l) ? result.config.names[i] : l)), BASELINE_NAME]);
  const order = result.airlines.map((_, i) => i).sort((a, b) => result.airlines[b].equity - result.airlines[a].equity || (result.airlines[b].died ?? 99) - (result.airlines[a].died ?? 99));
  const models = kind === 'models';
  const actual = result.airlines.map((a) => a.equity);
  const start = result.decisions[0].find(Boolean).equity;
  const anyDead = result.airlines.some((a) => a.died);
  const title = headline(result, labels);
  const L = analysis?.luck;
  const M = analysis?.market;
  const cell = (seat) => `${key(seat)}${esc(labels[seat])}`;
  const legend = `<p class="legend">${labels.map((l, i) => `<span>${key(i)}${esc(l)}</span>`).join('')}</p>`;
  const parts = [];

  parts.push(`<div class="top"><span>The airline game${playedAt ? `, ${esc(playedAt)}` : ''}</span><button type="button" data-print>Print or save as PDF</button></div>
<h1>${esc(title)}</h1>
<p class="lede">${models ? 'Four AI models each ran an airline for five years, deciding every three months.' : 'Four algorithms each ran an airline for five years, deciding every three months without a model being asked.'} This report was written from the match's log by a program. The figures are the log's, and notes are printed word for word.</p>
${table(['Airline', 'Run by', 'After five years'], order.map((i) => [`${key(i)}${esc(result.airlines[i].name)}`, i < n ? `${esc(labels[i])}${players[i].about ? ` <span class="unit">${esc(players[i].about)}</span>` : ''}` : 'Fixed rules, no AI', result.airlines[i].alive ? mil(actual[i]) : `Bankrupt in ${when(result.airlines[i].died)}`]), 'standing')}
<p>Each airline began with ${mil(start)}: ${mil(rules.startCash)} in the bank and the rest in deposits for ${rules.startAircraft} leased planes.</p>`);

  parts.push(`<h2 class="page">Five years of money</h2>${chart('value', specs.value, { menu: `<label class="pick"><span hidden>Figure</span><select aria-label="Figure to show">${['value', 'cash', 'operating', 'passengers', 'share', 'awareness'].map((k) => `<option value="${k}">${esc(specs[k].title)}</option>`).join('')}</select></label>` })}
${eventBands(result).length ? '<p class="unit">Grey bands are events: a downturn, dear fuel or a travel boom.</p>' : ''}
${chart('firstYear', specs.firstYear)}
${table(['End of', ...labels.map((_, i) => cell(i))], Array.from({ length: 10 }, (_, i) => (i + 1) * 6).filter((m) => result.months[m - 1]).map((m) => [when(m), ...result.airlines.map((_, i) => { const a = result.months[m - 1].airlines[i]; return a ? (a.cash < 0 ? 'bankrupt' : mil(a.equity)) : '–'; })]))}
<h3>How they flew</h3>${legend}<div class="pair">${['planes', 'load', 'ticket', 'debt'].map((k) => chart(k, specs[k])).join('')}</div>
<h3>The market they all had</h3><div class="pair">${['demand', 'fuel'].map((k) => chart(k, specs[k])).join('')}</div>
<h3>Where the money came from and went</h3>
${table(['Million euros', ...labels.map((_, i) => cell(i))], [
    ['Tickets and extras', 'revenue', 1], ['Flights, fees, service, sales', 'flying', -1], ['Aircraft and crew', 'aircraft', -1], ['Bases, head office, marketing', 'overhead', -1],
    ['Opening, training, penalties', 'oneOff', -1], ['Interest', 'interest', -1], ['Tax', 'tax', -1], ['Back from the airport', 'rebate', 1],
  ].map(([name, k, sign]) => [name, ...fig.map((f) => mil(sign * f[k]))]).concat([
    ['Lowest in the bank', ...fig.map((f) => mil(f.lowestCash))], ['Passengers', ...fig.map((f) => mil(f.passengers, 2))],
    ['Seats sold', ...fig.map((f) => `${Math.round(f.load * 100)}%`)], ['Average ticket, euros', ...fig.map((f) => f.ticket.toFixed(0))], ['Most aircraft', ...fig.map((f) => f.mostPlanes)],
  ]))}
<h3>What stood out</h3>${table(['When', 'What the log says'], moments(result, labels).map(([m, text]) => [when(m), esc(text)]), 'wrap')}`);

  if (analysis) {
    const again = analysis.mode === 'agents';
    parts.push(`<h2 class="page">Strategy or luck?</h2>
<p>${again ? `The four algorithms played the whole match again ${L[0].n} times with other good and bad months, and decided anew every time. That measures the algorithms themselves, not one lucky year.` : `No model was asked anything new. Its orders were repeated ${analysis.runs.length} times with other good and bad months and another price of fuel. ${BASELINE_NAME} follows rules, so it decides again each time.`} A bankrupt airline counts as worth nothing.</p>
<h3>Value under other luck</h3><p class="unit">Million euros. The bar holds 8 in 10 runs, the line in it is the middle one, the diamond is this match</p>${rangeChart(L, labels, actual)}
${table(['Airline', 'Average', 'Middle', 'Bankrupt', again ? 'Worth the most of the four' : 'Not counted', `Beats ${BASELINE_NAME}`, 'This match was luckier than'], L.map((s, i) => [cell(i), mil(s.mean), mil(s.median), `${s.bankrupt} of ${s.n}`, again ? (i < n ? share(s.wins, s.matches) : '–') : s.notCounted, i < n ? share(s.beatsBaseline, s.n) : '–', s.luckier === null || !s.n ? '–' : `${Math.round(s.luckier * 100)}% of runs`]))}
${again ? '' : `<p>A run isn't counted for an airline when its orders stopped being possible, or when it was still flying after its last order in the real match, because nobody knows what the model would have done.</p>`}
${labels.slice(0, n).map((l, i) => (L[i].bankrupt || L[i].notCounted ? `<h3>${key(i)}${esc(l)} in the ${analysis.runs.length} runs</h3>${squares(analysis.runs, i)}` : '')).join('')}
<h3>In other markets</h3><p>The same again, but with routes that are bigger or smaller than thought and travellers who look more or less at the price. A strategy that only works in one market falls back here.</p>
${table(['Airline', 'Average', 'Middle', 'Bankrupt', `Beats ${BASELINE_NAME}`], M.map((s, i) => [cell(i), s.n ? mil(s.mean) : '–', s.n ? mil(s.median) : '–', `${s.bankrupt} of ${s.n}`, i < n ? share(s.beatsBaseline, s.n) : '–']))}
<h3>What the decisions were worth</h3><p>${again ? `How much more each algorithm was worth than ${BASELINE_NAME} in the same runs.` : `${BASELINE_NAME}'s fixed rules flew each airline instead, in the same seat, with the same rivals and the same luck. The difference is what the model's own decisions added.`} The range holds the true average with 95% certainty; when it includes zero, it could be chance.</p>
${table(['Airline', 'Compared with the fixed rules', 'Range', 'Better in', 'Verdict'], analysis.swap.map((s, i) => [cell(i), s.n ? signed(s.mean) : '–', s.n > 1 ? `${signed(s.low)} to ${signed(s.high)}` : '–', s.n ? `${s.better} of ${s.n}` : '–', s.n < 10 ? 'Too few runs to say' : s.low > 0 ? 'Better than fixed rules' : s.high < 0 ? 'Worse than fixed rules' : 'No clear difference']))}`);
    if (analysis.impact.length) {
      const top = [];
      for (let seat = 0; seat < n; seat++) top.push(...analysis.impact.filter((d) => d.seat === seat).sort((a, b) => Math.abs(b.mean) - Math.abs(a.mean)).slice(0, 4));
      const most = Math.max(...top.map((d) => Math.abs(d.mean)), 1);
      parts.push(`<h3>The decisions that mattered most</h3><p>Each was left out while everything else stayed, under this and ${IMPACTS(analysis)} other runs of luck. Later orders that no longer fit were left out too, so read these as a hint of size, not as an exact price.</p>
${table(['Decision', 'Made', 'Effect on the final value', ''], top.map((d) => { const row = result.decisions[d.quarter - 1][d.seat]; return [cell(d.seat), when(row.month), signed(d.mean), `<svg viewBox="0 0 160 14" style="width:160px" aria-hidden="true"><line class="zero" x1="80" x2="80" y1="0" y2="14"/><rect x="${d.mean >= 0 ? 80 : 80 - Math.abs(d.mean) / most * 76}" y="2" width="${Math.max(1.5, Math.abs(d.mean) / most * 76)}" height="10" rx="3" fill="${d.mean >= 0 ? '#257de0' : '#ec4647'}"/></svg>`]; }))}`);
    }
  }

  parts.push(`<h2 class="page">How the game was played</h2>
<p>Five airlines start at Brussels in January with the same ${rules.startAircraft} planes, the same four routes and the same money. Four are run by ${models ? 'an AI model' : 'an algorithm'}. The fifth, ${BASELINE_NAME}, follows fixed rules.</p>
<p>${models ? 'At the start of every quarter each model gets a page of text with its own accounts, planes and routes, and which airlines flew each route in the quarter that just ended. It answers with its orders and a note to itself. Every page is a new conversation, so a model only knows what the page says.' : 'At the start of every quarter each algorithm gets the same figures a model would read on its page, and gives back its orders. It runs shut off from everything else.'} Then a program works out the next three months. This happens 20 times.</p>
<p>They all decide at the same moment. Nobody sees another airline's plans, money or results; timetables of the last quarter are public, with tickets rounded to five euros. They do feel each other: they share the travellers on a route, and many orders for leased planes make the next contracts dearer for everybody.</p>
<h3>Ruleset: ${esc(rules.label)}</h3><p>${esc(rules.about)}</p>
<h3>${BASELINE_NAME}'s rules</h3><ul><li>A ticket gets dearer when more than 86 percent of the seats on the route were sold, and cheaper when fewer were. It changes by 6 percent at most, apart from the season.</li><li>One more plane is leased only if there are routes that should pay for it, and six months of bills stay in the bank.</li><li>The routes that earn the most for each hour in the air get the planes.</li><li>It never opens a second base, never borrows and never advertises.</li></ul>
<h3>Who answered</h3>${table(models ? ['Airline', 'Model', 'Decisions', 'Corrected', 'Not usable', 'Time', 'Tokens in / out', 'Cost'] : ['Airline', 'Algorithm', 'Decisions', 'Not usable'], fig.slice(0, n).map((f, i) => (models
    ? [esc(f.airline), esc(labels[i]), f.decisions, f.corrected, f.unusable, `${Math.round(f.seconds / 60)} min`, `${whole(f.inputTokens)} / ${whole(f.outputTokens)}`, f.costUsd === null ? '–' : `$${f.costUsd.toFixed(2)}`]
    : [esc(f.airline), esc(labels[i]), f.decisions, f.unusable])))}
${extra}
<h2>What this match can't tell you</h2><ul>
<li><b>Which ${models ? 'model' : 'algorithm'} is best at running an airline.</b> ${models ? 'This is one match. A model that answers the same page again may answer differently, and the runs with other luck only repeat orders made for this one.' : 'The runs above only pit these four against each other. Against other rivals the order can be different.'}</li>
<li><b>Anything about real airlines.</b> The market is invented and simpler than a real one.</li>
<li><b>How they handle what didn't happen.</b> ${eventBands(result).length ? `This match had ${eventBands(result).map((e) => ({ downturn: 'a downturn', fuelShock: 'dear fuel', boom: 'a travel boom' })[e.kind]).join(', ')}.` : 'No downturn, fuel shock or boom came in these five years.'}</li>
<li><b>Whether ${BASELINE_NAME}'s rules are good in general.</b> They were tried in this market before; the others never saw it.</li></ul>`);

  const turns = result.decisions.map((q) => {
    const rows = q.map((d, seat) => (d && seat < n ? `<div class="turn"><h4>${cell(seat)}</h4><p class="at">${mil(d.equity)} worth, ${mil(d.cash)} in the bank, ${d.planes} aircraft</p><p>${esc(d.done.length || d.decision ? describe(d.done) : 'Its answer could not be used, so nothing changed.')}</p>${!d.decision && d.errors?.length ? `<p class="bad">${esc(d.errors.slice(0, 3).join(' '))}</p>` : ''}${d.firstErrors?.length && d.decision ? `<p class="unit">Corrected once: ${esc(d.firstErrors[0])}</p>` : ''}${d.note ? `<p class="note">${esc(d.note)}</p>` : ''}</div>` : '')).join('');
    return rows ? `<h3>${when(q.find(Boolean).month)} (decision ${q.find(Boolean).quarter} of 20)</h3>${rows}` : '';
  }).join('');
  parts.push(`<h2 class="page">Every decision${models ? ' and every note' : ''}</h2><p>What each airline had when it decided, what it ordered${models ? ', and its note, word for word' : ''}. Flights are round trips a week, tickets are in euros.</p>${turns}`);
  if (firstPage) parts.push(`<h2 class="page">The page they got on the first day</h2><p>The same for all of them apart from the name of the airline. Later pages repeat the rules and add the airline's own results, orders and notes.</p><pre>${esc(firstPage)}</pre>`);
  else parts.push(`<h2 class="page">The rules in full</h2><pre>${esc(rulesText(new Match(result.config).view(0)))}</pre>`);
  if (hash) parts.push(`<h2>The log's fingerprint</h2><p>Every decision and every month is in the log. This is its SHA-256 fingerprint. Playing the saved decisions again with the same luck number (${esc(result.config.luck)}) gives the same months and the same fingerprint.</p><p class="print">${hash}</p>`);

  const json = JSON.stringify(specs).replace(/</g, '\\u003c');
  const body = `<main class="rapport">${parts.join('\n')}</main><script type="application/json" id="airline-charts">${json}</script>`;
  if (!standalone) return { css: CSS, body, title };
  return `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${esc(title)}</title><style>body{margin:0;background:#fff}${CSS}</style></head>
<body>${body}
<script>(${wireReport.toString()})(document, ${drawLines.toString()});</script></body></html>`;
}

const IMPACTS = (analysis) => Math.max(...analysis.impact.map((d) => d.n)) - 1;
