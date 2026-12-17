import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import test from 'node:test';

test('banner settings and status never start repairs; only Repair does', async () => {
  const source = readFileSync(new URL('../lib/api.dart', import.meta.url), 'utf8');
  const script = source.match(/static const _adminBannersScript = r'''([\s\S]*?)''';/)[1];
  const elements = new Map();
  function element(id) {
    if (!elements.has(id)) elements.set(id, {
      value: '', style: {}, dataset: {}, listeners: {}, innerHTML: '', textContent: '',
      classList: { toggle() {}, add() {}, remove() {} },
      addEventListener(type, callback) { this.listeners[type] = callback; },
      querySelectorAll() { return []; }, setAttribute() {},
      showModal() { this.open = true; }, close() { this.open = false; },
      getBoundingClientRect() { return { width: 400, height: 250 }; },
    });
    return elements.get(id);
  }
  const requests = [];
  let repairing = false;
  runInNewContext(script, {
    document: { body: { appendChild() {} }, getElementById: element, addEventListener() {}, querySelectorAll() { return []; } },
    window: { addEventListener() {} },
    setTimeout() {}, clearTimeout() {}, setInterval() {}, clearInterval() {},
    fetch: async (url, init) => {
      requests.push([url, init.method || 'GET', init.body]);
      let body;
      if (url.endsWith('/repair/settings')) {
        body = init.method === 'PUT' ? { saved: true, acceptedPrice: { input: 1, output: 2 },
            routes: JSON.parse(init.body).routes.map((r) => Object.assign({ acceptedPrice: { input: 1, output: 2 } }, r)) }
          : {
              route: { upstream: 'openrouter', model: 'test/model' },
              keys: [
                { upstream: 'openrouter', label: 'OpenRouter' },
                { upstream: 'openai', label: 'OpenAI' },
                { upstream: 'azure', label: 'Azure AI Foundry' },
              ],
              models: { openrouter: ['test/model'], openai: ['gpt-4.1'], azure: ['scene-repair'] },
              maxCostUsd: .25,
            };
      } else if (url.includes('/repair/')) {
        repairing = true;
        body = { started: true };
      } else {
        body = { running: false, sceneCount: 1, missingCount: 1,
          items: [{ id: 'pagoda_demo', state: 'failed', detail: 'ReferenceError: broken' }],
          repairs: repairing ? [{ id: 'pagoda_demo', state: 'running', detail: 'Repairing…', startedAtMs: Date.now() - 600000,
            timings: [{ label: 'Attempt 1', model: 100000, render: 370000 }, { label: 'Attempt 2', model: 42000 }],
            phase: 'queue', phaseStartedAtMs: Date.now() - 65000 }] : [] };
      }
      return { ok: true, status: 200, json: async () => body };
    },
  });
  const settle = () => new Promise(setImmediate);
  await settle();
  assert.match(element('bannersRows').innerHTML, /data-repair-scene="pagoda_demo">Repair</);
  assert.equal(requests.filter(([, method]) => method === 'POST').length, 0);
  await element('bannersRepairSettingsBtn').listeners.click();
  assert.equal(element('bnRepairSettings').open, true);
  assert.equal(element('bnRepairModel0').value, 'test/model');
  assert.equal(element('bnRepairWorkers0').value, 3);
  const key = element('bnRepairKey0');
  for (const [provider, model, label] of [
    ['openai', 'gpt-4.1', 'Model'],
    ['azure', 'scene-repair', 'Deployment name'],
  ]) {
    assert.match(element('bnRepairRoutes').innerHTML, new RegExp('value="' + provider + '"'));
    key.value = provider;
    key.listeners.change();
    assert.equal(element('bnRepairModelLabel0').textContent, label);
    assert.equal(element('bnRepairReferencePrice0').hidden, false);
    assert.match(element('bnRepairModels0').innerHTML, new RegExp('value="' + model + '"'));
    assert.equal(element('bnRepairModel0').value, '');
    element('bnRepairModel0').value = model;
    await element('bnRepairForm').listeners.submit({ preventDefault() {} });
    const [, method, body] = requests.at(-1);
    assert.equal(method, 'PUT');
    assert.equal(JSON.parse(body).routes.length, 1);
    assert.equal(JSON.parse(body).routes[0].upstream, provider);
    assert.equal(JSON.parse(body).routes[0].model, model);
  }

  // A second model starts on a provider the first doesn't use, and both are
  // saved with their own worker counts.
  element('bnRepairAdd').listeners.click();
  assert.equal(element('bnRepairKey1').value, 'openrouter');
  element('bnRepairModel1').value = 'test/model';
  element('bnRepairWorkers1').value = '5';
  await element('bnRepairForm').listeners.submit({ preventDefault() {} });
  const routes = JSON.parse(requests.at(-1)[2]).routes;
  assert.deepEqual(routes.map((r) => [r.upstream, r.model, r.workers]),
    [['azure', 'scene-repair', 3], ['openrouter', 'test/model', 5]]);
  element('bnRepairWorkers1').value = '0';
  const before = requests.length;
  await element('bnRepairForm').listeners.submit({ preventDefault() {} });
  assert.equal(requests.length, before);
  assert.match(element('bnRepairNote').textContent, /Model 2: workers/);
  element('bnRepairWorkers1').value = '5';
  element('bnRepairRoutes').listeners.click({ target: { closest: () => ({ dataset: { repairRemove: '1' } }) } });
  await element('bnRepairForm').listeners.submit({ preventDefault() {} });
  assert.equal(JSON.parse(requests.at(-1)[2]).routes.length, 1);
  assert.equal(requests.filter(([, method]) => method === 'POST').length, 0);
  assert.match(element('bnRepairNote').textContent, /No repair was started/);
  const button = { dataset: { repairScene: 'pagoda_demo' }, disabled: false };
  await element('bannersRows').listeners.click({ target: { closest: () => button } });
  await settle();
  assert.equal(requests.filter(([, method]) => method === 'POST').length, 1);
  assert.equal(element('bannersMissingBtn').disabled, true);
  assert.match(element('bannersRows').innerHTML, /Repairing/);
  const card = element('bgRepairs').innerHTML;
  assert.match(card, /Attempt 1: model 1m40s · render 6m10s/);
  assert.match(card, /Attempt 2: model 42s · <strong>waiting for a render slot 1m0[5-6]s<\/strong>/);
});

test('all other providers and agent harnesses can be selected and saved', async () => {
  const source = readFileSync(new URL('../lib/api.dart', import.meta.url), 'utf8');
  const script = source.match(/static const _adminBannersScript = r'''([\s\S]*?)''';/)[1];
  const elements = new Map();
  function element(id) {
    if (!elements.has(id)) elements.set(id, {
      value: '', style: {}, dataset: {}, listeners: {}, innerHTML: '', textContent: '',
      classList: { toggle() {}, add() {}, remove() {} },
      addEventListener(type, callback) { this.listeners[type] = callback; },
      querySelectorAll() { return []; }, setAttribute() {},
      showModal() { this.open = true; }, close() { this.open = false; },
      getBoundingClientRect() { return { width: 400, height: 250 }; },
    });
    return elements.get(id);
  }
  const requests = [];
  runInNewContext(script, {
    document: { body: { appendChild() {} }, getElementById: element, addEventListener() {}, querySelectorAll() { return []; } },
    window: { addEventListener() {} },
    setTimeout() {}, clearTimeout() {}, setInterval() {}, clearInterval() {},
    fetch: async (url, init) => {
      requests.push([url, init.method || 'GET', init.body]);
      let body;
      if (url.endsWith('/repair/settings')) {
        body = init.method === 'PUT'
          ? {
              saved: true,
              acceptedPrice: null,
              routes: JSON.parse(init.body).routes.map((r) => Object.assign({ acceptedPrice: null }, r)),
            }
          : {
              routes: [],
              keys: [
                { upstream: 'ollama', label: 'Ollama Cloud' },
                { upstream: 'groq', label: 'Groq' },
                { upstream: 'nvidia', label: 'NVIDIA' },
                { upstream: 'agent', label: 'Agent harness' },
              ],
              models: {
                ollama: ['qwen3-coder:480b-cloud'],
                groq: ['llama-3.3-70b-versatile'],
                nvidia: ['deepseek-ai/deepseek-v3.2'],
                agent: ['opencode', 'opencode:opencode/big-pickle', 'gemini'],
              },
              agentOnline: true,
              agentHarnesses: [
                { id: 'opencode', name: 'OpenCode', installed: true, ready: true, efforts: [{ value: 'high', label: 'High' }] },
                { id: 'gemini', name: 'Gemini CLI', installed: true, ready: true, efforts: [] },
              ],
              maxCostUsd: 0.25,
              maxOutputTokens: 16384,
            };
      } else {
        body = { running: false, sceneCount: 0, missingCount: 0, items: [], repairs: [] };
      }
      return { ok: true, status: 200, json: async () => body };
    },
  });
  await new Promise(setImmediate);
  await element('bannersRepairSettingsBtn').listeners.click();
  assert.match(element('bnRepairRoutes').innerHTML, /value="ollama"/);
  assert.match(element('bnRepairRoutes').innerHTML, /value="groq"/);
  assert.match(element('bnRepairRoutes').innerHTML, /value="nvidia"/);
  assert.match(element('bnRepairRoutes').innerHTML, /value="agent"/);
  assert.match(element('bnRepairEffort0').innerHTML, /Default<\/option>/);

  // Switching to Agent harness adapts the model label, hint, and efforts.
  element('bnRepairKey0').value = 'agent';
  element('bnRepairKey0').listeners.change();
  assert.equal(element('bnRepairModelLabel0').textContent, 'Harness : model');
  assert.equal(element('bnRepairAgentNote0').hidden, false);
  assert.match(element('bnRepairModels0').innerHTML, /value="opencode:opencode\/big-pickle"/);
  element('bnRepairModel0').value = 'opencode:opencode/big-pickle';
  element('bnRepairModel0').listeners.input();
  assert.match(element('bnRepairAgentNote0').textContent, /OpenCode is ready/);
  assert.match(element('bnRepairEffort0').innerHTML, /value="high"/);
  element('bnRepairEffort0').value = 'high';

  // Switching to a harness without effort flags resets effort back to ''.
  element('bnRepairModel0').value = 'gemini';
  element('bnRepairModel0').listeners.input();
  assert.equal(element('bnRepairEffort0').value, '');
  assert.match(element('bnRepairEffort0').innerHTML, /no effort flag/);

  element('bnRepairModel0').value = 'opencode:opencode/big-pickle';
  element('bnRepairModel0').listeners.input();
  element('bnRepairEffort0').value = 'high';
  await element('bnRepairForm').listeners.submit({ preventDefault() {} });
  const [, method, savedBody] = requests.at(-1);
  assert.equal(method, 'PUT');
  assert.deepEqual(JSON.parse(savedBody).routes[0], {
    upstream: 'agent',
    model: 'opencode:opencode/big-pickle',
    reasoningEffort: 'high',
    workers: 3,
  });
  assert.match(element('bnRepairRoutes').innerHTML, /Runs in agent-runner/);
});
