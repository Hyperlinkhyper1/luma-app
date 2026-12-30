// The agent runner: takes benchmark jobs from luma-sync through a shared
// folder, runs each through a coding-agent CLI in an empty folder of its
// own, and hands the page back. See README.md in this folder.
//
// Isolation, from the outside in:
// - its own container, with none of luma-sync's data, env or keys, and no
//   network path to any other luma container (they talk only through
//   /control, a folder only root here and luma-sync's user can open);
// - outbound traffic to private and link-local ranges is rejected before any
//   job runs, so an agent reaches the internet and nothing on the home LAN;
// - every harness is its own uid with a 0700 home (its sign-in) and a 0700
//   work area; a job's folder holds PROMPT.md and nothing else, and is wiped
//   when the job ends, along with every process that uid left behind.

import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import { existsSync, readFileSync } from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { freebuffReady } from './freebuff.mjs';
import { serveLogin } from './login.mjs';
import {
  AGENT_CONTRACT,
  HARNESSES,
  INSTRUCTION,
  REPAIR_INSTRUCTION,
  TOOL_INSTRUCTION,
  harnessEnv,
  parseClineFree,
  parseKimiConfig,
  parseModelList,
  parseModelNames,
  parseUsage,
  parseVibeCatalog,
  pickPage,
  validateJob,
} from './harnesses.mjs';

const CONTROL = process.env.AGENT_CONTROL_DIR ?? '/control';
const HOMES = process.env.AGENT_HOMES_DIR ?? '/agents';
const WORK = process.env.AGENT_WORK_DIR ?? '/work';
const ALLOW_LAN = process.env.LUMA_AGENT_ALLOW_LAN === '1';
const MAX_PAGE = 12 * 1024 * 1024;
const MAX_STDOUT = 8 * 1024 * 1024;
export const MODELS_EVERY_MS = 12 * 60 * 60 * 1000;
export const MODELS_RETRY_MS = 60 * 60 * 1000;
const FREEBUFF_HELPER = fileURLToPath(new URL('./freebuff.mjs', import.meta.url));
const VIBE_PYTHON = '/opt/uv/tools/mistral-vibe/bin/python';
const VIBE_HELPER = fileURLToPath(new URL('./vibe_models.py', import.meta.url));
const LOGIN_HELPER = fileURLToPath(new URL('./login.mjs', import.meta.url));

export const BLOCKED_V4 = [
  '0.0.0.0/8',
  '10.0.0.0/8',
  '100.64.0.0/10',
  '127.0.0.0/8',
  '169.254.0.0/16',
  '172.16.0.0/12',
  '192.168.0.0/16',
  '224.0.0.0/4',
  '240.0.0.0/4',
];
export const BLOCKED_V6 = ['::1/128', 'fc00::/7', 'fe80::/10', 'ff00::/8'];

/** The iptables commands that shut private ranges off, loopback (Docker's
 * DNS at 127.0.0.11) excepted. Rules sit in a chain of their own, so a
 * restart replaces them instead of stacking copies. */
export function firewallCommands(bin, blocked) {
  const chain = 'LUMA_AGENT_OUT';
  return [
    [bin, ['-w', '-N', chain], true],
    [bin, ['-w', '-F', chain], false],
    [bin, ['-w', '-A', chain, '-o', 'lo', '-j', 'RETURN'], false],
    ...blocked.map((net) => [bin, ['-w', '-A', chain, '-d', net, '-j', 'REJECT'], false]),
    [bin, ['-w', '-D', 'OUTPUT', '-j', chain], true],
    [bin, ['-w', '-I', 'OUTPUT', '1', '-j', chain], false],
  ];
}

const status = {
  network: 'starting',
  accepting: false,
  harnesses: new Map(),
};
const queues = new Map(HARNESSES.map((h) => [h.id, []]));
const running = new Map();
const signingIn = new Set();
let loginAvailable = false;
let heartbeatWrite = Promise.resolve();
let refreshAckMs = 0;
let refreshChain = Promise.resolve();

const homeOf = (h) => `${HOMES}/${h.id}`;
const workOf = (h) => `${WORK}/${h.id}`;

function log(...parts) {
  console.log(new Date().toISOString(), '[agent-runner]', ...parts);
}

/** Runs one command as [h]'s user, in its environment. Never as root. */
export function asUserCommand(cwd, cmd, args) {
  // libuv changes directory before it drops to the uid, and root here has
  // no DAC_OVERRIDE, so it can't enter a harness's 0700 folders. The shell
  // changes directory once it already is that user, then becomes [cmd].
  return ['/bin/sh', ['-c', 'cd "$0" && exec "$@"', cwd, cmd, ...args]];
}

function spawnAs(h, cmd, args, { cwd, env } = {}) {
  const [bin, argv] = asUserCommand(cwd ?? homeOf(h), cmd, args);
  return spawn(bin, argv, {
    uid: h.uid,
    gid: h.uid,
    cwd: '/',
    env: { ...harnessEnv(h, homeOf(h)), ...env },
    stdio: ['pipe', 'pipe', 'pipe'],
  });
}

function runAs(h, cmd, args, { cwd, input, timeoutMs = 60000, maxBytes = 1024 * 1024 } = {}) {
  return collect(spawnAs(h, cmd, args, { cwd }), { input, timeoutMs, maxBytes });
}

function runRoot(cmd, args, { timeoutMs = 30000 } = {}) {
  return collect(spawn(cmd, args, { stdio: ['pipe', 'pipe', 'pipe'], env: { PATH: '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' } }), {
    timeoutMs,
    maxBytes: 64 * 1024,
  });
}

function collect(child, { input, timeoutMs, maxBytes }) {
  return new Promise((resolve) => {
    const out = [];
    const err = [];
    let outBytes = 0;
    let errBytes = 0;
    const timer = setTimeout(() => child.kill('SIGKILL'), timeoutMs);
    child.stdout.on('data', (b) => {
      if (outBytes < maxBytes) out.push(b);
      outBytes += b.length;
    });
    child.stderr.on('data', (b) => {
      if (errBytes < 65536) err.push(b);
      errBytes += b.length;
    });
    child.on('error', (e) => {
      clearTimeout(timer);
      resolve({ code: -1, stdout: Buffer.alloc(0), stderr: String(e.message ?? e) });
    });
    child.on('close', (code, signal) => {
      clearTimeout(timer);
      resolve({ code: code ?? -1, signal, stdout: Buffer.concat(out), stderr: Buffer.concat(err).toString('utf8') });
    });
    if (input != null) child.stdin.end(input);
    else child.stdin.end();
  });
}

async function lockNetwork() {
  if (ALLOW_LAN) return 'open (LUMA_AGENT_ALLOW_LAN=1)';
  for (const [bin, args, mayFail] of firewallCommands('iptables', BLOCKED_V4)) {
    const r = await runRoot(bin, args);
    if (r.code !== 0 && !mayFail) throw new Error(`${bin} ${args.join(' ')}: ${r.stderr.trim()}`);
  }
  const hasV6 = existsSync('/proc/net/if_inet6') && readFileSync('/proc/net/if_inet6', 'utf8').split('\n').some((l) => l.trim() && !l.trim().endsWith(' lo'));
  if (hasV6) {
    for (const [bin, args, mayFail] of firewallCommands('ip6tables', BLOCKED_V6)) {
      const r = await runRoot(bin, args);
      if (r.code !== 0 && !mayFail) throw new Error(`${bin} ${args.join(' ')}: ${r.stderr.trim()}`);
    }
  }
  return 'locked';
}

/** A folder only [uid] can open. Made by root, mode set while root still
 * owns it, then handed over (CAP_CHOWN; there is no CAP_FOWNER here). */
async function privateDir(dir, uid) {
  await fs.mkdir(dir, { recursive: true });
  const st = await fs.stat(dir);
  if (st.uid === uid) return;
  if (st.uid === 0) await fs.chmod(dir, 0o700);
  await fs.chown(dir, uid, uid);
}

async function prepareHarness(h) {
  await privateDir(homeOf(h), h.uid);
  await privateDir(workOf(h), h.uid);
  for (const [rel, content] of Object.entries(h.files ?? {})) {
    await runAs(h, 'sh', ['-c', '[ -e "$1" ] && exit 0; mkdir -p "$(dirname "$1")" && cat > "$1"', 'sh', `${homeOf(h)}/${rel}`], {
      input: content,
    });
  }
}

/** Refreshes a CLI's model catalog on a 12-hour schedule (with `--refresh`
 * when supported so local caches pick up newly added free models), falling
 * back to the cached list on a cold-start failure and retrying in an hour. */
export async function refreshHarnessModels(h, prev, { signedIn, force = false, now = Date.now(), run }) {
  let models = prev.models ?? [];
  let modelsAt = prev.modelsAt ?? 0;
  let modelsNextAt = prev.modelsNextAt ?? 0;
  const authChanged = signedIn !== prev.signedIn;
  const due = force || now >= modelsNextAt || authChanged;
  if (!(h.models || h.modelFeed) || !due) {
    return { models, modelsAt, modelsNextAt, refreshed: false, added: [], removed: [] };
  }
  const primary = h.modelFeed ?? h.refreshModels ?? h.models;
  let r = await run(primary);
  let next = [];
  if (r.code === 0) {
    const text = r.stdout.toString('utf8');
    next = h.modelFeed ? parseClineFree(text) : parseModelList(text);
    if (!next) r = { ...r, code: -1 };
  }
  if (r.code === 0) {
    // A feed that lists nothing is believed: those models stopped being free.
    if (h.modelFeed || next.length > 0 || models.length === 0 || authChanged) {
      const before = new Set(models);
      const after = new Set(next);
      const added = modelsAt > 0 ? next.filter((m) => !before.has(m)) : [];
      const removed = modelsAt > 0 ? models.filter((m) => !after.has(m)) : [];
      return {
        models: next,
        modelsAt: now,
        modelsNextAt: now + MODELS_EVERY_MS,
        refreshed: true,
        added,
        removed,
      };
    }
    return { models, modelsAt, modelsNextAt: now + MODELS_RETRY_MS, refreshed: false, added: [], removed: [] };
  }
  if (models.length === 0 && h.refreshModels && h.models) {
    const fallback = await run(h.models);
    if (fallback.code === 0) {
      const cached = parseModelList(fallback.stdout.toString('utf8'));
      if (cached.length > 0) models = cached;
    }
  }
  return {
    models,
    modelsAt,
    modelsNextAt: now + MODELS_RETRY_MS,
    refreshed: false,
    failedCode: r.code,
    added: [],
    removed: [],
  };
}

async function fetchFeed(url) {
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(30000) });
    return { code: res.ok ? 0 : res.status, stdout: Buffer.from(await res.text()) };
  } catch {
    return { code: -1, stdout: Buffer.alloc(0) };
  }
}

async function refreshHarness(h, { models = false } = {}) {
  const prev = status.harnesses.get(h.id) ?? {};
  const which = await runRoot('sh', ['-c', `command -v ${h.bin}`]);
  const installed = which.code === 0;
  let version = prev.version ?? '';
  if (installed && !version) {
    const v = await runAs(h, h.bin, ['--version'], { timeoutMs: 30000 });
    const output = (v.stdout.toString('utf8') || v.stderr).trim();
    version = h.id === 'freebuff'
      ? output.match(/^(?:Freebuff(?: CLI)?\s+)?v?(\d+\.\d+\.\d+)\s*$/im)?.[1] ?? ''
      : output.split('\n')[0].slice(0, 80);
  }
  const creds = await runAs(h, 'sh', ['-c', 'for p; do [ -e "$HOME/$p" ] && exit 0; done; exit 1', 'sh', ...h.credentials], {
    timeoutMs: 10000,
  });
  let signedIn = creds.code === 0;
  let list = prev.models ?? [];
  let modelsAt = prev.modelsAt ?? 0;
  let modelsNextAt = prev.modelsNextAt ?? 0;
  let freebuff = prev.freebuff ?? null;
  if (installed && (h.models || h.modelFeed) && !running.has(h.id)) {
    const res = await refreshHarnessModels(h, prev, {
      signedIn,
      force: models,
      run: (args) => (h.modelFeed ? fetchFeed(args) : runAs(h, h.bin, args, { timeoutMs: 90000 })),
    });
    list = res.models;
    modelsAt = res.modelsAt;
    modelsNextAt = res.modelsNextAt;
    if (res.failedCode != null) {
      log(`could not refresh ${h.id} models (exit ${res.failedCode}), retrying in 1h`);
    } else if (res.added.length || res.removed.length) {
      log(
        `${h.id} models updated (${list.length})`
        + (res.added.length ? `, new: ${res.added.join(', ')}` : '')
        + (res.removed.length ? `, gone: ${res.removed.join(', ')}` : ''),
      );
    }
  }
  let modelNames = prev.modelNames ?? {};
  if (installed && h.modelNames && (modelsAt !== prev.modelsAt || !prev.modelNames)) {
    const r = await runAs(h, 'cat', [`${homeOf(h)}/${h.modelNames}`], { timeoutMs: 10000 });
    modelNames = r.code === 0 ? parseModelNames(r.stdout.toString('utf8'), list) : {};
  }
  if (installed && h.modelCache) {
    const due = models || signedIn !== prev.signedIn || Date.now() >= modelsNextAt;
    if (signedIn && due && !running.has(h.id)) {
      const r = await runAs(h, VIBE_PYTHON, [VIBE_HELPER]);
      if (r.code === 0) modelsAt = Date.now();
      else log(`could not refresh ${h.id} models (exit ${r.code}): ${r.stderr.trim().split('\n').at(-1).slice(0, 300)}`);
      modelsNextAt = Date.now() + (r.code === 0 ? MODELS_EVERY_MS : MODELS_RETRY_MS);
    }
    const r = await runAs(h, 'cat', [`${homeOf(h)}/${h.modelCache}`], { timeoutMs: 10000 });
    modelNames = signedIn && r.code === 0 ? parseVibeCatalog(r.stdout.toString('utf8')) : {};
    list = Object.keys(modelNames);
  }
  if (installed && h.modelConfig) {
    const r = signedIn
      ? await runAs(h, 'cat', [`${homeOf(h)}/${h.modelConfig}`], { timeoutMs: 10000 })
      : null;
    modelNames = r && r.code === 0 ? parseKimiConfig(r.stdout.toString('utf8')) : {};
    list = Object.keys(modelNames);
    if (!signedIn || list.length === 0) {
      modelsAt = 0;
    } else if (models || !modelsAt || list.join('\0') !== (prev.models ?? []).join('\0')) {
      modelsAt = Date.now();
    }
  }
  if (h.id === 'freebuff' && installed) {
    if (signedIn) {
      const account = await runAs(h, process.execPath, [FREEBUFF_HELPER, 'snapshot', version], { timeoutMs: 15000 });
      if (account.code === 0) {
        const { signedIn: authenticated, ...catalog } = JSON.parse(account.stdout.toString('utf8'));
        signedIn = authenticated;
        if (catalog.models) {
          freebuff = catalog;
          modelsAt = Date.now();
        }
      }
    }
    if (!signedIn) freebuff = null;
    list = Object.keys(freebuff?.models ?? {});
  }
  status.harnesses.set(h.id, { installed, version, signedIn, models: list, modelNames, modelsAt, modelsNextAt, freebuff });
}

async function writeControl(name, data) {
  const tmp = `${CONTROL}/.${name}.${process.pid}.tmp`;
  await fs.writeFile(tmp, JSON.stringify(data));
  await fs.rename(tmp, `${CONTROL}/${name}`);
}

async function heartbeat() {
  return runRefreshPass({ force: false });
}

function runRefreshPass({ force = false, harnessId = null, ackMs = 0 } = {}) {
  refreshChain = refreshChain.then(async () => {
    const targets = harnessId ? HARNESSES.filter((h) => h.id === harnessId) : HARNESSES;
    for (const h of targets) {
      if (signingIn.has(h.id)) continue;
      try {
        await refreshHarness(h, { models: force });
      } catch (e) {
        log(`could not check ${h.id}: ${e.message ?? e}`);
      }
    }
    if (ackMs > refreshAckMs) refreshAckMs = ackMs;
    await publishHeartbeat();
  }).catch((e) => log(`refresh pass failed: ${e.message ?? e}`));
  return refreshChain;
}

function publishHeartbeat() {
  heartbeatWrite = heartbeatWrite.then(() => writeControl('harnesses.json', {
    updatedAtMs: Date.now(),
    refreshAckMs,
    network: status.network,
    accepting: status.accepting,
    loginAvailable,
    harnesses: HARNESSES.map((h) => {
      const s = status.harnesses.get(h.id) ?? {};
      return {
        id: h.id,
        name: h.name,
        installed: !!s.installed,
        version: s.version ?? '',
        signedIn: !!s.signedIn,
        needsLogin: h.needsLogin,
        experimental: h.mode === 'tty',
        defaultModel: h.defaultModel,
        efforts: Object.entries(h.efforts ?? {}).map(([value, label]) => ({ value, label })),
        models: s.models ?? [],
        modelNames: s.modelNames ?? {},
        modelsUpdatedAtMs: s.modelsAt || 0,
        listsModels: !!h.models || !!h.modelFeed || !!h.modelCache || !!h.modelConfig || h.id === 'freebuff',
        ...(s.freebuff ? { freebuff: s.freebuff } : {}),
        free: h.free,
        busy: running.get(h.id)?.job.id ?? null,
        queued: queues.get(h.id).length,
        login: `docker compose exec agent-runner agent-login ${h.id}`,
      };
    }),
  })).catch((e) => log(`could not write harnesses.json: ${e.message ?? e}`));
  return heartbeatWrite;
}

async function scan() {
  let names;
  try {
    names = await fs.readdir(CONTROL);
  } catch (e) {
    log(`cannot read ${CONTROL}: ${e.message ?? e}`);
    return;
  }
  for (const name of names) {
    if (name === 'harnesses.refresh') {
      const file = `${CONTROL}/${name}`;
      let req = {};
      try {
        req = JSON.parse(await fs.readFile(file, 'utf8'));
      } catch {}
      await fs.rm(file, { force: true });
      const harnessId = typeof req?.harness === 'string' && HARNESSES.some((h) => h.id === req.harness)
        ? req.harness
        : null;
      const ackMs = Number.isFinite(req?.requestedAtMs) ? req.requestedAtMs : Date.now();
      log(`manual refresh requested${harnessId ? ` for ${harnessId}` : ''}`);
      runRefreshPass({ force: true, harnessId, ackMs }).catch(() => {});
      continue;
    }
    if (name.endsWith('.stop')) {
      const id = name.slice(0, -5);
      await fs.rm(`${CONTROL}/${name}`, { force: true });
      await stopJob(id);
    }
  }
  if (!status.accepting) return;
  for (const name of names) {
    if (!name.endsWith('.job.json')) continue;
    const file = `${CONTROL}/${name}`;
    let job;
    try {
      job = validateJob(JSON.parse(await fs.readFile(file, 'utf8')));
    } catch {
      job = null;
    }
    const id = name.slice(0, -'.job.json'.length);
    if (!job || job.id !== id) {
      await fs.rm(file, { force: true });
      if (/^[a-z0-9]{6,32}$/.test(id)) await finish(id, { state: 'failed', error: 'The runner could not read this job.' });
      continue;
    }
    try {
      await fs.rename(file, `${CONTROL}/${id}.claimed.json`);
    } catch {
      continue;
    }
    queues.get(job.harness.id).push(job);
    log(`queued ${id} on ${job.harness.id}${job.model ? ` (${job.model})` : ''}`);
  }
  for (const h of HARNESSES) {
    if (running.has(h.id) || signingIn.has(h.id)) continue;
    const next = queues.get(h.id).shift();
    if (next) runJob(next).catch((e) => log(`job ${next.id} crashed: ${e.stack ?? e}`));
  }
}

async function stopJob(id) {
  for (const [hid, q] of queues) {
    const i = q.findIndex((j) => j.id === id);
    if (i >= 0) {
      q.splice(i, 1);
      await finish(id, { state: 'stopped', error: 'Stopped before it started.' });
      log(`dropped queued ${id} from ${hid}`);
      return;
    }
  }
  for (const run of running.values()) {
    if (run.job.id === id) {
      run.stopped = true;
      if (run.stopCli) await run.stopCli();
      else await killAll(run.job.harness);
      log(`stopped ${id}`);
    }
  }
}

/** Ends every process [h]'s user has, by having that user signal them:
 * root here has no CAP_KILL over other users. */
async function killAll(h) {
  await runAs(h, 'pkill', ['-KILL', '-u', String(h.uid)], { timeoutMs: 15000 });
}

async function finish(id, result) {
  await writeControl(`${id}.result.json`, { id, finishedAtMs: Date.now(), ...result }).catch((e) =>
    log(`could not write result ${id}: ${e.message ?? e}`),
  );
  await fs.rm(`${CONTROL}/${id}.claimed.json`, { force: true });
  await fs.rm(`${CONTROL}/${id}.state.json`, { force: true });
}

const stripAnsi = (s) => s.replace(/\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07|\x1b[()][A-Z0-9]|\r/g, '');

async function listFiles(h, dir) {
  const r = await runAs(h, 'find', [dir, '-maxdepth', '4', '-type', 'f', '-not', '-path', '*/node_modules/*', '-printf', '%s\t%P\n'], {
    timeoutMs: 30000,
  });
  return r.stdout
    .toString('utf8')
    .split('\n')
    .filter(Boolean)
    .map((l) => {
      const [size, ...p] = l.split('\t');
      return { path: p.join('\t'), size: Number(size) };
    })
    .filter((f) => f.path !== 'PROMPT.md');
}

const MAX_TOOL_BODY = 4 * 1024 * 1024;
const TOOL_CALL_TIMEOUT_MS = 20 * 60 * 1000;

/** Per-job loopback HTTP bridge for Longitude tool benchmarks. Accepts calls
 * from `luma-tool` (authenticated by a per-job random token), hands them to
 * luma-sync via `<id>.treq.<seq>.json`, and returns `<id>.tres.<seq>.json`. */
export async function startToolBridge(jobId, run, { controlDir = CONTROL, pollMs = 150, timeoutMs = TOOL_CALL_TIMEOUT_MS } = {}) {
  const token = crypto.randomBytes(32).toString('hex');
  const expected = Buffer.from(`Bearer ${token}`, 'utf8');
  let seq = 0;
  let closed = false;

  const writeFile = async (name, data) => {
    const tmp = `${controlDir}/.${name}.${process.pid}.tmp`;
    await fs.writeFile(tmp, JSON.stringify(data));
    await fs.rename(tmp, `${controlDir}/${name}`);
  };

  const waitForReply = async (n) => {
    const resPath = `${controlDir}/${jobId}.tres.${n}.json`;
    const deadline = Date.now() + timeoutMs;
    while (!closed && !run.stopped && Date.now() < deadline) {
      try {
        const raw = await fs.readFile(resPath, 'utf8');
        await fs.rm(resPath, { force: true }).catch(() => {});
        return JSON.parse(raw);
      } catch (e) {
        if (e?.code !== 'ENOENT' && !(e instanceof SyntaxError)) throw e;
      }
      await new Promise((r) => setTimeout(r, pollMs));
    }
    if (run.stopped || closed) return { ok: false, answer: 'The run was stopped.', finished: false };
    return { ok: false, answer: 'Timed out waiting for luma-sync to answer this tool call.', finished: false };
  };

  const server = http.createServer(async (req, res) => {
    const send = (code, body) => {
      const buf = Buffer.from(JSON.stringify(body), 'utf8');
      res.writeHead(code, { 'Content-Type': 'application/json', 'Content-Length': buf.length });
      res.end(buf);
    };
    if (req.method !== 'POST' || req.url !== '/call') return send(404, { error: 'Not found.' });
    const auth = Buffer.from(String(req.headers.authorization ?? ''), 'utf8');
    if (auth.length !== expected.length || !crypto.timingSafeEqual(auth, expected)) {
      return send(401, { error: 'Unauthorized.' });
    }
    try {
      const chunks = [];
      let bytes = 0;
      for await (const c of req) {
        bytes += c.length;
        if (bytes > MAX_TOOL_BODY) return send(413, { error: 'Tool call payload too large.' });
        chunks.push(c);
      }
      const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      if (!body || typeof body !== 'object') return send(400, { error: 'Invalid tool call.' });
      const n = ++seq;
      await writeFile(`${jobId}.treq.${n}.json`, {
        seq: n,
        type: body.type === 'step' ? 'step' : 'tool',
        ...(typeof body.name === 'string' ? { name: body.name } : {}),
        ...(typeof body.argsRaw === 'string' ? { argsRaw: body.argsRaw } : {}),
        ...(typeof body.text === 'string' ? { text: body.text } : {}),
      });
      const reply = await waitForReply(n);
      if (reply?.finished === true) run.toolFinished = true;
      send(200, {
        ok: reply?.ok === true,
        answer: typeof reply?.answer === 'string' ? reply.answer : '',
        finished: reply?.finished === true,
      });
    } catch (e) {
      send(500, { error: String(e?.message ?? e) });
    }
  });

  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  const addr = server.address();
  return {
    url: `http://127.0.0.1:${addr.port}`,
    token,
    get count() {
      return seq;
    },
    async close() {
      closed = true;
      await new Promise((resolve) => server.close(() => resolve()));
      const names = await fs.readdir(controlDir).catch(() => []);
      for (const name of names) {
        if (name.startsWith(`${jobId}.treq.`) || name.startsWith(`${jobId}.tres.`)) {
          await fs.rm(`${controlDir}/${name}`, { force: true }).catch(() => {});
        }
      }
    },
  };
}

async function runJob(job) {
  const h = job.harness;
  const dir = `${workOf(h)}/${job.id}`;
  const toolsMode = job.mode === 'tools';
  const repairMode = job.mode === 'repair';
  const instruction = toolsMode ? TOOL_INSTRUCTION : repairMode ? REPAIR_INSTRUCTION : INSTRUCTION;
  const run = { job, stopped: false, toolFinished: false, tail: '', stdout: [], stdoutBytes: 0 };
  running.set(h.id, run);
  const startedAtMs = Date.now();
  let bridge = null;
  const state = (phase) =>
    writeControl(`${job.id}.state.json`, {
      id: job.id,
      state: 'running',
      phase,
      harness: h.id,
      model: job.model,
      startedAtMs,
      logTail: run.tail.slice(-4000),
    }).catch(() => {});
  try {
    await state('preparing');
    await killAll(h);
    const mk = await runAs(h, 'sh', ['-c', 'rm -rf "$1" && mkdir -p "$1" && cat > "$1/PROMPT.md"', 'sh', dir], {
      input: toolsMode || repairMode ? job.prompt : job.prompt + AGENT_CONTRACT,
    });
    if (mk.code !== 0) throw new Error(`could not make the job folder: ${mk.stderr.trim()}`);
    if (repairMode) {
      const wr = await runAs(h, 'sh', ['-c', 'cat > "$1/index.html"', 'sh', dir], {
        input: job.html,
      });
      if (wr.code !== 0) throw new Error(`could not write index.html: ${wr.stderr.trim()}`);
    }

    const usageFile = h.usageFile ? `${workOf(h)}/${h.usageFile}` : null;
    if (usageFile) await runAs(h, 'rm', ['-rf', path.posix.dirname(usageFile)], { timeoutMs: 60000 });

    if (toolsMode) {
      bridge = await startToolBridge(job.id, run);
    }

    const tty = h.id === 'freebuff';
    let terminal;
    let picked;
    if (tty) {
      if (job.model) {
        const models = status.harnesses.get(h.id)?.freebuff?.models ?? {};
        if (!Object.hasOwn(models, job.model)) throw new Error('Freebuff no longer lists this model for the runner account. Refresh the model picker.');
        picked = { ...models[job.model], effort: job.effort };
      }
      if (job.effort && !picked?.efforts.some((e) => e.value === job.effort)) {
        throw new Error(`Freebuff does not offer ${job.effort} reasoning for ${picked?.name ?? 'its default model'}.`);
      }
      const configured = await runAs(h, process.execPath, [FREEBUFF_HELPER, 'select', picked?.key ?? '', job.effort], { timeoutMs: 10000 });
      if (configured.code !== 0) throw new Error('Could not set the Freebuff CLI model preference.');
      const { default: { Terminal } } = await import('@xterm/headless');
      terminal = new Terminal({ cols: 160, rows: 50, scrollback: 0, allowProposedApi: true });
    }
    if (run.stopped) throw new Error('Stopped.');
    const command = tty
      ? ['script', '-qfec', 'stty cols 160 rows 50 && exec freebuff', '/dev/null']
      : [h.bin, ...h.args(job.model, instruction, job.effort)];
    const bridgeEnv = bridge ? { TOOL_BRIDGE_URL: bridge.url, TOOL_BRIDGE_TOKEN: bridge.token } : undefined;
    const child = spawnAs(h, 'timeout', ['-k', '30', String(job.timeoutSec), ...command], { cwd: dir, env: bridgeEnv });
    let lastOutputAt = Date.now();
    const onData = (b) => {
      terminal?.write(b);
      lastOutputAt = Date.now();
      if (run.stdoutBytes < MAX_STDOUT) run.stdout.push(b);
      run.stdoutBytes += b.length;
      run.tail = (run.tail + stripAnsi(b.toString('utf8'))).slice(-16000);
    };
    child.stdout.on('data', onData);
    child.stderr.on('data', (b) => {
      lastOutputAt = Date.now();
      run.tail = (run.tail + stripAnsi(b.toString('utf8'))).slice(-16000);
    });
    const exited = new Promise((resolve) => {
      child.on('error', (e) => resolve({ code: -1, error: e.message }));
      child.on('close', (code, signal) => resolve({ code, signal }));
    });
    if (tty) {
      run.stopCli = async () => {
        // SIGINT lets Freebuff end the hour and return unused allowance.
        await runAs(h, 'pkill', ['-INT', '-u', String(h.uid), '-x', 'freebuff'], { timeoutMs: 3000 });
        const closed = await Promise.race([exited, new Promise((resolve) => setTimeout(resolve, 6000))]);
        if (!closed && running.get(h.id) === run) await killAll(h);
      };
    }
    child.stdin.on('error', () => {});
    if (!tty) child.stdin.end();

    const ticker = setInterval(() => state('working'), 5000);
    let settle = null;
    if (tty) settle = driveFreebuff(h, child, terminal, dir, picked, () => lastOutputAt, run, { instruction, toolsMode, repairMode });
    const exit = await exited;
    clearInterval(ticker);
    if (settle) settle.cancel();
    terminal?.dispose();
    await state('collecting');

    const timedOut = exit.code === 124 || exit.code === 137;
    const settled = tty && run.settled;
    let usage = Buffer.concat(run.stdout).toString('utf8');
    if (usageFile) {
      const r = await runAs(h, 'cat', [usageFile], { timeoutMs: 30000, maxBytes: 4 * 1024 * 1024 });
      usage = r.code === 0 ? r.stdout.toString('utf8') : '';
    }
    if (toolsMode) {
      const error = run.stopped
        ? 'Stopped.'
        : run.ttyError ?? (timedOut && !settled ? `Timed out after ${Math.round(job.timeoutSec / 60)} minutes.` : null);
      await finish(job.id, {
        state: run.stopped ? 'stopped' : run.ttyError ? 'failed' : 'done',
        error,
        exitCode: exit.code ?? null,
        timedOut: timedOut && !settled,
        durationSec: Math.round((Date.now() - startedAtMs) / 1000),
        tokens: tty ? { input: 0, output: 0, cached: 0, total: 0, cost: 0 } : parseUsage(usage),
        toolCalls: bridge?.count ?? 0,
        toolFinished: !!run.toolFinished,
        logTail: run.tail.slice(-8000),
        harness: h.id,
        model: job.model,
      });
      log(`${job.id} on ${h.id} (tools): ${bridge?.count ?? 0} calls${run.toolFinished ? ', finished' : ''}`);
      return;
    }

    const files = await listFiles(h, dir);
    const page = pickPage(files);
    let html = null;
    let error = null;
    if (page) {
      const size = files.find((f) => f.path === page)?.size ?? 0;
      if (size > MAX_PAGE) error = `${page} is ${Math.round(size / 1048576)} MB, over the ${MAX_PAGE / 1048576} MB limit.`;
      else {
        const r = await runAs(h, 'cat', [`${dir}/${page}`], { maxBytes: MAX_PAGE + 1, timeoutMs: 30000 });
        html = r.stdout.toString('utf8');
      }
    }
    if (!html && !error) {
      error = run.stopped
        ? 'Stopped.'
        : run.ttyError ?? (timedOut
          ? `No page after ${Math.round(job.timeoutSec / 60)} minutes.`
          : `The agent ended (exit ${exit.code ?? exit.signal}) without writing index.html.`);
    }
    await finish(job.id, {
      state: run.stopped ? 'stopped' : html ? 'done' : 'failed',
      error: html ? null : error,
      exitCode: exit.code ?? null,
      timedOut: timedOut && !settled,
      durationSec: Math.round((Date.now() - startedAtMs) / 1000),
      tokens: tty ? { input: 0, output: 0, cached: 0, total: 0, cost: 0 } : parseUsage(usage),
      page,
      files: files.slice(0, 60).map((f) => `${f.path} (${f.size} B)`),
      html,
      logTail: run.tail.slice(-8000),
      harness: h.id,
      model: job.model,
    });
    log(`${job.id} on ${h.id}: ${html ? 'page' : error}`);
  } catch (e) {
    await finish(job.id, { state: run.stopped ? 'stopped' : 'failed', error: String(e.message ?? e), logTail: run.tail.slice(-8000), harness: h.id });
    log(`${job.id} failed: ${e.message ?? e}`);
  } finally {
    await bridge?.close().catch(() => {});
    await killAll(h).catch(() => {});
    if (h.id === 'freebuff') {
      const restored = await runAs(h, process.execPath, [FREEBUFF_HELPER, 'restore'], { timeoutMs: 10000 });
      if (restored.code !== 0) log('could not restore the Freebuff CLI model preference');
    }
    await runAs(h, 'rm', ['-rf', dir], { timeoutMs: 60000 }).catch(() => {});
    // /tmp is memory: what a CLI leaves there would stay in RAM for good.
    await runAs(h, 'find', ['/tmp', '-xdev', '-mindepth', '1', '-user', String(h.uid), '-delete'], { timeoutMs: 60000 }).catch(() => {});
    running.delete(h.id);
    scan().catch(() => {});
  }
}

/** Use the rendered footer to confirm the CLI's actual choice before typing.
 * A saved row can be unavailable or replaced by the Freebuff default. */
function driveFreebuff(h, child, terminal, dir, picked, lastOutputAt, run, { instruction = INSTRUCTION, toolsMode = false, repairMode = false } = {}) {
  let cancelled = false;
  const interrupted = () => cancelled || run.stopped;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const screen = () => Array.from({ length: terminal.rows }, (_, i) =>
    terminal.buffer.active.getLine(i)?.translateToString(true) ?? '',
  ).join('\n');
  (async () => {
    const readyBy = Date.now() + 90000;
    const ready = () => freebuffReady(screen(), picked?.name, picked?.effort);
    while (!interrupted() && Date.now() < readyBy && !ready()) await sleep(500);
    if (interrupted()) return;
    if (!ready()) {
      run.ttyError = picked
        ? `Freebuff did not open ${picked.name}${picked.effort ? ` at ${picked.effort} reasoning` : ''}. Check the account's model access and first-run prompts.`
        : 'Freebuff did not open its chat. Check sign-in and first-run prompts.';
      await killAll(h);
      return;
    }
    let initialFile = '';
    if (repairMode) {
      const r0 = await runAs(h, 'stat', ['-c', '%s %y', `${dir}/index.html`], { timeoutMs: 10000 });
      if (interrupted()) return;
      if (r0.code === 0) initialFile = r0.stdout.toString('utf8').trim();
    }
    child.stdin.write(instruction);
    await sleep(500);
    if (interrupted()) return;
    child.stdin.write('\r');
    let lastFile = initialFile;
    let stableSince = 0;
    while (!interrupted()) {
      await sleep(15000);
      if (interrupted()) return;
      const view = screen().replace(/\s+/g, ' ');
      if (/Not enough hours for |Take over that session\?|This ends your current model session|Uses [\d.]+ .* from your wallet/.test(view)) {
        run.ttyError = 'Freebuff needs approval or more allowance to start the session. Check the balance and active session in Freebuff.';
        await killAll(h);
        return;
      }
      if (toolsMode) {
        if (run.toolFinished && Date.now() - lastOutputAt() >= 15000) {
          run.settled = true;
          await run.stopCli();
          return;
        }
        continue;
      }
      const r = await runAs(h, 'stat', ['-c', '%s %y', `${dir}/index.html`], { timeoutMs: 10000 });
      if (interrupted()) return;
      const file = r.code === 0 ? r.stdout.toString('utf8').trim() : '';
      const edited = !repairMode || file !== initialFile;
      if (file && !file.startsWith('0 ') && edited && file === lastFile) {
        stableSince ||= Date.now();
        if (Date.now() - stableSince >= 90000 && Date.now() - lastOutputAt() >= 60000) {
          run.settled = true;
          await run.stopCli();
          return;
        }
      } else if (repairMode && file === initialFile && Date.now() - lastOutputAt() >= 120000) {
        run.settled = true;
        await run.stopCli();
        return;
      } else stableSince = 0;
      lastFile = file;
    }
  })().catch(() => {});
  return { cancel: () => (cancelled = true) };
}

async function main() {
  log('starting');
  try {
    status.network = await lockNetwork();
  } catch (e) {
    status.network = `error: ${e.message ?? e}`;
    log(`refusing jobs, the firewall did not go up: ${status.network}`);
  }
  for (const h of HARNESSES) {
    try {
      await prepareHarness(h);
    } catch (e) {
      log(`could not prepare ${h.id}: ${e.message ?? e}`);
    }
  }
  status.accepting = !status.network.startsWith('error');
  // Jobs claimed before a restart never finished; say so instead of
  // leaving luma-sync waiting.
  for (const name of await fs.readdir(CONTROL).catch(() => [])) {
    if (name.endsWith('.claimed.json')) {
      await finish(name.slice(0, -'.claimed.json'.length), { state: 'failed', error: 'The agent runner restarted during this run.' });
    }
  }
  try {
    await serveLogin({
      socketPath: path.join(CONTROL, 'login.sock'),
      active: signingIn,
      available: (h) => status.accepting && status.harnesses.get(h.id)?.installed,
      busy: (h) => running.has(h.id) || queues.get(h.id).length > 0,
      spawnTerminal: (h, cols, rows) => spawnAs(h, 'timeout', [
        '--kill-after=3', '600', 'script', '-qfe', '-E', 'never', '-c',
        `stty cols ${cols} rows ${rows} && exec ${[h.bin, ...h.login].join(' ')}`, '/dev/null',
      ], { env: { TERM: 'xterm-256color', NO_BROWSER: 'true' } }),
      configure: async (h, body) => {
        const result = await runAs(h, process.execPath, [LOGIN_HELPER, h.id], {
          input: JSON.stringify(body), timeoutMs: 5000,
        });
        if (result.code !== 0) return false;
        await refreshHarness(h);
        await publishHeartbeat();
        return true;
      },
      stop: killAll,
      cleanup: async (h) => {
        await killAll(h);
        await refreshHarness(h, { models: true });
        await publishHeartbeat();
        return status.harnesses.get(h.id)?.signedIn;
      },
    });
    loginAvailable = true;
  } catch (e) {
    log(`could not open the admin sign-in socket: ${e.message ?? e}`);
  }
  await heartbeat();
  setInterval(() => heartbeat().catch(() => {}), 60000);
  setInterval(() => scan().catch((e) => log(`scan: ${e.message ?? e}`)), 3000);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((e) => {
    log(`fatal: ${e.stack ?? e}`);
    process.exit(1);
  });
}
