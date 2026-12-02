import fs from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import puppeteer from 'puppeteer-core';

const [scenesDir, outFile, onlyList] = process.argv.slice(2);
const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(BAGGAGE|__COMPAT_LAYER|CHROME_CRASHPAD_PIPE_NAME)$/.test(k)));
let targets = [];
for (const name of await fs.readdir(scenesDir)) {
  const full = path.join(scenesDir, name);
  const st = await fs.stat(full);
  if (st.isDirectory()) {
    try { await fs.access(path.join(full, 'index.html')); targets.push({ id: name, file: path.join(full, 'index.html') }); } catch {}
  } else if (name.endsWith('.html')) {
    targets.push({ id: name.slice(0, -5), file: full });
  }
}
if (onlyList) {
  const only = new Set((await fs.readFile(onlyList, 'utf8')).split(/\s+/).filter(Boolean));
  targets = targets.filter(t => only.has(t.id));
}
targets.sort((a, b) => a.id.localeCompare(b.id));
console.log(`auditing ${targets.length} scenes`);

const browser = await puppeteer.launch({
  executablePath: 'C:/Program Files (x86)/Microsoft/Edge/Application/158.0.4370.45/msedge.exe',
  headless: 'new', env, protocolTimeout: 120000,
  args: ['--no-sandbox', '--use-angle=d3d11', '--allow-file-access-from-files', '--autoplay-policy=no-user-gesture-required', '--mute-audio'],
});

const results = [];
async function audit(t) {
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', e => { if (errors.length < 5 && !errors.includes(e.message)) errors.push(e.message); });
  page.on('requestfailed', r => { const u = r.url(); if (!u.startsWith('data:') && errors.length < 5) errors.push(`REQFAIL ${u} ${r.failure()?.errorText}`); });
  await page.setViewport({ width: 1120, height: 700 });
  await page.evaluateOnNewDocument(() => {
    window.__draws = 0;
    for (const type of [WebGLRenderingContext, WebGL2RenderingContext]) {
      for (const name of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced']) {
        const o = type.prototype[name];
        if (!o) continue;
        type.prototype[name] = function (...a) { window.__draws++; return o.apply(this, a); };
      }
    }
  });
  let draws = 0, d2 = 0, svg = 0, loadErr = null;
  try {
    await page.goto(pathToFileURL(t.file).href, { waitUntil: 'domcontentloaded', timeout: 30000 });
    await new Promise(r => setTimeout(r, 7000));
    const a = await page.evaluate(() => window.__draws);
    await new Promise(r => setTimeout(r, 1500));
    const info = await page.evaluate(() => ({
      draws: window.__draws,
      canvas2d: [...document.querySelectorAll('canvas')].filter(c => c.width > 50 && !c.getContext('webgl') && !c.getContext('webgl2')).length,
      svg: document.querySelectorAll('svg path, svg circle, svg rect, svg polygon').length,
    }));
    draws = info.draws; d2 = info.canvas2d; svg = info.svg;
    t.animating = info.draws > a;
  } catch (e) { loadErr = e.message; }
  results.push({ id: t.id, draws, animating: !!t.animating, canvas2d: d2, svg, errors, loadErr });
  await page.close().catch(() => {});
}

const queue = [...targets];
let done = 0;
await Promise.all(Array.from({ length: 4 }, async () => {
  while (queue.length) {
    const t = queue.shift();
    await audit(t);
    if (++done % 25 === 0) { console.log(`${done}/${targets.length}`); await fs.writeFile(outFile, JSON.stringify(results, null, 1)); }
  }
}));
await browser.close();
await fs.writeFile(outFile, JSON.stringify(results, null, 1));
const bad = results.filter(r => r.errors.length || r.loadErr || (!r.draws && !r.canvas2d && !r.svg));
console.log(`done: ${results.length}, suspicious: ${bad.length}`);
for (const r of bad) console.log(r.id, r.draws, r.loadErr || '', r.errors.join(' | ').slice(0, 300));
