import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';

import { createRendererServer } from '../tool/renderer_service.mjs';
import { MAX_STEPS, describeStep, validateSteps } from '../tool/scene_look.mjs';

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
