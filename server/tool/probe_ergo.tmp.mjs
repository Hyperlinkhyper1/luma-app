import puppeteer from 'puppeteer-core';
import path from 'node:path';
const file = process.argv[2];
const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(BAGGAGE|__COMPAT_LAYER|CHROME_CRASHPAD_PIPE_NAME)$/.test(k)));
const browser = await puppeteer.launch({
  executablePath: 'C:/Program Files (x86)/Microsoft/Edge/Application/158.0.4370.45/msedge.exe',
  headless: 'new', env,
  args: ['--no-sandbox', '--use-angle=d3d11', '--enable-unsafe-swiftshader', '--window-size=1280,800'],
});
const page = await browser.newPage();
await page.setViewport({ width: 1280, height: 800 });
page.on('console', m => console.log('console.' + m.type() + ':', m.text()));
page.on('pageerror', e => console.log('PAGEERROR:', e.message));
page.on('requestfailed', r => console.log('REQFAIL:', r.url(), r.failure()?.errorText));
await page.goto('file:///' + path.resolve(file).replace(/\\/g, '/'), { waitUntil: 'load', timeout: 60000 });
await new Promise(r => setTimeout(r, 8000));
const info = await page.evaluate(() => {
  const c = document.querySelector('canvas');
  return { canvas: !!c, w: c?.width, h: c?.height, stats: document.getElementById('stats')?.textContent };
});
console.log(JSON.stringify(info));
await page.evaluate(() => document.querySelectorAll('#title,#hud,#vignette').forEach(e => e.style.display = 'none'));
await page.screenshot({ path: process.argv[3] || 'ergo.png' });
await browser.close();
