import { spawn } from 'node:child_process';
import fsSync from 'node:fs';
import fs from 'node:fs/promises';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { renderFilm, renderImage, validateFilm, validateImage } from './film_render.mjs';
import { NoWebGlError, launchRenderBrowser } from './render_browser.mjs';
import { lookAtScene, validateSteps } from './scene_look.mjs';

const toolDir = path.dirname(fileURLToPath(import.meta.url));
const maxBody = 128 * 1024 * 1024;
const pngSignature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

export class SceneRenderError extends Error {}

export function validateScene(value) {
  if (!value || !/^[a-z0-9_-]{1,160}$/.test(value.id) || !/^[a-z0-9_]{1,80}$/.test(value.kind)) {
    throw new Error('Invalid scene identity.');
  }
  if (typeof value.scene !== 'string' || !/^[A-Za-z0-9+/]*={0,2}$/.test(value.scene) || value.scene.length === 0 || value.scene.length % 4 !== 0) {
    throw new Error('Invalid scene bytes.');
  }
  const scene = Buffer.from(value.scene, 'base64');
  if (scene.length > 96 * 1024 * 1024) throw new Error('Scene exceeds renderer request limit.');
  let framing = null;
  if (value.framing != null) {
    const keys = ['px', 'py', 'pz', 'qx', 'qy', 'qz', 'qw'];
    if (!keys.every((k) => Number.isFinite(value.framing[k]))) throw new Error('Invalid framing.');
    for (const key of ['fov', 'zoom']) {
      if (value.framing[key] != null) {
        if (!Number.isFinite(value.framing[key])) throw new Error('Invalid framing.');
        keys.push(key);
      }
    }
    framing = Object.fromEntries(keys.map((k) => [k, value.framing[k]]));
  }
  return { id: value.id, kind: value.kind, scene, framing };
}

// Puppeteer starts Chromium detached, in a process group of its own, so
// killing the render script's group never reached the browser. Orphaned to
// the container's init, it kept animating its scene on SwiftShader at most
// of a core with nothing left to screenshot it. Kills therefore walk the
// whole process tree, read from /proc.
export function processTable(procDir = '/proc') {
  const table = new Map();
  let names = [];
  try { names = fsSync.readdirSync(procDir); } catch { return table; }
  for (const name of names) {
    if (!/^\d+$/.test(name)) continue;
    try {
      const stat = fsSync.readFileSync(path.join(procDir, name, 'stat'), 'utf8');
      const ppid = Number(stat.slice(stat.lastIndexOf(')') + 2).split(' ')[1]);
      if (Number.isInteger(ppid)) table.set(Number(name), ppid);
    } catch { /* Exited meanwhile. */ }
  }
  return table;
}

export function descendants(table, root) {
  const found = [];
  const queue = [root];
  while (queue.length > 0) {
    const parent = queue.shift();
    for (const [pid, ppid] of table) {
      if (ppid === parent && !found.includes(pid)) {
        found.push(pid);
        queue.push(pid);
      }
    }
  }
  return found;
}

const killQuietly = (pid) => {
  try { process.kill(pid, 'SIGKILL'); } catch { /* Already exited. */ }
};

// Kills whatever hangs off the container's init besides this service: in
// the renderer container that is only ever a browser some render left
// behind, along with its GPU, renderer and crashpad children.
export function reapOrphans({ table = processTable(), self = process.pid } = {}) {
  const orphans = [...table].filter(([pid, ppid]) => ppid === 1 && pid !== self).map(([pid]) => pid);
  for (const pid of orphans) {
    for (const p of [...descendants(table, pid).reverse(), pid]) killQuietly(p);
  }
  return orphans;
}

// The WebGL backend the last render settled on. Finding it means launching
// Chromium once per candidate (up to three on a host whose GPU is mapped in
// but unusable), so later renders try that one first.
let knownBackend = null;

// What a render script or browser started here gets as its environment:
// nothing of the service's own, and a config and cache under [scratch].
const isolatedEnv = (scratch) => ({
  PATH: process.platform === 'win32' ? process.env.PATH : '/usr/local/bin:/usr/bin:/bin',
  ...(process.platform === 'win32' ? { SystemRoot: process.env.SystemRoot } : {}),
  HOME: os.tmpdir(), TMPDIR: os.tmpdir(), TEMP: os.tmpdir(), TMP: os.tmpdir(),
  XDG_CONFIG_HOME: path.join(scratch, 'config'), XDG_CACHE_HOME: path.join(scratch, 'cache'),
});

// Kills [pid] and everything under it. Chromium starts detached, in a
// process group of its own, so killing a parent never reaches it.
function killTree(pid) {
  if (!pid) return;
  if (process.platform !== 'linux') {
    killQuietly(pid);
    return;
  }
  const tree = descendants(processTable(), pid);
  try { process.kill(-pid, 'SIGKILL'); } catch { /* Already exited. */ }
  killQuietly(pid);
  for (const p of tree) killQuietly(p);
}

// A cold Chromium plus its WebGL probe costs seconds before a scene even
// loads, on every render. The service keeps finished browsers warm instead
// and hands one to the next render, which runs each scene in an incognito
// context of its own. A browser goes back only when its render ended
// cleanly; one that was killed, crashed or timed out is closed, as is one
// that has served [maxRenders] scenes or sat unused for [idleMs]. The
// render slots bound how many are ever out at once.
export function createBrowserPool({ launch, maxRenders = 25, idleMs = 5 * 60 * 1000 } = {}) {
  const idle = [];
  const close = (entry) => {
    clearTimeout(entry.timer);
    return Promise.resolve(entry.close()).catch(() => {});
  };
  return {
    get idle() { return idle.length; },
    async take() {
      while (idle.length > 0) {
        const entry = idle.pop();
        clearTimeout(entry.timer);
        if (entry.browser.connected) return entry;
        await close(entry);
      }
      return { ...(await launch()), renders: 0 };
    },
    give(entry, healthy) {
      entry.renders++;
      if (!healthy || !entry.browser.connected || entry.renders >= maxRenders) {
        void close(entry);
        return;
      }
      entry.timer = setTimeout(() => {
        const i = idle.indexOf(entry);
        if (i >= 0) idle.splice(i, 1);
        void close(entry);
      }, idleMs);
      entry.timer.unref?.();
      idle.push(entry);
    },
    async closeAll() {
      await Promise.all(idle.splice(0).map(close));
    },
  };
}

export async function launchWarmBrowser() {
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_browser_'));
  try {
    const started = await launchRenderBrowser({
      chromium: process.env.LUMA_CHROMIUM_BIN ?? '/usr/bin/chromium',
      preferred: knownBackend,
      env: isolatedEnv(scratch),
    });
    knownBackend = started.backend.key;
    const pid = started.browser.process()?.pid;
    // Banner renders must never slow down the machine; the browser's own
    // renderer processes inherit this.
    try { os.setPriority(pid, os.constants.priority.PRIORITY_LOW); } catch { /* Not permitted here. */ }
    return {
      browser: started.browser,
      label: `${started.backend.name} · ${started.gl}`,
      close: async () => {
        await Promise.race([started.browser.close().catch(() => {}),
          new Promise((r) => setTimeout(r, 10000).unref())]);
        killTree(pid);
        await fs.rm(scratch, { recursive: true, force: true });
      },
    };
  } catch (e) {
    if (e instanceof NoWebGlError) knownBackend = null;
    await fs.rm(scratch, { recursive: true, force: true });
    throw e;
  }
}

let sharedPool;

// The service's warm browsers; null when LUMA_RENDERER_WARM_BROWSERS=0
// asks for a cold browser per render, as before.
export function renderBrowserPool() {
  if (process.env.LUMA_RENDERER_WARM_BROWSERS === '0') return null;
  return (sharedPool ??= createBrowserPool({ launch: launchWarmBrowser }));
}

export async function closeRenderBrowsers() {
  await sharedPool?.closeAll();
}

export async function renderWithProcess(scene, signal, { pool = renderBrowserPool() } = {}) {
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_renderer_'));
  let child;
  const kill = () => killTree(child?.pid);
  // Killed before it finished on its own: whatever it had open in a warm
  // browser is still running there, so that browser is not reused.
  let cut = false;
  const stop = () => { cut = true; kill(); };
  const timeout = setTimeout(stop, 9 * 60 * 1000);
  let warm = null;
  let clean = false;
  try {
    if (pool) {
      // Without one (no WebGL, a launch that failed) the render script
      // launches its own and reports why, as it always did.
      warm = await pool.take().catch((e) => {
        console.error(`No warm browser for ${scene.id}: ${String(e).split('\n')[0]}`);
        return null;
      });
    }
    await fs.mkdir(path.join(scratch, 'scenes'));
    await fs.writeFile(path.join(scratch, 'scenes', `${scene.id}.${['cathedral', 'asset_blender'].includes(scene.kind) ? 'glb' : 'html'}`), scene.scene);
    await fs.writeFile(path.join(scratch, 'manifest.json'), JSON.stringify({ benchmarks: [{ id: scene.id, kind: scene.kind }] }));
    if (scene.framing) {
      await fs.mkdir(path.join(scratch, 'framing'));
      await fs.writeFile(path.join(scratch, 'framing', `${scene.id}.json`), JSON.stringify(scene.framing));
    }
    child = spawn(process.execPath, [path.join(toolDir, 'render_previews.mjs'), '--root', scratch,
      '--out', path.join(scratch, 'previews'), '--ids', scene.id, '--jobs', '1',
      ...(warm
        ? ['--browser-ws', warm.browser.wsEndpoint()]
        : ['--chromium-bin', process.env.LUMA_CHROMIUM_BIN ?? '/usr/bin/chromium',
          ...(knownBackend ? ['--backend', knownBackend] : [])]),
      ...(process.env.LUMA_PREVIEW_MAX_FPS ? ['--max-fps', process.env.LUMA_PREVIEW_MAX_FPS] : [])], {
      detached: process.platform === 'linux',
      env: isolatedEnv(scratch),
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let output = '';
    const capture = (chunk) => { output = (output + chunk.toString('utf8')).slice(-32000); };
    child.stdout.on('data', capture);
    child.stderr.on('data', capture);
    signal.addEventListener('abort', stop, { once: true });
    if (signal.aborted) stop();
    const code = await new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('close', resolve);
    });
    clean = code === 0 && !cut && !signal.aborted;
    if (signal.aborted) throw new Error('Render cancelled.');
    knownBackend = /^BACKEND ([a-z0-9-]+)$/m.exec(output)?.[1] ?? knownBackend;
    if (code === 3) knownBackend = null;
    if (code !== 0 || !output.split(/\r?\n/).some((line) => line === `OK   ${scene.id}`)) {
      console.error(`Render of ${scene.id} exited with ${code}:\n${output.slice(-8000)}`);
      throw new SceneRenderError(output.split(/\r?\n/).find((line) => line.startsWith(`FAIL ${scene.id}:`)) ?? 'Renderer failed.');
    }
    const png = await fs.readFile(path.join(scratch, 'previews', `${scene.id}.png`));
    return { png, backend: /^RENDERER (.+)$/m.exec(output)?.[1] ?? warm?.label ?? 'isolated Chromium',
      detail: output.split(/\r?\n/).filter((line) => line.startsWith(`NOTE ${scene.id} `))
        .map((line) => line.slice(`NOTE ${scene.id} `.length)).filter((line) => !line.startsWith('source:')).join(' · ') };
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', stop);
    kill();
    if (warm) pool.give(warm, clean);
    await fs.rm(scratch, { recursive: true, force: true });
  }
}

// A tool benchmark's film: its scenes as stills, or the whole thing as MP4.
// A browser that drew one is closed after it when anything went wrong: code
// stuck in a loop keeps its page busy for good.
export async function renderFilmWithBrowser(film, signal, { pool = renderBrowserPool() } = {}) {
  const warm = pool ? await pool.take() : await launchWarmBrowser();
  let clean = false;
  try {
    const result = await renderFilm(film, { browser: warm.browser, signal });
    clean = !signal.aborted && result.errors.length === 0;
    return result;
  } finally {
    if (pool) pool.give(warm, clean); else await warm.close();
  }
}

export async function renderImageWithBrowser(image, signal, { pool = renderBrowserPool() } = {}) {
  const warm = pool ? await pool.take() : await launchWarmBrowser();
  let clean = false;
  try {
    const result = await renderImage(image, { browser: warm.browser, signal });
    clean = !signal.aborted && !result.error;
    return result;
  } finally {
    if (pool) pool.give(warm, clean); else await warm.close();
  }
}

// One look of the benchmark judge at a scene. Its page is a model's own code,
// so a browser that lost one is closed rather than reused.
export async function lookWithBrowser(scene, steps, signal, { pool = renderBrowserPool(), timeoutMs } = {}) {
  const warm = pool ? await pool.take() : await launchWarmBrowser();
  let clean = false;
  try {
    const result = await lookAtScene(scene, steps, { browser: warm.browser, signal, timeoutMs });
    clean = !signal.aborted && !result.cut;
    return result;
  } catch (e) {
    const why = String(e?.message ?? e).split('\n')[0];
    throw new SceneRenderError(why === 'The scene stopped answering.' && warm.label?.startsWith('software')
      ? `${why} The renderer has no GPU, so scenes are drawn on the CPU; see LUMA_RENDERER_RENDER_GID.` : why);
  } finally {
    if (pool) pool.give(warm, clean); else await warm.close();
  }
}

const safeHeader = (text) => String(text ?? '').replace(/[^\x20-\x7e]/g, ' ').slice(0, 1000);

// Runs one Luau bundle under lute: the Fishing Waters fish editor's model
// previews, built from AI-written species files. Lives here rather than in the
// main server for the same reason AI HTML does — this container holds no data
// or credentials and has no route out.
export async function runLuauWithProcess(source, signal, { lute = process.env.LUMA_LUTE_BIN ?? 'lute', timeoutMs = 90000 } = {}) {
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_luau_'));
  let child;
  const kill = () => { try { child?.kill('SIGKILL'); } catch { /* Already exited. */ } };
  const timeout = setTimeout(kill, timeoutMs);
  try {
    await fs.writeFile(path.join(scratch, 'bundle.luau'), source);
    child = spawn(lute, ['run', 'bundle.luau'], {
      cwd: scratch,
      env: { PATH: process.platform === 'win32' ? process.env.PATH : '/usr/local/bin:/usr/bin:/bin',
        ...(process.platform === 'win32' ? { SystemRoot: process.env.SystemRoot } : {}),
        HOME: scratch, TMPDIR: scratch },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    const out = [];
    let outLength = 0;
    let err = '';
    child.stdout.on('data', (chunk) => {
      outLength += chunk.length;
      if (outLength > maxBody) kill(); else out.push(chunk);
    });
    child.stderr.on('data', (chunk) => { err = (err + chunk.toString('utf8')).slice(-32000); });
    signal.addEventListener('abort', kill, { once: true });
    if (signal.aborted) kill();
    const code = await new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('close', (exit, killed) => resolve(killed ? -1 : exit));
    });
    if (signal.aborted) throw new Error('Run cancelled.');
    return { code, stdout: Buffer.concat(out).toString('utf8'), stderr: outLength > maxBody ? 'Output too large.' : err };
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', kill);
    kill();
    await fs.rm(scratch, { recursive: true, force: true });
  }
}

// Scores one Robot Battles submission. Its ai.js is a model's code, and
// node:vm is no security boundary, so it runs in here like the Luau does.
// `error` is what is wrong with the submission.
export async function runRobotBattles(submission, signal, { timeoutMs = 3 * 60 * 1000 } = {}) {
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_robots_'));
  let child;
  let timedOut = false;
  const kill = () => { try { child?.kill('SIGKILL'); } catch { /* Already exited. */ } };
  const timeout = setTimeout(() => { timedOut = true; kill(); }, timeoutMs);
  try {
    child = spawn(process.execPath, ['--max-old-space-size=512', path.join(toolDir, 'robot_battles_eval.mjs')], {
      cwd: scratch, env: isolatedEnv(scratch), stdio: ['pipe', 'pipe', 'pipe'],
    });
    const out = [];
    let outLength = 0;
    let err = '';
    child.stdout.on('data', (chunk) => {
      outLength += chunk.length;
      if (outLength > maxBody) kill(); else out.push(chunk);
    });
    child.stderr.on('data', (chunk) => { err = (err + chunk.toString('utf8')).slice(-32000); });
    child.stdin.on('error', () => { /* It ended before reading everything. */ });
    const closed = new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('close', resolve);
    });
    signal.addEventListener('abort', kill, { once: true });
    if (signal.aborted) kill();
    child.stdin.end(submission);
    const code = await closed;
    if (signal.aborted) throw new Error('Run cancelled.');
    if (timedOut) return { error: 'The battles did not finish in time.' };
    if (code !== 0) return { error: err.trim().slice(0, 1000) || 'Robot Battles evaluation failed.' };
    return { result: JSON.parse(Buffer.concat(out).toString('utf8')) };
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', kill);
    kill();
    await fs.rm(scratch, { recursive: true, force: true });
  }
}

// One request of the airline game (see airline_game_eval.mjs). An algorithm in
// it is a model's code, so it gets a process of its own like a robot's AI.
export async function runAirlineGame(request, signal, { timeoutMs = 4 * 60 * 1000 } = {}) {
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_airline_'));
  let child;
  let timedOut = false;
  const kill = () => { try { child?.kill('SIGKILL'); } catch { /* Already exited. */ } };
  const timeout = setTimeout(() => { timedOut = true; kill(); }, timeoutMs);
  try {
    child = spawn(process.execPath, ['--max-old-space-size=512', path.join(toolDir, 'airline_game_eval.mjs')], {
      cwd: scratch, env: isolatedEnv(scratch), stdio: ['pipe', 'pipe', 'pipe'],
    });
    const out = [];
    let outLength = 0;
    let err = '';
    child.stdout.on('data', (chunk) => {
      outLength += chunk.length;
      if (outLength > maxBody) kill(); else out.push(chunk);
    });
    child.stderr.on('data', (chunk) => { err = (err + chunk.toString('utf8')).slice(-8000); });
    child.stdin.on('error', () => { /* It ended before reading everything. */ });
    const closed = new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('close', resolve);
    });
    signal.addEventListener('abort', kill, { once: true });
    if (signal.aborted) kill();
    child.stdin.end(JSON.stringify(request));
    const code = await closed;
    if (signal.aborted) throw new Error('Run cancelled.');
    if (timedOut) return { error: 'The airline game did not finish in time.' };
    if (code !== 0) return { error: err.trim().slice(0, 1000) || 'The airline game failed.' };
    return { result: JSON.parse(Buffer.concat(out).toString('utf8')) };
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', kill);
    kill();
    await fs.rm(scratch, { recursive: true, force: true });
  }
}

// A match report as a PDF on A4. The page is luma's own, but holds what models
// wrote, so its scripts stay off.
export async function printWithBrowser(html, signal, { pool = renderBrowserPool() } = {}) {
  const warm = pool ? await pool.take() : await launchWarmBrowser();
  let clean = false;
  let context;
  const stop = () => { void context?.close().catch(() => {}); };
  signal.addEventListener('abort', stop, { once: true });
  try {
    context = await warm.browser.createBrowserContext();
    const page = await context.newPage();
    await page.setJavaScriptEnabled(false);
    await page.setContent(html, { waitUntil: 'load', timeout: 30000 });
    const pdf = await page.pdf({
      format: 'A4', printBackground: true, timeout: 60000, displayHeaderFooter: true, headerTemplate: '<span></span>',
      footerTemplate: '<div style="width:100%;padding:0 15mm;font:8px sans-serif;color:#666;text-align:right"><span class="pageNumber"></span></div>',
      margin: { top: '16mm', bottom: '16mm', left: '15mm', right: '15mm' },
    });
    clean = !signal.aborted;
    return Buffer.from(pdf);
  } finally {
    signal.removeEventListener('abort', stop);
    await context?.close().catch(() => {});
    if (pool) pool.give(warm, clean); else await warm.close();
  }
}

// Every render is a Chromium of its own, and on SwiftShader each one takes
// most of a core for a minute or more; the server's workers and banner
// repairs together can ask for many at once. Renders past `renderSlots` wait
// their turn instead of all running side by side.
export function defaultRenderSlots(env = process.env, cpus = os.availableParallelism?.() ?? os.cpus().length) {
  const set = Number.parseInt(env.LUMA_RENDERER_CONCURRENCY ?? '', 10);
  if (Number.isInteger(set) && set > 0) return set;
  return Math.max(1, Math.min(2, Math.floor(cpus / 2)));
}

export function createSlots(size) {
  let free = size;
  const waiting = [];
  return {
    get waiting() { return waiting.length; },
    // `first` is for short jobs a model's run is waiting on: they go ahead of
    // the scenes and films in the queue, in their own order.
    async acquire(signal, { first = false } = {}) {
      if (free > 0) { free--; return; }
      await new Promise((resolve, reject) => {
        const entry = { resolve, reject, first };
        const behind = first ? waiting.findIndex((w) => !w.first) : -1;
        waiting.splice(behind < 0 ? waiting.length : behind, 0, entry);
        signal?.addEventListener('abort', () => {
          const i = waiting.indexOf(entry);
          if (i >= 0) { waiting.splice(i, 1); reject(new Error('Render cancelled.')); }
        }, { once: true });
      });
    },
    release() {
      const next = waiting.shift();
      if (next) next.resolve(); else free++;
    },
  };
}

export function createRendererServer({ render = renderWithProcess, runLuau = runLuauWithProcess, film = renderFilmWithBrowser, image = renderImageWithBrowser, robots = runRobotBattles, airline = runAirlineGame, print = printWithBrowser, look = lookWithBrowser, maxJobs = 12,
  renderSlots = defaultRenderSlots() } = {}) {
  let active = 0;
  const slots = createSlots(renderSlots);
  const server = http.createServer(async (request, response) => {
    if (request.method === 'GET' && request.url === '/health') {
      response.writeHead(200, { 'Content-Type': 'text/plain' }).end('ok');
      return;
    }
    const luau = request.url === '/luau';
    if (request.method !== 'POST' || !['/render', '/film', '/image', '/look', '/luau', '/robot-battles', '/airline-game', '/airline-pdf'].includes(request.url)) {
      response.writeHead(404).end();
      return;
    }
    if (request.headers['content-type']?.split(';')[0] !== 'application/json') {
      response.writeHead(415).end();
      return;
    }
    if (active >= maxJobs) { response.writeHead(503).end('Renderer busy.'); return; }
    active++;
    const controller = new AbortController();
    response.once('close', () => { if (!response.writableFinished) controller.abort(); });
    try {
      const chunks = [];
      let length = 0;
      for await (const chunk of request) {
        length += chunk.length;
        if (length > maxBody) { response.writeHead(413).end(); return; }
        chunks.push(chunk);
      }
      if (luau) {
        let source;
        try { source = JSON.parse(Buffer.concat(chunks).toString('utf8')).source; } catch { /* Checked below. */ }
        if (typeof source !== 'string' || source.length === 0 || source.length > 16 * 1024 * 1024) {
          response.writeHead(400).end('Invalid Luau request.');
          return;
        }
        const result = await runLuau(source, controller.signal);
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      if (request.url === '/robot-battles') {
        let submission;
        try { submission = JSON.parse(Buffer.concat(chunks).toString('utf8')).submission; } catch { /* Checked below. */ }
        if (typeof submission !== 'string' || !submission.trim()) {
          response.writeHead(400).end('Invalid Robot Battles request.');
          return;
        }
        // The AI gets 5 ms a tick, so it shouldn't fight renders for a core.
        await slots.acquire(controller.signal, { first: true });
        let result;
        try { result = await robots(submission, controller.signal); } finally { slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      if (request.url === '/airline-game') {
        let asked;
        try { asked = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { /* Checked below. */ }
        if (!asked || typeof asked.op !== 'string') { response.writeHead(400).end('Invalid airline game request.'); return; }
        // Reading a page takes a moment and a live match waits for it, so only
        // the heavy requests wait for a slot.
        const heavy = asked.op === 'report' || asked.op === 'algorithm';
        if (heavy) await slots.acquire(controller.signal, { first: true });
        let result;
        try { result = await airline(asked, controller.signal); } finally { if (heavy) slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      if (request.url === '/airline-pdf') {
        let html;
        try { html = JSON.parse(Buffer.concat(chunks).toString('utf8')).html; } catch { /* Checked below. */ }
        if (typeof html !== 'string' || !html.trim()) { response.writeHead(400).end('Invalid report.'); return; }
        await slots.acquire(controller.signal, { first: true });
        let pdf;
        try { pdf = await print(html, controller.signal); } finally { slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/pdf' }).end(pdf);
        return;
      }
      if (request.url === '/film') {
        let asked;
        try { asked = validateFilm(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
        catch { response.writeHead(400).end('Invalid film request.'); return; }
        await slots.acquire(controller.signal, { first: asked.stills !== null });
        let result;
        try { result = await film(asked, controller.signal); } finally { slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      if (request.url === '/image') {
        let asked;
        try { asked = validateImage(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
        catch { response.writeHead(400).end('Invalid image request.'); return; }
        await slots.acquire(controller.signal, { first: true });
        let result;
        try { result = await image(asked, controller.signal); } finally { slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      if (request.url === '/look') {
        let asked;
        try {
          const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
          asked = { scene: validateScene(body), steps: validateSteps(body.steps) };
        } catch { response.writeHead(400).end('Invalid look request.'); return; }
        await slots.acquire(controller.signal);
        let result;
        try { result = await look(asked.scene, asked.steps, controller.signal); } finally { slots.release(); }
        response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
        return;
      }
      let scene;
      try { scene = validateScene(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch { response.writeHead(400).end('Invalid render request.'); return; }
      await slots.acquire(controller.signal);
      let result;
      try { result = await render(scene, controller.signal); } finally { slots.release(); }
      if (!Buffer.isBuffer(result.png) || result.png.length > 16 * 1024 * 1024 || !result.png.subarray(0, 8).equals(pngSignature)) {
        throw new Error('Renderer did not produce a PNG.');
      }
      response.writeHead(200, { 'Content-Type': 'image/png', 'Content-Length': result.png.length,
        'X-Renderer-Backend': safeHeader(result.backend), 'X-Renderer-Detail': safeHeader(result.detail) }).end(result.png);
    } catch (error) {
      if (!response.headersSent) response.writeHead(500, { 'Content-Type': 'application/json' }).end(JSON.stringify({
        message: error instanceof SceneRenderError ? error.message.slice(0, 1000) : 'Scene could not be rendered.',
      }));
    } finally { active--; }
  });
  server.requestTimeout = 15 * 60 * 1000;
  server.headersTimeout = 30000;
  return server;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.platform === 'linux' && process.env.LUMA_RENDERER_REAP_ORPHANS === '1') {
    const sweep = () => {
      const reaped = reapOrphans();
      if (reaped.length > 0) console.log(`Reaped ${reaped.length} orphaned renderer process(es).`);
    };
    sweep();
    setInterval(sweep, 30000).unref();
  }
  for (const signal of ['SIGTERM', 'SIGINT']) {
    process.once(signal, () => { closeRenderBrowsers().finally(() => process.exit(0)); });
  }
  createRendererServer().listen(Number(process.env.PORT ?? 8081), '0.0.0.0', () => console.log('Isolated renderer listening.'));
}
