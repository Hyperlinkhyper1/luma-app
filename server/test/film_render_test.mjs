import assert from 'node:assert/strict';
import test from 'node:test';

import { sceneBody, validateFilm } from '../tool/film_render.mjs';
import { createRendererServer } from '../tool/renderer_service.mjs';

const scene = { code: 'ctx.fillRect(0,0,W,H)', seconds: 3, transition: 'fade' };

test('a film request is cleaned before it reaches a page', () => {
  const film = validateFilm({ theme: { colors: [{ name: 'Navy', value: '0B1D3A' }, { name: '__x', value: 'red' }], heading_font: 'Cambria', body_font: '"><script>' },
    scenes: [{ ...scene, transition: 'explode', extra: 1 }], stills: [0, 4, 'x'] });
  assert.deepEqual(film, { scenes: [{ code: scene.code, seconds: 3, transition: 'cut' }], theme: { navy: '#0B1D3A', heading: 'Cambria', body: 'Arial' }, stills: [0] });
  for (const scenes of [[], [{ ...scene, seconds: 0 }], [{ ...scene, code: 1 }], Array(4).fill({ ...scene, seconds: 20 })]) {
    assert.throws(() => validateFilm({ scenes }));
  }
});

test('/film answers with what the film renderer makes', async () => {
  const server = createRendererServer({ film: async (film) => ({ stills: film.scenes.map((s) => s.code), errors: [] }) });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const ask = (body) => fetch(`http://127.0.0.1:${server.address().port}/film`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
    const ok = await ask({ scenes: [scene] });
    assert.deepEqual(await ok.json(), { stills: [scene.code], errors: [] });
    assert.equal((await ask({ scenes: 'x' })).status, 400);
  } finally {
    server.close();
  }
});

test('a scene sent as a whole function is drawn, not only defined', () => {
  const run = (code) => { const calls = []; new Function('ctx', 't', 'p', 'W', 'H', 'theme', sceneBody(code))({ fillRect: (...a) => calls.push(a) }, 0, 0, 16, 9, {}); return calls; };
  for (const code of ['ctx.fillRect(0,0,W,H)', 'function draw(ctx, t, p, W, H) { ctx.fillRect(0,0,W,H) }', 'const W = 16, H = 9; ctx.fillRect(0,0,W,H)', 'function box() { ctx.fillRect(0,0,W,H) }\nbox();']) {
    assert.deepEqual(run(code), [[0, 0, 16, 9]], code);
  }
});
