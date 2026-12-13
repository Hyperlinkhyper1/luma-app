// Works out how much is in a pack, in kilograms or litres, so products can be
// compared by price per kg/L. The stores write sizes as free text: "500 g",
// "ca. 275 g", "6 x 330 ML", "4 x 0,5 l", "1.5 Liter", "20 x 50 CL.".

// No milligrams: they are always a dose ("ibuprofen 400 mg, 20 stuks"), never
// what the pack weighs.
const UNITS = {
  g: ['kg', 0.001],
  gr: ['kg', 0.001],
  gram: ['kg', 0.001],
  kg: ['kg', 1],
  kilo: ['kg', 1],
  kilogram: ['kg', 1],
  ml: ['l', 0.001],
  milliliter: ['l', 0.001],
  cl: ['l', 0.01],
  centiliter: ['l', 0.01],
  dl: ['l', 0.1],
  l: ['l', 1],
  liter: ['l', 1],
};

const UNIT = Object.keys(UNITS).sort((a, b) => b.length - a.length).join('|');

// The lookbehind keeps a match from starting halfway a number, and skips the
// end of a range ("luiers 11-16 kg" is the baby) or a ratio ("8 mg/5 ml" is a
// dose).
const SIZE = new RegExp(
  '(?<!\\d|\\d[.,]|\\d\\s*-\\s*|/\\s*)' +
    '((?:\\d+\\s*[x×]\\s*)*)' +
    `(\\d+(?:[.,]\\d+)?)\\s*(${UNIT})(?![\\p{L}\\d])` +
    '(?:\\s*[x×]\\s*(\\d+)(?![\\d.,]))?',
  'giu'
);
// Anything above this is a misread, not a supermarket product.
const MAX_AMOUNT = 1000;
const PER_KILO = /\bper (?:kilo|kg)\b/i;
const MULTIPACK = /(?<!\d)(\d+)\s*-?\s*(?:pack|pak)(?!\p{L})/iu;

// Things named after the litres they hold instead of what is in them: bin
// bags, food boxes, pans, glasses, bottles to refill.
const HOLDS_VOLUME = new RegExp(
  '(?:zak(?:ken|jes?)?|bak(?:jes?)?|boxen|box|emmers?|pan(?:nen)?|beugelpot|doos(?:jes?)|bewaardo(?:os|zen)|' +
    'glas|glazen|bekers?|schaal(?:tjes?)?|schalen|kan|kom(?:men)?|s-fles|waterfles|drinkfles)(?!\\p{L})',
  'iu'
);

function sizesIn(text) {
  return Array.from(text.matchAll(SIZE), ([, before, number, unit, after]) => {
    const [baseUnit, factor] = UNITS[unit.toLowerCase()];
    const counts = [...(before.match(/\d+/g) || []), ...(after ? [after] : [])].map(Number);
    const amount = counts.reduce((total, count) => total * count, Number(number.replace(',', '.')) * factor);
    return { amount: Number(amount.toFixed(4)), unit: baseUnit, counted: counts.length > 0 };
  }).filter((size) => size.amount > 0);
}

function sizeFromQuantity(quantity) {
  const [size] = sizesIn(quantity);
  if (size) return size;
  return PER_KILO.test(quantity) ? { amount: 1, unit: 'kg' } : null;
}

function sizeFromName(name) {
  const size = sizesIn(name).pop();
  if (!size) return null;
  if (size.unit === 'l') {
    if (HOLDS_VOLUME.test(name)) return null;
    // "6-pack 330ML" gives the size of one can. Weights are left alone, as
    // there the name gives the total ("3-pack Protein Bars 120g").
    const pack = size.counted ? null : name.match(MULTIPACK);
    if (pack && Number(pack[1]) > 0) {
      return { amount: Number((size.amount * Number(pack[1])).toFixed(4)), unit: size.unit };
    }
  }
  return size;
}

/**
 * Returns { amount, unit: 'kg' | 'l' }, or null when the pack isn't sold by
 * weight or volume. A store's own size text always wins; the name is only
 * read when the store gives none, which is how Jumbo lists most products.
 */
function parsePackSize({ quantity = null, name = null } = {}) {
  const size = quantity ? sizeFromQuantity(quantity) : name ? sizeFromName(name) : null;
  return size && size.amount <= MAX_AMOUNT ? { amount: size.amount, unit: size.unit } : null;
}

module.exports = { parsePackSize };
