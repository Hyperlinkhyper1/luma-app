import { createMatch, stepMatch, summarizeMatch, MATCH_TIME_LIMIT_S } from './engine/match.js';
import { createMeleeReferenceRobot, createRangedReferenceRobot } from './engine/reference_robots.js';
import { createArenaRenderer } from './viewer/arena_renderer.js';

const stage = document.getElementById('stage');
const hazardSelect = document.getElementById('hazardSelect');
const robotCountSelect = document.getElementById('robotCountSelect');
const seedInput = document.getElementById('seedInput');
const cameraToggle = document.getElementById('cameraToggle');
const playPauseBtn = document.getElementById('playPauseBtn');
const stepBtn = document.getElementById('stepBtn');
const speedBtn = document.getElementById('speedBtn');
const restartBtn = document.getElementById('restartBtn');
const resultRestartBtn = document.getElementById('resultRestartBtn');
const matchTimer = document.getElementById('matchTimer');
const matchStateBadge = document.getElementById('matchStateBadge');
const rosterPanel = document.getElementById('rosterPanel');
const resultBanner = document.getElementById('resultBanner');
const resultTitle = document.getElementById('resultTitle');
const resultSub = document.getElementById('resultSub');

const renderer = createArenaRenderer(stage);
window.addEventListener('resize', () => renderer.resize());

const SPEEDS = [1, 2, 4];
let speedIndex = 0;
let playing = true;
let cameraMode = 'fixed';
let match = null;
let accumulatorMs = 0;
let lastFrameMs = performance.now();

const COLORS = ['#ef6b48', '#38bdf8', '#22c55e', '#f59e0b', '#a855f7', '#ec4899'];

function buildLineup(count) {
  const robots = [];
  for (let i = 0; i < count; i++) {
    const spec = i % 2 === 0
      ? createMeleeReferenceRobot(`melee_${i + 1}`)
      : createRangedReferenceRobot(`ranged_${i + 1}`);
    spec.color = COLORS[i % COLORS.length];
    spec.name = `${spec.name} #${i + 1}`;
    robots.push(spec);
  }
  return robots;
}

function startNewMatch() {
  const count = Math.max(2, Math.min(6, Number(robotCountSelect.value) || 2));
  const hazard = hazardSelect.value;
  const seed = Number(seedInput.value) || 42;

  match = createMatch({ seed, hazard, robots: buildLineup(count) });
  renderer.buildArena(hazard, count);
  renderer.syncMatchRobots(match);
  renderer.update(match);
  resultBanner.hidden = true;
  playing = true;
  playPauseBtn.textContent = 'Pause';
  accumulatorMs = 0;
  updateHud();
}

function updateHud() {
  const s = summarizeMatch(match);
  matchTimer.textContent = `${s.durationS.toFixed(1)}s / ${MATCH_TIME_LIMIT_S.toFixed(1)}s`;
  matchStateBadge.textContent = s.finished
    ? (s.resultType === 'draw' ? 'Draw' : `${s.resultType.toUpperCase()}`)
    : (playing ? 'Live' : 'Paused');

  rosterPanel.innerHTML = s.robots
    .map((r) => {
      const hpPct = Math.max(0, Math.min(100, (r.hp / Math.max(1, r.maxHp)) * 100));
      const enPct = Math.max(0, Math.min(100, (r.energy / 1000) * 100));
      const raw = match.robots.find((mr) => mr.id === r.id);
      const status = !r.alive
        ? `KO (${r.koReason})`
        : (raw?.guarding ? 'guard' : (raw?.activeClip ?? 'idle'));
      return `
        <div class="robot-card ${r.alive ? '' : 'dead'}">
          <div class="robot-head">
            <span><i class="swatch" style="background:${raw?.color ?? '#38bdf8'}"></i>${r.name}</span>
            <span>${Math.ceil(r.hp)} / ${r.maxHp}</span>
          </div>
          <div class="bar hp"><i style="width:${hpPct.toFixed(1)}%"></i></div>
          <div class="bar en"><i style="width:${enPct.toFixed(1)}%"></i></div>
          <div class="robot-meta">
            <span>Energy ${Math.round(r.energy)}</span>
            <span>${status}</span>
          </div>
        </div>
      `;
    })
    .join('');

  if (s.finished) {
    resultBanner.hidden = false;
    if (s.winnerId) {
      const winRobot = s.robots.find((r) => r.id === s.winnerId);
      resultTitle.textContent = `${winRobot?.name ?? s.winnerId} Wins!`;
      resultSub.textContent = `${s.resultType.toUpperCase()} at ${s.durationS.toFixed(1)}s · Hash 0x${s.stateHash.toString(16)}`;
    } else {
      resultTitle.textContent = 'Match Draw';
      resultSub.textContent = `Equal HP at ${s.durationS.toFixed(1)}s · Hash 0x${s.stateHash.toString(16)}`;
    }
  }
}

cameraToggle.addEventListener('click', () => {
  cameraMode = cameraMode === 'fixed' ? 'orbit' : 'fixed';
  renderer.setCameraMode(cameraMode);
  cameraToggle.textContent = `Camera: ${cameraMode === 'fixed' ? 'Fixed' : 'Orbit'}`;
});

playPauseBtn.addEventListener('click', () => {
  if (match?.finished) return;
  playing = !playing;
  playPauseBtn.textContent = playing ? 'Pause' : 'Play';
  updateHud();
});

stepBtn.addEventListener('click', () => {
  if (!match || match.finished) return;
  playing = false;
  playPauseBtn.textContent = 'Play';
  stepMatch(match);
  renderer.update(match);
  updateHud();
});

speedBtn.addEventListener('click', () => {
  speedIndex = (speedIndex + 1) % SPEEDS.length;
  speedBtn.textContent = `${SPEEDS[speedIndex]}x`;
});

restartBtn.addEventListener('click', startNewMatch);
resultRestartBtn.addEventListener('click', startNewMatch);
hazardSelect.addEventListener('change', startNewMatch);
robotCountSelect.addEventListener('change', startNewMatch);

function frame(nowMs) {
  const dtMs = Math.min(100, nowMs - lastFrameMs);
  lastFrameMs = nowMs;

  if (playing && match && !match.finished) {
    accumulatorMs += dtMs * SPEEDS[speedIndex];
    const stepMs = 1000 / 60;
    let steps = 0;
    while (accumulatorMs >= stepMs && !match.finished && steps < 12) {
      stepMatch(match);
      renderer.update(match);
      accumulatorMs -= stepMs;
      steps++;
    }
    if (steps > 0) updateHud();
  }

  renderer.renderFrame();
  requestAnimationFrame(frame);
}

startNewMatch();
requestAnimationFrame(frame);
