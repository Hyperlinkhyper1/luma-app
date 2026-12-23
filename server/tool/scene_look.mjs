// The benchmark judge's eyes and hands (server/lib/benchmark_judge.dart): opens
// one scene in the isolated renderer, walks around it or carries out the steps
// a model asked for, and answers with every picture on one sheet.
//
// Each look opens the scene afresh, so nothing has to stay open while the
// model thinks, and the same steps always start from the same place.
import { GLB_KINDS, canvasVisible, capFrameRate, installMainCanvas, pressStart, relaxWebGl, repairGlb, sceneScreen } from './scene_page.mjs';
import { closeContext, within } from './film_render.mjs';
import { H, W } from './render_browser.mjs';
import { isolatePage, sceneUrl } from './renderer_network.mjs';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export const MAX_STEPS = 6;
const MAX_CONTROLS = 30;
const LOOK_TIMEOUT_MS = 170000;
const SHEET_TIMEOUT_MS = 45000;
const KEYS = new Set(['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space', 'Enter', 'Escape', 'Tab', 'Shift', 'Backspace', 'Home', 'End', 'PageUp', 'PageDown']);

const number = (v, low, high) => {
  const n = typeof v === 'string' && v.trim() !== '' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? Math.min(high, Math.max(low, n)) : null;
};
const words = (v, most) => (typeof v === 'string' || typeof v === 'number' ? String(v).replace(/\s+/g, ' ').trim().slice(0, most) : '');

// One step as the page helpers take it, or `{ do: 'none', problem }` when it
// makes no sense: that is told on the sheet rather than failing the look.
function cleanStep(raw) {
  const kind = words(raw?.do, 20).toLowerCase();
  const bad = (problem) => ({ do: 'none', problem });
  const control = number(raw?.control, 1, 999);
  const text = words(raw?.text, 80);
  switch (kind) {
    case 'orbit': {
      const right = number(raw.right, -360, 360) ?? 0;
      const up = number(raw.up, -90, 90) ?? 0;
      return right || up ? { do: kind, right, up } : bad('orbit needs right or up in degrees');
    }
    case 'zoom': {
      const amount = number(raw.amount, -20, 20);
      return amount ? { do: kind, amount } : bad('zoom needs an amount');
    }
    case 'scroll': {
      const amount = number(raw.amount, -20, 20);
      return amount ? { do: kind, amount } : bad('scroll needs an amount in screens');
    }
    case 'click': {
      const x = number(raw.x, 0, 100);
      const y = number(raw.y, 0, 100);
      if (control !== null) return { do: kind, control: Math.round(control) };
      if (text) return { do: kind, text };
      return x !== null && y !== null ? { do: kind, x, y } : bad('click needs a control number, its text, or x and y');
    }
    case 'drag': {
      const at = [raw.x, raw.y, raw.to_x, raw.to_y].map((v) => number(v, 0, 100));
      return at.includes(null) ? bad('drag needs x, y, to_x and to_y') : { do: kind, at };
    }
    case 'set': {
      const value = words(raw.value, 200);
      if (control === null && !text) return bad('set needs a control number or its text');
      return control !== null ? { do: kind, control: Math.round(control), value } : { do: kind, text, value };
    }
    case 'key': {
      const asked = words(raw.key, 12);
      const key = asked === '' || /^space$/i.test(asked) ? 'Space' : [...KEYS].find((k) => k.toLowerCase() === asked.toLowerCase()) ?? asked;
      if (!KEYS.has(key) && !/^[a-z0-9]$/i.test(key)) return bad(`there is no key "${asked}"`);
      return { do: kind, key, seconds: number(raw.seconds, 0, 10) ?? 0 };
    }
    case 'wait': return { do: kind, seconds: number(raw.seconds, 0.5, 20) ?? 3 };
    default: return bad(`there is no step "${kind}"`);
  }
}

// `null` asks for the tour.
export function validateSteps(value) {
  if (value == null) return null;
  if (!Array.isArray(value) || value.length === 0 || value.length > MAX_STEPS) throw new Error('Invalid steps.');
  return value.map(cleanStep);
}

export function describeStep(s) {
  const target = s.control ? `control ${s.control}` : `“${s.text}”`;
  switch (s.do) {
    case 'orbit': return ['orbit', s.right && `${Math.abs(s.right)}° ${s.right > 0 ? 'right' : 'left'}`, s.up && `${Math.abs(s.up)}° ${s.up > 0 ? 'up' : 'down'}`].filter(Boolean).join(' ');
    case 'zoom': return s.amount > 0 ? `zoom in ${s.amount}` : `zoom out ${-s.amount}`;
    case 'scroll': return `scroll ${s.amount > 0 ? 'down' : 'up'} ${Math.abs(s.amount)}`;
    case 'click': return s.x === undefined ? `click ${target}` : `click at ${s.x}, ${s.y}`;
    case 'drag': return `drag ${s.at[0]}, ${s.at[1]} to ${s.at[2]}, ${s.at[3]}`;
    case 'set': return `set ${target} to ${s.value}`;
    case 'key': return `key ${s.key}${s.seconds ? ` for ${s.seconds} s` : ''}`;
    case 'wait': return `wait ${s.seconds} s`;
    default: return s.problem;
  }
}

// Installed before the page's own scripts. Controls keep the number they first
// got, so a menu that opens later adds numbers instead of shifting them.
export function installControls() {
  // A link that leaves the page would leave the judge with nothing to look at.
  window.addEventListener('click', (e) => {
    const link = e.target?.closest?.('a[href]');
    if (link && link.href.split('#')[0] !== location.href.split('#')[0]) e.preventDefault();
  });
  const known = [];
  const selector = 'button,[role=button],[role=tab],[role=switch],[role=checkbox],[role=radio],[role=slider],input,select,textarea,summary,a[href],[onclick]';
  const seen = (el) => {
    const r = el.getBoundingClientRect();
    return r.width >= 4 && r.height >= 4 && el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true });
  };
  const label = (el) => {
    const own = el.getAttribute('aria-label') || (el.labels?.[0]?.innerText) || (/^(input|select|textarea)$/i.test(el.tagName) ? '' : el.innerText)
      || el.title || el.placeholder || el.name || el.id || (el.type === 'button' || el.type === 'submit' ? el.value : '')
      || (/^(input|select)$/i.test(el.tagName) ? el.parentElement?.innerText : '');
    return String(own || '').replace(/\s+/g, ' ').trim().slice(0, 48);
  };
  const kind = (el) => {
    const tag = el.tagName.toLowerCase();
    if (tag === 'input') return el.type === 'range' ? 'slider' : ['checkbox', 'radio', 'button', 'submit'].includes(el.type) ? el.type : `${el.type} field`;
    if (tag === 'a') return 'link';
    if (tag === 'summary') return 'fold-out';
    return el.getAttribute('role') || (tag === 'div' || tag === 'span' ? 'button' : tag);
  };
  // A button drawn in an SVG has no click() of its own.
  const press = (el) => (typeof el.click === 'function' ? el.click() : el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window })));
  window.__lumaControls = {
    list(most) {
      for (const el of document.querySelectorAll(selector)) if (!known.includes(el) && el.type !== 'hidden' && seen(el)) known.push(el);
      const out = [];
      for (const [i, el] of known.entries()) {
        if (out.length >= most || !el.isConnected || !seen(el)) continue;
        out.push({
          n: i + 1, type: kind(el), label: label(el),
          ...(el.type === 'range' ? { min: el.min || '0', max: el.max || '100', value: el.value } : {}),
          ...(el.tagName === 'SELECT' ? { options: [...el.options].slice(0, 10).map((o) => o.text.trim().slice(0, 30)) } : {}),
          ...(el.type === 'checkbox' || el.type === 'radio' ? { on: el.checked } : {}),
          ...(el.disabled ? { disabled: true } : {}),
        });
      }
      return out;
    },
    find({ control, text }) {
      this.list(0);
      if (control) return known[control - 1] ?? null;
      const want = text.toLowerCase();
      const all = known.filter((el) => el.isConnected && seen(el));
      return all.find((el) => label(el).toLowerCase() === want) ?? all.find((el) => label(el).toLowerCase().includes(want)) ?? null;
    },
    // Where to press it, or null after pressing it from script because
    // something else lies on top.
    aim(target) {
      const el = this.find(target);
      if (!el) return { missing: true };
      el.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      const r = el.getBoundingClientRect();
      const x = r.x + r.width / 2, y = r.y + r.height / 2;
      const top = document.elementFromPoint(x, y);
      if (top && (top === el || el.contains(top) || top.contains(el))) return { x, y };
      press(el);
      return { done: true };
    },
    set(target, value) {
      const el = this.find(target);
      if (!el) return { missing: true };
      if (el.type === 'checkbox' || el.type === 'radio') {
        const on = !/^(off|false|0|no)$/i.test(value);
        if (el.checked !== on) press(el);
        return { ok: true };
      }
      if (el.tagName === 'SELECT') {
        const want = value.toLowerCase();
        const option = [...el.options].find((o) => o.text.trim().toLowerCase() === want || o.value.toLowerCase() === want)
          ?? [...el.options].find((o) => o.text.toLowerCase().includes(want));
        if (!option) return { problem: 'has no such option' };
        el.value = option.value;
      } else if ('value' in el && /^(input|textarea)$/i.test(el.tagName)) {
        const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, value);
      } else return { problem: 'takes no value' };
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.dispatchEvent(new Event('change', { bubbles: true }));
      return { ok: true };
    },
    // The drawing, and a spot on it that no panel covers.
    stage() {
      const canvas = window.__lumaMainCanvas?.();
      const svg = [...document.querySelectorAll('svg')].sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0];
      const el = canvas && canvas.clientWidth * canvas.clientHeight > innerWidth * innerHeight * 0.2 ? canvas : svg;
      const r = el?.getBoundingClientRect() ?? { x: 0, y: 0, width: innerWidth, height: innerHeight };
      const spots = [[0.5, 0.5], [0.42, 0.45], [0.58, 0.45], [0.5, 0.35], [0.5, 0.65], [0.35, 0.5], [0.65, 0.5], [0.3, 0.3], [0.7, 0.7]]
        .map(([x, y]) => [r.x + r.width * x, r.y + r.height * y]);
      const free = spots.find(([x, y]) => { const top = document.elementFromPoint(x, y); return top && (top === el || el?.contains(top)); });
      const [x, y] = free ?? [innerWidth / 2, innerHeight / 2];
      return { x, y, width: r.width, height: r.height, canvas: el === canvas && !!canvas };
    },
  };
}

function glbViewer(base64) {
  const three = 'https://cdn.jsdelivr.net/npm/three@0.160.0';
  return `<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;height:100%;overflow:hidden;background:#23242e}canvas{display:block}p{color:#fff;font:16px sans-serif;margin:24px}</style></head><body>
<script type="module">
try {
  const THREE = await import('${three}/build/three.module.js');
  const { GLTFLoader } = await import('${three}/examples/jsm/loaders/GLTFLoader.js');
  const { OrbitControls } = await import('${three}/examples/jsm/controls/OrbitControls.js');
  const { RoomEnvironment } = await import('${three}/examples/jsm/environments/RoomEnvironment.js');
  const bytes = Uint8Array.from(atob('${base64}'), (c) => c.charCodeAt(0));
  const gltf = await new GLTFLoader().parseAsync(bytes.buffer, '');
  const renderer = new THREE.WebGLRenderer({ antialias: true });
  renderer.setSize(innerWidth, innerHeight);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  document.body.append(renderer.domElement);
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x23242e);
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  const sun = new THREE.DirectionalLight(0xffffff, 1.6);
  sun.position.set(3, 5, 4);
  scene.add(sun, gltf.scene);
  const box = new THREE.Box3().setFromObject(gltf.scene);
  if (box.isEmpty()) throw new Error('the model has no geometry');
  const centre = box.getCenter(new THREE.Vector3()), reach = box.getSize(new THREE.Vector3()).length() / 2;
  const camera = new THREE.PerspectiveCamera(40, innerWidth / innerHeight, reach / 2000, reach * 40);
  camera.position.copy(centre).add(new THREE.Vector3(0.75, 0.45, 1).normalize().multiplyScalar(reach * 3));
  const controls = new OrbitControls(camera, renderer.domElement);
  controls.target.copy(centre);
  renderer.setAnimationLoop(() => { controls.update(); renderer.render(scene, camera); });
} catch (e) {
  const p = document.createElement('p');
  p.textContent = 'The model could not be opened: ' + (e && e.message || e);
  document.body.append(p);
}
document.documentElement.dataset.lumaViewer = 'ready';
</script></body></html>`;
}

const visible = (page) => page.evaluate(() => {
  const c = window.__lumaMainCanvas?.();
  return { canvas: !!c, drawn: !!c || document.querySelectorAll('svg').length > 0 || (document.body?.innerText.trim().length ?? 0) > 0, complete: document.readyState === 'complete' };
});

// Waits for whatever the page is to be there: past its loading card and its
// splash, with a moment for the intro. An empty or broken page is not a
// failure: that is what the judge should see.
async function settle(page, kind) {
  if (GLB_KINDS.has(kind)) {
    await page.waitForSelector('html[data-luma-viewer]', { timeout: 90000 }).catch(() => {});
    return sleep(1500);
  }
  if (/_skin$/.test(kind)) {
    const state = await page.waitForFunction(() => ['ready', 'error', 'needs-model'].includes(document.documentElement.dataset.skinState) && document.documentElement.dataset.skinState, { timeout: 90000, polling: 250 }).then((s) => s.jsonValue(), () => null);
    // The gun comes from the Workshop, not from the contestant: without it
    // there is no skin to judge.
    if (state === 'needs-model') throw new Error('the gun of this skin is missing on the server');
    return sleep(1000);
  }
  const from = Date.now();
  let pressed = false;
  for (;;) {
    const now = await visible(page);
    const { loading } = await sceneScreen(page);
    const waited = Date.now() - from;
    if (now.complete && now.drawn && !loading && (!now.canvas || await canvasVisible(page))) break;
    if (!pressed && waited > 3000) pressed = await pressStart(page);
    if (waited > (loading ? 60000 : now.canvas ? 25000 : 15000)) break;
    await sleep(500);
  }
  if (!pressed) await pressStart(page);
  await sleep(5000);
}

const pct = (v, size) => (v / 100) * size;

async function dragBy(page, x, y, dx, dy) {
  await page.mouse.move(x, y);
  await page.mouse.down();
  const steps = Math.max(4, Math.ceil(Math.hypot(dx, dy) / 20));
  for (let i = 1; i <= steps; i++) {
    await page.mouse.move(x + dx * i / steps, y + dy * i / steps);
    await sleep(16);
  }
  await sleep(60);
  await page.mouse.up();
}

// Most scenes use three.js's OrbitControls, where one full turn is one canvas
// height of dragging. Others turn at their own speed, so degrees are a guide.
async function orbit(page, { right = 0, up = 0 }) {
  const stage = await page.evaluate(() => window.__lumaControls.stage());
  let dx = -right / 360 * stage.height;
  let dy = up / 360 * stage.height;
  const most = Math.max(80, Math.min(stage.width, stage.height) * 0.35);
  while (Math.hypot(dx, dy) > 1) {
    const share = Math.min(1, most / Math.hypot(dx, dy));
    await dragBy(page, stage.x, stage.y, dx * share, dy * share);
    dx -= dx * share;
    dy -= dy * share;
  }
}

async function wheel(page, notches, size) {
  const { x, y } = await page.evaluate(() => window.__lumaControls.stage());
  await page.mouse.move(x, y);
  for (let i = 0; i < Math.ceil(Math.abs(notches)); i++) {
    await page.mouse.wheel({ deltaY: Math.sign(notches) * size });
    await sleep(60);
  }
}

// Carries out one step; answers with what went wrong, if anything did.
async function act(page, s) {
  switch (s.do) {
    case 'none': return s.problem;
    case 'orbit': await orbit(page, s); await sleep(900); return null;
    case 'zoom': await wheel(page, -s.amount, 120); await sleep(900); return null;
    case 'scroll': {
      const before = await page.evaluate(() => scrollY);
      await wheel(page, s.amount * 5, H / 5);
      await sleep(900);
      // A canvas that swallows the wheel would otherwise keep the page still.
      if (await page.evaluate(() => scrollY) === before) await page.evaluate((by) => window.scrollBy(0, by), s.amount * H);
      await sleep(600);
      return null;
    }
    case 'click': {
      if (s.x !== undefined) {
        await page.mouse.click(pct(s.x, W), pct(s.y, H));
      } else {
        const at = await page.evaluate((t) => window.__lumaControls.aim(t), s);
        if (at.missing) return `${describeStep(s).replace(/^click /, '')} was not on the page`;
        if (!at.done) await page.mouse.click(at.x, at.y);
      }
      await sleep(1800);
      return null;
    }
    case 'drag': {
      const [x, y, toX, toY] = s.at;
      await dragBy(page, pct(x, W), pct(y, H), pct(toX - x, W), pct(toY - y, H));
      await sleep(900);
      return null;
    }
    case 'set': {
      const done = await page.evaluate((t, v) => window.__lumaControls.set(t, v), s, s.value);
      if (done.missing) return 'that control was not on the page';
      if (done.problem) return `that control ${done.problem}`;
      await sleep(1500);
      return null;
    }
    case 'key':
      await page.keyboard.down(s.key);
      await sleep(Math.max(80, s.seconds * 1000));
      await page.keyboard.up(s.key);
      await sleep(900);
      return null;
    default:
      await sleep(s.seconds * 1000);
      return null;
  }
}

const picture = async (page) => Buffer.from(await page.screenshot({ type: 'jpeg', quality: 82 })).toString('base64');

// The first look every contestant gets: a film at four moments, a drawing from
// four sides, a long page from top to bottom.
async function tour(page, add) {
  await add('opening view');
  const film = await page.evaluate(() => {
    const f = window.FILM;
    return f && typeof f.seek === 'function' && f.duration > 0 ? Number(f.duration) : 0;
  });
  if (film) {
    for (const share of [0.3, 0.6, 0.88]) {
      await page.evaluate((t) => { window.FILM.pause?.(); window.FILM.seek(t); }, film * share);
      await sleep(1200);
      await add(`film at ${Math.round(film * share)} of ${Math.round(film)} s`);
    }
    return;
  }
  const { stage, tall } = await page.evaluate(() => ({
    stage: window.__lumaControls.stage(),
    tall: Math.max(document.documentElement.scrollHeight, document.body?.scrollHeight ?? 0) / innerHeight,
  }));
  const steps = tall > 1.3
    ? [0.33, 0.66, 1].map((share) => ({ do: 'scroll', amount: Math.max(0.5, (tall - 1) / 3), name: `${Math.round(share * 100)}% down the page` }))
    : stage.canvas
      ? [{ do: 'orbit', right: 90, up: 0 }, { do: 'orbit', right: 90, up: 0 }, { do: 'orbit', right: 45, up: 30 }]
      : [{ do: 'wait', seconds: 4 }];
  for (const s of steps) {
    await act(page, s);
    await add(s.name ?? describeStep(s));
  }
}

const escape = (text) => String(text).replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);

async function sheet(context, shots) {
  const columns = shots.length === 1 ? 1 : 2;
  const cell = columns === 1 ? 1000 : 596;
  const page = await context.newPage();
  await page.setViewport({ width: columns * cell + (columns + 1) * 4, height: 400, deviceScaleFactor: 1 });
  await page.setContent(`<!doctype html><style>body{margin:0;padding:4px;background:#000;display:grid;grid-template-columns:repeat(${columns},${cell}px);gap:4px}figure{margin:0}img{display:block;width:${cell}px;height:${Math.round(cell * H / W)}px}figcaption{font:600 15px sans-serif;color:#fff;background:#26263a;padding:3px 8px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}</style>${
    shots.map((s, i) => `<figure><figcaption>${i + 1}. ${escape(s.caption)}</figcaption><img src="data:image/jpeg;base64,${s.jpeg}"></figure>`).join('')}`);
  await page.evaluate(() => Promise.all([...document.images].map((i) => i.decode().catch(() => {}))));
  return Buffer.from(await page.screenshot({ type: 'jpeg', quality: 74, fullPage: true })).toString('base64');
}

// Resolves to `{ jpeg, shots, controls, notes }`. [scene] is the renderer's
// checked request; [steps] null walks around the scene. Without a GPU a heavy
// scene takes seconds a frame: one that runs out of time is judged on the
// pictures it did get, and says so with `cut`.
export async function lookAtScene(scene, steps, { browser, signal, timeoutMs = LOOK_TIMEOUT_MS, maxFps = Number(process.env.LUMA_PREVIEW_MAX_FPS ?? 20) } = {}) {
  let context = await browser.createBrowserContext();
  const stop = () => { void context.close().catch(() => {}); };
  signal?.addEventListener('abort', stop, { once: true });
  let timer;
  let controls = [];
  const shots = [];
  const notes = [];
  const errors = [];
  const walk = async () => {
    const page = await context.newPage();
    page.on('pageerror', (e) => { if (errors.length < 3) errors.push(String(e?.message ?? e).split('\n')[0].slice(0, 160)); });
    page.on('dialog', (d) => { void d.dismiss().catch(() => {}); });
    await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
    if (maxFps > 0) await page.evaluateOnNewDocument(capFrameRate, maxFps);
    if (!GLB_KINDS.has(scene.kind)) await page.evaluateOnNewDocument(relaxWebGl);
    await page.evaluateOnNewDocument(installMainCanvas);
    await page.evaluateOnNewDocument(installControls);
    await isolatePage(page, GLB_KINDS.has(scene.kind) ? glbViewer(repairGlb(scene.scene).toString('base64')) : scene.scene.toString('utf8'));
    await page.goto(sceneUrl, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await settle(page, scene.kind);
    const add = async (caption) => { shots.push({ caption, jpeg: await picture(page) }); };
    const list = () => page.evaluate((most) => window.__lumaControls.list(most), MAX_CONTROLS);
    controls = await list();
    if (steps === null) {
      await tour(page, add);
    } else {
      for (const [i, s] of steps.entries()) {
        let problem;
        try { problem = await act(page, s); } catch (e) { problem = `failed: ${String(e?.message ?? e).split('\n')[0].slice(0, 120)}`; }
        if (problem) notes.push(`Step ${i + 1} (${describeStep(s)}): ${problem}.`);
        await add(describeStep(s));
      }
      controls = await list();
    }
    const screen = await sceneScreen(page);
    if (screen.error) notes.push(`The page shows an error: "${screen.error}".`);
    if (screen.loading) notes.push('The page was still loading.');
    return false;
  };
  const walking = walk();
  walking.catch(() => {});
  try {
    const cut = await Promise.race([walking, new Promise((resolve) => {
      timer = setTimeout(() => resolve(true), timeoutMs);
    })]);
    // Copies: a walk that was cut short goes on until its page is closed.
    const taken = [...shots];
    const told = [...notes];
    const found = controls;
    if (cut && taken.length === 0) throw new Error('The scene stopped answering.');
    if (cut) told.push(`Only ${taken.length} ${taken.length === 1 ? 'picture was' : 'pictures were'} taken: the judge's machine draws this scene slowly. That is no fault of the scene.`);
    if (errors.length) told.push(`Script error on the page: ${errors[0]}`);
    // Two pages share the browser's one renderer; a scene that keeps drawing
    // would only slow the sheet down. The sheet gets a context of its own:
    // closing just the page would wait for a picture still being taken.
    await closeContext(context);
    context = await browser.createBrowserContext();
    const jpeg = await within(sheet(context, taken), SHEET_TIMEOUT_MS, 'The scene stopped answering.');
    return { jpeg, shots: taken.map((s) => s.caption), controls: found, notes: told, ...(cut ? { cut } : {}) };
  } finally {
    clearTimeout(timer);
    signal?.removeEventListener('abort', stop);
    await closeContext(context);
  }
}
