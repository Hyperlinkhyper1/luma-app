import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';

import { createRendererServer, lookWithBrowser } from '../tool/renderer_service.mjs';
import { MAX_STEPS, describeStep, lookAtScene, validateSteps } from '../tool/scene_look.mjs';

test('steps are cleaned, and a bad one is told rather than thrown', () => {
  assert.equal(validateSteps(undefined), null);
  assert.deepEqual(validateSteps([
    { do: 'orbit', right: '90', up: 400 }, { do: 'CLICK', control: 3, text: 'x' }, { do: 'click', x: 50, y: 120 },
    { do: 'key', key: 'space', seconds: 99 }, { do: 'zoom' }, { do: 'eval', text: 'alert(1)' },
  ]), [
    { do: 'orbit', right: 90, up: 90 }, { do: 'click', control: 3 }, { do: 'click', x: 50, y: 100 },
    { do: 'key', key: 'Space', seconds: 10 }, { do: 'none', problem: 'zoom needs an amount' }, { do: 'none', problem: 'there is no step "eval"' },
  ]);
  assert.equal(validateSteps([{ do: 'key', key: 'F5' }])[0].do, 'none');
  for (const steps of [[], 'x', Array(MAX_STEPS + 1).fill({ do: 'wait' })]) assert.throws(() => validateSteps(steps));
  assert.equal(describeStep({ do: 'orbit', right: -45, up: 30 }), 'orbit 45° left 30° up');
});

test('/look hands the scene and the steps on, and says why one failed', async () => {
  const asked = [];
  const server = createRendererServer({ look: async (scene, steps) => {
    asked.push([scene.id, scene.scene.toString(), steps]);
    return { jpeg: 'AAAA', shots: [], controls: [], notes: [] };
  } });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const ask = (body) => fetch(`http://127.0.0.1:${server.address().port}/look`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
    const scene = { id: 'pagoda_x', kind: 'pagoda', scene: Buffer.from('<p>').toString('base64') };
    assert.equal((await (await ask(scene)).json()).jpeg, 'AAAA');
    await ask({ ...scene, steps: [{ do: 'wait', seconds: 1 }] });
    assert.deepEqual(asked, [['pagoda_x', '<p>', null], ['pagoda_x', '<p>', [{ do: 'wait', seconds: 1 }]]]);
    assert.equal((await ask({ ...scene, steps: 'x' })).status, 400);
    assert.equal((await ask({ ...scene, id: '../x' })).status, 400);
  } finally {
    server.close();
  }
});

// A browser whose scene page takes [quick] pictures and then hangs.
function slowBrowser(quick) {
  const nothing = async () => {};
  const page = (screenshot) => new Proxy({ screenshot, evaluate: async () => ({ complete: true, drawn: true }), on() {} }, {
    get: (own, name) => (name === 'then' ? undefined : own[name] ?? nothing),
  });
  let taken = 0;
  const pages = [
    page(() => (taken++ < quick ? Promise.resolve(Buffer.from('shot')) : new Promise(() => {}))),
    page(async () => Buffer.from('sheet')),
  ];
  return { connected: true, createBrowserContext: async () => ({ newPage: async () => pages.shift(), close: nothing }) };
}
const slowScene = { id: 'pagoda_x', kind: 'pagoda', scene: Buffer.from('<p>') };
const twoWaits = validateSteps([{ do: 'wait', seconds: 0.5 }, { do: 'wait', seconds: 1 }]);

test('a scene that runs out of time is judged on the pictures it got', async () => {
  const look = await lookAtScene(slowScene, twoWaits, { browser: slowBrowser(1), timeoutMs: 8000 });
  assert.equal(Buffer.from(look.jpeg, 'base64').toString(), 'sheet');
  assert.deepEqual([look.shots, look.cut], [['wait 0.5 s'], true]);
  assert.match(look.notes.join(' '), /Only 1 picture was taken/);
});

test('a scene without a single picture fails', async () => {
  await assert.rejects(lookAtScene(slowScene, twoWaits, { browser: slowBrowser(0), timeoutMs: 7000 }), /stopped answering/);
});

test('a cut look costs the browser, and a missing GPU is named', async () => {
  const given = [];
  const pool = (browser) => ({ take: async () => ({ browser, label: 'software · SwiftShader' }), give: (_, healthy) => given.push(healthy) });
  const signal = new AbortController().signal;
  await assert.rejects(lookWithBrowser(slowScene, twoWaits, signal, { pool: pool(slowBrowser(0)), timeoutMs: 7000 }), /no GPU/);
  await lookWithBrowser(slowScene, twoWaits, signal, { pool: pool(slowBrowser(1)), timeoutMs: 8000 });
  assert.deepEqual(given, [false, false]);
});

test('the renderer image has every file its service imports', () => {
  const root = new URL('../', import.meta.url);
  const image = fs.readFileSync(new URL('Renderer.Dockerfile', root), 'utf8');
  const seen = new Set();
  const visit = (file) => {
    if (seen.has(file)) return;
    seen.add(file);
    for (const [, next] of fs.readFileSync(new URL(`tool/${file}`, root), 'utf8').matchAll(/from '\.\/([\w]+\.mjs)'/g)) visit(next);
  };
  visit('renderer_service.mjs');
  visit('render_previews.mjs');
  for (const file of seen) assert.ok(image.includes(`tool/${file}`), `${file} is not copied`);
});
