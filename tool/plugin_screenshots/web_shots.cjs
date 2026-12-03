// Marketplace screenshots for the plugins whose page is a bundled web scene
// (WebView in the app), rendered with headless Edge.
//
//   flutter test tool/plugin_screenshots/scene_strings_test.dart
//   node tool/plugin_screenshots/web_shots.cjs [plugin-id ...]
//
// Serves assets/ (and an unpacked copy of the wiki site) on a loopback port,
// opens each scene at 1280x800 and writes plugins/<id>/screenshots/<name>.jpg.
// Uses puppeteer-core from server/tool/node_modules and the installed Edge.

const fs = require('fs');
const path = require('path');
const http = require('http');
const os = require('os');
const { execFileSync } = require('child_process');

const root = path.resolve(__dirname, '..', '..');
const puppeteer = require(path.join(root, 'server/tool/node_modules/puppeteer-core'));

const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.css': 'text/css', '.json': 'application/json', '.png': 'image/png',
  '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.glb': 'model/gltf-binary',
  '.gltf': 'model/gltf+json', '.wasm': 'application/wasm', '.woff2': 'font/woff2',
  '.ttf': 'font/ttf', '.webp': 'image/webp', '.ico': 'image/x-icon',
};

function wikiDir() {
  const out = path.join(os.tmpdir(), 'luma-wiki-shot');
  if (!fs.existsSync(path.join(out, 'index.html'))) {
    fs.mkdirSync(out, { recursive: true });
    execFileSync('C:/Windows/System32/tar.exe', ['-xf', path.join(root, 'assets/wiki_site/site.zip'), '-C', out]);
  }
  return out;
}

// Model Viewer opens whatever file the app hands it; for the screenshot it gets
// a generated chess king (a lathed OBJ written here, nothing borrowed).
function demoModel() {
  const profile = [
    [0, 0], [0.95, 0], [0.95, 0.12], [0.82, 0.2], [0.85, 0.3], [0.6, 0.42], [0.42, 0.6],
    [0.34, 1.0], [0.3, 1.5], [0.36, 1.62], [0.6, 1.7], [0.6, 1.78], [0.34, 1.86],
    [0.42, 2.1], [0.5, 2.3], [0.38, 2.42], [0, 2.46],
  ];
  const seg = 64, v = [], n = [], f = [];
  for (let i = 0; i < profile.length; i++) {
    const [r, y] = profile[i];
    const prev = profile[Math.max(0, i - 1)], next = profile[Math.min(profile.length - 1, i + 1)];
    const dr = next[0] - prev[0], dy = next[1] - prev[1];
    const len = Math.hypot(dr, dy) || 1;
    for (let j = 0; j < seg; j++) {
      const a = (j / seg) * Math.PI * 2, c = Math.cos(a), s = Math.sin(a);
      v.push([r * c, y, r * s]);
      n.push([(dy / len) * c, -dr / len, (dy / len) * s]);
    }
  }
  for (let i = 0; i < profile.length - 1; i++) for (let j = 0; j < seg; j++) {
    const a = i * seg + j + 1, b = i * seg + ((j + 1) % seg) + 1;
    const c = (i + 1) * seg + ((j + 1) % seg) + 1, d = (i + 1) * seg + j + 1;
    f.push([a, d, c, b]);
  }
  const fmt = (p) => p.map((x) => x.toFixed(4)).join(' ');
  return [
    ...v.map((p) => 'v ' + fmt(p)),
    ...n.map((p) => 'vn ' + fmt(p)),
    ...f.map((q) => 'f ' + q.map((k) => k + '//' + k).join(' ')),
  ].join(String.fromCharCode(10));
}

const virtual = {
  '/model_viewer/config.json': () => JSON.stringify({
    format: 'obj', file: 'demo.obj', loading: 'Loading model…', missing: 'Some textures are missing',
    error: 'Could not open this model.', play: 'Play', pause: 'Pause', reset: 'Reset view',
  }),
  '/model_viewer/demo.obj': demoModel,
};

function serve() {
  const mounts = [['/wiki/', () => wikiDir()], ['/', () => path.join(root, 'assets')]];
  const server = http.createServer((req, res) => {
    const url = decodeURIComponent(req.url.split('?')[0]);
    if (virtual[url]) { res.writeHead(200, { 'content-type': types[path.extname(url)] || 'text/plain' }); res.end(virtual[url]()); return; }
    if (url.startsWith('/__plugins/')) {
      const file = path.join(root, 'plugins', url.slice(11));
      if (fs.existsSync(file)) { res.writeHead(200, { 'content-type': 'image/jpeg' }); fs.createReadStream(file).pipe(res); return; }
    }
    const [prefix, dir] = mounts.find(([p]) => url.startsWith(p));
    let file = path.join(dir(), url.slice(prefix.length));
    // The wiki's pages link their styles and scripts from the site root.
    if (!fs.existsSync(file) && prefix === '/') file = path.join(wikiDir(), url);
    if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
    if (!fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  });
  return new Promise((r) => server.listen(0, '127.0.0.1', () => r(server)));
}

// Written by scene_strings_test.dart: the English strings the app's WebView
// bridge would send each scene.
function sceneStrings() {
  const file = path.join(os.tmpdir(), 'luma_scene_strings.json');
  if (!fs.existsSync(file)) {
    execFileSync('flutter', ['test', 'tool/plugin_screenshots/scene_strings_test.dart'], { cwd: root, shell: true });
  }
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Each scene: plugin id, file name, path under the server, how long to let it
// run, and an optional in-page setup step.
const scenes = require('./web_scenes.cjs');

(async () => {
  const only = process.argv.slice(2);
  const server = await serve();
  const base = `http://127.0.0.1:${server.address().port}`;
  const edgeRoot = 'C:/Program Files (x86)/Microsoft/Edge/Application';
  const version = fs.readdirSync(edgeRoot).filter((d) => /^\d+\./.test(d)).sort().pop();
  const env = Object.fromEntries(
    Object.entries(process.env).filter(
      ([k]) => !/^(BAGGAGE|__COMPAT_LAYER|CHROME_CRASHPAD_PIPE_NAME)$/.test(k),
    ),
  );
  const browser = await puppeteer.launch({
    executablePath: `${edgeRoot}/${version}/msedge.exe`,
    headless: 'new',
    env,
    args: ['--no-sandbox', '--use-angle=d3d11', '--enable-unsafe-swiftshader', '--lang=en-US'],
  });
  for (const scene of scenes) {
    if (only.length && !only.includes(scene.id)) continue;
    const page = await browser.newPage();
    await page.setViewport({ width: 1280, height: 800, deviceScaleFactor: 1.25 });
    const errors = [];
    page.on('pageerror', (e) => errors.push(e.message));
    if (process.env.SHOT_DEBUG) page.on('console', (m) => console.log('   console:', m.text().slice(0, 200)));
    try {
      await page.goto(base + scene.path, { waitUntil: 'load', timeout: 60000 });
      if (scene.strings) {
        await page.evaluate((payload) => window.LumaSceneI18n?.set(payload), sceneStrings()[scene.strings]);
      }
      await sleep(scene.wait ?? 3000);
      if (scene.setup) {
        await page.evaluate(scene.setup);
        await sleep(scene.after ?? 2000);
      }
      const dir = path.join(root, 'plugins', scene.id, 'screenshots');
      fs.mkdirSync(dir, { recursive: true });
      await page.screenshot({ path: path.join(dir, `${scene.name}.jpg`), type: 'jpeg', quality: 84 });
      if (process.env.SHOT_DEBUG) console.log('   text:', (await page.evaluate(() => document.body.innerText)).slice(0, 300).replace(/s+/g, ' '));
      console.log(`ok   ${scene.id} ${scene.name}${errors.length ? '  (page errors: ' + errors.slice(0, 2).join(' | ') + ')' : ''}`);
    } catch (e) {
      console.log(`FAIL ${scene.id} ${scene.name}: ${e.message}`);
    }
    await page.close();
  }
  await browser.close();
  server.close();
})();
