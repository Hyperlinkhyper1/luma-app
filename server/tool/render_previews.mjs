import { execFile } from 'node:child_process';
import { createHash } from 'node:crypto';
import { AsyncLocalStorage } from 'node:async_hooks';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';
import { PNG } from 'pngjs';
import puppeteer from 'puppeteer-core';

import { installShotControl } from './shot_control.mjs';
import { benchmarkSceneFile } from './benchmark_scene_file.mjs';
import { isolatePage, sceneUrl } from './renderer_network.mjs';
import { H, NoWebGlError, W, launchRenderBrowser } from './render_browser.mjs';

const execFileAsync = promisify(execFile);

// Renders PNG banners for benchmark scenes.
//
// The luma admin dashboard runs this in the background (see
// server/lib/preview_render.dart) to fill in missing banners or re-render
// every one; operators can also run it by hand after dropping new scenes in:
//
//   cd server/tool && npm install
//   node render_previews.mjs --root ../benchmarks --out <dataDir>/ai_benchmarks/previews
//
// Without --ids it renders only scenes that have no banner yet; --ids a,b,c
// renders exactly those, replacing what is there. --override <dir> is checked
// for the scene file (<id>.html or <id>.glb) and manifest.json before --root,
// mirroring the server's data-directory overlay. --scene-dir <dir> holds
// pages the server prepared for this run and wins over both.
//
// Cathedral banners are shot from inside the nave, never the outside: the
// viewer probes the GLB with rays for an enclosed ground-floor space, stands
// at one end of it and looks down its length. An open hall is shot from the
// model's own camera if that stands inside it; a model with neither gets no
// banner at all rather than an exterior shot.
// Pagoda banners are all shot the same way however the scene was written:
// fast-forwarded to its brightest time of day, frozen there, and framed as
// the whole garden from an elevated three-quarter angle (see
// shot_control.mjs). Engine and PC scenes keep their own camera.
//
// Needs node + a headless Chromium. Chromium is found via --chromium-bin,
// $CHROMIUM_BIN, or well-known install paths. --jobs N (default 2, or
// $LUMA_PREVIEW_JOBS) renders that many scenes side by side, each worker in
// a browser of its own so one crashing scene takes down only itself. WebGL
// runs on the GPU when Chromium can reach one (d3d11 on Windows, EGL or
// Vulkan over /dev/dri on Linux — the Docker service maps it in) and falls
// back to SwiftShader on the CPU otherwise; --gpu off forces software.
// --backend <key> tries that backend first (the isolated renderer passes the
// one the last render settled on, so it is not re-probed every time).
// --browser-ws <endpoint> renders in an already running browser instead of
// launching one (the isolated renderer keeps a few warm): one scene at a
// time, each in a fresh incognito context, and the browser is left running.
// A browser lost mid-run exits with code 4 so its owner replaces it.
// --max-fps N (default 20, or $LUMA_PREVIEW_MAX_FPS; 0 for no cap) caps how
// often a non-Pagoda scene may draw; Pagoda scenes are capped by
// shot_control.
//
// Prints one `START <id>` and one `OK   <id>` / `FAIL <id>: <reason>` line
// per scene, `STEP <id> <0–1> <what>` and `NOTE <id> <text>` lines while one
// renders, and one `RENDERER <backend>` and `BACKEND <key>` line; the server
// follows progress by those lines.

const sleep =(ms) => new Promise((r) => setTimeout(r, ms));

// The scene being rendered, so the shooting helpers can report how far in
// they are without threading the id through every call. Scenes can render
// side by side, so it follows the async context rather than a global.
const sceneContext = new AsyncLocalStorage();
const step = (fraction, what) => {
  const id = sceneContext.getStore();
  if (id) console.log(`STEP ${id} ${Math.min(1, Math.max(0, fraction)).toFixed(2)} ${what}`);
};
const note = (text) => {
  const id = sceneContext.getStore();
  console.log(id ? `NOTE ${id} ${text}` : `  ${text}`);
};

function arg(name, fallback = null) {
  const i = process.argv.indexOf(`--${name}`);
  if (i >= 0 && i + 1 < process.argv.length) return process.argv[i + 1];
  const env = process.env[name.toUpperCase().replace(/-/g, '_')];
  return env ?? fallback;
}

async function findChromium(explicit) {
  const candidates = [
    explicit,
    process.env.CHROMIUM_BIN,
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  ].filter(Boolean);
  for (const c of candidates) {
    try {
      await fs.promises.access(c, fs.constants.X_OK);
      return c;
    } catch {
      // Next candidate. Edge on Windows lives under a versioned directory.
      if (c.endsWith('msedge.exe')) {
        const dir = path.dirname(c);
        try {
          const versions = (await fs.promises.readdir(dir, { withFileTypes: true }))
            .filter((d) => d.isDirectory() && /^\d+\./.test(d.name))
            .map((d) => d.name)
            .sort()
            .reverse();
          for (const v of versions) {
            const p = path.join(dir, v, 'msedge.exe');
            try {
              await fs.promises.access(p, fs.constants.X_OK);
              return p;
            } catch {
              // Keep looking.
            }
          }
        } catch {
          // No Edge directory at all.
        }
      }
    }
  }
  // Last resort: whatever `chromium`/`google-chrome` is on PATH.
  for (const bin of ['chromium', 'chromium-browser', 'google-chrome']) {
    try {
      const { stdout } = await execFileAsync(process.platform === 'win32' ? 'where' : 'which', [bin]);
      const p = stdout.split(/\r?\n/).map((s) => s.trim()).filter(Boolean)[0];
      if (p) return p;
    } catch {
      // Not on PATH.
    }
  }
  return null;
}

// Mean luminance (0–1) and its spread over a PNG, and the share of pixels
// that stand out from its most common colour. A solid colour (a scene that
// never drew) has both near zero; a dark but real drawing has a low spread
// and still a figure share well above it.
function lumaStats(buffer) {
  const png = PNG.sync.read(Buffer.from(buffer));
  const d = png.data;
  let sum = 0;
  let sq = 0;
  let n = 0;
  const counts = new Map();
  for (let i = 0; i < d.length; i += 4 * 3) {
    const l = (0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]) / 255;
    sum += l;
    sq += l * l;
    n++;
    const key = ((d[i] >> 2) << 12) | ((d[i + 1] >> 2) << 6) | (d[i + 2] >> 2);
    counts.set(key, (counts.get(key) ?? 0) + 1);
  }
  let mode = 0;
  let best = -1;
  for (const [key, count] of counts) if (count > best) { best = count; mode = key; }
  const r = (mode >> 12) << 2;
  const g = ((mode >> 6) & 63) << 2;
  const b = (mode & 63) << 2;
  let off = 0;
  for (let i = 0; i < d.length; i += 4 * 3) {
    if (Math.max(Math.abs(d[i] - r), Math.abs(d[i + 1] - g), Math.abs(d[i + 2] - b)) > 8) off++;
  }
  const mean = sum / n;
  return { mean, spread: Math.sqrt(Math.max(0, sq / n - mean * mean)), figure: off / n };
}

const isBlank = ({ spread, figure }) => spread < 0.02 && figure < 0.02;

// Brightness of the middle of the frame, where the framed garden sits, so a
// bright sky over an unlit garden (dusk, or a sun behind the pagoda) does
// not pass for daytime.
async function sampleLuma(page) {
  const buf = await page.screenshot({
    clip: { x: W * 0.3, y: H * 0.3, width: W * 0.4, height: H * 0.45, scale: 0.2 },
  });
  return lumaStats(buf);
}

// Whether the scene's canvas is what's on screen, rather than a loading or
// splash overlay drawn over it. Transparent HUD layers don't count as
// covering; only elements with a mostly opaque background do.
async function canvasVisible(page) {
  return page.evaluate(() => {
    const canvas = window.__lumaMainCanvas();
    if (!canvas) return false;
    const opaque = (el) => {
      const s = getComputedStyle(el);
      if (s.visibility === 'hidden' || Number(s.opacity) < 0.5) return false;
      if (s.backgroundImage && s.backgroundImage !== 'none') return true;
      const m = s.backgroundColor.match(/rgba?\(([^)]+)\)/);
      if (!m) return false;
      const parts = m[1].split(',').map((x) => parseFloat(x));
      return parts.length < 4 || parts[3] > 0.5;
    };
    let covered = 0;
    for (const [fx, fy] of [[0.5, 0.5], [0.35, 0.62], [0.66, 0.4]]) {
      let el = document.elementFromPoint(innerWidth * fx, innerHeight * fy);
      while (el && el !== document.body && el !== document.documentElement) {
        if (el === canvas || el.contains(canvas)) break;
        if (opaque(el)) {
          covered++;
          break;
        }
        el = el.parentElement;
      }
    }
    return covered < 2;
  });
}

// Some scenes open on a "click to begin" splash.
async function pressStart(page) {
  return page.evaluate(() => {
    const b = [...document.querySelectorAll('button, [role=button], .start, #start')].find(
      (el) =>
        el.offsetParent !== null &&
        (el.id === 'howto-close' || /^\s*(start|begin|enter|explore|play|enter the garden|begin journey)\b/i.test(el.textContent || '')),
    );
    if (b) b.click();
    return !!b;
  });
}

const warp = (page, on, maxSteps) =>
  page.evaluate((o, m) => window.__lumaShot && window.__lumaShot.setWarp(o, m), on, maxSteps);
const virtualMs = (page) => page.evaluate(() => (window.__lumaShot ? window.__lumaShot.virtualMs() : 0));

// Fast-forwards through the scene's day cycle to learn how bright its day
// gets, then on to the next moment that bright, and freezes time there.
// Scenes with no cycle stay where they are (their clock already reads late
// morning).
async function findDaylight(page, from = 0.5, to = 0.85) {
  step(from, 'learning the day cycle');
  await warp(page, true, 600);
  const v0 = await virtualMs(page);
  const t0 = Date.now();
  let lo = Infinity;
  let hi = -Infinity;
  while (Date.now() - t0 < 45000 && (await virtualMs(page)) - v0 < 8 * 60 * 1000) {
    await sleep(700);
    step(from + (to - from) * 0.5 * Math.min(1, (Date.now() - t0) / 45000), 'learning the day cycle');
    const { mean } = await sampleLuma(page);
    lo = Math.min(lo, mean);
    hi = Math.max(hi, mean);
  }
  const range = hi - lo;
  if (!(range > 0.05)) {
    await page.evaluate(() => window.__lumaShot.freeze());
    return `no day cycle (luma ${hi.toFixed(2)})`;
  }
  const target = lo + range * 0.92;
  const approach = lo + range * 0.5;
  const t1 = Date.now();
  let reached = false;
  let mean = lo;
  // From here time only moves in short bursts between samples, and stands
  // still while one is taken, so the moment that measured bright is the
  // moment that gets shot — not one a few fast-forwarded frames later, in
  // the dark.
  await page.evaluate(() => window.__lumaShot.freeze());
  step(from + (to - from) * 0.5, 'waiting for daylight');
  while (Date.now() - t1 < 90000) {
    step(from + (to - from) * (0.5 + 0.5 * Math.min(1, (Date.now() - t1) / 90000)), 'waiting for daylight');
    ({ mean } = await sampleLuma(page));
    if (mean >= target) {
      reached = true;
      break;
    }
    // Close in slowly once it's getting light, so a short day isn't
    // skipped between two samples.
    if (mean < approach) {
      await warp(page, true, 600);
      await sleep(700);
    } else {
      await warp(page, true, 60);
      await page.evaluate(() => window.__lumaShot.waitFrames(1));
    }
    await warp(page, false);
  }
  return reached
    ? `daylight at luma ${mean.toFixed(2)} (cycle ${lo.toFixed(2)}–${hi.toFixed(2)})`
    : `daylight not reached, best effort at ${mean.toFixed(2)} (cycle ${lo.toFixed(2)}–${hi.toFixed(2)})`;
}

// Pins the camera to a hand-set framing and lets a few frames draw it.
async function applyFraming(page, framing) {
  const used = await page.evaluate((f) => window.__lumaShot.useFraming(f), framing);
  if (!used.ok) throw new Error(`saved framing could not be applied: ${used.reason}`);
  await page.evaluate(() => window.__lumaShot.waitFrames(3));
  return used;
}

async function shootPagoda(page, framing) {
  step(0.1, 'building the garden');
  // Hook shape varies per scene: voxelCount is a plain number in most
  // scenes, a function in a few older ones.
  await page
    .waitForFunction(
      `(() => { const v = window.__VOXEL__ && window.__VOXEL__.voxelCount; const n = typeof v === 'function' ? v() : v; return typeof n === 'number' && n > 1000; })()`,
      { timeout: 120000, polling: 500 },
    )
    .catch(() => {});
  const t0 = Date.now();
  let lastPress = 0;
  step(0.25, 'waiting for the loading screen');
  while (!(await canvasVisible(page))) {
    if (Date.now() - t0 > 90000) throw new Error('scene never got past its loading screen');
    if (Date.now() - lastPress > 4000) {
      lastPress = Date.now();
      await pressStart(page);
    }
    await sleep(1000);
  }
  // Let fade-outs finish, and fast-forward past build-up animations and
  // camera intros before reading the scene's framing.
  step(0.35, 'skipping intro animations');
  await warp(page, true, 600);
  await sleep(3000);
  await warp(page, false);
  step(0.45, 'framing');
  if (framing) {
    // The operator's own shot: no fitting, no refit, just daylight.
    const used = await applyFraming(page, framing);
    note(`framing: ${used.camera}`);
    note(await findDaylight(page));
  } else {
    const framed = await page.evaluate(() => window.__lumaShot.frame());
    note(`framing: ${framed.ok ? `${framed.camera}, distance ${framed.distance}, box ${framed.box}` : framed.reason}`);
    note(await findDaylight(page));
    // Refit on the finished scene (same side, same angle) — some gardens
    // only fade in or finish building by now — and let a few real frames
    // draw it.
    const refit = await page.evaluate(() => window.__lumaShot.frame());
    if (!framed.ok) {
      note(`reframing: ${refit.ok ? `${refit.camera}, distance ${refit.distance}, box ${refit.box}` : refit.reason}`);
    }
  }
  step(0.9, 'final frames');
  await page.evaluate(() => window.__lumaShot.waitFrames(3));
  // Some scenes fill their HUD counters on a frame timer — wait for real
  // numbers so the banner never shows "-- voxels".
  await page
    .waitForFunction(
      `(() => { const els = [...document.querySelectorAll('#stat,#voxel-count,#hudVox')]; return els.length === 0 || els.every(e => !e.textContent.includes('--')); })()`,
      { timeout: 15000, polling: 500 },
    )
    .catch(() => {});
  await sleep(1500);
}

// Waits for the scene's canvas. A scene whose script threw before it made one
// never will, so once an uncaught error has been seen and a grace period has
// passed with still no canvas, give up with that error instead of waiting out
// the full timeout (which would be minutes of nothing for every broken scene).
const SCRIPT_ERROR_GRACE_MS = 20000;
const CONSOLE_ERROR_GRACE_MS = 45000;
async function waitForCanvas(page, timeout = 120000) {
  const t0 = Date.now();
  for (;;) {
    if (await page.$('canvas')) return;
    const waited = Date.now() - t0;
    if (page.lumaErrors?.length && waited > SCRIPT_ERROR_GRACE_MS) {
      throw new Error(`no canvas after a script error: ${page.lumaErrors[0]}`);
    }
    // A scene that catches its own init failure and logs it never draws
    // either, but a stray console error is weaker evidence, so wait longer.
    if (page.lumaConsole?.length && waited > CONSOLE_ERROR_GRACE_MS) {
      throw new Error(`no canvas after a console error: ${page.lumaConsole[0]}`);
    }
    if (waited > timeout) {
      throw new Error(`Waiting for selector \`canvas\` failed: ${timeout}ms exceeded`);
    }
    await sleep(250);
  }
}

async function settleCanvas(page) {
  step(0.2, 'waiting for the canvas');
  await waitForCanvas(page);
  step(0.5, 'letting it draw');
  await sleep(10000);
}

const shootEngine = settleCanvas;
const shootServerRack = settleCanvas;

// A failure that is the scene's own fault (it gave up and said so, or never
// got past its loading screen), as opposed to the renderer's. Its old banner
// is a picture of the same problem, so it is removed rather than kept.
class BadSceneError extends Error {}

// Visible text that means the page gave up instead of drawing.
const ERROR_SCREEN =
  /webgl\s*(2(\.0)?\s*)?(is\s+)?(not\s+|un)(available|supported)|(failed|unable) to (initiali[sz]e|create|get)\s+(a\s+)?webgl|your (browser|device) does(n't| not) support|error creating webgl/i;

// Visible text that means the page is still getting ready: a verb, then an
// ellipsis or a percentage within the same short label.
const LOADING_SCREEN =
  /\b(loading|generating|initiali[sz]ing|preparing|compiling|building|baking|downloading)\b[^\n]{0,40}?(\.\.\.|…|\d+\s*%)/i;

async function sceneScreen(page) {
  return page.evaluate((errorSrc, loadingSrc) => {
    const errorPattern = new RegExp(errorSrc, 'i');
    const loadingPattern = new RegExp(loadingSrc, 'i');
    const body = document.body;
    const text = body?.innerText ?? '';
    if (!errorPattern.test(text) && !loadingPattern.test(text)) return { loading: null };

    // innerText still includes splash screens faded out with opacity: 0.
    const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT);
    const visible = [];
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      if (node.textContent.trim() && node.parentElement.checkVisibility({
        checkOpacity: true, checkVisibilityCSS: true,
      })) visible.push(node.textContent);
    }
    const visibleText = visible.join('\n');
    const error = visibleText.match(errorPattern);
    if (error) return { error: error[0] };
    const loading = visibleText.match(loadingPattern);
    return { loading: loading ? loading[0] : null };
  }, ERROR_SCREEN.source, LOADING_SCREEN.source);
}

// The scene's largest canvas and where it sits.
async function mainCanvasRect(page) {
  return page.evaluate(() => {
    const canvas = window.__lumaMainCanvas();
    if (!canvas) return null;
    const r = canvas.getBoundingClientRect();
    return { x: r.x, y: r.y, width: r.width, height: r.height };
  });
}

// Hide page elements outside the canvas and its ancestors, including HUDs,
// control panels and title cards. Returns how many were hidden.
async function hideOverlays(page) {
  return page.evaluate(() => {
    const canvas = window.__lumaMainCanvas();
    if (!canvas) return 0;
    let hidden = 0;
    for (const el of document.body.querySelectorAll('*')) {
      if (el === canvas || el.contains(canvas) || canvas.contains(el)) continue;
      if (el.closest('[data-luma-hidden]')) continue;
      const s = getComputedStyle(el);
      if (s.visibility === 'hidden' || s.display === 'none') continue;
      const r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) continue;
      el.dataset.lumaHidden = '1';
      el.style.setProperty('visibility', 'hidden', 'important');
      hidden++;
    }
    return hidden;
  });
}

// How much the middle of the frame varies; near zero is a flat colour
// (a black canvas that hasn't drawn, or a plain loading backdrop).
async function centreSpread(page) {
  const buf = await page.screenshot({
    clip: { x: W * 0.15, y: H * 0.15, width: W * 0.7, height: H * 0.7, scale: 0.25 },
  });
  return lumaStats(buf).spread;
}

// The newer scene tests are each a model's own page, so nothing about them
// can be assumed beyond "there is a canvas". Many open on a loading or
// "generating…" card, a cinematic fade from black, or a click-to-start
// splash, so this waits for all of that to clear and for the canvas to
// actually show something, then gives the scene a long while to settle
// before hiding the HUD and shooting the scene itself.
async function shootCanvasScene(page) {
  step(0.15, 'waiting for the canvas');
  await waitForCanvas(page, 180000);
  const t0 = Date.now();
  let pressed = false;
  step(0.25, 'waiting for the loading screen');
  for (;;) {
    const screen = await sceneScreen(page);
    if (screen.error) throw new BadSceneError(`the scene showed an error screen: "${screen.error}"`);
    if (!screen.loading && (await canvasVisible(page))) break;
    if (!pressed && Date.now() - t0 > 3000) pressed = await pressStart(page);
    // Nothing says it is still loading, so what covers the canvas is a panel or
    // a splash that stays; hideOverlays takes it away.
    if (!screen.loading && Date.now() - t0 > 45000) break;
    if (Date.now() - t0 > 240000) {
      throw new BadSceneError(`scene never got past its loading screen${screen.loading ? ` ("${screen.loading}")` : ''}`);
    }
    step(0.25 + 0.2 * Math.min(1, (Date.now() - t0) / 240000), 'waiting for the loading screen');
    await sleep(1000);
  }
  if (!pressed) await pressStart(page);
  step(0.5, 'waiting for the scene to draw');
  const t1 = Date.now();
  while (Date.now() - t1 < 60000 && (await centreSpread(page)) < 0.03) await sleep(1500);
  step(0.65, 'letting it settle');
  await sleep(15000);
  const late = await sceneScreen(page);
  if (late.error) throw new BadSceneError(`the scene showed an error screen: "${late.error}"`);
  const hidden = await hideOverlays(page);
  if (hidden > 0) {
    await sleep(500);
    note(`hid ${hidden} overlay${hidden === 1 ? '' : 's'}`);
  }
}

// Where to crop the banner: the canvas itself when it shares the page with a
// sidebar or panel, so the scene fills the banner rather than the chrome.
// Full-page canvases, and odd shapes that wouldn't fit a banner, shoot the
// whole viewport as before.
async function sceneClip(page) {
  const r = await mainCanvasRect(page);
  if (!r) return null;
  const x = Math.max(0, r.x);
  const y = Math.max(0, r.y);
  const width = Math.min(W, r.x + r.width) - x;
  const height = Math.min(H, r.y + r.height) - y;
  const share = (width * height) / (W * H);
  const aspect = width / Math.max(1, height);
  if (share > 0.9 || share < 0.35 || aspect < 1.2 || aspect > 2.4) return null;
  return { x, y, width, height };
}

// Nobody watches these frames live, so a scene may draw at most maxFps times
// a second: on SwiftShader every frame costs real CPU, and the long settle
// waits below would otherwise spend a core each on frames that are thrown
// away. Callbacks still run inside a real animation frame, so clock-driven
// animation keeps its speed (in coarser steps) and a scene's own errors are
// reported where they happen.
function capFrameRate(maxFps) {
  const realRAF = window.requestAnimationFrame.bind(window);
  const realCancel = window.cancelAnimationFrame.bind(window);
  const realNow = performance.now.bind(performance);
  const gap = 1000 / maxFps;
  let lastFrame = -Infinity;
  let seq = 0;
  const live = new Map();
  const enter = (id, cb) => {
    live.set(id, { raf: realRAF((t) => {
      live.delete(id);
      if (t > lastFrame) lastFrame = t;
      cb(t);
    }) });
  };
  window.requestAnimationFrame = (cb) => {
    const id = ++seq;
    const wait = lastFrame + gap - realNow();
    if (wait <= 0) enter(id, cb);
    else live.set(id, { timer: setTimeout(() => enter(id, cb), wait) });
    return id;
  };
  window.cancelAnimationFrame = (id) => {
    const entry = live.get(id);
    if (!entry) return;
    live.delete(id);
    if (entry.timer) clearTimeout(entry.timer);
    else realCancel(entry.raf);
  };
}

// Which canvas is the scene. It is the largest one, but pages often stack a
// 2D canvas of the same size over it (a HUD, a dial, film grain), and taking
// that one instead would hide the 3D scene as if it were an overlay.
function installMainCanvas() {
  const drawnIn3d = new WeakSet();
  const original = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
    const context = original.call(this, type, ...rest);
    if (context && /webgl|webgpu/.test(type)) drawnIn3d.add(this);
    return context;
  };
  const area = (c) => c.clientWidth * c.clientHeight;
  window.__lumaMainCanvas = () => {
    const all = [...document.querySelectorAll('canvas')].sort((a, b) => area(b) - area(a));
    return all.find((c) => drawnIn3d.has(c) && area(c) > 0 && area(c) >= 0.8 * area(all[0])) ?? all[0];
  };
}

// Takes away the one WebGL option that turns a slow-but-working context
// (SwiftShader, or a GPU Chromium half-trusts) into "WebGL is unavailable".
function relaxWebGl() {
  const patch = (proto) => {
    if (!proto?.getContext) return;
    const original = proto.getContext;
    proto.getContext = function (type, attrs) {
      if (attrs && typeof attrs === 'object' && attrs.failIfMajorPerformanceCaveat) {
        attrs = { ...attrs, failIfMajorPerformanceCaveat: false };
      }
      return original.call(this, type, attrs);
    };
  };
  patch(globalThis.HTMLCanvasElement?.prototype);
  patch(globalThis.OffscreenCanvas?.prototype);
}

async function shootSvgScene(page) {
  // World Timeline pages are SVG by rule, never canvas: wait for an svg with
  // something drawn in it, then let the opening chapter animate in.
  step(0.2, 'waiting for the svg');
  const drawn = (n) =>
    `[...document.querySelectorAll('svg')].some((s) => s.querySelectorAll('path,circle,ellipse,rect,polygon').length > ${n})`;
  try {
    await page.waitForFunction(drawn(5), { timeout: 60000, polling: 500 });
  } catch (e) {
    // A sparse page may never draw more than a globe on a sky: that is the
    // whole drawing, so shoot it.
    if (!(await page.evaluate(drawn(1)))) throw e;
  }
  const t0 = Date.now();
  for (;;) {
    const screen = await sceneScreen(page);
    if (screen.error) throw new BadSceneError(`the scene showed an error screen: "${screen.error}"`);
    if (!screen.loading) break;
    if (Date.now() - t0 > 120000) throw new BadSceneError(`scene never finished loading ("${screen.loading}")`);
    await sleep(1000);
  }
  await pressStart(page);
  step(0.5, 'letting it animate');
  await sleep(15000);
}

const SCORED_TASK_KINDS = new Set(['bug_fixing', 'data_analysis', 'document_understanding', 'planning_optimization', 'security_review']);
const DOCUMENT_KINDS = new Set(['excel_workbook', 'powerpoint_deck', 'word_document', 'transit_launch', 'scaledown_transit']);
const SCENE_KINDS = [...DOCUMENT_KINDS, 'engine', 'pc', 'cathedral', 'keyboard', 'cruise_ship', 'server_rack', ...SCORED_TASK_KINDS,
  'sports_car', 'train_world', 'world_timeline', 'fluid_sim', 'galaxy', 'cruise_port', 'website_landing_page', 'website_3d_showcase', 'website_luma', 'butterfly_knife', 'weapon_skin', 'deagle_skin', 'm4a1s_skin', 'xm1014_skin', 'motherboard_pcb', 'lego_scene', 'minecraft_models', 'fighter_jet', 'weather_sim', 'medieval_battle_film', 'space_battle_film', 'cyberpunk_svg', 'robot_battles', 'asset_threejs', 'asset_blender'];
// Kinds stored as a .glb rather than a page.
const GLB_KINDS = new Set(['cathedral', 'asset_blender']);
const CANVAS_SCENE_KINDS = new Set(['sports_car', 'train_world', 'fluid_sim', 'galaxy', 'cruise_port', 'butterfly_knife', 'weapon_skin', 'deagle_skin', 'm4a1s_skin', 'xm1014_skin', 'motherboard_pcb', 'lego_scene', 'minecraft_models', 'fighter_jet', 'weather_sim', 'medieval_battle_film', 'space_battle_film', 'robot_battles', 'asset_threejs']);

const WEAPON_SKIN_KINDS = new Set(['weapon_skin', 'deagle_skin', 'm4a1s_skin', 'xm1014_skin']);

async function shootWeaponSkin(page) {
  step(0.25, 'applying the skin');
  const state = await page.waitForFunction(
    () => {
      const state = document.documentElement.dataset.skinState;
      return state === 'ready' || state === 'error' ? state : false;
    },
    // Parsing and projecting the 5 MB Workshop mesh is CPU work, slow on a
    // low-priority render capped to a couple of cores.
    { timeout: 120000, polling: 250 },
  );
  if (await state.jsonValue() === 'error') {
    throw new BadSceneError(await page.$eval('#status', (status) => status.textContent));
  }
  const mesh = await page.evaluate(() => document.documentElement.dataset.awpMesh);
  note(mesh === 'cs2' ? 'mesh: CS2 Workshop gun' : 'mesh: stand-in AWP (Workshop AWP unavailable)');
  await hideOverlays(page);
}

// An Office file's viewer: the first pages, without the viewer's own bars.
async function shootDocument(page) {
  step(0.3, 'opening the document');
  await page.waitForSelector('html[data-ready="true"]', { timeout: 60000 });
  await page.evaluate(() => window.lumaDocumentBanner());
  await sleep(500);
  // A workbook can open on a sheet its model left empty: show the first one
  // with something on it instead.
  const sheets = await page.evaluate(() => document.querySelectorAll('nav [role="tab"]').length);
  for (let i = 1; i < sheets && isBlank(lumaStats(await page.screenshot())); i++) {
    await page.evaluate((at) => document.querySelectorAll('nav [role="tab"]')[at].click(), i);
    await sleep(500);
  }
}

async function shootWebsiteLandingPage(page, settleMs = 2000) {
  step(0.2, 'waiting for the website');
  await page.waitForFunction(
    () => document.readyState === 'complete' && document.body.innerText.trim().length > 0,
    { timeout: 60000, polling: 250 },
  );
  await page.evaluate(async () => {
    await document.fonts.ready;
    window.scrollTo(0, 0);
  });
  step(0.5, 'letting the hero settle');
  await sleep(settleMs);
}

// A website over a WebGL world: the banner keeps its text, so it can't go
// through the canvas path, which hides everything but the drawing.
async function shoot3dWebsite(page) {
  await waitForCanvas(page);
  await shootWebsiteLandingPage(page, 12000);
  const screen = await sceneScreen(page);
  if (screen.error) throw new BadSceneError(`the scene showed an error screen: "${screen.error}"`);
}

async function shootKeyboard(page) {
  step(0.2, 'waiting for the page');
  // Keyboard scenes are drawn every which way — canvas, SVG, or plain CSS
  // keycaps — so wait for the page to have painted anything rather than for
  // a canvas, then let the assembly animation play out.
  await page
    .waitForFunction(
      `document.readyState === 'complete' && document.querySelector('canvas,svg,[class*="key"],[id*="key"]') !== null`,
      { timeout: 60000, polling: 500 },
    )
    .catch(() => {});
  // Most scenes assemble the board first; skip that where the scene offers
  // it, otherwise wait it out so the banner shows the finished keyboard.
  const skipped = await page.evaluate(() => {
    const skip = [...document.querySelectorAll('button')].find((b) =>
      /skip/i.test(b.textContent || b.title || ''),
    );
    if (skip) skip.click();
    return Boolean(skip);
  });
  step(0.4, 'waiting for the board to assemble');
  await sleep(skipped ? 4000 : 20000);
}

async function shootCruiseShip(page) {
  step(0.2, 'waiting for the ship');
  // Only the hand-built ship (cruise_ship_gpt6_astra_ultra) has a debug API to
  // pose the camera and clock. Every other ship is a model's own page, which
  // never defines one, so it is shot like any other canvas scene: once it has
  // drawn. Waiting for an API that can't exist failed all of them.
  await waitForCanvas(page, 90000);
  const seen = Date.now();
  let hooked = false;
  while (!hooked && Date.now() - seen < 20000) {
    hooked = await page.evaluate(() => Boolean(window.cruiseDebug));
    if (!hooked) await sleep(250);
  }
  if (!hooked) {
    step(0.5, 'letting it draw');
    await sleep(5000);
    return;
  }
  await page.waitForFunction(() => window.cruiseDebug?.ready === true || window.cruiseDebug?.error,
    { timeout: 90000, polling: 100 });
  await page.evaluate(() => {
    if (window.cruiseDebug.error) throw new Error(window.cruiseDebug.error);
    window.cruiseDebug.setView('tender');
    window.cruiseDebug.setTime(16.5);
    window.cruiseDebug.setWeather('clear');
    window.cruiseDebug.setCamera({ x: -45, y: 8, z: 225, yaw: -1.46, pitch: 0.10 });
    window.cruiseDebug.hideUI?.();
  });
  await page.addStyleTag({ content: 'body > :not(canvas):not(script):not(style) { visibility: hidden !important; } canvas { visibility: visible !important; }' });
  await sleep(2000);
  await page.evaluate(() => {
    if (window.cruiseDebug.error) throw new Error(window.cruiseDebug.error);
  });
}

async function shootPc(page) {
  // PC scenes are bespoke: the power control and the online indicator
  // differ per scene. The module scripts (and their click handlers) only
  // exist after the Three.js CDN imports resolve, so wait for the canvas
  // plus a margin before touching the power control.
  step(0.2, 'waiting for the canvas');
  await waitForCanvas(page);
  await sleep(3000);
  step(0.4, 'powering on');
  const clickPower = () =>
    page.evaluate(() => {
      const direct = ['#pwr', '#powerBtn', '#power-btn', '#btnPower', '#power']
        .map((sel) => document.querySelector(sel))
        .find(Boolean);
      if (direct) {
        direct.click();
        return true;
      }
      const byText = [...document.querySelectorAll('button')].find((b) =>
        /power|boot|⏻|⭘/i.test(b.textContent || b.title || ''),
      );
      if (byText) {
        byText.click();
        return true;
      }
      return false;
    });
  const isOnline = () => /\b(?:online|running|system on)\b/i.test(document.body.innerText) ||
    Boolean(document.querySelector('button[aria-label^="System online"]'));
  await clickPower();
  await sleep(4000);
  const online = await page
    .waitForFunction(isOnline, { timeout: 8000, polling: 500 })
    .then(() => true)
    .catch(() => false);
  const poweringOn = await page.evaluate(() =>
    ['#pwr', '#powerBtn', '#power-btn', '#btnPower', '#power'].some((selector) =>
      document.querySelector(selector)?.getAttribute('aria-pressed') === 'true'),
  );
  if (!online && !poweringOn) {
    await clickPower();
  }
  await page.waitForFunction(isOnline, { timeout: 60000, polling: 500 }).catch(() => {});
  await sleep(2000);
}

function readManifest(dirs) {
  for (const dir of dirs) {
    const file = path.join(dir, 'manifest.json');
    if (!fs.existsSync(file)) continue;
    try {
      return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
    } catch {
      // A broken override must not hide the seed roster.
    }
  }
  return { benchmarks: [] };
}

function cathedralViewerHtml(base64Glb) {
  const three = 'https://cdn.jsdelivr.net/npm/three@0.160.0';
  return `<!doctype html>
<html><head><meta charset="utf-8">
<style>html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#11101a}canvas{display:block}</style>
</head><body>
<script type="module">
  window.__lumaCathedral = null;
  const fail = (error) => { window.__lumaCathedral = { error: String(error) }; };
  let THREE, GLTFLoader, RoomEnvironment;
  try {
    THREE = await import('${three}/build/three.module.js');
    ({ GLTFLoader } = await import('${three}/examples/jsm/loaders/GLTFLoader.js'));
    ({ RoomEnvironment } = await import('${three}/examples/jsm/environments/RoomEnvironment.js'));
  } catch (e) {
    THREE = null;
    fail('Could not load three.js: ' + (e && e.message || e));
  }
  if (THREE) {
    const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
    renderer.setPixelRatio(1);
    renderer.setSize(innerWidth, innerHeight);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.15;
    document.body.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x11101a);
    const pmrem = new THREE.PMREMGenerator(renderer);
    scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.add(new THREE.HemisphereLight(0xfff4e0, 0x2a2630, 0.6));

    const binary = atob('${base64Glb}'), bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    new GLTFLoader().parse(bytes.buffer, '', (gltf) => {
      try { frameInterior(gltf.scene, gltf.cameras); } catch (e) { fail(e && e.message || e); }
    }, (e) => fail('GLB load failed: ' + (e && e.message || e)));

    function frameInterior(root, cameras) {
      scene.add(root);
      root.updateMatrixWorld(true);
      const meshes = [];
      root.traverse((o) => {
        if (!o.isMesh) return;
        meshes.push(o);
        for (const m of [].concat(o.material)) if (m) m.side = THREE.DoubleSide;
        // three.js interpolates vertex normals at every hit and throws on a
        // zero-area triangle, so the probes only see positions.
        const probe = new THREE.BufferGeometry();
        probe.setAttribute('position', o.geometry.attributes.position);
        probe.setIndex(o.geometry.index);
        probe.groups = o.geometry.groups;
        const raycast = o.raycast;
        o.raycast = function (raycaster, hits) {
          const drawn = this.geometry;
          this.geometry = probe;
          try { raycast.call(this, raycaster, hits); } finally { this.geometry = drawn; }
        };
      });
      const box = new THREE.Box3().setFromObject(root);
      if (meshes.length === 0 || box.isEmpty()) return fail('the GLB has no geometry');
      const size = box.getSize(new THREE.Vector3()), centre = box.getCenter(new THREE.Vector3());
      const longX = size.x >= size.z;
      const length = longX ? size.x : size.z, width = longX ? size.z : size.x, height = size.y;
      const axis = longX ? new THREE.Vector3(1, 0, 0) : new THREE.Vector3(0, 0, 1);
      const across = longX ? new THREE.Vector3(0, 0, 1) : new THREE.Vector3(1, 0, 0);
      const up = new THREE.Vector3(0, 1, 0);
      const ray = new THREE.Raycaster();
      const hit = (origin, dir) => {
        ray.set(origin, dir);
        ray.far = Infinity;
        const h = ray.intersectObjects(meshes, false)[0];
        if (!h) return { dist: Infinity, front: false };
        const n = h.face ? h.face.normal.clone().transformDirection(h.object.matrixWorld) : dir.clone().negate();
        return { dist: h.distance, front: n.dot(dir) < 0 };
      };
      const eps = Math.max(height, length) * 0.002;
      const minRoom = height * 0.12;
      const views = [];
      for (let t = -0.42; t <= 0.4201; t += 0.06) {
        for (const s of [0, -0.18, 0.18]) {
          const base = centre.clone().addScaledVector(axis, t * length).addScaledVector(across, s * width);
          let y = box.min.y + eps, room = null;
          for (let i = 0; i < 8 && y < box.max.y; i++) {
            const h = hit(new THREE.Vector3(base.x, y, base.z), up);
            if (!Number.isFinite(h.dist)) break;
            if (h.dist >= minRoom) { room = { floor: y, gap: h.dist, roofFront: h.front }; break; }
            y += h.dist + eps;
          }
          if (!room) continue;
          const eye = new THREE.Vector3(base.x, room.floor + room.gap * 0.3, base.z);
          const left = hit(eye, across.clone().negate()), right = hit(eye, across);
          if (!Number.isFinite(left.dist) || !Number.isFinite(right.dist)) continue;
          for (const sign of [1, -1]) {
            const dir = axis.clone().multiplyScalar(sign);
            const fwd = hit(eye, dir), back = hit(eye, dir.clone().negate());
            if (!Number.isFinite(fwd.dist) || !Number.isFinite(back.dist)) continue;
            const fronts = [room.roofFront, left.front, right.front, fwd.front, back.front].filter(Boolean).length;
            if (fronts < 2 || fwd.dist < length * 0.15) continue;
            const score = fwd.dist / length + 0.5 * room.gap / height + 0.1 * fronts - 0.2 * Math.abs(s);
            views.push({ score, eye, dir, fwd: fwd.dist, room });
          }
        }
      }
      views.sort((a, b) => b.score - a.score);
      // The inside of a hollow pillar is enclosed too, but a picture of
      // nothing: prefer a spot that looks at a few different parts.
      const partsSeen = ({ eye, dir }) => {
        const seen = new Set();
        for (const x of [-0.8, -0.4, 0, 0.4, 0.8]) {
          for (const y of [-0.3, 0, 0.3]) {
            const side = new THREE.Vector3().crossVectors(dir, up);
            ray.set(eye, dir.clone().addScaledVector(side, x).addScaledVector(up, y).normalize());
            const h = ray.intersectObjects(meshes, false)[0];
            if (h) seen.add(h.object);
          }
        }
        return seen.size;
      };
      const best = views.find((v) => partsSeen(v) >= Math.min(3, meshes.length)) ?? views[0];
      const maxDim = Math.max(size.x, size.y, size.z);
      let camera, eye, target;
      if (best) {
        eye = best.eye;
        target = eye.clone().addScaledVector(best.dir, best.fwd * 0.8);
        target.y = best.room.floor + best.room.gap * 0.42;
      } else {
        const down = up.clone().negate();
        for (const authored of cameras) {
          if (!authored.isPerspectiveCamera) continue;
          const position = authored.getWorldPosition(new THREE.Vector3());
          if (!box.containsPoint(position)) continue;
          const direction = authored.getWorldDirection(new THREE.Vector3());
          const side = new THREE.Vector3().crossVectors(direction, up).normalize();
          const floor = hit(position, down).dist;
          const ceiling = hit(position, up).dist;
          const hasWalls = side.lengthSq() > 0
            && Number.isFinite(hit(position, side).dist)
            && Number.isFinite(hit(position, side.clone().negate()).dist);
          if (!Number.isFinite(ceiling) || !(floor < height * 0.15 || hasWalls)) continue;
          if (partsSeen({ eye: position, dir: direction }) < Math.min(3, meshes.length)) continue;
          camera = authored.clone();
          camera.quaternion.copy(authored.getWorldQuaternion(new THREE.Quaternion()));
          eye = position;
          target = eye.clone().addScaledVector(direction, maxDim * 0.1);
          break;
        }
        // Some GLBs include deep chasms and exterior terrain in their bounds.
        // Look for a walkable level above that base, along either horizontal axis.
        if (!camera) {
          let fallback = null;
          for (const [direction, cross, span, breadth] of [
            [axis, across, length, width], [across, axis, width, length],
          ]) {
            for (let t = -0.42; t <= 0.4201; t += 0.084) {
              for (const s of [0, -0.07, 0.07, -0.14, 0.14]) {
                const position = centre.clone().addScaledVector(direction, t * span)
                  .addScaledVector(cross, s * breadth);
                for (const fraction of [0.035, 0.075, 0.12, 0.19, 0.28]) {
                  position.y = box.min.y + height * fraction;
                  const floor = hit(position, down).dist;
                  if (floor <= eps * 0.1 || floor >= height * 0.15) continue;
                  const roof = hit(position, up).dist;
                  if (!Number.isFinite(roof) || roof < minRoom * 0.6) continue;
                  const left = hit(position, cross).dist;
                  const right = hit(position, cross.clone().negate()).dist;
                  if (!Number.isFinite(left + right)) continue;
                  for (const sign of [1, -1]) {
                    const aim = direction.clone().multiplyScalar(sign);
                    const forward = hit(position, aim).dist;
                    if (!Number.isFinite(forward) || forward < span * 0.12) continue;
                    const score = forward / length + 0.6 * roof / height
                      - 2 * floor / height - 0.8 * Math.abs(s);
                    if ((!fallback || score > fallback.score)
                        && partsSeen({ eye: position, dir: aim }) >= Math.min(3, meshes.length)) {
                      fallback = { score, eye: position.clone(), aim, forward, roof };
                    }
                  }
                }
              }
            }
          }
          if (fallback) {
            eye = fallback.eye;
            target = eye.clone().addScaledVector(fallback.aim, fallback.forward * 0.8);
            target.y += Math.min(fallback.roof * 0.12, fallback.forward * 0.25);
          } else {
            // An open hall without walls or a roof: the model's own camera,
            // if it stands on the floor among its columns.
            const authored = cameras.find((c) => {
              const position = c.getWorldPosition(new THREE.Vector3());
              return c.isPerspectiveCamera && box.containsPoint(position)
                && hit(position, down).dist < height * 0.15;
            });
            if (!authored) return fail('no enclosed interior found to shoot from inside');
            eye = authored.getWorldPosition(new THREE.Vector3());
            target = eye.clone().add(authored.getWorldDirection(new THREE.Vector3()));
            camera = authored.clone();
          }
        }
      }
      if (!camera) {
        camera = new THREE.PerspectiveCamera(62, innerWidth / innerHeight, maxDim * 0.0005, maxDim * 10);
        camera.position.copy(eye);
        camera.lookAt(target);
      } else {
        camera.position.copy(eye);
        camera.aspect = innerWidth / innerHeight;
        camera.updateProjectionMatrix();
      }
      let frames = 0;
      const tick = () => {
        renderer.render(scene, camera);
        if (++frames === 4) {
          const r = (v) => v.toArray().map((n) => +n.toFixed(2)).join(',');
          window.__lumaCathedral = { loaded: true, eye: r(eye), target: r(target) };
        } else requestAnimationFrame(tick);
      };
      tick();
    }
  }
</script></body></html>`;
}

// A Blender asset, seen from outside with the whole model in frame.
function modelViewerHtml(base64Glb) {
  const three = 'https://cdn.jsdelivr.net/npm/three@0.160.0';
  return `<!doctype html>
<html><head><meta charset="utf-8">
<style>html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#20222b}canvas{display:block}</style>
</head><body>
<script type="module">
  window.__lumaCathedral = null;
  try {
    const THREE = await import('${three}/build/three.module.js');
    const { GLTFLoader } = await import('${three}/examples/jsm/loaders/GLTFLoader.js');
    const { RoomEnvironment } = await import('${three}/examples/jsm/environments/RoomEnvironment.js');
    const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
    renderer.setPixelRatio(1);
    renderer.setSize(innerWidth, innerHeight);
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    document.body.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x20222b);
    scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
    const sun = new THREE.DirectionalLight(0xffffff, 1.5);
    sun.position.set(3, 5, 4);
    scene.add(sun);
    const binary = atob('${base64Glb}'), bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    const gltf = await new GLTFLoader().parseAsync(bytes.buffer, '');
    scene.add(gltf.scene);
    gltf.scene.updateMatrixWorld(true);
    const box = new THREE.Box3().setFromObject(gltf.scene);
    if (box.isEmpty()) throw new Error('the GLB has no geometry');
    const centre = box.getCenter(new THREE.Vector3());
    const camera = new THREE.PerspectiveCamera(32, innerWidth / innerHeight, 0.01, 1e6);
    const forward = new THREE.Vector3(-0.75, -0.45, -1).normalize();
    const right = new THREE.Vector3().crossVectors(forward, camera.up).normalize();
    const up = new THREE.Vector3().crossVectors(right, forward);
    const tanY = Math.tan(THREE.MathUtils.degToRad(camera.fov / 2)) * 0.88, tanX = tanY * camera.aspect;
    let distance = 0;
    for (let i = 0; i < 8; i++) {
      const p = new THREE.Vector3(i & 1 ? box.max.x : box.min.x, i & 2 ? box.max.y : box.min.y,
        i & 4 ? box.max.z : box.min.z).sub(centre);
      distance = Math.max(distance, Math.max(Math.abs(p.dot(right)) / tanX, Math.abs(p.dot(up)) / tanY) - p.dot(forward));
    }
    camera.position.copy(centre).addScaledVector(forward, -distance);
    camera.near = distance / 1000;
    camera.far = distance * 10;
    camera.updateProjectionMatrix();
    camera.lookAt(centre);
    renderer.render(scene, camera);
    window.__lumaCathedral = { ok: true };
  } catch (e) {
    window.__lumaCathedral = { error: 'GLB load failed: ' + (e && e.message || e) };
  }
</script></body></html>`;
}

// Models often write a wrong total length (or a wrong last-chunk length) into
// the GLB header. Loaders reject that outright, so rewrite the lengths from
// the bytes actually present before validating.
function repairGlb(input) {
  if (input.length < 20 || input.toString('ascii', 0, 4) !== 'glTF') return input;
  const bytes = Buffer.from(input);
  bytes.writeUInt32LE(bytes.length, 8);
  let offset = 12;
  while (offset + 8 <= bytes.length) {
    const remaining = bytes.length - offset - 8;
    const chunkLength = bytes.readUInt32LE(offset);
    if (chunkLength > remaining) {
      bytes.writeUInt32LE(remaining, offset);
      break;
    }
    offset += 8 + chunkLength;
  }
  return bytes;
}

function validateGlb(bytes, id) {
  if (bytes.length < 20 || bytes.toString('ascii', 0, 4) !== 'glTF') {
    throw new Error(`invalid GLB for ${id}: missing glTF header`);
  }
  if (bytes.readUInt32LE(4) !== 2) {
    throw new Error(`invalid GLB for ${id}: expected glTF version 2`);
  }
  if (bytes.readUInt32LE(16) !== 0x4e4f534a) {
    throw new Error(`invalid GLB for ${id}: first chunk is not JSON`);
  }
  const jsonLength = bytes.readUInt32LE(12);
  if (jsonLength > bytes.length - 20) {
    throw new Error(`invalid GLB for ${id}: JSON chunk exceeds the file size`);
  }
  try {
    JSON.parse(bytes.toString('utf8', 20, 20 + jsonLength).trim());
  } catch {
    throw new Error(`invalid GLB for ${id}: malformed JSON chunk`);
  }
}

async function main() {
  // Lowest scheduling priority, inherited by the browser it launches: a
  // banner render must never slow down the server or the desktop it runs on.
  try {
    os.setPriority(os.constants.priority.PRIORITY_LOW);
  } catch {
    // Not permitted here; render at normal priority.
  }
  const root = arg('root', '../benchmarks');
  const override = arg('override');
  // Pages the server prepared for this run (Weapon Skin: the current viewer
  // with the Workshop AWP embedded), read before the stored scene.
  const sceneDir = arg('scene-dir');
  const outDir = arg('out', path.join(root, 'previews'));
  const onlyIds = arg('ids');
  const only = onlyIds ? onlyIds.split(',').map((s) => s.trim()).filter(Boolean) : [];
  const manifest = readManifest([override, root].filter(Boolean));
  const kindOf = (id) =>
    manifest.benchmarks.find((x) => x.id === id)?.kind ??
    (SCENE_KINDS.find((k) => id.startsWith(`${k}_`)) ?? 'pagoda');
  const sceneExtension = (id) => (GLB_KINDS.has(kindOf(id)) ? 'glb' : 'html');
  const sceneFile = (id) => {
    const staged = sceneDir && path.join(sceneDir, `${id}.${sceneExtension(id)}`);
    if (staged && fs.existsSync(staged)) return staged;
    return benchmarkSceneFile({ root, override, id, ext: sceneExtension(id) });
  };
  // A hand-set camera from the dashboard's framing editor, overlaid the
  // same way as scenes.
  const framingOf = (id) => {
    for (const dir of [override, root].filter(Boolean)) {
      const file = path.join(dir, 'framing', `${id}.json`);
      if (!fs.existsSync(file)) continue;
      try {
        const f = JSON.parse(fs.readFileSync(file, 'utf8'));
        if (['px', 'py', 'pz', 'qx', 'qy', 'qz', 'qw'].every((k) => Number.isFinite(f[k]))) return f;
      } catch {
        // Unreadable: frame automatically instead.
      }
    }
    return null;
  };
  const ids =
    only.length > 0
      ? only
      : manifest.benchmarks
          .map((b) => b.id)
          .filter((id) => !fs.existsSync(path.join(outDir, `${id}.png`)));
  if (ids.length === 0) {
    console.log('nothing to capture');
    return;
  }
  await fs.promises.mkdir(outDir, { recursive: true });

  // A warm browser someone else owns: render in it, never close it.
  const wsEndpoint = arg('browser-ws');
  let browser;
  let launch;
  if (wsEndpoint) {
    try {
      browser = await puppeteer.connect({ browserWSEndpoint: wsEndpoint, protocolTimeout: 300000, defaultViewport: null });
    } catch (e) {
      console.error(`could not reach the shared browser: ${String(e).split('\n')[0]}`);
      process.exit(4);
    }
    launch = async () => { throw new Error('the shared browser was lost'); };
    console.log(`capturing ${ids.length} scenes in a shared browser`);
  } else {
    const chromium = await findChromium(arg('chromium-bin'));
    if (!chromium) {
      console.error('no headless Chromium found (tried $CHROMIUM_BIN, PATH and well-known paths)');
      process.exit(2);
    }
    console.log(`capturing ${ids.length} scenes with ${chromium}, one at a time`);
    let started;
    try {
      started = await launchRenderBrowser({ chromium, gpu: arg('gpu', 'auto'), preferred: arg('backend'),
        log: (line) => console.log(line) });
    } catch (e) {
      if (!(e instanceof NoWebGlError)) throw e;
      console.error(e.message);
      process.exit(3);
    }
    browser = started.browser;
    launch = started.relaunch;
    console.log(`RENDERER ${started.backend.name} · ${started.gl}`);
    console.log(`BACKEND ${started.backend.key}`);
  }
  const failed = [];
  const jobs = wsEndpoint ? 1 : Math.max(1, Math.min(ids.length,
    Number.parseInt(arg('jobs', process.env.LUMA_PREVIEW_JOBS ?? '2'), 10) || 1));
  const browsers = [browser];
  const maxFps = Number.parseFloat(arg('max-fps', process.env.LUMA_PREVIEW_MAX_FPS ?? '20'));

  const renderScene = async (id, worker) => {
    console.log(`START ${id}`);
    const file = sceneFile(id);
    if (!file) {
      console.log(`FAIL ${id}: no scene file`);
      failed.push(id);
      return;
    }
    const source = await fs.promises.readFile(file);
    note(`source: ${file} · sha256 ${createHash('sha256').update(source).digest('hex')}`);
    const kind = kindOf(id);
    // A scene that crashes the browser takes only itself down.
    if (!worker.browser.connected) {
      if (wsEndpoint) {
        console.log(`FAIL ${id}: the shared browser was lost`);
        failed.push(id);
        return;
      }
      await worker.browser.close().catch(() => {});
      worker.browser = await launch();
      browsers[worker.index] = worker.browser;
    }
    let page = null;
    // In a shared browser every scene gets its own incognito context: they
    // all load from the same origin, and nothing one leaves in storage or
    // the cache may reach the next.
    let context = null;
    // The first thing the scene itself complained about, so a timeout
    // says why (a CDN import that never loaded, a WebGL error) instead of
    // just what was waited for.
    let pageProblem = '';
    try {
      if (wsEndpoint) context = await worker.browser.createBrowserContext();
      page = await (context ?? worker.browser).newPage();
      page.lumaErrors = [];
      page.lumaConsole = [];
      // The browser's own report of an uncaught error, which (unlike the
      // 'pageerror' event) says where in the scene's file it happened, so a
      // repair can be pointed at the line instead of searching 60 kB for it.
      const cdp = await page.createCDPSession();
      await cdp.send('Runtime.enable');
      cdp.on('Runtime.exceptionThrown', ({ exceptionDetails: d }) => {
        const own = (f) => f?.url === sceneUrl;
        const frame = (d.stackTrace?.callFrames ?? []).find(own) ?? (own(d) ? d : null);
        const text = String(d.exception?.description || d.text || 'error').split('\n')[0]
          .replace(/^(Uncaught\s+)?\w*Error:\s*/, '');
        const where = frame && Number.isInteger(frame.lineNumber)
          ? ` (at line ${frame.lineNumber + 1}:${(frame.columnNumber ?? 0) + 1})` : '';
        page.lumaErrors.push(text + where);
        pageProblem ||= `page error: ${text}${where}`;
      });
      // Errors a scene catches and logs instead of letting them escape.
      cdp.on('Runtime.consoleAPICalled', (e) => {
        if (e.type !== 'error') return;
        const first = e.args?.[0];
        const text = String(first?.description || first?.value || 'error').split('\n')[0]
          .replace(/^\w*Error:\s*/, '').slice(0, 300);
        const frame = (e.stackTrace?.callFrames ?? []).find(
          (f) => f.url === sceneUrl);
        const where = frame && Number.isInteger(frame.lineNumber)
          ? ` (at line ${frame.lineNumber + 1}:${(frame.columnNumber ?? 0) + 1})` : '';
        const note = `${text}${where}`;
        if (page.lumaConsole.length < 5 && !page.lumaConsole.includes(note)) page.lumaConsole.push(note);
      });
      page.on('requestfailed', (r) => {
        if (/\.(m?js)(\?|$)/.test(r.url())) pageProblem ||= `could not load ${r.url()} (${r.failure()?.errorText ?? 'failed'})`;
      });
      await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
      step(0.02, 'loading the scene');
      const framing = framingOf(id);
      // Engine and PC scenes keep their own clock; with a saved framing
      // they get just the camera hook.
      if (kind !== 'pagoda' && maxFps > 0) await page.evaluateOnNewDocument(capFrameRate, maxFps);
      if (!GLB_KINDS.has(kind)) await page.evaluateOnNewDocument(relaxWebGl);
      await page.evaluateOnNewDocument(installMainCanvas);
      if (WEAPON_SKIN_KINDS.has(kind)) {
        await page.evaluateOnNewDocument(() => { window.__lumaWeaponSkinBanner = true; });
      }
      if (kind === 'pagoda') await page.evaluateOnNewDocument(installShotControl);
      else if (framing) await page.evaluateOnNewDocument(installShotControl, { clock: false });
      if (GLB_KINDS.has(kind)) {
        const glb = repairGlb(await fs.promises.readFile(file));
        validateGlb(glb, id);
        await isolatePage(page, (kind === 'cathedral' ? cathedralViewerHtml : modelViewerHtml)(glb.toString('base64')));
        await page.goto(sceneUrl, { waitUntil: 'domcontentloaded', timeout: 120000 });
        const modelLoad = await page.waitForFunction(
          '(() => window.__lumaCathedral)()',
          { timeout: 120000, polling: 250 },
        );
        const loadResult = await modelLoad.jsonValue();
        if (loadResult.error) {
          if (/no enclosed interior|no geometry/.test(loadResult.error)) throw new BadSceneError(loadResult.error);
          throw new Error(loadResult.error);
        }
        if (kind === 'cathedral') note(`interior camera ${loadResult.eye} -> ${loadResult.target}`);
        await sleep(1000);
      } else {
        await isolatePage(page, source.toString('utf8'));
        await page.goto(sceneUrl, { waitUntil: 'domcontentloaded', timeout: 120000 });
      }
      if (kind === 'pagoda') await shootPagoda(page, framing);
      else if (!GLB_KINDS.has(kind)) {
        if (kind === 'engine') await shootEngine(page);
        else if (kind === 'server_rack') await shootServerRack(page);
        else if (kind === 'keyboard') await shootKeyboard(page);
        else if (kind === 'cruise_ship') await shootCruiseShip(page);
        else if (kind === 'world_timeline' || kind === 'cyberpunk_svg') await shootSvgScene(page);
        else if (kind === 'website_landing_page') await shootWebsiteLandingPage(page);
        // Its opening animation runs up to six seconds before it holds still.
        else if (kind === 'website_luma') await shootWebsiteLandingPage(page, 8000);
        else if (kind === 'website_3d_showcase') await shoot3dWebsite(page);
        else if (DOCUMENT_KINDS.has(kind)) await shootDocument(page);
        else if (SCORED_TASK_KINDS.has(kind)) await page.waitForSelector('main h2');
        else if (WEAPON_SKIN_KINDS.has(kind)) await shootWeaponSkin(page);
        else if (CANVAS_SCENE_KINDS.has(kind)) await shootCanvasScene(page);
        else await shootPc(page);
        if (framing) note(`framing: ${(await applyFraming(page, framing)).camera}`);
      }
      // For canvas scenes, capture the drawing itself without the surrounding
      // controls, labels or splash screens. Validate after hiding them so UI
      // cannot make an empty canvas look like a successful render.
      const canvasKinds = new Set(['pagoda', 'engine', 'pc', 'server_rack', 'cruise_ship', ...CANVAS_SCENE_KINDS]);
      if (canvasKinds.has(kind)) {
        const screen = await sceneScreen(page);
        // Panels over the canvas are no reason to fail: they are hidden next, and
        // the check for a blank frame below judges what is really there.
        if (screen.error || screen.loading) {
          throw new BadSceneError(`scene did not reach a visible drawing${screen.error || screen.loading ? `: ${screen.error || screen.loading}` : ''}`);
        }
        await hideOverlays(page);
        await sleep(500);
      }
      step(0.97, 'capturing');
      const clip = canvasKinds.has(kind) && !framing ? await sceneClip(page) : null;
      if (clip) note(`cropped to the canvas (${Math.round(clip.width)}×${Math.round(clip.height)})`);
      const png = await page.screenshot(clip ? { type: 'png', clip } : { type: 'png' });
      // Low contrast alone is not blank: an underlit rack or garden still
      // draws a figure over its background.
      if (isBlank(lumaStats(png))) throw new BadSceneError('blank frame (solid colour)');
      // Write beside the target and rename, so the server never serves a
      // half-written banner.
      const target = path.join(outDir, `${id}.png`);
      await fs.promises.writeFile(`${target}.tmp`, png);
      await fs.promises.rename(`${target}.tmp`, target);
      console.log(`OK   ${id}`);
    } catch (e) {
      const reason = String(e).split('\n')[0];
      const problem = pageProblem || (page?.lumaConsole?.length ? `console error: ${page.lumaConsole[0]}` : '');
      console.log(`FAIL ${id}: ${problem ? `${reason} (${problem.slice(0, 300)})` : reason}`);
      failed.push(id);
      if (e instanceof BadSceneError) {
        await fs.promises.rm(path.join(outDir, `${id}.png`), { force: true }).catch(() => {});
      }
    } finally {
      if (page) await page.close().catch(() => {});
      if (context) await context.close().catch(() => {});
      // A breather for the GPU before the next scene; none after the last.
      if (queue.length > 0) await sleep(1000);
    }
  };

  const queue = [...ids];
  const runWorker = async (index) => {
    const worker = { index, browser: index === 0 ? browser : await launch() };
    browsers[index] = worker.browser;
    for (let id = queue.shift(); id !== undefined; id = queue.shift()) {
      await sceneContext.run(id, () => renderScene(id, worker));
    }
  };
  if (jobs > 1) console.log(`rendering ${jobs} scenes at a time`);
  try {
    await Promise.all(Array.from({ length: jobs }, (_, i) => runWorker(i)));
  } finally {
    if (wsEndpoint) {
      if (!browser.connected) process.exitCode = 4;
      await browser.disconnect().catch(() => {});
    } else {
      await Promise.all(browsers.map((b) => b.close().catch(() => {})));
    }
  }
  console.log(`done: ${ids.length - failed.length} ok, ${failed.length} failed`);
  if (failed.length > 0) console.log('failed: ' + failed.join(', '));
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
