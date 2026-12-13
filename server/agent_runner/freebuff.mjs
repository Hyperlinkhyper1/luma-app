import { createHash, createPrivateKey, sign } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { FREEBUFF_EFFORTS } from './harnesses.mjs';

const origin = 'https://www.codebuff.com';
const catalogPath = '/api/v1/freebuff/models';
const sessionPath = '/api/v1/freebuff/session';
const catalogKey = /^[a-z0-9][a-z0-9-]{1,63}$/;
const legacyModels = {
  'deepseek/deepseek-v4-flash': 'DeepSeek V4.1 Flash',
  'deepseek/deepseek-v4-flash-fast': 'DeepSeek V4.1 Flash Fast',
  'upstage/solar-pro4': 'Solar Pro 4',
  'upstage/solar-mini4': 'Solar Mini 4',
  'openai/gpt-6-luna': 'GPT-6 Luna',
};

function amount(value) {
  return Number.isFinite(value) && value >= 0 ? value : null;
}

function displayName(value) {
  return typeof value === 'string'
    ? value.replace(/[\u0000-\u001f\u007f-\u009f]/g, '').trim().slice(0, 100)
    : '';
}

/** "DeepSeek V4.1 Flash" as a model id: deepseek-v4.1-flash. */
function modelSlug(name) {
  return name.toLowerCase().replace(/[^a-z0-9.]+/g, '-').replace(/^[-.]+|[-.]+$/g, '');
}

function effortList(row) {
  const levels = Array.isArray(row.efforts) ? row.efforts : [];
  return Object.entries(FREEBUFF_EFFORTS)
    .filter(([value]) => levels.includes(value))
    .map(([value, label]) => ({ value, label }));
}

/** The account's models, by the id the dashboard shows. The catalog's own
 * keys are opaque (m-8db1ccbba6), so ids come from the display names and
 * each entry keeps its `key` for the CLI's settings. */
export function freebuffOptions(catalog, session, legacySession = session) {
  const balance = session?.freebucks;
  const prices = balance?.prices;
  const legacyPrices = legacySession?.freebucks?.prices;
  const models = {};
  const rows = Array.isArray(catalog?.rows) ? catalog.rows : [];
  const open = [];
  for (const row of rows.slice(0, 250)) {
    const name = displayName(row?.displayName);
    if (!name || !catalogKey.test(row?.key ?? '') || row.access !== 'open' ||
        (row.opensAt != null && !(row.opensAt <= catalog.issuedAt)) ||
        (Array.isArray(row.badges) && row.badges.some((badge) => badge?.kind === 'stalled'))) continue;
    open.push({ row, name, slug: modelSlug(name) });
  }
  for (const { row, name, slug } of open) {
    // Two rows may share a name; their keys then tell them apart.
    const shared = open.some((other) => other.row !== row && other.slug === slug);
    models[!slug ? row.key : shared ? `${slug}-${row.key}` : slug] = {
      name,
      key: row.key,
      freebucks: amount(prices?.[row.key] ?? prices?.[row.handle]),
      efforts: effortList(row),
    };
  }
  if (!rows.length) {
    const locked = legacySession?.freebucks?.planRequiredModelIds;
    for (const [id, name] of Object.entries(legacyModels)) {
      const freebucks = amount(legacyPrices?.[id]);
      if (freebucks == null || (Array.isArray(locked) && locked.includes(id))) continue;
      models[id] = { name, key: id, freebucks, efforts: [] };
    }
  }
  return {
    models,
    dailyRemaining: amount(balance?.daily?.remaining),
    dailyLimit: amount(balance?.daily?.limit),
    wallet: amount(balance?.wallet?.balance),
    resetsAt: typeof balance?.daily?.resetAt === 'string' ? balance.daily.resetAt : null,
  };
}

async function readJson(file) {
  try {
    return JSON.parse(await fs.readFile(file, 'utf8'));
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}

// Reuse the CLI installation's registered device for read-only requests.
// The CLI owns registration, model handles, session admission and spending.
function deviceHeaders(device, account, endpoint, fetchId = '') {
  const hash = (text) => createHash('sha256').update(text).digest('hex');
  const accountScope = account.id ? `user:${account.id}` : `token:${hash(account.authToken).slice(0, 32)}`;
  const keyId = device?.registrations?.[`${origin} ${accountScope}`];
  if (!keyId || !device.privateKey) return {};
  const timestamp = String(Date.now());
  const payload = ['freebuff-device-v1', 'GET', endpoint, timestamp, hash(''), fetchId].join('\n');
  const key = createPrivateKey({ key: Buffer.from(device.privateKey, 'base64url'), format: 'der', type: 'pkcs8' });
  return {
    'x-freebuff-device-key': keyId,
    'x-freebuff-device-ts': timestamp,
    'x-freebuff-device-sig': sign(null, Buffer.from(payload), key).toString('base64url'),
  };
}

async function snapshot(config, version) {
  const account = (await readJson(path.join(config, 'credentials.json')))?.default;
  if (!account?.authToken) return { signedIn: account?.tokenStore === 'keychain' };
  const device = await readJson(path.join(config, 'device-key.json')).catch(() => null);
  async function get(endpoint, catalogHeaders = {}, fetchId) {
    try {
      const response = await fetch(origin + endpoint, {
        headers: {
          Authorization: `Bearer ${account.authToken}`,
          'x-freebuff-client': 'cli',
          ...(version ? { 'x-freebuff-client-version': version } : {}),
          ...catalogHeaders,
          ...(catalogHeaders['x-freebuff-catalog-protocol'] ? deviceHeaders(device, account, endpoint, fetchId) : {}),
        },
        redirect: 'error',
        signal: AbortSignal.timeout(6000),
      });
      return { status: response.status, body: response.ok ? await response.json() : null };
    } catch {
      return {};
    }
  }
  const protocol = { 'x-freebuff-catalog-protocol': '1' };
  const [catalog, legacy] = await Promise.all([get(catalogPath, protocol), get(sessionPath)]);
  if (legacy.status === 401 && !catalog.body) return { signedIn: false };
  if (!legacy.body && !catalog.body) return { signedIn: true };
  const fetchId = catalog.body?.fetchId;
  const session = typeof fetchId === 'string'
    ? await get(sessionPath, { ...protocol, 'x-freebuff-catalog-fetch': fetchId }, fetchId)
    : {};
  return { signedIn: true, ...freebuffOptions(catalog.body, session.body ?? legacy.body, legacy.body) };
}

const effortsField = 'freebuffCatalogReasoningEfforts';
const selectionFields = ['freebuffModelKey', 'freebuffModel', 'byokConnection', effortsField];

async function writeJson(file, value) {
  const tmp = `${file}.${process.pid}.tmp`;
  try {
    await fs.writeFile(tmp, JSON.stringify(value), { mode: 0o600, flag: 'wx' });
    await fs.rename(tmp, file);
  } finally {
    await fs.rm(tmp, { force: true });
  }
}

export async function restoreSelection(config) {
  const journal = path.join(config, 'luma-selection.json');
  const previous = await readJson(journal);
  if (!previous) return;
  const file = path.join(config, 'settings.json');
  const settings = await readJson(file) ?? {};
  for (const field of selectionFields) delete settings[field];
  await writeJson(file, { ...settings, ...previous });
  await fs.unlink(journal);
}

/** Points the CLI at [model] (a catalog key) for one run. Without an [effort]
 * the model runs at its own default, not a level picked in an earlier session. */
export async function selectModel(config, model, effort = '') {
  await restoreSelection(config);
  if (!model) return;
  const catalog = catalogKey.test(model);
  if (!catalog && !Object.hasOwn(legacyModels, model)) throw new Error('Invalid Freebuff selection');
  if (effort && !(catalog && Object.hasOwn(FREEBUFF_EFFORTS, effort))) throw new Error('Invalid Freebuff reasoning level');
  const file = path.join(config, 'settings.json');
  const settings = await readJson(file) ?? {};
  const previous = Object.fromEntries(selectionFields.map((field) => [field, settings[field]]));
  await fs.mkdir(config, { recursive: true, mode: 0o700 });
  await writeJson(path.join(config, 'luma-selection.json'), previous);
  for (const field of selectionFields) delete settings[field];
  settings[catalog ? 'freebuffModelKey' : 'freebuffModel'] = model;
  const efforts = { ...previous[effortsField] };
  delete efforts[model];
  if (effort) efforts[model] = effort;
  if (Object.keys(efforts).length) settings[effortsField] = efforts;
  await writeJson(file, settings);
}

/** Whether the chat is open on [modelName], and at [effort] when one is
 * asked for: the footer reads "Model • high · folder · /model to change". */
export function freebuffReady(screen, modelName, effort = '') {
  return screen.split('\n').some((line) => {
    const marker = line.indexOf(' · /model to change');
    if (marker < 0) return false;
    const footer = line.slice(0, marker);
    const directory = footer.lastIndexOf(' · ');
    if (directory < 0) return false;
    const selected = footer.slice(0, directory).trim();
    if (effort) return selected.toLowerCase() === `${modelName} • ${effort}`.toLowerCase();
    return !!selected && (!modelName || selected === modelName || selected.startsWith(`${modelName} • `));
  });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const config = path.join(process.env.HOME, '.config', 'manicode');
  try {
    switch (process.argv[2]) {
      case 'snapshot': console.log(JSON.stringify(await snapshot(config, process.argv[3]))); break;
      case 'select': await selectModel(config, process.argv[3], process.argv[4]); break;
      case 'restore': await restoreSelection(config); break;
      default: process.exitCode = 1;
    }
  } catch {
    // This process can read credentials. Its errors must never reach job logs.
    process.exitCode = 1;
  }
}
