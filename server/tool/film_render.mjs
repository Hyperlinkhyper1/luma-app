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
      return { run: new Function('ctx', 't', 'p', 'W', 'H', 'theme', ...names, s.code) };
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

const within = (promise, ms, message) => {
  let timer;
  return Promise.race([promise, new Promise((_, reject) => { timer = setTimeout(() => reject(new Error(message)), ms); })])
    .finally(() => clearTimeout(timer));
};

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
    await page.evaluate(setUp, { scenes: film.scenes, theme: film.theme, width: FILM.width, height: FILM.height, transition: TRANSITION });
    const errors = [];
    const ask = film.stills ?? film.scenes.map((_, i) => i);
    const compiled = await page.evaluate(() => window.lumaFilm.check());
    const stills = [];
    for (const i of ask) {
      if (compiled[i]) { errors.push({ scene: i, message: compiled[i] }); continue; }
      for (const share of film.stills ? STILLS : [0]) {
        try {
          stills.push(await within(page.evaluate((...a) => window.lumaFilm.still(...a), i, share, 800), 20000,
            'one frame took longer than 20 seconds to draw'));
        } catch (e) {
          errors.push({ scene: i, message: reason(e) });
          break;
        }
      }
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
    await context.close().catch(() => {});
    await fs.rm(scratch, { recursive: true, force: true });
  }
}
