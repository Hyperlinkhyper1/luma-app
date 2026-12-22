// What render_previews.mjs (banners) and scene_look.mjs (the benchmark judge)
// share: reading a benchmark page they know nothing about, and the scripts
// installed in it before its own run.

// Whether the scene's canvas is what's on screen, rather than a loading or
// splash overlay drawn over it. Transparent HUD layers don't count as
// covering; only elements with a mostly opaque background do.
export async function canvasVisible(page) {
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
export async function pressStart(page) {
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

// Visible text that means the page gave up instead of drawing.
export const ERROR_SCREEN =
  /webgl\s*(2(\.0)?\s*)?(is\s+)?(not\s+|un)(available|supported)|(failed|unable) to (initiali[sz]e|create|get)\s+(a\s+)?webgl|your (browser|device) does(n't| not) support|error creating webgl/i;

// Visible text that means the page is still getting ready: a verb, then an
// ellipsis or a percentage within the same short label.
export const LOADING_SCREEN =
  /\b(loading|generating|initiali[sz]ing|preparing|compiling|building|baking|downloading)\b[^\n]{0,40}?(\.\.\.|…|\d+\s*%)/i;

export async function sceneScreen(page) {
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

// Nobody watches these frames live, so a scene may draw at most maxFps times
// a second: on SwiftShader every frame costs real CPU, and the long settle
// waits below would otherwise spend a core each on frames that are thrown
// away. Callbacks still run inside a real animation frame, so clock-driven
// animation keeps its speed (in coarser steps) and a scene's own errors are
// reported where they happen.
export function capFrameRate(maxFps) {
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
export function installMainCanvas() {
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
export function relaxWebGl() {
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

// Kinds stored as a .glb rather than a page.
export const GLB_KINDS = new Set(['cathedral', 'asset_blender']);

// Models often write a wrong total length (or a wrong last-chunk length) into
// the GLB header. Loaders reject that outright, so rewrite the lengths from
// the bytes actually present before validating.
export function repairGlb(input) {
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
