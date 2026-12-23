// Runs a contestant's ai.js next to the live arena, each in a Worker of its
// own. The page's Content-Security-Policy goes along into a blob: worker, so
// the code has no network, and a Worker has no DOM. Nothing it answers is used
// beyond the four fields of its own command.
import { AI_THINK_BUDGET_MS, SANDBOX_RAYCAST_HELPER, normalizeAiScript } from '../engine/ai_sandbox.js';

const START_TIMEOUT_MS = 4000;
// A tick that never ends can only be stopped from outside.
const HANG_TIMEOUT_MS = 1500;

const IDLE = Object.freeze({ drive: 0, turn: 0, weapon: false, guard: false });

export function aiWorkerSource(aiSource) {
  return `'use strict';
${SANDBOX_RAYCAST_HELPER}
(() => {
  const post = self.postMessage.bind(self);
  const now = performance.now.bind(performance);
  const update = (function () {
    ${normalizeAiScript(aiSource)}
  })();
  self.addEventListener('message', (event) => {
    const { id, snapshot } = event.data;
    let calls = 0;
    const read = (name) => () => { calls++; return snapshot[name]; };
    const sensors = Object.freeze({
      raycast: (dir) => { calls++; return __raycastSnapshot(snapshot, dir); },
      nearestRobot: read('nearestRobot'),
      ownHP: read('ownHP'),
      ownEnergy: read('ownEnergy'),
      contacts: read('contacts'),
      ownPosition: () => snapshot.ownPosition,
      ownForward: () => snapshot.ownForward,
      ownVelocity: () => snapshot.ownVelocity,
      time: () => snapshot.time,
      tick: () => snapshot.tick,
      arenaBounds: () => snapshot.arenaBounds,
    });
    const start = now();
    try {
      const c = update(sensors) || {};
      const elapsedMs = now() - start;
      post({ id, elapsedMs, calls, cmd: {
        drive: Number(c.drive), turn: Number(c.turn), weapon: Boolean(c.weapon), guard: Boolean(c.guard),
      } });
    } catch (e) {
      post({ id, elapsedMs: now() - start, calls, error: String((e && e.message) || e) });
    }
  });
  post({ ready: true });
})();
`;
}

export async function startAi(aiSource) {
  const url = URL.createObjectURL(new Blob([aiWorkerSource(aiSource)], { type: 'text/javascript' }));
  const worker = new Worker(url);
  let failure = null;
  let waiting = null;
  let nextId = 0;

  const stop = (reason) => {
    failure ??= reason;
    worker.terminate();
    waiting?.(null);
  };

  try {
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('ai.js did not start in time')), START_TIMEOUT_MS);
      worker.onmessage = () => { clearTimeout(timer); resolve(); };
      worker.onerror = (e) => {
        e.preventDefault();
        clearTimeout(timer);
        reject(new Error(e.message || 'ai.js could not be started'));
      };
    });
  } catch (e) {
    worker.terminate();
    throw e;
  } finally {
    URL.revokeObjectURL(url);
  }

  worker.onmessage = (event) => waiting?.(event.data);
  worker.onerror = (e) => { e.preventDefault(); stop(e.message || 'ai.js stopped'); };

  return {
    get failure() { return failure; },
    // The benchmark's rule: a tick over budget, or one that throws, idles.
    think(snapshot) {
      if (failure) return Promise.resolve({ cmd: IDLE, sensorCalls: 0 });
      const id = nextId++;
      return new Promise((resolve) => {
        const timer = setTimeout(() => stop('ai.js got stuck'), HANG_TIMEOUT_MS);
        waiting = (answer) => {
          if (answer && answer.id !== id) return;
          clearTimeout(timer);
          waiting = null;
          const late = !answer || answer.elapsedMs > AI_THINK_BUDGET_MS;
          resolve({
            cmd: late || !answer.cmd ? IDLE : answer.cmd,
            sensorCalls: Number(answer?.calls) || 0,
            late,
            error: answer?.error ? String(answer.error) : null,
          });
        };
        worker.postMessage({ id, snapshot });
      });
    },
    dispose() { stop('disposed'); },
  };
}
