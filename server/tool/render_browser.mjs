import fs from 'node:fs';
import puppeteer from 'puppeteer-core';

import { browserNetworkArgs } from './renderer_network.mjs';

// Launching the headless Chromium that shoots banners, shared by
// render_previews.mjs (which launches its own) and renderer_service.mjs
// (which keeps a few warm and hands them to render_previews.mjs over
// --browser-ws, so a render doesn't pay for a cold start and a WebGL probe).

export const W = 1120;
export const H = 700;

export class NoWebGlError extends Error {}

// The WebGL renderer strings Chromium reports when it fell back to the CPU.
export const softwareGl = /swiftshader|llvmpipe|softpipe|software/i;

// Chromium flags per WebGL backend, best first. A GPU backend is only kept
// when a probe page actually gets a hardware WebGL context from it.
// [preferred] (a backend key) goes first: each probe is a whole Chromium
// launch, so the one that worked last time is tried before the rest.
export function backends({ gpu = 'auto', preferred = null, platform = process.platform,
  hasDri = () => fs.existsSync('/dev/dri') } = {}) {
  const mode = String(gpu || 'auto').toLowerCase();
  const software = { name: 'software', key: 'swiftshader', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] };
  if (mode === 'off' || mode === '0' || mode === 'false') return [software];
  const hardware = ['--ignore-gpu-blocklist', '--enable-gpu-rasterization'];
  let list;
  if (platform === 'win32') {
    list = [{ name: 'gpu', key: 'd3d11', args: [...hardware, '--use-angle=d3d11'] }, software];
  } else if (platform === 'linux' && !hasDri()) {
    return [software];
  } else {
    list = [
      { name: 'gpu', key: 'gl-egl', args: [...hardware, '--use-gl=angle', '--use-angle=gl-egl'] },
      { name: 'gpu', key: 'vulkan', args: [...hardware, '--use-angle=vulkan', '--enable-features=Vulkan', '--disable-vulkan-surface'] },
      software,
    ];
  }
  const index = list.findIndex((b) => b.key === preferred);
  if (index > 0) list.unshift(...list.splice(index, 1));
  return list;
}

// The WebGL renderer string a blank page gets, or null without WebGL.
export async function probeWebGl(browser) {
  const page = await browser.newPage();
  try {
    return await page.evaluate(() => {
      const gl = document.createElement('canvas').getContext('webgl');
      if (!gl) return null;
      const info = gl.getExtension('WEBGL_debug_renderer_info');
      return String(info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
    });
  } finally {
    await page.close().catch(() => {});
  }
}

export function launchWithBackend(chromium, backend, { env } = {}) {
  return puppeteer.launch({
    executablePath: chromium,
    headless: true,
    protocolTimeout: 300000,
    ...(env ? { env } : {}),
    args: [
      `--window-size=${W},${H}`,
      '--force-device-scale-factor=1',
      ...browserNetworkArgs,
      '--disable-dev-shm-usage',
      '--mute-audio',
      '--disable-background-timer-throttling',
      '--disable-renderer-backgrounding',
      '--disable-backgrounding-occluded-windows',
      // One scene per browser at a time, so a browser is one renderer.
      '--renderer-process-limit=1',
      ...backend.args,
    ],
  });
}

// Launches Chromium on the first backend that gives scenes a working WebGL.
// Resolves to the browser, the backend it settled on, the WebGL renderer
// string, and `relaunch` for another browser on that same backend. Throws
// NoWebGlError when not even SwiftShader works.
export async function launchRenderBrowser({ chromium, gpu = 'auto', preferred = null, env, log = () => {} }) {
  for (const backend of backends({ gpu, preferred })) {
    let browser = null;
    try {
      browser = await launchWithBackend(chromium, backend, { env });
      const gl = await probeWebGl(browser);
      if (gl && (backend.name === 'software' || !softwareGl.test(gl))) {
        return { browser, backend, gl, relaunch: () => launchWithBackend(chromium, backend, { env }) };
      }
      log(`  ${backend.name} backend ${backend.args.at(-1)} unusable: ${gl ? `software fallback (${gl})` : 'no WebGL'}`);
    } catch (e) {
      log(`  ${backend.name} backend ${backend.args.at(-1)} failed to launch: ${String(e).trim().slice(0, 2000).replace(/\n+/g, '\n    ')}`);
    }
    await browser?.close().catch(() => {});
  }
  throw new NoWebGlError('Chromium has no working WebGL here, not even SwiftShader — every scene would render blank.');
}
