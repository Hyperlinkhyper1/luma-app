const express = require('express');
const cors = require('cors');

const { Supermarket, Product, SyncLog } = require('../models');
const config = require('../config/env');
const { registerAdminRoutes } = require('./admin');

const VALID_SORTS = new Set([
  'relevance',
  'price_asc',
  'price_desc',
  'name_asc',
  'unit_price_asc',
  'unit_price_desc',
]);
const MAX_LIMIT = 100;

// Search is public and unauthenticated. Every query word becomes two LIKE
// scans and every market slug a placeholder, and a deep OFFSET makes MySQL
// walk and discard every row before it, so a single long URL could tie up
// the database. These bounds sit far above anything the app sends.
const MAX_QUERY_WORDS = 10;
const MAX_QUERY_LENGTH = 200;
const MAX_MARKETS = 20;
const MAX_OFFSET = 10000;

function marketSlugsFrom(raw) {
  const value = typeof raw === 'string' ? raw.trim() : '';
  if (!value) return null;
  return value.split(',').map((s) => s.trim()).filter(Boolean).slice(0, MAX_MARKETS);
}

function searchQueryFrom(raw) {
  const value = typeof raw === 'string' ? raw.trim().slice(0, MAX_QUERY_LENGTH) : '';
  return value.split(/\s+/).filter(Boolean).slice(0, MAX_QUERY_WORDS).join(' ');
}

function serializeProduct(row) {
  return {
    id: row.id,
    name: row.name,
    brand: row.brand,
    description: row.description,
    category: row.category,
    subcategory: row.subcategory,
    imageUrl: row.image_url,
    productUrl: row.product_url,
    quantity: row.quantity,
    unit: row.unit,
    barcode: row.barcode,
    market: {
      id: row.market_id,
      slug: row.market_slug,
      name: row.market_name,
      logoUrl: row.market_logo_url,
    },
    price: row.price === null || row.price === undefined ? null : Number(row.price),
    oldPrice: row.old_price === null || row.old_price === undefined ? null : Number(row.old_price),
    // Price per whole kilogram or litre; null when the pack isn't sold by
    // weight or volume.
    unitPrice: row.unit_price === null || row.unit_price === undefined ? null : Number(row.unit_price),
    unitPriceUnit: row.unit_price === null || row.unit_price === undefined ? null : row.pack_unit,
    currency: row.currency,
    isDiscounted: Boolean(row.is_discounted),
    discountPercentage:
      row.discount_percentage === null || row.discount_percentage === undefined
        ? null
        : Number(row.discount_percentage),
    discountText: row.discount_text,
  };
}

function createApp() {
  const app = express();
  app.use(cors());
  app.use(express.json());

  app.get('/api/health', (req, res) => {
    res.json({ status: 'ok' });
  });

  app.get('/api/markets', async (req, res, next) => {
    try {
      const markets = await Supermarket.findAll();
      res.json({
        markets: markets.map((m) => ({
          id: m.id,
          slug: m.slug,
          name: m.name,
          logoUrl: m.logo_url,
          websiteUrl: m.website_url,
        })),
      });
    } catch (error) {
      next(error);
    }
  });

  app.get('/api/products/search', async (req, res, next) => {
    try {
      const query = searchQueryFrom(req.query.q);
      const marketSlugs = marketSlugsFrom(req.query.market);
      const category = typeof req.query.category === 'string' && req.query.category.trim()
        ? req.query.category.trim()
        : null;
      const onlyDiscounted = req.query.onlyDeals === 'true';

      const sort = VALID_SORTS.has(req.query.sort) ? req.query.sort : 'relevance';
      const limit = Math.min(MAX_LIMIT, Math.max(1, Number.parseInt(req.query.limit, 10) || 40));
      const offset = Math.min(MAX_OFFSET, Math.max(0, Number.parseInt(req.query.offset, 10) || 0));

      const rows = await Product.search({
        query: query || null,
        marketSlugs,
        category,
        onlyDiscounted,
        sort,
        limit,
        offset,
      });

      res.json({
        products: rows.map(serializeProduct),
        limit,
        offset,
      });
    } catch (error) {
      next(error);
    }
  });

  app.get('/api/products/categories', async (req, res, next) => {
    try {
      const marketSlugs = marketSlugsFrom(req.query.market);

      const rows = await Product.categories({ marketSlugs });
      res.json({
        categories: rows.map((row) => ({ name: row.category, count: Number(row.count) })),
      });
    } catch (error) {
      next(error);
    }
  });

  registerAdminRoutes(app);

  // eslint-disable-next-line no-unused-vars
  app.use((error, req, res, next) => {
    console.error(error);
    res.status(500).json({ error: 'Internal server error' });
  });

  return app;
}

function start() {
  const app = createApp();
  const port = Number(process.env.PORT || 3000);

  // Syncs run inside this process, so any sync log still 'running' at boot
  // died with the previous process — mark it failed instead of leaving it
  // stuck as 'running' forever.
  SyncLog.failAbandonedRuns()
    .then((count) => {
      if (count > 0) console.warn(`Marked ${count} abandoned sync run(s) as failed on startup.`);
    })
    .catch((error) => console.error('Failed to clean up abandoned sync runs:', error.message));

  Product.refreshPackSizes()
    .then((count) => {
      if (count > 0) console.log(`Updated the pack size of ${count} product(s).`);
    })
    .catch((error) => console.error('Failed to refresh pack sizes:', error.message));

  app.listen(port, () => {
    console.log(`Supermarket product API listening on port ${port} (env: ${config.env})`);
  });
}

if (require.main === module) {
  start();
}

module.exports = { createApp, start };
