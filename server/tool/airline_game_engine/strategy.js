// A model's algorithm: taking it out of its page, and running it where it can
// reach nothing. It only ever gets and gives JSON.
export const DECIDE_MS = 1000;
export const MAX_SOURCE = 200000;
const MAX_REPLY = 200000;
const MAX_MEMORY = 20000;

/// `{ name, source }` out of a submission, or null.
export function strategyIn(page) {
  const text = String(page ?? '');
  const tag = /<script\b[^>]*\bid\s*=\s*["']airline-strategy["'][^>]*>([\s\S]*?)<\/script>/i.exec(text);
  if (!tag || !tag[1].trim() || tag[1].length > MAX_SOURCE) return null;
  const name = /\bdata-name\s*=\s*"([^"]{1,60})"/i.exec(tag[0])?.[1] ?? '';
  return { name: name.trim(), source: tag[1].trim() };
}

/// The code around a strategy. Chance and the clock are taken away, because
/// the same match has to come out the same every time.
export function wrap(source) {
  const plain = source.replace(/^\s*export\s+default\s+(?=(async\s+)?function\b)/gm, '').replace(/^\s*export\s+(?=function|const|let|var|class)/gm, '').replace(/^\s*export\s*\{[^}]*\};?/gm, '');
  return `'use strict';
const __run = (function (Date, performance, setTimeout, setInterval, postMessage, self, globalThis, fetch) {
  const parse = JSON.parse, text = JSON.stringify;
  let seed = 1;
  Math.random = function () { seed = (seed * 48271) % 2147483647; return seed / 2147483647; };
  const chosen = (function () {
${plain}
;
    if (typeof decide !== 'function') throw new Error('The strategy has no function decide(state).');
    return decide;
  })();
  return function (input) {
    const state = parse(input);
    seed = state.month * 7919 + 1;
    return text(chosen(state) ?? null);
  };
})();`;
}

/// Reads what a strategy gave back.
export function readReply(reply) {
  if (typeof reply !== 'string') throw new Error('It decided nothing.');
  if (reply.length > MAX_REPLY) throw new Error('Its decision is too long.');
  const decision = JSON.parse(reply);
  if (!decision || typeof decision !== 'object' || Array.isArray(decision)) throw new Error('decide(state) has to give an object.');
  if (decision.memory !== undefined && JSON.stringify(decision.memory).length > MAX_MEMORY) throw new Error(`"memory" can hold ${MAX_MEMORY} characters.`);
  return decision;
}

/// Runs a strategy in a browser, in a Worker of its own. Agents of the same
/// strategy share [health]: after two hangs it is not asked again.
export function browserAgent(source, { timeoutMs = DECIDE_MS * 3, health = { hung: 0 } } = {}) {
  const code = `${wrap(source)}
onmessage = (e) => { let m; try { m = { ok: true, reply: __run(e.data) }; } catch (x) { m = { ok: false, error: String((x && x.message) || x).slice(0, 300) }; } postMessage(m); };`;
  const url = URL.createObjectURL(new Blob([code], { type: 'text/javascript' }));
  let worker = null;
  let broken = null;
  const stop = () => { worker?.terminate(); worker = null; };
  return {
    decide(view) {
      if (broken) return Promise.reject(new Error(broken));
      if (health.hung >= 2) return Promise.reject(new Error('It took too long to decide twice, so it was not asked again.'));
      worker ??= new Worker(url);
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => { health.hung++; stop(); reject(new Error('It took too long to decide.')); }, timeoutMs);
        worker.onmessage = ({ data }) => {
          clearTimeout(timer);
          if (!data?.ok) { reject(new Error(data?.error ?? 'It failed.')); return; }
          try { resolve(readReply(data.reply)); } catch (e) { reject(e); }
        };
        worker.onerror = (e) => { clearTimeout(timer); e.preventDefault?.(); broken = String(e.message || 'The strategy could not start.').slice(0, 300); stop(); reject(new Error(broken)); };
        worker.postMessage(JSON.stringify(view));
      });
    },
    dispose() { stop(); URL.revokeObjectURL(url); },
  };
}
