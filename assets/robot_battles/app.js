import {
  createMatch, stepMatch, summarizeMatch, buildSensorSnapshot, MATCH_TIME_LIMIT_S, MAX_ARMOR_RATING,
} from './engine/match.js';
import { TICK_HZ } from './engine/physics.js';
import { validateRobotContract } from './engine/contract.js';
import { createMeleeReferenceRobot } from './engine/reference_robots.js';
import { createArenaRenderer } from './viewer/arena_renderer.js';
import { startAi } from './viewer/ai_worker.js';

const $ = (id) => document.getElementById(id);
const config = JSON.parse($('arena-config').textContent);
const text = config.labels;
document.documentElement.lang = config.lang ?? 'en';

const COLORS = ['#ff6b4a', '#38bdf8', '#4ade80', '#fbbf24', '#c084fc', '#f472b6'];
const SPEEDS = [1, 2, 4];
const STEP_MS = 1000 / TICK_HZ;

const view = createArenaRenderer($('stage'));
addEventListener('resize', () => view.resize());

function el(tag, className, content) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (content != null) node.textContent = content;
  return node;
}

// Many models wrote their armor as 40 where the engine wants 0.4. The
// benchmark disqualifies that; here everyone gets to fight, held to the same
// limits: the engine caps weapons, speed and torque itself.
function openRules(spec) {
  const share = (v) => {
    const n = Number(v);
    if (!Number.isFinite(n) || n < 0) return 0;
    return Math.min(MAX_ARMOR_RATING, n > 1 ? n / 100 : n);
  };
  return {
    ...spec,
    armorRating: share(spec.armorRating),
    ...(spec.guardArmorBonus == null ? {} : { guardArmorBonus: share(spec.guardArmorBonus) }),
  };
}

const fighters = (config.robots ?? []).map((robot, i) => ({
  id: `fighter_${i}`,
  name: robot.model,
  color: COLORS[i % COLORS.length],
  spec: openRules(robot.spec),
  violations: validateRobotContract(robot.spec).violations,
  wins: 0,
}));

let round = null;
let roundNumber = 0;
let playing = true;
let speedIndex = 0;

for (const f of fighters) {
  const tag = el('div', 'tag');
  tag.style.setProperty('--team', f.color);
  tag.append(el('span', null, f.name));
  const bar = el('div', 'bar');
  f.tagFill = bar.appendChild(el('i'));
  tag.append(bar);
  $('tags').append(tag);
  f.tag = tag;

  const card = el('div', 'card');
  card.style.setProperty('--team', f.color);
  const head = card.appendChild(el('div', 'head'));
  head.append(el('b', null, f.name));
  f.winsText = head.appendChild(el('span', 'wins'));
  f.hpFill = card.appendChild(el('div', 'bar')).appendChild(el('i'));
  f.energyFill = card.appendChild(el('div', 'bar energy')).appendChild(el('i'));
  const meta = card.appendChild(el('div', 'meta'));
  f.hpText = meta.appendChild(el('span'));
  f.statusText = meta.appendChild(el('span'));
  f.note = card.appendChild(el('div', 'note'));
  f.card = card;
  $('roster').append(card);
}

function setPhase(phase) {
  document.body.dataset.phase = phase;
}

async function newRound() {
  const old = round;
  const mine = { fighters: [], match: null, time: 0, busy: false, started: false };
  round = mine;
  old?.fighters.forEach((e) => e.ai?.dispose());
  $('result').hidden = true;
  setPhase('loading');
  $('announce').textContent = text.loading;

  // Everyone moves up one corner each round, so no one keeps the better one.
  const shift = roundNumber++ % fighters.length;
  const order = fighters.map((_, i) => fighters[(i + shift) % fighters.length]);

  const entries = await Promise.all(order.map(async (fighter) => {
    const source = fighter.spec.aiSource;
    const entry = { fighter, ai: null, error: null, standIn: false };
    if (typeof source !== 'string') {
      entry.standIn = true;
    } else {
      try {
        entry.ai = await startAi(source);
      } catch (e) {
        entry.error = String(e?.message ?? e);
      }
    }
    return entry;
  }));
  if (round !== mine) {
    entries.forEach((e) => e.ai?.dispose());
    return;
  }

  mine.fighters = entries;
  mine.match = createMatch({
    seed: roundNumber,
    hazard: config.hazard,
    enforceContract: false,
    robots: entries.map((e) => ({
      ...e.fighter.spec,
      instanceId: e.fighter.id,
      name: e.fighter.name,
      color: e.fighter.color,
      aiUpdate: e.standIn ? createMeleeReferenceRobot('pilot').aiUpdate : undefined,
    })),
  });
  // Parts without a colour of their own fall back to the team's.
  view.buildArena(config.hazard, entries.length);
  view.syncMatchRobots(mine.match);
  view.update(mine.match);
  view.setFollowing(true);
  playing = true;
  updateHud();

  setPhase('countdown');
  for (const count of ['3', '2', '1']) {
    $('announce').textContent = count;
    await new Promise((resolve) => setTimeout(resolve, 650));
    if (round !== mine) return;
  }
  $('announce').textContent = text.fight;
  setTimeout(() => { if (round === mine) $('announce').textContent = ''; }, 700);
  mine.started = true;
  setPhase('fight');
  updateHud();
}

async function tick(r) {
  const commands = new Map();
  await Promise.all(r.fighters.map(async (entry, i) => {
    const robot = r.match.robots[i];
    if (!robot.alive || entry.standIn) return;
    if (!entry.ai) {
      commands.set(robot.id, null);
      return;
    }
    const answer = await entry.ai.think(buildSensorSnapshot(r.match, robot));
    commands.set(robot.id, answer.cmd);
    robot.stats.sensorCalls += answer.sensorCalls;
    if (answer.late) robot.stats.overtimeTicks++;
    entry.error = entry.ai.failure ?? answer.error ?? entry.error;
  }));
  if (round !== r) return;
  stepMatch(r.match, commands);
  view.update(r.match);
}

async function advance(r) {
  r.busy = true;
  const start = performance.now();
  while (round === r && playing && !r.match.finished && r.time >= STEP_MS && performance.now() - start < 24) {
    await tick(r);
    r.time -= STEP_MS;
  }
  // A slow device runs in slow motion instead of falling ever further behind.
  r.time = Math.min(r.time, STEP_MS * 8);
  r.busy = false;
  if (round !== r) return;
  updateHud();
  if (r.match.finished) finish(r);
}

const knockoutText = (robot) =>
  robot.koReason === 'pit_fall' && config.hazard === 'pit' ? text.fell : text.knockedOut;

function updateHud() {
  const { match, fighters: entries } = round;
  if (!match) return;
  const s = summarizeMatch(match);
  $('timer').textContent = `${s.durationS.toFixed(1)} / ${MATCH_TIME_LIMIT_S}s`;
  $('playPause').textContent = playing ? text.pause : text.play;
  $('playPause').disabled = match.finished;
  entries.forEach((entry, i) => {
    const f = entry.fighter;
    const robot = match.robots[i];
    const r = s.robots[i];
    const hp = `${Math.max(0, Math.min(100, (r.hp / Math.max(1, r.maxHp)) * 100))}%`;
    f.hpFill.style.width = hp;
    f.tagFill.style.width = hp;
    f.energyFill.style.width = `${Math.max(0, Math.min(100, r.energy / 10))}%`;
    f.hpText.textContent = `${Math.ceil(r.hp)} / ${Math.round(r.maxHp)}`;
    f.statusText.textContent = r.alive ? (robot.guarding ? text.guarding : '') : knockoutText(robot);
    f.winsText.textContent = f.wins > 0 ? `${f.wins} ★` : '';
    f.card.classList.toggle('down', !r.alive);
    f.tag.classList.toggle('down', !r.alive);
    const notes = [];
    if (entry.standIn) notes.push(text.standIn);
    if (entry.error) notes.push(text.aiError);
    if (f.violations.length > 0) notes.push(text.overLimits);
    f.note.textContent = notes.join(' · ');
    f.note.title = [entry.error, ...f.violations].filter(Boolean).join('\n');
  });
}

function finish(r) {
  const s = summarizeMatch(r.match);
  const rows = s.robots.map((robot, i) => ({ robot, fighter: r.fighters[i].fighter }));
  const last = (row) => (row.robot.koTick == null ? Infinity : row.robot.koTick);
  rows.sort((a, b) =>
    (b.robot.id === s.winnerId) - (a.robot.id === s.winnerId) ||
    (last(a) === last(b) ? 0 : last(b) - last(a)) ||
    b.robot.hp - a.robot.hp);
  const winner = rows.find((row) => row.robot.id === s.winnerId)?.fighter;
  if (winner) winner.wins++;
  updateHud();

  $('result').style.setProperty('--team', winner?.color ?? '#94a3b8');
  $('resultTitle').textContent = winner ? text.wins.replace('{model}', winner.name) : text.draw;
  $('resultSub').textContent =
    (s.resultType === 'timeout' ? text.byHealth : s.resultType === 'ko' ? text.byKnockout : text.noWinner)
      .replace('{seconds}', s.durationS.toFixed(1));
  $('ranking').replaceChildren(...rows.map(({ robot, fighter }) => {
    const row = el('li');
    row.style.setProperty('--team', fighter.color);
    row.append(el('b', null, fighter.name), el('span', null,
      text.stats.replace('{damage}', String(Math.round(robot.damageDealt))).replace('{hits}', String(robot.hitsLanded))));
    return row;
  }));
  setPhase('finished');
  setTimeout(() => { if (round === r) $('result').hidden = false; }, 900);
}

function togglePlay() {
  if (!round?.started || round.match.finished) return;
  playing = !playing;
  updateHud();
}

$('restart').textContent = text.restart;
$('rematch').textContent = text.rematch;
$('follow').textContent = text.follow;
$('playPause').textContent = text.pause;
$('playPause').addEventListener('click', togglePlay);
$('restart').addEventListener('click', start);
$('rematch').addEventListener('click', start);
$('speed').addEventListener('click', () => {
  speedIndex = (speedIndex + 1) % SPEEDS.length;
  $('speed').textContent = `${SPEEDS[speedIndex]}×`;
});
$('follow').addEventListener('click', () => view.setFollowing(true));
view.onFollowChange((on) => { $('follow').hidden = on; });

let lastFrame = performance.now();
function frame(now) {
  const dt = Math.min(100, now - lastFrame);
  lastFrame = now;
  const r = round;
  if (r?.started && playing && !r.match.finished) {
    r.time += dt * SPEEDS[speedIndex];
    if (!r.busy && r.time >= STEP_MS) advance(r).catch(fail);
  }
  if (r?.match?.finished) view.stepEffects();
  view.renderFrame(dt / 1000);
  if (r?.match) {
    r.fighters.forEach(({ fighter }, i) => {
      const at = view.tagPosition(r.match.robots[i]);
      fighter.tag.hidden = !at;
      if (at) fighter.tag.style.transform = `translate(${at.x}px, ${at.y}px) translate(-50%, -100%)`;
    });
  }
  requestAnimationFrame(frame);
}

function fail(error) {
  console.error(error);
  setPhase('error');
  $('announce').textContent = text.error;
}

function start() {
  newRound().catch(fail);
}

start();
requestAnimationFrame(frame);
