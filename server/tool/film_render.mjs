// Draws a tool benchmark's film (server/lib/tool_benchmarks/run.dart): the
// scenes are JavaScript a model wrote, so they run in a page of their own in
// the isolated renderer, with no network and a time limit, and only pictures
// come back. ffmpeg turns the frames into an MP4.
import { spawn } from 'node:child_process';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';

export const FILM = { width: 1280, height: 720, fps: 24, maxSeconds: 60 };
const STILLS = [0.18, 0.55, 0.9];
const TRANSITION = 0.6;

export function validateFilm(value) {
  const scenes = value?.scenes;
  if (!Array.isArray(scenes) || scenes.length === 0 || scenes.length > 40) throw new Error('Invalid scenes.');
  let total = 0;
  const clean = scenes.map((s) => {
    const seconds = Number(s?.seconds);
    if (typeof s?.code !== 'string' || s.code.length > 80000 || !(seconds >= 1 && seconds <= 20)) throw new Error('Invalid scene.');
    total += seconds;
    return { code: s.code, seconds, transition: ['fade', 'slide', 'wipe'].includes(s.transition) ? s.transition : 'cut' };
  });
  if (total > FILM.maxSeconds + 0.01) throw new Error('The film is too long.');
  const theme = {};
  for (const c of Array.isArray(value.theme?.colors) ? value.theme.colors : []) {
    if (/^[A-Za-z][\w-]{0,30}$/.test(c?.name) && /^#?[0-9a-f]{6}$/i.test(c?.value)) theme[c.name.toLowerCase()] = `#${c.value.replace('#', '')}`;
  }
  const font = (name) => (/^[A-Za-z][A-Za-z ]{1,40}$/.test(name ?? '') ? name : 'Arial');
  theme.heading = font(value.theme?.heading_font);
  theme.body = font(value.theme?.body_font);
  const stills = value.stills == null ? null : value.stills.filter((i) => Number.isInteger(i) && i >= 0 && i < clean.length);
  return { scenes: clean, theme, stills };
}

const ARGS = 'ctx, t, p, W, H, theme';

// A scene should be the body of draw(), but many models send the whole
// function. Run as a body that only declares it, and the film stays black
// without a word about why; so a draw() nobody calls is called. The braces let
// a scene name its own W, theme or ease.
export function sceneBody(code) {
  const text = code.trim().replace(/;+$/, '');
  if (/^(function\s*\(|\([\w\s,]*\)\s*=>|\w+\s*=>)/.test(text)) return `(${text}\n)(${ARGS});`;
  const declared = /\bfunction\s+draw\s*\(|\b(?:const|let|var)\s+draw\s*=/.test(code);
  const called = /(?<!\bfunction\s+)(?<![\w.$])draw\s*\(/.test(code);
  return `{\n${code}\n${declared && !called ? `;draw(${ARGS});\n` : ''}}`;
}

// Runs in the page. Scenes get frozen copies of nothing but their own
// arguments and the helpers.
function setUp({ scenes, theme, width, height, transition }) {
  const helpers = {
    clamp: (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)),
    lerp: (a, b, x) => a + (b - a) * x,
    ease: (x) => { const k = Math.min(1, Math.max(0, x)); return k * k * (3 - 2 * k); },
    seg: (p, a, b) => helpers.ease((p - a) / ((b - a) || 1e-9)),
    rand: (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); },
  };
  const names = Object.keys(helpers);
  const canvas = () => Object.assign(document.createElement('canvas'), { width, height });
  const out = canvas(), one = canvas(), two = canvas();
  const draws = scenes.map((s) => {
    try {
      return { run: new Function('ctx', 't', 'p', 'W', 'H', 'theme', ...names, s.body) };
    } catch (e) {
      return { error: `${e.name}: ${e.message}` };
    }
  });
  const starts = [];
  let total = 0;
  for (const s of scenes) { starts.push(total); total += s.seconds; }
  const scene = (target, i, t) => {
    const ctx = target.getContext('2d');
    ctx.reset?.();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, width, height);
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, width, height);
    if (draws[i].error) throw new Error(draws[i].error);
    draws[i].run(ctx, t, Math.min(1, t / scenes[i].seconds), width, height, { ...theme }, ...names.map((n) => helpers[n]));
    ctx.setTransform(1, 0, 0, 1, 0, 0);
  };
  window.lumaFilm = {
    total,
    check: () => draws.map((d) => d.error ?? null),
    still: (i, share, w) => {
      scene(one, i, scenes[i].seconds * share);
      const small = Object.assign(document.createElement('canvas'), { width: w, height: Math.round(w * height / width) });
      small.getContext('2d').drawImage(one, 0, 0, small.width, small.height);
      return small.toDataURL('image/jpeg', 0.82).split(',')[1];
    },
    // Whether the last still is the black it started from.
    blank: () => {
      const tiny = Object.assign(document.createElement('canvas'), { width: 160, height: 90 });
      const g = tiny.getContext('2d', { willReadFrequently: true });
      g.drawImage(one, 0, 0, 160, 90);
      const px = g.getImageData(0, 0, 160, 90).data;
      for (let i = 0; i < px.length; i += 4) if (px[i] > 3 || px[i + 1] > 3 || px[i + 2] > 3) return false;
      return true;
    },
    frames: (from, count, fps) => {
      const list = [];
      for (let n = from; n < from + count; n++) {
        const at = n / fps;
        let i = starts.length - 1;
        while (i > 0 && at < starts[i]) i--;
        const t = at - starts[i];
        const ctx = out.getContext('2d');
        ctx.setTransform(1, 0, 0, 1, 0, 0);
        ctx.globalAlpha = 1;
        scene(one, i, t);
        const kind = i > 0 && t < transition ? scenes[i].transition : 'cut';
        if (kind === 'cut') {
          ctx.drawImage(one, 0, 0);
        } else {
          // The last scene holds its final frame while the new one enters.
          const k = helpers.ease(t / transition);
          scene(two, i - 1, scenes[i - 1].seconds);
          ctx.drawImage(two, kind === 'slide' ? -width * k : 0, 0);
          if (kind === 'fade') {
            ctx.globalAlpha = k;
            ctx.drawImage(one, 0, 0);
            ctx.globalAlpha = 1;
          } else if (kind === 'slide') {
            ctx.drawImage(one, width * (1 - k), 0);
          } else if (k > 0) {
            ctx.drawImage(one, 0, 0, width * k, height, 0, 0, width * k, height);
          }
        }
        list.push(out.toDataURL('image/jpeg', 0.93).split(',')[1]);
      }
      return list;
    },
  };
}

export const within = (promise, ms, message) => {
  let timer;
  return Promise.race([promise, new Promise((_, reject) => { timer = setTimeout(() => reject(new Error(message)), ms); })])
    .finally(() => clearTimeout(timer));
};

// A page stuck in a model's loop can keep its context from closing. The caller
// throws that browser away, so waiting longer would only hold its slot.
export const closeContext = (context, ms = 10000) =>
  within(context.close(), ms, 'the page did not close').catch(() => {});

const reason = (e) => String(e?.message ?? e).split('\n')[0].replace(/^(Evaluation failed: )?(Error: )?/, '').slice(0, 400);

// [browser] is a puppeteer browser. Resolves to `{stills, errors}` when the
// film asks for stills, else to `{mp4, seconds, stillSeconds, errors}`.
export async function renderFilm(film, { browser, ffmpeg = process.env.LUMA_FFMPEG_BIN ?? 'ffmpeg', signal } = {}) {
  const context = await browser.createBrowserContext();
  const scratch = await fs.mkdtemp(path.join(os.tmpdir(), 'luma_film_'));
  let encoder;
  const stop = () => { encoder?.kill('SIGKILL'); void context.close().catch(() => {}); };
  signal?.addEventListener('abort', stop, { once: true });
  try {
    const page = await context.newPage();
    // 'unsafe-eval' is for new Function; nothing may be fetched.
    await page.setContent(`<!DOCTYPE html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval'; img-src data:"><body></body>`);
    await page.evaluate(setUp, { scenes: film.scenes.map((s) => ({ ...s, body: sceneBody(s.code) })), theme: film.theme, width: FILM.width, height: FILM.height, transition: TRANSITION });
    const errors = [];
    const ask = film.stills ?? film.scenes.map((_, i) => i);
    const compiled = await page.evaluate(() => window.lumaFilm.check());
    const stills = [];
    for (const i of ask) {
      if (compiled[i]) { errors.push({ scene: i, message: compiled[i] }); continue; }
      let blank = Boolean(film.stills);
      for (const share of film.stills ? STILLS : [0]) {
        try {
          stills.push(await within(page.evaluate((...a) => window.lumaFilm.still(...a), i, share, 800), 20000,
            'one frame took longer than 20 seconds to draw'));
          blank &&= await page.evaluate(() => window.lumaFilm.blank());
        } catch (e) {
          errors.push({ scene: i, message: reason(e) });
          blank = false;
          break;
        }
      }
      if (blank) errors.push({ scene: i, message: 'the scene stays black from start to end. Its code has to draw on ctx when it runs' });
      // A page stuck in a loop answers nothing after it either.
      if (errors.at(-1)?.message.includes('20 seconds')) break;
    }
    if (film.stills || errors.length) return { stills: film.stills ? stills : [], errors };

    const target = path.join(scratch, 'film.mp4');
    encoder = spawn(ffmpeg, ['-hide_banner', '-loglevel', 'error', '-y', '-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', String(FILM.fps), '-i', '-',
      '-c:v', 'libx264', '-preset', 'medium', '-crf', '21', '-maxrate', '3200k', '-bufsize', '6400k', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', target],
    { stdio: ['pipe', 'ignore', 'pipe'] });
    let said = '';
    encoder.stderr.on('data', (d) => { said = (said + d).slice(-2000); });
    encoder.stdin.on('error', () => { /* Its exit says why. */ });
    const ended = new Promise((resolve, reject) => {
      encoder.once('error', reject);
      encoder.once('close', (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg failed: ${said}`))));
    });
    ended.catch(() => {});
    const seconds = film.scenes.reduce((sum, s) => sum + s.seconds, 0);
    const count = Math.round(seconds * FILM.fps);
    const moved = new Set();
    let last = null;
    for (let from = 0; from < count; from += 12) {
      const frames = await within(page.evaluate((...a) => window.lumaFilm.frames(...a), from, Math.min(12, count - from), FILM.fps),
        120000, 'drawing the film took too long');
      for (const [n, frame] of frames.entries()) {
        if (last !== null && frame !== last) moved.add(Math.floor((from + n) / FILM.fps));
        last = frame;
        if (!encoder.stdin.write(Buffer.from(frame, 'base64'))) {
          await Promise.race([new Promise((r) => encoder.stdin.once('drain', r)), ended]);
        }
      }
    }
    encoder.stdin.end();
    await ended;
    const mp4 = await fs.readFile(target);
    return { mp4: mp4.toString('base64'), seconds: count / FILM.fps, stillSeconds: Math.max(0, Math.ceil(seconds) - moved.size), errors: [] };
  } finally {
    signal?.removeEventListener('abort', stop);
    encoder?.kill('SIGKILL');
    await closeContext(context);
    await fs.rm(scratch, { recursive: true, force: true });
  }
}

export const IMAGE = { min: 400, max: 2560, defaultWidth: 1920, defaultHeight: 1080 };

export function validateImage(value) {
  if (typeof value?.code !== 'string' || !value.code.trim() || value.code.length > 200000) {
    throw new Error('Invalid image code.');
  }
  const width = Math.round(Number(value.width ?? IMAGE.defaultWidth));
  const height = Math.round(Number(value.height ?? IMAGE.defaultHeight));
  if (!(width >= IMAGE.min && width <= IMAGE.max) || !(height >= IMAGE.min && height <= IMAGE.max)) {
    throw new Error(`Image size must be between ${IMAGE.min} and ${IMAGE.max} pixels.`);
  }
  const theme = {};
  for (const c of Array.isArray(value.theme?.colors) ? value.theme.colors : []) {
    if (/^[A-Za-z][\w-]{0,30}$/.test(c?.name) && /^#?[0-9a-f]{6}$/i.test(c?.value)) theme[c.name.toLowerCase()] = `#${c.value.replace('#', '')}`;
  }
  const font = (name) => (/^[A-Za-z][A-Za-z ]{1,40}$/.test(name ?? '') ? name : 'Arial');
  theme.heading = font(value.theme?.heading_font);
  theme.body = font(value.theme?.body_font);
  return { code: value.code, width, height, theme };
}

const IMAGE_ARGS = 'ctx, W, H, theme';

export function imageBody(code) {
  const text = code.trim().replace(/;+$/, '');
  if (/^(function\s*\(|\([\w\s,]*\)\s*=>|\w+\s*=>)/.test(text)) return `(${text}\n)(${IMAGE_ARGS});`;
  const declared = /\bfunction\s+draw\s*\(|\b(?:const|let|var)\s+draw\s*=/.test(code);
  const called = /(?<!\bfunction\s+)(?<![\w.$])draw\s*\(/.test(code);
  return `{\n${code}\n${declared && !called ? `;draw(${IMAGE_ARGS});\n` : ''}}`;
}

// Draws a single high-resolution PNG from a model's 2D canvas script.
export async function renderImage(image, { browser, signal } = {}) {
  const context = await browser.createBrowserContext();
  const stop = () => { void context.close().catch(() => {}); };
  signal?.addEventListener('abort', stop, { once: true });
  try {
    const page = await context.newPage();
    await page.setContent(`<!DOCTYPE html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval'; img-src data:"><body></body>`);
    const result = await within(page.evaluate(({ body, width, height, theme }) => {
      const helpers = {
        clamp: (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)),
        lerp: (a, b, x) => a + (b - a) * x,
        ease: (x) => { const k = Math.min(1, Math.max(0, x)); return k * k * (3 - 2 * k); },
        seg: (p, a, b) => helpers.ease((p - a) / ((b - a) || 1e-9)),
        rand: (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); },
      };
      const names = Object.keys(helpers);
      let fn;
      try {
        fn = new Function('ctx', 'W', 'H', 'theme', ...names, body);
      } catch (e) {
        return { error: `${e.name}: ${e.message}` };
      }
      const canvas = Object.assign(document.createElement('canvas'), { width, height });
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#FFFFFF';
      ctx.fillRect(0, 0, width, height);
      try {
        fn(ctx, width, height, { ...theme }, ...names.map((n) => helpers[n]));
      } catch (e) {
        return { error: `${e.name}: ${e.message}` };
      }
      const tiny = Object.assign(document.createElement('canvas'), { width: 160, height: 90 });
      const g = tiny.getContext('2d', { willReadFrequently: true });
      g.drawImage(canvas, 0, 0, 160, 90);
      const px = g.getImageData(0, 0, 160, 90).data;
      const r0 = px[0], g0 = px[1], b0 = px[2];
      let uniform = true;
      for (let i = 4; i < px.length; i += 4) {
        if (Math.abs(px[i] - r0) > 3 || Math.abs(px[i + 1] - g0) > 3 || Math.abs(px[i + 2] - b0) > 3) {
          uniform = false;
          break;
        }
      }
      if (uniform) return { error: 'the canvas is completely blank. Your code must draw onto ctx when it runs' };
      const png = canvas.toDataURL('image/png').split(',')[1];
      const maxW = Math.min(width, 1200);
      const prev = Object.assign(document.createElement('canvas'), { width: maxW, height: Math.round(maxW * height / width) });
      prev.getContext('2d').drawImage(canvas, 0, 0, prev.width, prev.height);
      const jpeg = prev.toDataURL('image/jpeg', 0.88).split(',')[1];
      return { png, jpeg, width, height };
    }, { body: imageBody(image.code), width: image.width, height: image.height, theme: image.theme }), 30000, 'drawing the image took longer than 30 seconds');
    return result;
  } catch (e) {
    return { error: reason(e) };
  } finally {
    signal?.removeEventListener('abort', stop);
    await closeContext(context);
  }
}
