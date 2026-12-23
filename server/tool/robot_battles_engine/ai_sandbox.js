// Sandboxed AI execution for Robot Battles.
// - In the browser: runs contestant ai.js inside a <iframe sandbox="allow-scripts">
//   with CSP default-src 'none'; script-src 'unsafe-inline', zero network/DOM/storage.
// - In Node.js: runs contestant ai.js inside an isolated node:vm context with
//   no globals (no fetch, fs, process, storage, DOM) and a hard 5 ms timeout.

export const AI_THINK_BUDGET_MS = 5;

const FORBIDDEN_PATTERNS = [
  { re: /\bfetch\s*\(/, reason: 'network access (fetch) is forbidden in ai.js' },
  { re: /\bXMLHttpRequest\b/, reason: 'network access (XMLHttpRequest) is forbidden in ai.js' },
  { re: /\bWebSocket\b/, reason: 'network access (WebSocket) is forbidden in ai.js' },
  { re: /\blocalStorage\b|\bsessionStorage\b|\bindexedDB\b/, reason: 'storage access is forbidden in ai.js' },
  { re: /\bdocument\b|\bwindow\b|\bparent\b|\btop\b/, reason: 'DOM/parent frame access is forbidden in ai.js' },
  { re: /\bimportScripts\b|\bWorker\b/, reason: 'worker spawning is forbidden in ai.js' },
];

export function auditAiSource(aiSource) {
  if (typeof aiSource !== 'string' || !aiSource.trim()) {
    return { ok: false, reason: 'ai.js is empty or missing.' };
  }
  for (const rule of FORBIDDEN_PATTERNS) {
    if (rule.re.test(aiSource)) {
      return { ok: false, reason: `Sandbox violation: ${rule.reason}` };
    }
  }
  return { ok: true, reason: null };
}

// Convert ES module / CommonJS variants into a uniform wrapper returning update(sensors).
export function normalizeAiScript(aiSource) {
  let code = String(aiSource);
  // Strip `export default function` -> `function update` or `__defaultExport =`
  code = code.replace(/\bexport\s+default\s+function\s+([A-Za-z_$][\w$]*)?/g, (_, name) =>
    name ? `function ${name}` : 'function update',
  );
  code = code.replace(/\bexport\s+function\s+/g, 'function ');
  code = code.replace(/\bexport\s+const\s+/g, 'const ');
  code = code.replace(/\bexport\s+let\s+/g, 'let ');
  code = code.replace(/\bexport\s+\{[^}]*\};?/g, '');
  return `
    const module = { exports: {} };
    const exports = module.exports;
    ${code}
    const __fn = typeof update === 'function'
      ? update
      : (typeof module.exports === 'function'
          ? module.exports
          : (typeof module.exports?.update === 'function' ? module.exports.update : null));
    if (typeof __fn !== 'function') {
      throw new Error('ai.js must export update(sensors)');
    }
    return __fn;
  `;
}

// Pure JS synchronous raycaster against public geometry snapshot passed to sandbox
export const SANDBOX_RAYCAST_HELPER = `
function __raycastSnapshot(snapshot, dir) {
  let dx = 0, dy = 0, dz = 1;
  if (Array.isArray(dir)) { dx = +dir[0] || 0; dy = +dir[1] || 0; dz = +dir[2] || 0; }
  else if (dir && typeof dir === 'object') { dx = +dir.x || 0; dy = +dir.y || 0; dz = +dir.z || 0; }
  const len = Math.hypot(dx, dy, dz);
  if (!(len > 1e-6)) {
    return { hit: false, distance: 30, point: snapshot.origin, normal: [0, 1, 0], kind: 'none', robotId: null, partId: null };
  }
  dx /= len; dy /= len; dz /= len;
  const ox = snapshot.origin[0], oy = snapshot.origin[1], oz = snapshot.origin[2];
  const half = snapshot.halfSize;
  const wallH = 1.6;
  let bestT = 30;
  let bestHit = null;
  function consider(t, normal, kind, robotId, partId) {
    if (t >= 0.02 && t < bestT) {
      bestT = t;
      bestHit = {
        hit: true,
        distance: t,
        point: [ox + dx * t, oy + dy * t, oz + dz * t],
        normal,
        kind,
        robotId: robotId || null,
        partId: partId || null,
      };
    }
  }
  if (dy < -1e-5) {
    const t = -oy / dy;
    if (t > 0 && t < bestT) {
      const hx = ox + dx * t, hz = oz + dz * t;
      const inPit = snapshot.hazard === 'pit' && Math.abs(hx) < 1.4 && Math.abs(hz) < 1.4;
      if (!inPit && Math.abs(hx) <= half && Math.abs(hz) <= half) {
        consider(t, [0, 1, 0], 'floor');
      }
    }
  }
  if (Math.abs(dx) > 1e-5) {
    for (const [sign, nx] of [[1, -1], [-1, 1]]) {
      const t = (sign * half - ox) / dx;
      if (t > 0 && t < bestT) {
        const hy = oy + dy * t, hz = oz + dz * t;
        if (hy >= 0 && hy <= wallH && Math.abs(hz) <= half) consider(t, [nx, 0, 0], 'wall');
      }
    }
  }
  if (Math.abs(dz) > 1e-5) {
    for (const [sign, nz] of [[1, -1], [-1, 1]]) {
      const t = (sign * half - oz) / dz;
      if (t > 0 && t < bestT) {
        const hy = oy + dy * t, hx = ox + dx * t;
        if (hy >= 0 && hy <= wallH && Math.abs(hx) <= half) consider(t, [0, 0, nz], 'wall');
      }
    }
  }
  for (const p of snapshot.colliders) {
    const rx = ox - p.pos[0], ry = oy - p.pos[1], rz = oz - p.pos[2];
    const b = rx * dx + ry * dy + rz * dz;
    const c = rx * rx + ry * ry + rz * rz - p.r * p.r;
    const disc = b * b - c;
    if (disc >= 0) {
      const t = -b - Math.sqrt(disc);
      if (t >= 0.02 && t < bestT) {
        const hx = ox + dx * t - p.pos[0], hy = oy + dy * t - p.pos[1], hz = oz + dz * t - p.pos[2];
        const nl = Math.hypot(hx, hy, hz) || 1;
        consider(t, [hx / nl, hy / nl, hz / nl], 'robot', p.robotId, p.partId);
      }
    }
  }
  return bestHit || { hit: false, distance: 30, point: [ox + dx * 30, oy + dy * 30, oz + dz * 30], normal: [0, 1, 0], kind: 'none', robotId: null, partId: null };
}
`;

export async function createNodeAiSandbox(aiSource, options = {}) {
  const audit = auditAiSource(aiSource);
  if (!audit.ok) {
    throw new Error(audit.reason);
  }
  const vm = await import('node:vm');
  const wrapped = `
    'use strict';
    ${SANDBOX_RAYCAST_HELPER}
    const __update = (function() {
      ${normalizeAiScript(aiSource)}
    })();
    function __runTick(snapshot) {
      let __sensorCalls = 0;
      const sensors = Object.freeze({
        raycast: (dir) => { __sensorCalls++; return __raycastSnapshot(snapshot, dir); },
        nearestRobot: () => { __sensorCalls++; return snapshot.nearestRobot; },
        ownHP: () => { __sensorCalls++; return snapshot.ownHP; },
        ownEnergy: () => { __sensorCalls++; return snapshot.ownEnergy; },
        contacts: () => { __sensorCalls++; return snapshot.contacts; },
        ownPosition: () => snapshot.ownPosition,
        ownForward: () => snapshot.ownForward,
        ownVelocity: () => snapshot.ownVelocity,
        time: () => snapshot.time,
        tick: () => snapshot.tick,
        arenaBounds: () => snapshot.arenaBounds,
      });
      const __t0 = __now();
      const cmd = __update(sensors);
      const __elapsed = __now() - __t0;
      return { cmd, sensorCalls: __sensorCalls, elapsedMs: __elapsed };
    }
  `;

  // Frozen isolated context: no process, require, fetch, fs, storage, DOM, or timers
  const sandbox = Object.create(null);
  sandbox.__now = () => performance.now();
  sandbox.Math = Math;
  sandbox.Number = Number;
  sandbox.String = String;
  sandbox.Boolean = Boolean;
  sandbox.Array = Array;
  sandbox.Object = Object;
  sandbox.JSON = JSON;
  sandbox.Infinity = Infinity;
  sandbox.NaN = NaN;
  sandbox.isFinite = Number.isFinite;
  sandbox.isNaN = Number.isNaN;

  const context = vm.createContext(sandbox, {
    codeGeneration: { strings: false, wasm: false },
  });
  const script = new vm.Script(wrapped, { filename: 'ai.js' });
  const tickScript = new vm.Script('__runTick(__snap)', { filename: 'ai_tick.js' });
  const timeoutMs = options.timeoutMs ?? AI_THINK_BUDGET_MS;
  script.runInContext(context, { timeout: 200 });

  return {
    type: 'node-vm',
    runTick(snapshot) {
      sandbox.__snap = snapshot;
      try {
        const res = tickScript.runInContext(context, {
          timeout: timeoutMs,
        });
        const elapsedMs = res?.elapsedMs ?? 0;
        if (elapsedMs > timeoutMs) {
          return { timedOut: true, elapsedMs, sensorCalls: 0, cmd: { drive: 0, turn: 0, weapon: false, guard: false } };
        }
        return { timedOut: false, elapsedMs, sensorCalls: res?.sensorCalls ?? 0, cmd: res?.cmd };
      } catch (err) {
        const isTimeout = /timed out/i.test(String(err?.message ?? err));
        return {
          timedOut: isTimeout,
          error: isTimeout ? null : String(err?.message ?? err),
          elapsedMs: isTimeout ? timeoutMs : 0,
          cmd: { drive: 0, turn: 0, weapon: false, guard: false },
        };
      } finally {
        sandbox.__snap = null;
      }
    },
    dispose() {},
  };
}

// Browser sandboxed <iframe sandbox="allow-scripts"> with strict CSP and MessageChannel.
export async function createIframeAiSandbox(aiSource, options = {}) {
  const audit = auditAiSource(aiSource);
  if (!audit.ok) {
    throw new Error(audit.reason);
  }
  if (typeof document === 'undefined') {
    throw new Error('createIframeAiSandbox requires a browser DOM');
  }

  const iframe = document.createElement('iframe');
  iframe.setAttribute('sandbox', 'allow-scripts');
  iframe.style.display = 'none';

  const safeBody = normalizeAiScript(aiSource).replace(/<\/script/gi, '<\\/script');
  const srcdoc = `<!doctype html><html><head>
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; connect-src 'none'; img-src 'none';">
</head><body><script>
'use strict';
(function() {
  const blocked = ['fetch','XMLHttpRequest','WebSocket','EventSource','localStorage','sessionStorage','indexedDB','caches','Worker','SharedWorker'];
  for (const k of blocked) {
    try { Object.defineProperty(window, k, { get() { throw new Error(k + ' is blocked in sandbox'); } }); } catch (_) {}
  }
  ${SANDBOX_RAYCAST_HELPER}
  let __update = null;
  let __initError = null;
  try {
    const fn = new Function(${JSON.stringify(safeBody)});
    __update = fn();
  } catch (e) {
    __initError = String(e && e.message || e);
  }
  window.addEventListener('message', (ev) => {
    const msg = ev.data;
    if (!msg || msg.type !== 'tick') return;
    const port = ev.ports && ev.ports[0];
    if (!port) return;
    if (__initError || typeof __update !== 'function') {
      port.postMessage({ ok: false, error: __initError || 'Missing update()' });
      return;
    }
    const snapshot = msg.snapshot;
    const sensors = Object.freeze({
      raycast: (dir) => __raycastSnapshot(snapshot, dir),
      nearestRobot: () => snapshot.nearestRobot,
      ownHP: () => snapshot.ownHP,
      ownEnergy: () => snapshot.ownEnergy,
      contacts: () => snapshot.contacts,
      ownPosition: () => snapshot.ownPosition,
      ownForward: () => snapshot.ownForward,
      ownVelocity: () => snapshot.ownVelocity,
      time: () => snapshot.time,
      tick: () => snapshot.tick,
      arenaBounds: () => snapshot.arenaBounds,
    });
    const t0 = performance.now();
    try {
      const cmd = __update(sensors);
      const elapsedMs = performance.now() - t0;
      port.postMessage({ ok: true, cmd, elapsedMs });
    } catch (e) {
      port.postMessage({ ok: false, error: String(e && e.message || e), elapsedMs: performance.now() - t0 });
    }
  });
  window.parent.postMessage({ type: 'robot-ai-ready', error: __initError }, '*');
})();
</script></body></html>`;

  await new Promise((resolve, reject) => {
    const onReady = (ev) => {
      if (ev.source === iframe.contentWindow && ev.data?.type === 'robot-ai-ready') {
        window.removeEventListener('message', onReady);
        if (ev.data.error) reject(new Error(ev.data.error));
        else resolve();
      }
    };
    window.addEventListener('message', onReady);
    iframe.srcdoc = srcdoc;
    document.body.appendChild(iframe);
  });

  const budgetMs = options.timeoutMs ?? AI_THINK_BUDGET_MS;
  return {
    type: 'iframe',
    runTickAsync(snapshot) {
      return new Promise((resolve) => {
        const ch = new MessageChannel();
        let settled = false;
        const timer = setTimeout(() => {
          if (settled) return;
          settled = true;
          resolve({ timedOut: true, elapsedMs: budgetMs + 0.1, cmd: { drive: 0, turn: 0, weapon: false, guard: false } });
        }, Math.max(budgetMs, 10));
        ch.port1.onmessage = (ev) => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          const data = ev.data ?? {};
          const elapsedMs = data.elapsedMs ?? 0;
          if (elapsedMs > budgetMs) {
            resolve({ timedOut: true, elapsedMs, cmd: { drive: 0, turn: 0, weapon: false, guard: false } });
          } else {
            resolve({ timedOut: false, elapsedMs, error: data.error ?? null, cmd: data.cmd });
          }
        };
        iframe.contentWindow.postMessage({ type: 'tick', snapshot }, '*', [ch.port2]);
      });
    },
    dispose() {
      iframe.remove();
    },
  };
}
