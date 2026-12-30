import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import test from 'node:test';

import { AIRLINE_NAMES, AIRCRAFT, RULESETS, ROUTES } from '../../assets/airline_game/engine/world.js';
import { Match, playMatch, playNow, readAnswer } from '../../assets/airline_game/engine/match.js';
import { equityOf } from '../../assets/airline_game/engine/game.js';
import { makeLuck } from '../../assets/airline_game/engine/luck.js';
import { pageFor } from '../../assets/airline_game/engine/view.js';
import { HOUSE } from '../../assets/airline_game/engine/house.js';
import { analyseOrders, fingerprint, replay } from '../../assets/airline_game/engine/analysis.js';
import { renderReport } from '../../assets/airline_game/engine/report.js';
import { strategyIn } from '../../assets/airline_game/engine/strategy.js';
import { answer, nodeAgent } from '../tool/airline_game_eval.mjs';
import { promptFile } from '../tool/airline_game_prompt.mjs';
import { createRendererServer } from '../tool/renderer_service.mjs';

const names = AIRLINE_NAMES;
const house = (...ids) => ids.map((id) => HOUSE[id]);
const four = house('cautious', 'expander', 'discounter', 'baseline');
const nothing = [null, null, null, null];

test('the same luck and decisions always give the same match', async () => {
  const a = playNow({ luck: 5, names }, four);
  const b = await playMatch({ luck: 5, names }, four);
  assert.equal(await fingerprint(a), await fingerprint(b));
  assert.notEqual(await fingerprint(a), await fingerprint(playNow({ luck: 6, names }, four)));
  const again = replay(a, {});
  assert.deepEqual(again.equity, a.airlines.map((x) => x.equity));
  assert.deepEqual(again.counted, [true, true, true, true, true]);
});

test('no seat is better than another', () => {
  const a = playNow({ luck: 3, names }, four);
  const b = playNow({ luck: 3, names }, [...four].reverse());
  const sorted = (r) => r.airlines.slice(0, 4).map((x) => x.equity);
  sorted(a).forEach((v, i) => assert.ok(Math.abs(v - sorted(b)[3 - i]) < 2000, `${v} and ${sorted(b)[3 - i]}`));
});

test('every euro is accounted for', () => {
  const r = playNow({ luck: 4, names }, four);
  const match = new Match({ luck: 4, names });
  for (let q = 0; !match.over; q++) {
    const before = match.game.airlines.map((a) => a.cash);
    match.play(r.decisions[q].slice(0, 4));
    const months = match.game.log.slice(-3);
    match.game.airlines.forEach((a, seat) => {
      const done = match.decisions.at(-1)[seat];
      // Only quarters in which no deposit or loan moved can be added up here.
      if (!done || done.done.some((d) => d.kind !== 'route' && d.kind !== 'marketing') || a.loans.length || months.some((m) => !m.airlines[seat])) return;
      const deposits = months.map((m) => m.airlines[seat].deposits);
      if (new Set([...deposits, match.game.log.at(-4)?.airlines[seat]?.deposits ?? deposits[0]]).size > 1) return;
      const flow = months.reduce((s, m) => {
        const x = m.airlines[seat];
        const operating = x.tickets + x.extras - x.flights - x.fees - x.service - x.sales - x.aircraft - x.crew - x.bases - x.marketing;
        assert.equal(operating, x.operating);
        return s + operating - x.interest - x.oneOff - x.tax + x.rebate;
      }, 0);
      assert.equal(a.cash, before[seat] + flow, `quarter ${q + 1}, seat ${seat}`);
    });
  }
});

test('a decision counts as a whole', () => {
  const m = new Match({ names });
  const cash = m.game.airlines[0].cash;
  const bad = m.check(0, { orders: [{ type: 'A320neo', count: 1 }], routes: [{ route: 'BRU-MAD', weekly: 28 }] });
  assert.equal(bad.ok, false);
  assert.match(bad.errors[0], /hours a week/);
  m.play([{ decision: { orders: [{ type: 'A320neo', count: 9 }], note: 'x' } }, null, null, null]);
  assert.equal(m.decisions[0][0].decision, null);
  assert.equal(m.game.airlines[0].fleet.length, 2);
  assert.equal(m.decisions[0][0].note, '');
  assert.equal(m.decisions[0][0].cash, cash);
  for (const wrong of [{ routes: 'all' }, { service: 'gold' }, { service: 'constructor' }, { cheat: 1 }, { borrow: 5e6 }, { routes: [{ route: '__proto__' }] },
    { routes: [{ route: 'BRU-MAD', ticket: 1 }] }, { orders: [{ type: 'A320neo', base: 'ATH' }] }, { marketing: NaN }, [], null, 3]) {
    assert.equal(m.check(0, wrong).ok, false, JSON.stringify(wrong));
  }
});

test('deposits, penalties and bankruptcy', () => {
  const m = new Match({ names });
  const order = m.check(0, { orders: [{ type: 'A320neo', count: 2 }] });
  assert.equal(order.ok, true);
  m.play([{ decision: { orders: [{ type: 'A320neo', count: 2 }] } }, null, null, null]);
  const a = () => m.game.airlines[0];
  const deposit = AIRCRAFT.A320neo.rent * 3;
  assert.equal(m.game.log[0].airlines[0].deposits, deposit * 4);
  m.play([{ decision: { fleet: [{ aircraft: 'P1', action: 'return_early' }], routes: Object.keys(a().routes).map((route) => ({ route, weekly: 4 })) } }, null, null, null]);
  assert.equal(m.decisions[1][0].done.find((d) => d.kind === 'return_early').penalty, AIRCRAFT.A320neo.rent * 6);
  assert.equal(m.game.log.at(-1).airlines[0].deposits, deposit * 3);

  const broke = new Match({ names });
  for (let q = 0; q < 8 && !broke.over; q++) {
    const four4 = { decision: { orders: [{ type: 'A321neo', count: 4 }] } };
    broke.play([broke.check(0, four4.decision).ok ? four4 : null, null, null, null]);
  }
  const dead = broke.game.airlines[0];
  assert.equal(dead.alive, false);
  assert.ok(dead.cash < 0);
  assert.equal(equityOf(dead, 60), 0);
  assert.equal(broke.game.log.at(-1).airlines[0], null);
  assert.equal(broke.check(0, {}).ok, false);
});

test('an airline learns nothing about the others but last quarter\'s timetable', () => {
  const m = new Match({ names });
  const secret = 131.37;
  m.play([null, { decision: { service: 'premium', marketing: 123457, routes: [{ route: 'BRU-MAD', ticket: secret }], note: 'TOPSECRET' } }, null, null]);
  const view = JSON.stringify(m.view(0));
  const page = pageFor(m.view(0));
  for (const text of ['TOPSECRET', '123457', '123,457', String(secret), String(m.game.airlines[1].cash)]) {
    assert.ok(!view.includes(text) && !page.includes(text), text);
  }
  assert.match(page, /BRU-MAD: Birch A320neo 6 a week, about 130/);
  assert.ok(pageFor(m.view(1)).includes('TOPSECRET'));
  assert.ok(!view.includes('luck'));
});

test('rivals feel each other', () => {
  const alone = new Match({ names });
  const crowded = new Match({ names });
  const cheap = { decision: { routes: [{ route: 'BRU-MAD', ticket: 80 }] } };
  alone.play(nothing);
  crowded.play([null, cheap, cheap, cheap]);
  const pax = (m) => m.game.last.results[0].routes['BRU-MAD'].pax;
  assert.ok(pax(crowded) < pax(alone) * 0.9);
  const four4 = { decision: { orders: [{ type: 'A320neo', count: 3 }] } };
  const greedy = new Match({ names });
  greedy.play([four4, four4, four4, null]);
  assert.ok(greedy.view(3).leasePriceFactor > 1.04);
});

test('every ruleset plays, and the crisis always comes', () => {
  for (const ruleset of Object.keys(RULESETS)) {
    const r = playNow({ ruleset, luck: 2, names }, four);
    assert.equal(r.months.length, 60);
    assert.ok(r.airlines[4].equity > 0, ruleset);
  }
  for (let luck = 0; luck < 30; luck++) {
    const kinds = makeLuck(RULESETS.crisis, luck).events.map((e) => e.kind);
    assert.ok(kinds.includes('downturn') && kinds.includes('fuelShock'));
  }
});

test('the fixed rules never ask for what they can\'t have', () => {
  for (let luck = 1; luck <= 12; luck++) {
    for (const quarter of playNow({ luck, names }, four).decisions) {
      for (const row of quarter) assert.deepEqual(row?.errors ?? [], []);
    }
  }
});

test('finds the answer in what a model writes around it', () => {
  assert.deepEqual(readAnswer('I think {so}.\n```json\n{"note":"a } b"}\n```\nDone.'), { note: 'a } b' });
  assert.deepEqual(readAnswer('{"routes":[{"route":"BRU-MAD"}]}'), { routes: [{ route: 'BRU-MAD' }] });
  assert.equal(readAnswer('no'), null);
  assert.equal(readAnswer('[1]'), null);
});

test('an algorithm runs without a way out, and the same every time', async () => {
  const source = `export default function decide(s) {
    if (typeof fetch !== 'undefined' || typeof process !== 'undefined' || typeof require !== 'undefined' || Date) throw new Error('reach');
    return { memory: { n: (s.memory?.n ?? 0) + 1, r: Math.random() }, note: String(s.memory?.n) };
  }`;
  const play = () => playMatch({ luck: 1, names }, [nodeAgent(source), ...four.slice(1)]);
  const [a, b] = [await play(), await play()];
  assert.equal(await fingerprint(a), await fingerprint(b));
  assert.equal(a.decisions[19][0].note, '19');
  assert.throws(() => nodeAgent('let x = 1;'), /no function decide/);
  const escape = nodeAgent('function decide(s) { return s.constructor.constructor("return process")(); }');
  assert.throws(() => escape.decide({ month: 1 }));
  const hang = nodeAgent('function decide() { for (;;); }');
  for (let i = 0; i < 2; i++) assert.throws(() => hang.decide({ month: 1 }), /timed out/);
  const start = Date.now();
  assert.throws(() => hang.decide({ month: 1 }), /twice/);
  assert.ok(Date.now() - start < 200);
});

test('a submission becomes a report that still holds the algorithm', async () => {
  const code = 'function decide(state) { return { note: "a < b && c" }; }';
  const { html, summary } = await answer({ op: 'algorithm', submission: `<html><script type="text/plain" id="airline-strategy" data-name="Sit &quot;still&quot;">${code}</script></html>` });
  assert.equal(strategyIn(html).source, code);
  assert.equal(summary.runs, 40);
  assert.match(html, /<meta name="luma-airline-game"/);
  assert.match((await answer({ op: 'algorithm', submission: '<html></html>' })).error, /airline-strategy/);
  assert.match((await answer({ op: 'algorithm', submission: '<script id="airline-strategy">let a;</script>' })).error, /can't be started/);
});

test('the report escapes what models write', async () => {
  const evil = '</script><img src=x onerror=alert(1)>';
  const r = playNow({ luck: 1, names }, [{ decide: (v) => (v.month === 1 ? { note: evil } : { marketing: v.month * 1000, note: '' }) }, ...four.slice(1)]);
  const analysis = analyseOrders(r, { lucks: 6, markets: 3, swaps: 3, impacts: 1 });
  const html = renderReport({ result: r, analysis, players: [{ label: evil }, { label: 'B' }, { label: 'B' }, { label: 'D' }], hash: await fingerprint(r) });
  assert.ok(!html.includes('<img'));
  assert.ok(html.includes('B (Birch)') && html.includes('B (Cedar)'));
  assert.ok(!/NaN|undefined|Infinity/.test(html.replace(/<script>[\s\S]*<\/script>/, '')));
});

test('the server\'s requests: a page for everybody, a check, a report', async () => {
  const match = { ruleset: 'standard', luck: '9' };
  const first = await answer({ op: 'turn', match });
  assert.deepEqual(Object.keys(first.pages), ['0', '1', '2', '3']);
  assert.equal(first.pages[0].replaceAll('Alder', 'X'), first.pages[1].replaceAll('Birch', 'X'));
  assert.equal((await answer({ op: 'check', match, seat: 0, answer: '{"note":"hi"}' })).ok, true);
  const decisions = playNow({ ...match, names }, four).decisions.map((q) => q.slice(0, 4));
  assert.equal((await answer({ op: 'turn', match, decisions })).over, true);
  await assert.rejects(answer({ op: 'report', match, decisions: decisions.slice(0, 3), players: [] }), /not finished/);
  await assert.rejects(answer({ op: 'turn', match: { ruleset: 'constructor' } }), /ruleset/);
});

test('the renderer runs the game and prints its report', async (t) => {
  const server = createRendererServer({ print: async (html) => Buffer.from(`%PDF ${html.length}`) });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
  const post = (path, body) => fetch(`http://127.0.0.1:${server.address().port}${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const { result } = await (await post('/airline-game', { op: 'turn', match: { ruleset: 'standard', luck: '1' } })).json();
  assert.equal(result.quarter, 1);
  assert.match((await (await post('/airline-game', { op: 'nope' })).json()).error, /Unknown request/);
  assert.equal((await post('/airline-game', {})).status, 400);
  assert.equal(await (await post('/airline-pdf', { html: '<p>x' })).text(), '%PDF 4');
  assert.equal((await post('/airline-pdf', {})).status, 400);
});

test('the server has the app\'s own engine, and the brief says what it does', async () => {
  const docker = await fs.readFile(new URL('../Renderer.Dockerfile', import.meta.url), 'utf8');
  assert.match(docker, /tool\/airline_game_eval\.mjs/);
  assert.match(docker, /COPY tool\/airline_game_engine\//);
  const app = new URL('../../assets/airline_game/engine/', import.meta.url);
  const copy = new URL('../tool/airline_game_engine/', import.meta.url);
  const list = (await fs.readdir(app)).sort();
  assert.deepEqual((await fs.readdir(copy)).sort(), list);
  const read = async (dir, name) => (await fs.readFile(new URL(name, dir), 'utf8')).replaceAll('\r\n', '\n');
  for (const name of list) assert.equal(await read(copy, name), await read(app, name), `${name}: copy assets/airline_game/engine to server/tool/airline_game_engine`);
  assert.equal(await read(new URL('../lib/', import.meta.url), 'airline_game_prompt.dart'), promptFile(), 'run node tool/airline_game_prompt.mjs');
  assert.equal(Object.keys(ROUTES).length, 30);
});
