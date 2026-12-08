import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../lib/admin_databases.dart', import.meta.url), 'utf8');
const script = source.match(/static const script = r'''([\s\S]*?)''';/)[1];
const chunkSize = 64 * 1024 * 1024;
const file = (name, size = 10) => ({
  name, size, slice: (start, end) => ({ size: Math.min(end, size) - start }),
});
const response = (body, status = 200) => ({
  ok: status < 400, status, json: async () => body,
});

function dashboard(files, fetch) {
  const elements = new Map();
  function element(id) {
    if (!elements.has(id)) elements.set(id, {
      dataset: {}, listeners: {}, children: [], value: '',
      classList: { contains: () => false },
      addEventListener(type, callback) { this.listeners[type] = callback; },
      querySelector(selector) { return element(id + selector); },
      querySelectorAll: () => [],
      closest: () => ({}),
      replaceChildren(...children) { this.children = children; },
      append(child) { this.children.push(child); },
      getBoundingClientRect: () => ({ width: 10, height: 10 }),
      getContext: () => ({ clearRect() {} }),
      setAttribute() {},
    });
    return elements.get(id);
  }
  const input = element('cs2-db-file');
  input.files = files;
  input.value = 'selected';
  element('panel-databasesinput[name="cs2-heat-side"]:checked').value = 'all';
  runInNewContext(script, {
    document: {
      getElementById: element, querySelector: element, createElement: () => ({}),
    },
    window: {},
    ResizeObserver: class { observe() {} },
    Option: class { constructor(label, value) { Object.assign(this, { label, value }); } },
    crypto, Blob, URLSearchParams, fetch, setTimeout: setImmediate,
  });
  const form = element('cs2-db-replay');
  return {
    input,
    submit: () => form.listeners.submit({ preventDefault() {} }),
    button: form.querySelector('button[type=submit]'),
    folderButton: element('cs2-db-folder-open'),
    status: form.querySelector('[role=status]'),
    errors: element('cs2-db-replay-errors'),
    staged: element('cs2-db-staged'),
    heatView: element('cs2-heat-view'),
  };
}

test('the replay picker and importer queue files through parsing one at a time', async () => {
  assert.match(source, /<input id="cs2-db-file"[^>]*\bmultiple\b/);
  const requests = [];
  const firstResult = Promise.withResolvers();
  const pollStarted = Promise.withResolvers();
  const ui = dashboard([
    file('first.dem', chunkSize + 10), file('too-large.dem', 1024 ** 3 + 1),
    file('bad.dem'), file('last.DEM.BZ2'),
  ], async (url, init) => {
    const query = new URLSearchParams(url.split('?')[1]);
    const { name, upload, offset, total } = Object.fromEntries(query);
    requests.push({ name, upload, offset: Number(offset), size: init.body.size });
    if (name === 'first.dem') {
      if (offset === '0') return response({ received: chunkSize }, 202);
      if (offset !== total) return response({ processing: true }, 202);
      pollStarted.resolve();
      return firstResult.promise;
    }
    if (name === 'bad.dem') {
      return response({ error: 'replay_unreadable', message: 'Unreadable replay.' }, 422);
    }
    return response({ staged: 42, published: 0, maps: [], replayHeatmap: { name: 'Nuke' } });
  });

  const batch = ui.submit();
  await Promise.race([pollStarted.promise, batch]);
  assert.equal(ui.input.disabled, true);
  assert.equal(ui.button.disabled, true);
  assert.equal(ui.folderButton.disabled, true);
  assert.match(ui.status.textContent, /Reading replay 1 of 4 \(first\.dem\)/);
  await ui.submit();
  assert.deepEqual(requests.map(({ name, offset, size }) => [name, offset, size]), [
    ['first.dem', 0, chunkSize], ['first.dem', chunkSize, 10],
    ['first.dem', chunkSize + 10, 0],
  ]);

  firstResult.resolve(response({ staged: 20, published: 0, maps: [] }));
  await batch;
  assert.deepEqual(requests.slice(3).map(({ name }) => name), ['bad.dem', 'last.DEM.BZ2']);
  assert.equal(new Set(requests.slice(0, 3).map(({ upload }) => upload)).size, 1);
  assert.equal(new Set(requests.map(({ upload }) => upload)).size, 3);
  assert.equal(ui.status.textContent, 'Imported 2 of 4 replays. 2 failed.');
  assert.match(ui.errors.children[0].textContent, /too-large\.dem.*1 GiB/);
  assert.match(ui.errors.children[1].textContent, /bad\.dem.*Unreadable replay/);
  assert.equal(ui.staged.textContent, '42');
  assert.equal(ui.heatView.value, 'last');
  assert.equal(ui.input.value, '');
  assert.equal(ui.input.disabled, false);
  assert.equal(ui.button.disabled, false);
  assert.equal(ui.folderButton.disabled, false);
});

test('an interrupted request stops the queue with its error visible', async () => {
  let requests = 0;
  const ui = dashboard([file('first.dem'), file('second.dem')], async () => {
    requests++;
    throw new Error('Connection lost.');
  });
  await ui.submit();
  assert.equal(requests, 1);
  assert.match(ui.status.textContent, /Imported 0 of 2 replays\. Import stopped/);
  assert.match(ui.errors.children[0].textContent, /first\.dem.*Connection lost/);
  assert.equal(ui.button.disabled, false);
});
