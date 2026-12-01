const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function loadApp(calls) {
  const Product = {
    search: async (args) => {
      calls.search.push(args);
      return [];
    },
    categories: async (args) => {
      calls.categories.push(args);
      return [];
    },
  };
  const sandbox = {
    module: { exports: {} },
    console,
    process,
    __dirname: path.join(__dirname, '../src/api'),
    require: (id) => {
      if (id === '../models') return { Product, Supermarket: {}, SyncLog: {} };
      if (id === '../config/env') return { env: 'test' };
      if (id === './admin') return { registerAdminRoutes: () => {} };
      return require(id);
    },
  };
  vm.runInNewContext(
    fs.readFileSync(path.join(__dirname, '../src/api/server.js'), 'utf8'),
    sandbox,
  );
  return sandbox.module.exports.createApp();
}

async function withServer(app, run) {
  const server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  try {
    await run(`http://127.0.0.1:${server.address().port}`);
  } finally {
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
  }
}

test('public search bounds words, markets and offset', async () => {
  const calls = { search: [], categories: [] };
  await withServer(loadApp(calls), async (base) => {
    const words = Array.from({ length: 500 }, (_, i) => `w${i}`).join(' ');
    const markets = Array.from({ length: 500 }, (_, i) => `m${i}`).join(',');
    const url = `${base}/api/products/search?q=${encodeURIComponent(words)}` +
      `&market=${encodeURIComponent(markets)}&offset=999999999`;
    const response = await fetch(url);
    assert.equal(response.status, 200);

    const args = calls.search[0];
    assert.ok(args.query.split(' ').length <= 10);
    assert.ok(args.query.length <= 200);
    assert.ok(args.marketSlugs.length <= 20);
    assert.ok(args.offset <= 10000);

    await fetch(`${base}/api/products/categories?market=${encodeURIComponent(markets)}`);
    assert.ok(calls.categories[0].marketSlugs.length <= 20);
  });
});

test('ordinary searches pass through unchanged', async () => {
  const calls = { search: [], categories: [] };
  await withServer(loadApp(calls), async (base) => {
    await fetch(`${base}/api/products/search?q=${encodeURIComponent('  jonge   kaas ')}` +
      '&market=ah,jumbo&offset=80');
    const args = calls.search[0];
    assert.equal(args.query, 'jonge kaas');
    assert.deepEqual([...args.marketSlugs], ['ah', 'jumbo']);
    assert.equal(args.offset, 80);

    await fetch(`${base}/api/products/search`);
    assert.equal(calls.search[1].query, null);
    assert.equal(calls.search[1].marketSlugs, null);
  });
});
