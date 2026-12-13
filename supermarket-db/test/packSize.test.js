const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const { parsePackSize } = require('../src/supermarkets/packSize');

const quantity = (text, name = 'Product') => parsePackSize({ quantity: text, name });
const named = (name) => parsePackSize({ quantity: null, name });
const kg = (amount) => ({ amount, unit: 'kg' });
const l = (amount) => ({ amount, unit: 'l' });

test('reads the size texts every store uses', () => {
  assert.deepEqual(quantity('500 g'), kg(0.5));
  assert.deepEqual(quantity('ca. 275 g'), kg(0.275));
  assert.deepEqual(quantity('1.5 Kilo'), kg(1.5));
  assert.deepEqual(quantity('0,75 l'), l(0.75));
  assert.deepEqual(quantity('330 Milliliter'), l(0.33));
  assert.deepEqual(quantity(' 6 x 0,33 l'), l(1.98));
  assert.deepEqual(quantity('20 x 50 CL.'), l(10));
  assert.deepEqual(quantity('los per kilo'), kg(1));
});

test('has no size for products sold by the piece', () => {
  for (const text of ['per stuk', '6 stuks', '2x 8 stuks', '3 laags / 4400 vellen', '0 kg', '2-3 pers | 20 min']) {
    assert.equal(quantity(text), null, text);
  }
  assert.equal(parsePackSize({}), null);
  assert.equal(quantity('per stuk', 'Bewaardoos 700ml'), null);
});

test('falls back to the name when the store gives no size', () => {
  assert.deepEqual(named('7UP Zero 4x250ML'), l(1));
  assert.deepEqual(named('Evian Fles 4 x 6 x 500ML'), l(12));
  assert.deepEqual(named('AXE Douchegel 400 ml x 6 stuks'), l(2.4));
  assert.deepEqual(named('Grolsch Radler Blik 6-pack 330ML'), l(1.98));
  assert.deepEqual(named('Killerbody 3-pack Protein Bars 120g'), kg(0.12));
  assert.deepEqual(named('Pastasaus400 g'), kg(0.4));
  assert.deepEqual(named('Champignonpaté ca.170 g'), kg(0.17));
  assert.deepEqual(named('Mayonaise Truffel Pot 250ML'), l(0.25));
});

test('ignores numbers in a name that are not the contents', () => {
  for (const name of [
    'Luiers Maat 5 11-16 kg 31 Stuks',
    'Aspirine 500 mg tabletten, 20 stuks',
    'Pedaalemmerzakken met Handvat 25 L 50 Stuks',
    'HEMA Vershoudbakjes 2 x 2 L',
    'HEMA Waterfles 500 ml',
    '999 Games Take 5!',
  ]) {
    assert.equal(named(name), null, name);
  }
  assert.deepEqual(named('Elixer Forte hoestdrank 200 ml (8 mg/ 5 ml)'), l(0.2));
});

function loadProduct(respond) {
  const queries = [];
  const sandbox = {
    module: { exports: {} },
    require: (id) => {
      if (id === '../database/connection') {
        return {
          getPool: () => ({
            query: async (sql, params) => {
              queries.push({ sql, params });
              return [respond(sql)];
            },
          }),
        };
      }
      return require(path.join(__dirname, '../src/models', id));
    },
  };
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../src/models/Product.js'), 'utf8'), sandbox);
  return { Product: sandbox.module.exports, queries };
}

test('unit price sorts put products without a size last both ways', async () => {
  const { Product, queries } = loadProduct(() => []);
  await Product.search({ sort: 'unit_price_asc' });
  await Product.search({ sort: 'unit_price_desc' });
  const price = 'latest_price.price / p.pack_amount';
  assert.ok(queries[0].sql.includes(`ORDER BY ${price} IS NULL, ${price} ASC`));
  assert.ok(queries[1].sql.includes(`ORDER BY ${price} IS NULL, ${price} DESC`));
});

test('a sync stores the pack size', async () => {
  const { Product, queries } = loadProduct(() => ({ insertId: 1, affectedRows: 1 }));
  await Product.upsert(1, 'x', { name: 'Cola', quantity: '6 x 1,5 l' });
  assert.equal(queries[0].params.pack_amount, 9);
  assert.equal(queries[0].params.pack_unit, 'l');
  assert.match(queries[0].sql, /pack_amount = VALUES\(pack_amount\)/);
});

test('startup only rewrites pack sizes that changed', async () => {
  const rows = [
    { id: 1, name: 'Rijst', quantity: '1 kg', pack_amount: '1.0000', pack_unit: 'kg' },
    { id: 2, name: 'Cola', quantity: '1,5 l', pack_amount: null, pack_unit: null },
    { id: 3, name: 'Sinas', quantity: '1.5 L', pack_amount: null, pack_unit: null },
    { id: 4, name: 'Kam', quantity: 'per stuk', pack_amount: '5.0000', pack_unit: 'l' },
    { id: 5, name: 'Bloemen', quantity: 'per bos', pack_amount: null, pack_unit: null },
  ];
  const { Product, queries } = loadProduct((sql) => (sql.startsWith('SELECT') ? rows : {}));
  assert.equal(await Product.refreshPackSizes(), 3);
  const updates = queries.slice(1).map(({ params }) => [params.amount, params.unit, [...params.ids]]);
  assert.deepEqual(updates, [[1.5, 'l', [2, 3]], [null, null, [4]]]);
});
