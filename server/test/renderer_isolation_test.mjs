import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import http from 'node:http';
import { createRequire } from 'node:module';
import test from 'node:test';
import { closeContext } from '../tool/film_render.mjs';
import { browserNetworkArgs, isolatePage, sceneUrl, vendorBody, vendorResource } from '../tool/renderer_network.mjs';
import { closeRenderBrowsers, createBrowserPool, createRendererServer, launchWarmBrowser, createSlots, defaultRenderSlots, renderWithProcess, runLuauWithProcess, runRobotBattles, validateScene } from '../tool/renderer_service.mjs';

test('container syscall profile keeps default denial and supports glibc thread fallback', async () => {
  const profile = JSON.parse(await fs.readFile(new URL('../renderer-seccomp.json', import.meta.url), 'utf8'));
  assert.equal(profile.defaultAction, 'SCMP_ACT_ERRNO');
  const clone3 = profile.syscalls.find((rule) => rule.names.includes('clone3'));
  assert.equal(clone3.action, 'SCMP_ACT_ERRNO');
  assert.equal(clone3.errnoRet, 38);
  for (const name of ['clone', 'setns', 'unshare', 'chroot']) {
    assert.ok(profile.syscalls.some((rule) => rule.action === 'SCMP_ACT_ALLOW' && rule.names.includes(name) && !rule.args?.length));
  }
});

test('vendor allowlist rejects local files, private hosts, unknown packages and traversal', () => {
  for (const url of ['file:///data/secret.key', 'http://127.0.0.1:8080/admin',
    'https://cdn.jsdelivr.net.evil.test/npm/three@0.160.0/build/three.module.js',
    'https://unpkg.com/evil@0.160.0/build/three.module.js',
    'https://unpkg.com/three@9.0.0/build/three.module.js',
    'https://cdn.jsdelivr.net/npm/three@0.160.0/%2e%2e/%2e%2e/secret.key',
    'https://user:password@unpkg.com/three@0.160.0/build/three.module.js',
    'https://unpkg.com/three@0.160.0/examples/textures/private.jpg']) {
    assert.equal(vendorResource(url), null, url);
  }
});

test('all pinned Three.js versions are served locally with their own APIs', async () => {
  const manifest = JSON.parse(await fs.readFile(new URL('../tool/package.json', import.meta.url), 'utf8'));
  for (const alias of Object.keys(manifest.dependencies).filter((name) => name.startsWith('three-'))) {
    const version = alias.slice(6);
    const body = await vendorBody(`https://cdn.jsdelivr.net/npm/three@${version}/build/three.module.js`);
    assert.ok(body?.length > 1000, version);
    const controls = await vendorBody(`https://unpkg.com/three@${version}/examples/jsm/controls/OrbitControls.js`);
    assert.ok(controls?.includes('OrbitControls'), version);
    assert.ok(controls.includes(`three@${version}/build/three.module.js`), version);
  }
  assert.ok((await vendorBody('https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js')).length > 1000);
  // One copy of three per page, whichever address the page used for it.
  for (const url of ['https://cdn.jsdelivr.net/npm/three@0.170.0/+esm', 'https://unpkg.com/three@0.170.0/build/three.module.js']) {
    assert.equal(await vendorBody(url), `export * from 'https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js';\n`, url);
  }
  assert.ok((await vendorBody('https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/controls/OrbitControls.js/+esm')).includes('three@0.170.0/build/three.module.js'));
  assert.ok((await vendorBody('https://cdn.jsdelivr.net/npm/@google/model-viewer@3.5.0/dist/model-viewer.min.js')).length > 1000);
});

test('the import-map polyfill is answered with a no-op, not blocked', async () => {
  for (const url of ['https://unpkg.com/es-module-shims@1.8.0/dist/es-module-shims.js',
    'https://cdn.jsdelivr.net/npm/es-module-shims@1.10.0/dist/es-module-shims.min.js']) {
    const body = await vendorBody(url);
    assert.equal(typeof body, 'string', url);
    assert.equal(body.replace(/\/\*[\s\S]*?\*\//g, '').trim(), '', url);
  }
  for (const url of ['https://unpkg.com/es-module-shims@1.8.0/dist/other.js',
    'https://cdnjs.cloudflare.com/es-module-shims@1.8.0/dist/es-module-shims.js',
    'https://unpkg.com/es-module-shims@1.8.0/dist/%2e%2e/es-module-shims.js']) {
    assert.equal(vendorResource(url), null, url);
  }
});

test('page interceptor supplies the scene and aborts unapproved requests', async () => {
  let handler;
  const mainFrame = {};
  const page = { setBypassServiceWorker: async (v) => assert.equal(v, true),
    setRequestInterception: async (v) => assert.equal(v, true),
    mainFrame: () => mainFrame, on: (event, callback) => { assert.equal(event, 'request'); handler = callback; } };
  await isolatePage(page, '<h1>scene</h1>');
  const request = (url, method = 'GET', frame = mainFrame) => ({
    url: () => url, method: () => method, isNavigationRequest: () => true, frame: () => frame,
    respond: async (result) => result, abort: async () => 'blocked', continue: async () => 'continued',
    isInterceptResolutionHandled: () => false,
  });
  const scene = await handler(request(sceneUrl));
  assert.equal(scene.body, '<h1>scene</h1>');
  assert.match(scene.headers['Content-Security-Policy'], /form-action 'none'/);
  assert.equal(await handler(request('file:///data/secret.key')), 'blocked');
  assert.equal(await handler(request('http://server:8080/secret')), 'blocked');
  assert.equal(await handler(request(sceneUrl, 'POST')), 'blocked');
  assert.equal(await handler(request(sceneUrl, 'GET', {})), 'blocked');
});

test('renderer API validates identity and returns PNG bytes without exposing error details', async (t) => {
  const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0]);
  let scene;
  const server = createRendererServer({ render: async (s) => { scene = s; return { png, backend: 'sandbox', detail: 'frame' }; } });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
  const endpoint = `http://127.0.0.1:${server.address().port}/render`;
  const payload = { id: 'pc_test', kind: 'pc', scene: Buffer.from('<html>scene</html>').toString('base64') };
  let response = await fetch(endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
  assert.equal(response.status, 200);
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), png);
  assert.equal(scene.scene.toString(), '<html>scene</html>');
  for (const invalid of [{ ...payload, id: '../secret' }, { ...payload, scene: 'not base64' },
    { ...payload, framing: { px: 'no' } }]) {
    response = await fetch(endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(invalid) });
    assert.equal(response.status, 400);
  }
  assert.throws(() => validateScene({ ...payload, kind: '../../secret' }));
});

test('renders past the slot count queue instead of running side by side', async (t) => {
  const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0]);
  let running = 0;
  let peak = 0;
  const server = createRendererServer({ renderSlots: 2, render: async () => {
    peak = Math.max(peak, ++running);
    await new Promise((r) => setTimeout(r, 40));
    running--;
    return { png, backend: 'sandbox', detail: '' };
  } });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
  const endpoint = `http://127.0.0.1:${server.address().port}/render`;
  const body = JSON.stringify({ id: 'pc_test', kind: 'pc', scene: Buffer.from('<html></html>').toString('base64') });
  const statuses = await Promise.all(Array.from({ length: 5 }, () =>
    fetch(endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body }).then((r) => r.status)));
  assert.deepEqual(statuses, [200, 200, 200, 200, 200]);
  assert.equal(peak, 2);
});

test('a cancelled render leaves the queue without taking a slot', async () => {
  const slots = createSlots(1);
  await slots.acquire();
  const controller = new AbortController();
  const waiting = slots.acquire(controller.signal);
  assert.equal(slots.waiting, 1);
  controller.abort();
  await assert.rejects(waiting, /cancelled/);
  assert.equal(slots.waiting, 0);
  slots.release();
  await slots.acquire();
});

test('a drawing a model waits for goes ahead of queued scenes', async () => {
  const slots = createSlots(1);
  await slots.acquire();
  const order = [];
  const queue = [
    slots.acquire().then(() => order.push('scene')),
    slots.acquire(undefined, { first: true }).then(() => order.push('image 1')),
    slots.acquire(undefined, { first: true }).then(() => order.push('image 2')),
  ];
  for (const _ of queue) { slots.release(); }
  await Promise.all(queue);
  assert.deepEqual(order, ['image 1', 'image 2', 'scene']);
});

test('a page that never closes does not hold its slot', async () => {
  await closeContext({ close: () => new Promise(() => {}) }, 20);
});

test('render slots default to half the cores, at most two, unless set', () => {
  assert.equal(defaultRenderSlots({}, 1), 1);
  assert.equal(defaultRenderSlots({}, 4), 2);
  assert.equal(defaultRenderSlots({}, 32), 2);
  assert.equal(defaultRenderSlots({ LUMA_RENDERER_CONCURRENCY: '5' }, 4), 5);
  assert.equal(defaultRenderSlots({ LUMA_RENDERER_CONCURRENCY: '' }, 4), 2);
});

test('Chromium renders vendored Three.js while HTTP, files, WebSockets and worker requests stay blocked',
  { skip: !process.env.LUMA_TEST_CHROMIUM, timeout: 60000 }, async (t) => {
    const require = createRequire(new URL('../tool/package.json', import.meta.url));
    const puppeteer = require('puppeteer-core');
    let requests = 0;
    const trap = http.createServer((req, res) => { requests++; res.end('secret'); });
    trap.on('upgrade', (_, socket) => { requests++; socket.destroy(); });
    await new Promise((r) => trap.listen(0, '127.0.0.1', r));
    t.after(() => new Promise((r) => trap.close(r)));
    const address = `127.0.0.1:${trap.address().port}`;
    const browser = await puppeteer.launch({ executablePath: process.env.LUMA_TEST_CHROMIUM,
      headless: true, args: [...browserNetworkArgs, '--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
    t.after(() => browser.close());
    const page = await browser.newPage();
    await isolatePage(page, `<!doctype html><script type="module">
import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js';
const renderer = new THREE.WebGLRenderer(); document.body.append(renderer.domElement);
renderer.setSize(100,100); renderer.setClearColor(0x7a9911); renderer.render(new THREE.Scene(),new THREE.PerspectiveCamera());
window.__threeLoaded = THREE.REVISION;
fetch('http://${address}/secret').catch(()=>{});
fetch('file:///data/secret.key').catch(()=>{});
try { new WebSocket('ws://${address}/secret'); } catch {}
const worker = new Worker(URL.createObjectURL(new Blob(["fetch('http://${address}/worker').catch(()=>{});"],{type:'text/javascript'})));
window.__complete = true;</script>`);
    await page.goto(sceneUrl);
    await page.waitForFunction('window.__complete === true');
    assert.equal(await page.evaluate(() => window.__threeLoaded), '160');
    assert.ok((await page.screenshot()).length > 1000);
    // New targets have no interceptor or inherited CSP; the browser proxy
    // must still prevent them reaching loopback or connected services.
    const unfiltered = await browser.newPage();
    await unfiltered.evaluate(async (host) => {
      await fetch(`http://${host}/unfiltered`).catch(() => {});
    }, address);
    await unfiltered.close();
    await new Promise((r) => setTimeout(r, 700));
    assert.equal(requests, 0);
  });

test('isolated renderer service produces a real PNG through its HTTP contract',
  { skip: !process.env.LUMA_TEST_CHROMIUM, timeout: 60000 }, async (t) => {
    const original = process.env.LUMA_CHROMIUM_BIN;
    process.env.LUMA_CHROMIUM_BIN = process.env.LUMA_TEST_CHROMIUM;
    t.after(() => {
      if (original === undefined) delete process.env.LUMA_CHROMIUM_BIN;
      else process.env.LUMA_CHROMIUM_BIN = original;
    });
    t.after(closeRenderBrowsers);
    const server = createRendererServer({ render: renderWithProcess });
    await new Promise((r) => server.listen(0, '127.0.0.1', r));
    t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
    const scene = '<!doctype html><style>body{margin:0;background:#fff;color:#111;font:80px sans-serif}header{background:#239475;padding:80px}section{background:#c5982d;padding:60px}</style><header>Offline renderer</header><section>Isolated preview</section>';
    const response = await fetch(`http://127.0.0.1:${server.address().port}/render`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({
        id: 'website_landing_page_isolated', kind: 'website_landing_page', scene: Buffer.from(scene).toString('base64'),
      }),
    });
    assert.equal(response.status, 200, await response.clone().text());
    const png = Buffer.from(await response.arrayBuffer());
    assert.ok(png.length > 1000);
    assert.equal(png.subarray(1, 4).toString(), 'PNG');
  });

test('PCB capture continues after an opacity transition hides the loader',
  { skip: !process.env.LUMA_TEST_CHROMIUM, timeout: 60000 }, async (t) => {
    const original = process.env.LUMA_CHROMIUM_BIN;
    process.env.LUMA_CHROMIUM_BIN = process.env.LUMA_TEST_CHROMIUM;
    t.after(() => {
      if (original === undefined) delete process.env.LUMA_CHROMIUM_BIN;
      else process.env.LUMA_CHROMIUM_BIN = original;
    });
    const scene = Buffer.from(`<!doctype html>
<meta charset="utf-8">
<style>
  body { margin: 0 }
  #loader { position: fixed; inset: 0; background: black; color: white; transition: opacity .1s }
  #loader.ready { opacity: 0; pointer-events: none }
</style>
<div id="loader"><span>Generating PCB…</span></div>
<script type="module">
import * as THREE from 'https://unpkg.com/three@0.160.0/build/three.module.js';
const renderer = new THREE.WebGLRenderer();
renderer.setSize(innerWidth, innerHeight);
document.body.append(renderer.domElement);
const scene = new THREE.Scene();
const board = new THREE.Mesh(new THREE.BoxGeometry(3, 3, 0.12),
  new THREE.MeshBasicMaterial({ color: 0x199874 }));
board.rotation.set(0.35, 0.25, 0.25);
scene.add(board);
const camera = new THREE.PerspectiveCamera(45, innerWidth / innerHeight, 0.1, 100);
camera.position.z = 5;
renderer.render(scene, camera);
document.getElementById('loader').classList.add('ready');
</script>`);
    t.after(closeRenderBrowsers);
    const { png } = await renderWithProcess({ id: 'motherboard_pcb_faded_loader',
      kind: 'motherboard_pcb', scene }, AbortSignal.timeout(45000));
    assert.equal(png.subarray(1, 4).toString(), 'PNG');
  });

test('luau runs report output, failures and reject malformed requests', async (t) => {
  const runs = [];
  const server = createRendererServer({
    runLuau: async (source) => {
      runs.push(source);
      return source.includes('error(') ? { code: 1, stdout: '', stderr: 'boom' } : { code: 0, stdout: 'ok\n', stderr: '' };
    },
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
  const post = (body) => fetch(`http://127.0.0.1:${server.address().port}/luau`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  assert.deepEqual(await (await post({ source: 'print("ok")' })).json(), { code: 0, stdout: 'ok\n', stderr: '' });
  assert.deepEqual(await (await post({ source: 'error("x")' })).json(), { code: 1, stdout: '', stderr: 'boom' });
  assert.equal((await post({ source: '' })).status, 400);
  assert.equal((await post({ nope: 1 })).status, 400);
  assert.equal(runs.length, 2);
});

const robotSubmission = JSON.stringify({
  'robot.json': {
    id: 'bot', name: 'Bot', mass: 20, driveSpeed: 3,
    bodies: [{ id: 'chassis', mass: 20, pos: [0, 0.3, 0] }],
    parts: [{ id: 'hull', bodyId: 'chassis', role: 'chassis', shape: 'box', offset: [0, 0, 0], size: [0.6, 0.3, 0.8], mass: 20, hp: 80, triangles: 12 }],
    weapon: { type: 'melee', partId: 'hull', range: 1.5, damage: 15, cooldown: 0.8 },
  },
  'ai.js': 'export function update(s) { const n = s.nearestRobot(); return { drive: 1, turn: 0, weapon: n.distance < 1.5, guard: false }; }',
  'blueprint.json': { mass: 20 },
});

test('robot battles are fought in a process of their own', { timeout: 120000 }, async (t) => {
  const server = createRendererServer();
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => new Promise((r) => { server.closeAllConnections(); server.close(r); }));
  const post = (body) => fetch(`http://127.0.0.1:${server.address().port}/robot-battles`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  const { result } = await (await post({ submission: robotSubmission })).json();
  assert.equal(result.robot.id, 'bot');
  assert.equal(result.evaluation.scores.battle.matches, 6);
  assert.match((await (await post({ submission: '<html>no bundle</html>' })).json()).error, /robot-battles-bundle/);
  assert.equal((await post({ nope: 1 })).status, 400);
  const late = await runRobotBattles(robotSubmission, new AbortController().signal, { timeoutMs: 1 });
  assert.match(late.error, /in time/);
});

test('the renderer image has the Robot Battles evaluator, with the app\'s own engine', async () => {
  const docker = await fs.readFile(new URL('../Renderer.Dockerfile', import.meta.url), 'utf8');
  assert.match(docker, /tool\/robot_battles_eval\.mjs/);
  assert.match(docker, /COPY tool\/robot_battles_engine\//);
  const app = new URL('../../assets/robot_battles/engine/', import.meta.url);
  const copy = new URL('../tool/robot_battles_engine/', import.meta.url);
  const names = (await fs.readdir(app)).sort();
  assert.deepEqual((await fs.readdir(copy)).sort(), names);
  const read = async (dir, name) => (await fs.readFile(new URL(name, dir), 'utf8')).replaceAll('\r\n', '\n');
  for (const name of names) {
    assert.equal(await read(copy, name), await read(app, name), `${name}: copy assets/robot_battles/engine to server/tool/robot_battles_engine`);
  }
});

test('luau runs execute under lute with a timeout',
  { skip: !process.env.LUMA_TEST_LUTE, timeout: 60000 }, async () => {
    const lute = process.env.LUMA_TEST_LUTE;
    const signal = new AbortController().signal;
    const ok = await runLuauWithProcess('print(1 + 1)', signal, { lute });
    assert.deepEqual([ok.code, ok.stdout.trim()], [0, '2']);
    const failed = await runLuauWithProcess('error("broken fish")', signal, { lute });
    assert.notEqual(failed.code, 0);
    assert.match(failed.stderr + failed.stdout, /broken fish/);
    const slow = await runLuauWithProcess('while true do end', signal, { lute, timeoutMs: 1500 });
    assert.equal(slow.code, -1);
  });

test('warm browsers are reused after clean renders and replaced after anything else', async () => {
  const launched = [];
  const closed = [];
  const pool = createBrowserPool({ maxRenders: 3, idleMs: 30, launch: async () => {
    const entry = { browser: { connected: true }, label: 'fake', close: () => { closed.push(entry); } };
    launched.push(entry);
    return entry;
  } });
  const first = await pool.take();
  pool.give(first, true);
  assert.equal(pool.idle, 1);
  const again = await pool.take();
  assert.equal(again.browser, first.browser, 'a clean render hands its browser on');
  pool.give(again, false);
  assert.equal(closed.length, 1, 'a killed or failed render closes its browser');
  const fresh = await pool.take();
  assert.equal(launched.length, 2);
  fresh.browser.connected = false;
  pool.give(fresh, true);
  assert.equal(closed.length, 2, 'a crashed browser is never handed on');
  const worn = await pool.take();
  pool.give(worn, true);
  pool.give(await pool.take(), true);
  pool.give(await pool.take(), true);
  assert.equal(closed.length, 3, 'a browser is retired after maxRenders scenes');
  pool.give(await pool.take(), true);
  await new Promise((r) => setTimeout(r, 80));
  assert.equal(pool.idle, 0, 'an idle browser is closed after idleMs');
  assert.equal(closed.length, 4);
  const a = await pool.take();
  const b = await pool.take();
  assert.notEqual(a.browser, b.browser, 'two renders at once never share a browser');
  pool.give(a, true);
  pool.give(b, true);
  await pool.closeAll();
  assert.equal(pool.idle, 0);
  assert.equal(closed.length, 6);
});

test('a warm browser renders scene after scene without one leaking into the next',
  { skip: !process.env.LUMA_TEST_CHROMIUM, timeout: 120000 }, async (t) => {
    const original = process.env.LUMA_CHROMIUM_BIN;
    process.env.LUMA_CHROMIUM_BIN = process.env.LUMA_TEST_CHROMIUM;
    let launches = 0;
    const pool = createBrowserPool({ launch: () => { launches++; return launchWarmBrowser(); } });
    t.after(async () => {
      await pool.closeAll();
      if (original === undefined) delete process.env.LUMA_CHROMIUM_BIN;
      else process.env.LUMA_CHROMIUM_BIN = original;
    });
    const page = (script) => Buffer.from('<!doctype html><style>body{margin:0;background:#fff;font:80px sans-serif}'
      + 'header{background:#239475;padding:80px}section{background:#c5982d;padding:60px}</style>'
      + `<header>Warm browser</header><section>Second scene</section><script>${script}</script>`);
    const render = (id, script) => renderWithProcess({ id, kind: 'website_landing_page', scene: page(script) },
      AbortSignal.timeout(60000), { pool });
    // Leaves something behind on the origin every scene shares.
    const first = await render('website_landing_page_warm_one', "localStorage.setItem('left', '1');");
    assert.equal(first.png.subarray(1, 4).toString(), 'PNG');
    assert.equal(pool.idle, 1);
    // Blanks itself, which fails the render, if it can see what the last left.
    const second = await render('website_landing_page_warm_two',
      "if (localStorage.getItem('left')) document.body.replaceChildren();");
    assert.equal(second.png.subarray(1, 4).toString(), 'PNG');
    assert.equal(launches, 1, 'the second render reused the first one\'s browser');
    assert.match(second.backend, /·/);
  });
