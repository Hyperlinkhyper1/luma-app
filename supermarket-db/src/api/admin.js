const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');

const config = require('../config/env');
const { getPool } = require('../database/connection');
const { SyncLog } = require('../models');
const syncService = require('../services/syncService');

// The api can't rebuild its own container — docker compose would be killed
// along with it halfway through. Instead it drops a request file into this
// host-mounted directory, and a watcher on the host runs host/deploy.sh,
// which writes status.json and last.log back here.
const DEPLOY_DIR = path.resolve(__dirname, '..', '..', 'deploy');

// Constant-time key check (hash both sides so lengths always match).
function keyMatches(provided) {
  if (!config.adminKey || !provided) return false;
  const a = crypto.createHash('sha256').update(String(provided)).digest();
  const b = crypto.createHash('sha256').update(config.adminKey).digest();
  return crypto.timingSafeEqual(a, b);
}

function requireAdmin(req, res, next) {
  if (!config.adminKey) {
    // No key configured — pretend the endpoints don't exist at all.
    res.status(404).json({ error: 'Not found' });
    return;
  }
  const provided = req.headers['x-admin-key'] || req.query.key;
  if (!keyMatches(provided)) {
    res.status(401).json({ error: 'Invalid or missing admin key.' });
    return;
  }
  next();
}

async function collectStatus() {
  const pool = getPool();
  // Self-heal: a 'running' row with no heartbeat for a while belongs to a
  // dead or wedged run — fail it so the panel doesn't show it forever.
  await SyncLog.failStaleRuns();
  const [[productCounts]] = await pool.query(
    `SELECT COUNT(*) AS total, COALESCE(SUM(is_available), 0) AS available
     FROM products p INNER JOIN supermarkets sm ON sm.id = p.supermarket_id
     WHERE sm.slug <> 'picnic'`
  );
  const [[priceCounts]] = await pool.query(
    `SELECT COUNT(*) AS total FROM product_prices pp
     INNER JOIN products p ON p.id = pp.product_id
     INNER JOIN supermarkets sm ON sm.id = p.supermarket_id
     WHERE sm.slug <> 'picnic'`
  );
  const [perMarket] = await pool.query(
    `SELECT sm.slug, sm.name, COUNT(p.id) AS total
     FROM supermarkets sm LEFT JOIN products p ON p.supermarket_id = sm.id
     WHERE sm.slug <> 'picnic'
     GROUP BY sm.id ORDER BY sm.slug`
  );
  const logs = await SyncLog.findRecent({ limit: 20 });
  return {
    products: {
      total: Number(productCounts.total),
      available: Number(productCounts.available),
    },
    priceSnapshots: Number(priceCounts.total),
    perMarket: perMarket.map((r) => ({ slug: r.slug, name: r.name, total: Number(r.total) })),
    markets: syncService.slugs,
    running: logs.some((l) => l.status === 'running'),
    deploy: readDeployStatus(),
    syncs: logs.map((l) => ({
      id: l.id,
      market: l.supermarket_slug,
      marketName: l.supermarket_name,
      startedAt: l.started_at,
      finishedAt: l.finished_at,
      checked: l.products_checked,
      added: l.products_added,
      updated: l.products_updated,
      failed: l.products_failed,
      status: l.status,
      error: l.error_message,
    })),
  };
}

function readDeployStatus() {
  // The directory only exists inside the container when it's mounted (it's
  // in .dockerignore), so its absence means rebuilds aren't set up here.
  if (!fs.existsSync(DEPLOY_DIR)) return { available: false };
  let requestedAt = null;
  try {
    requestedAt = fs.statSync(path.join(DEPLOY_DIR, 'request')).mtime.toISOString();
  } catch (_) {}
  let last = null;
  try {
    last = JSON.parse(fs.readFileSync(path.join(DEPLOY_DIR, 'status.json'), 'utf8'));
  } catch (_) {}
  let log = '';
  try {
    log = fs.readFileSync(path.join(DEPLOY_DIR, 'last.log'), 'utf8')
      .split('\n').slice(-40).join('\n').trim();
  } catch (_) {}
  return { available: true, requestedAt, last, log };
}

function requestDeploy() {
  fs.writeFileSync(path.join(DEPLOY_DIR, 'request'), `${new Date().toISOString()}\n`);
}

function startSync(market) {
  // Fire and forget: progress and errors land in sync_logs (see BaseSync),
  // which is what the control panel polls — the HTTP request doesn't wait.
  const run = market ? syncService.syncOne(market) : syncService.syncAll();
  run.catch((error) => console.error('Admin-triggered sync failed:', error));
}

async function reloadDatabase(market) {
  const pool = getPool();
  if (market) {
    const [markets] = await pool.query('SELECT id FROM supermarkets WHERE slug = :slug', { slug: market });
    if (markets.length === 0) throw new Error(`Unknown market "${market}"`);
    const marketId = markets[0].id;
    // DELETE cascades to product_prices + product_history via FKs
    await pool.query('DELETE FROM products WHERE supermarket_id = :marketId', { marketId });
  } else {
    // Reload all = wipe the whole catalog (useful after schema changes or to
    // force a clean re-import without stale unavailable rows lingering).
    await pool.query('DELETE FROM products');
  }
}

function startReload(market) {
  // Like startSync but wipes that market's rows first so the next crawl
  // produces a truly fresh catalog (no stale unavailable rows carried over).
  const run = (async () => {
    await reloadDatabase(market);
    if (market) {
      return syncService.syncOne(market);
    }
    return syncService.syncAll();
  })();
  run.catch((error) => console.error('Admin-triggered reload failed:', error));
  return run;
}

function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (ch) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[ch]);
}

function controlPanelHtml(status, key) {
  const encodedKey = encodeURIComponent(key);
  const marketButtons = status.markets.map((slug) =>
    `<form method="post" action="/admin/sync?key=${encodedKey}" style="margin:0">` +
    `<input type="hidden" name="market" value="${esc(slug)}">` +
    `<button type="submit" class="ghost">Sync ${esc(slug)}</button></form>`
  ).join('');

  const reloadButtons = status.markets.map((slug) =>
    `<form method="post" action="/admin/database/reload?key=${encodedKey}" style="margin:0" onsubmit="return confirm('Reload ${esc(slug)} — this deletes all ${esc(slug)} products and re-fetches the full catalog. Continue?')">` +
    `<input type="hidden" name="market" value="${esc(slug)}">` +
    `<button type="submit" class="ghost danger">Reload ${esc(slug)}</button></form>`
  ).join('');

  const perMarketLine = (status.perMarket || [])
    .map((m) => `${esc(m.name)} (${esc(m.slug)}): ${m.total}`)
    .join(' · ');

  const rows = status.syncs.map((s) => {
    const color = s.status === 'success' ? '#7ee08a'
      : s.status === 'running' ? '#e0c87e' : '#e07e7e';
    return '<tr>' +
      `<td>${esc(s.marketName)}</td>` +
      `<td><span style="color:${color}">${esc(s.status)}</span></td>` +
      `<td>${esc(s.startedAt)}</td>` +
      `<td>${esc(s.finishedAt ?? '—')}</td>` +
      `<td>${s.checked}</td><td>${s.added}</td><td>${s.updated}</td><td>${s.failed}</td>` +
      `<td>${esc(s.error ?? '')}</td>` +
      '</tr>';
  }).join('');

  const refresh = status.running
    ? '<meta http-equiv="refresh" content="3">'
    : '';

  return `<!doctype html><html><head><meta charset="utf-8">${refresh}
<title>luma groceries — control panel</title>
<style>
body{background:#161320;color:#e8e4f3;font-family:system-ui,sans-serif;margin:0;padding:32px}
h1{font-size:20px;margin:0 0 24px}h2{font-size:15px;margin:28px 0 12px}
.stats{display:flex;gap:16px;flex-wrap:wrap;margin-bottom:28px}
.stat{background:#1e1a2b;border-radius:8px;padding:16px 20px;min-width:140px}
.stat .n{font-size:22px;font-weight:600}.stat .l{font-size:12px;color:#a49fb8;margin-top:4px}
.actions{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
button{background:#8a7ee0;color:#161320;border:none;border-radius:8px;padding:8px 16px;
font-size:13px;font-weight:600;cursor:pointer;font-family:inherit}
button.ghost{background:#1e1a2b;color:#a49fb8;border:1px solid #2c2640;font-weight:500}
button.ghost.danger{color:#f0a0a0;border-color:#4a2a3a}
button.danger{background:#c0392b;color:#fff;border-color:#c0392b}
table{border-collapse:collapse;width:100%;font-size:13px}
th{text-align:left;color:#a49fb8;font-weight:500;padding:8px 12px;border-bottom:1px solid #2c2640}
td{padding:8px 12px;border-bottom:1px solid #201c2c}
.note{color:#a49fb8;font-size:12px;margin-top:8px}
.reload-box{margin-top:18px;padding:16px;border:1px solid #2c2640;border-radius:8px;background:#1e1a2b}
.reload-box h3{margin:0 0 8px;font-size:13px;color:#e8e4f3}
</style></head><body>
<h1>luma groceries — control panel</h1>
<div class="stats">
<div class="stat"><div class="n">${status.products.total}</div><div class="l">Products</div></div>
<div class="stat"><div class="n">${status.products.available}</div><div class="l">Available</div></div>
<div class="stat"><div class="n">${status.priceSnapshots}</div><div class="l">Price snapshots</div></div>
</div>
${perMarketLine ? `<div class="note">${perMarketLine}</div>` : ''}
<h2>Reload / update database</h2>
<div class="actions">
<form method="post" action="/admin/sync?key=${encodedKey}" style="margin:0">
<button type="submit">Sync all markets</button></form>
${marketButtons}
</div>
<div class="note">Fetches the latest products and prices from each supermarket,
adds new products, updates existing ones, records price changes, and marks
products that disappeared as unavailable.${status.running
    ? ' <strong>A sync is running — this page refreshes automatically.</strong>' : ''}</div>
<div class="reload-box">
<h3>Reload database (wipe + re-fetch)</h3>
<div class="actions">
<form method="post" action="/admin/database/reload?key=${encodedKey}" style="margin:0" onsubmit="return confirm('Reload the entire database — this deletes ALL products and re-fetches every market. Continue?')">
<button type="submit" class="danger">Reload entire DB</button></form>
${reloadButtons}
</div>
<div class="note">Deletes existing products for the chosen market (cascades to prices/history) and immediately starts a fresh sync. Use after catalog fixes or to drop stale unavailable rows without waiting for them to age out.</div>
</div>
<h2>Recent syncs</h2>
<table><thead><tr><th>Market</th><th>Status</th><th>Started</th><th>Finished</th>
<th>Checked</th><th>Added</th><th>Updated</th><th>Failed</th><th>Error</th></tr></thead>
<tbody>${rows || '<tr><td colspan="9" style="color:#a49fb8">No syncs yet.</td></tr>'}</tbody></table>
</body></html>`;
}

function registerAdminRoutes(app) {
  const form = express.urlencoded({ extended: false });

  // The control panel carries the admin key in its URLs, so its pages must
  // never be cached, framed, or announced to another site in a Referer.
  app.use('/admin', (req, res, next) => {
    res.set({
      'Cache-Control': 'no-store',
      'Referrer-Policy': 'no-referrer',
      'X-Frame-Options': 'DENY',
      'X-Content-Type-Options': 'nosniff',
    });
    next();
  });

  app.get('/admin', requireAdmin, async (req, res, next) => {
    try {
      const status = await collectStatus();
      res
        .type('html')
        .send(controlPanelHtml(status, String(req.query.key || '')));
    } catch (error) {
      next(error);
    }
  });

  app.get('/admin/sync/status', requireAdmin, async (req, res, next) => {
    try {
      res.json(await collectStatus());
    } catch (error) {
      next(error);
    }
  });

  app.post('/admin/sync', requireAdmin, form, (req, res) => {
    const market = typeof req.body.market === 'string' && req.body.market.trim()
      ? req.body.market.trim()
      : null;
    if (market && !syncService.slugs.includes(market)) {
      res.status(400).json({ error: `Unknown market "${market}".` });
      return;
    }
    if (market && syncService.isRunning(market)) {
      // The panel already shows the run in progress, so a browser POST just
      // bounces back to it; API callers get an explicit conflict.
      if ((req.headers.accept || '').includes('text/html')) {
        res.redirect(303, `/admin?key=${encodeURIComponent(String(req.query.key || ''))}`);
      } else {
        res.status(409).json({ error: `A ${market} sync is already running.` });
      }
      return;
    }
    startSync(market);
    // Browser form POSTs land back on the panel; API callers get JSON.
    if ((req.headers.accept || '').includes('text/html')) {
      res.redirect(303, `/admin?key=${encodeURIComponent(String(req.query.key || ''))}`);
    } else {
      res.status(202).json({ started: true, market: market || 'all' });
    }
  });

  // Wipe + re-fetch: deletes existing rows for the chosen scope, then starts
  // the corresponding sync. Blocked while any sync is active so rows aren't
  // deleted mid-write.
  app.post('/admin/database/reload', requireAdmin, form, async (req, res, next) => {
    try {
      const market = typeof req.body.market === 'string' && req.body.market.trim()
        ? req.body.market.trim()
        : null;
      if (market && !syncService.slugs.includes(market)) {
        res.status(400).json({ error: `Unknown market "${market}".` });
        return;
      }
      const anyRunning = syncService.slugs.some((s) => syncService.isRunning(s));
      if (anyRunning) {
        const msg = 'A sync is already running — wait for it to finish before reloading the database.';
        if ((req.headers.accept || '').includes('text/html')) {
          res.status(409).type('html').send(`<p>${esc(msg)}</p><p><a href="/admin?key=${encodeURIComponent(String(req.query.key || ''))}">Back to control panel</a></p>`);
        } else {
          res.status(409).json({ error: msg });
        }
        return;
      }
      // Fire and forget — same pattern as /admin/sync — but wiping first.
      // The panel auto-refreshes via meta refresh while running.
      startReload(market);
      if ((req.headers.accept || '').includes('text/html')) {
        res.redirect(303, `/admin?key=${encodeURIComponent(String(req.query.key || ''))}`);
      } else {
        res.status(202).json({ started: true, reload: true, market: market || 'all' });
      }
    } catch (error) {
      next(error);
    }
  });
}

module.exports = { registerAdminRoutes };
