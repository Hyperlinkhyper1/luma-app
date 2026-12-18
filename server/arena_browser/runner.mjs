// The arena.ai browser: an ordinary Chromium on a virtual screen that the
// operator uses by hand from the admin dashboard. See README.md here.
//
// Nothing in here drives the page. There is no debugging port and no
// automation: the screen's VNC stream is all that leaves the container, and
// the mouse and keyboard in it are the operator's. The only things this
// program does with the browser are starting it, opening one of the fixed
// addresses in PAGES when its button is pressed, minimizing its window while
// nobody is looking, and stopping it.
//
// Isolation, from the outside in:
// - its own container and network, with none of luma-sync's data, env or
//   keys; the two share only /control, which only root here and luma-sync's
//   user can open;
// - outbound traffic to private and link-local ranges is rejected before the
//   browser may start, so a page can't reach this host or the home LAN;
// - the screen and browser run as the `arena` user, with Chromium's own
//   sandbox on.

import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import fs from 'node:fs/promises';
import net from 'node:net';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const CONTROL = process.env.ARENA_CONTROL_DIR ?? '/control';
const PROFILE = '/profile';
const DOWNLOADS = '/downloads';
const SCREEN_DIR = '/run/arena';
const SCREEN_SOCKET = `${SCREEN_DIR}/screen.sock`;
const DISPLAY = ':1';
const UID = 10301;
const GPU = '/dev/dri/renderD128';
// A page nobody sees still draws every frame, so its window is minimized after
// this long without a viewer. Its downloads and network requests carry on.
const HIDE_AFTER_MS = 20 * 1000;
const PATH_ENV = '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin';

export const MAX_FILE = 60 * 1024 * 1024;
const KEEP_FILES = 40;
const IDLE_MS = Math.max(5, Number(process.env.LUMA_ARENA_IDLE_MINUTES) || 60) * 60 * 1000;

/** What the dashboard's buttons open. Never an address from outside. */
export const PAGES = {
  random: 'https://arena.ai/code',
  choose: 'https://arena.ai/side-by-side',
  agent: 'https://arena.ai/agent',
};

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
 * DNS at 127.0.0.11) excepted. Same rules as agent_runner/runner.mjs. */
export function firewallCommands(bin, blocked) {
  const chain = 'LUMA_ARENA_OUT';
  return [
    [bin, ['-w', '-N', chain], true],
    [bin, ['-w', '-F', chain], false],
    [bin, ['-w', '-A', chain, '-o', 'lo', '-j', 'RETURN'], false],
    ...blocked.map((range) => [bin, ['-w', '-A', chain, '-d', range, '-j', 'REJECT'], false]),
    [bin, ['-w', '-D', 'OUTPUT', '-j', chain], true],
    [bin, ['-w', '-I', 'OUTPUT', '1', '-j', chain], false],
  ];
}

export function screenArgs() {
  return [
    DISPLAY,
    '-geometry', '1440x900',
    '-depth', '24',
    '-rfbport', '-1',
    '-rfbunixpath', SCREEN_SOCKET,
    // The folder around the socket is what keeps others out.
    '-rfbunixmode', '0666',
    '-SecurityTypes', 'None',
    '-AlwaysShared',
    // Every frame sent is encoded on the CPU and goes over a home uplink.
    '-FrameRate=30',
    '-nolisten', 'tcp',
    // Selecting text must not replace a prompt waiting on the clipboard.
    '-SendPrimary=0',
    '-SetPrimary=0',
    '-MaxCutText', String(16 * 1024 * 1024),
  ];
}

export function browserArgs(url, { gpu = false } = {}) {
  return [
    `--user-data-dir=${PROFILE}/chromium`,
    '--no-first-run',
    '--no-default-browser-check',
    '--password-store=basic',
    '--hide-crash-restore-bubble',
    '--start-maximized',
    // Drawing on the CPU takes every core the container may use, at a few
    // frames a second. It stays the fallback.
    ...(gpu
      ? ['--ignore-gpu-blocklist', '--enable-gpu-rasterization', '--use-angle=vulkan',
        '--enable-features=Vulkan', '--disable-vulkan-surface']
      : ['--use-angle=swiftshader']),
    '--enable-unsafe-swiftshader',
    url,
  ];
}

/** The window ids in `wmctrl -l` output. */
export function parseWindows(text) {
  return text.split('\n').map((line) => /^0x[0-9a-f]+/i.exec(line)?.[0]).filter(Boolean);
}

/** The command that becomes the arena user and runs [cmd], with the group that
 * owns the GPU as its only extra one. Node's own `uid` option drops them all. */
export function withGpuGroup(gid, cmd, args) {
  return ['setpriv', [`--reuid=${UID}`, `--regid=${UID}`, `--groups=${gid}`, '--', cmd, ...args]];
}

/** The finished downloads worth offering, from `find -printf` lines of
 * `size<TAB>mtime<TAB>name`, NUL-separated. */
export function parseDownloads(text) {
  const files = [];
  for (const line of text.split('\0')) {
    const match = /^(\d+)\t([\d.]+)\t([\s\S]+)$/.exec(line);
    if (!match) continue;
    const name = match[3];
    if (name.startsWith('.') || name.includes('/')) continue;
    if (/\.(crdownload|tmp|part)$/i.test(name)) continue;
    files.push({ size: Number(match[1]), mtime: Number(match[2]), name });
  }
  return files;
}

function log(...parts) {
  console.log(new Date().toISOString(), '[arena-browser]', ...parts);
}

function collect(child, { timeoutMs = 30000, maxBytes = 64 * 1024 } = {}) {
  return new Promise((resolve) => {
    const out = [];
    let bytes = 0;
    let err = '';
    const timer = setTimeout(() => child.kill('SIGKILL'), timeoutMs);
    child.stdout.on('data', (chunk) => {
      bytes += chunk.length;
      if (bytes <= maxBytes) out.push(chunk);
    });
    child.stderr.on('data', (chunk) => {
      if (err.length < 8192) err += chunk;
    });
    child.on('error', (e) => {
      clearTimeout(timer);
      resolve({ code: -1, stdout: Buffer.alloc(0), stderr: String(e.message), over: false });
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      resolve({ code: code ?? -1, stdout: Buffer.concat(out), stderr: err, over: bytes > maxBytes });
    });
  });
}

function runRoot(cmd, args) {
  return collect(spawn(cmd, args, { stdio: ['ignore', 'pipe', 'pipe'], env: { PATH: PATH_ENV } }));
}

const ARENA_ENV = {
  PATH: PATH_ENV,
  HOME: PROFILE,
  DISPLAY,
  LANG: 'C.UTF-8',
  XDG_CACHE_HOME: '/tmp/cache',
  XDG_CONFIG_HOME: `${PROFILE}/config`,
};

function spawnArena(cmd, args, stdio = ['ignore', 'ignore', 'inherit']) {
  return spawn(cmd, args, { uid: UID, gid: UID, cwd: '/', stdio, env: ARENA_ENV });
}

function runArena(cmd, args, options) {
  return collect(spawnArena(cmd, args, ['ignore', 'pipe', 'pipe']), options);
}

async function lockNetwork() {
  const apply = async (bin, blocked) => {
    for (const [cmd, args, mayFail] of firewallCommands(bin, blocked)) {
      const r = await runRoot(cmd, args);
      if (r.code !== 0 && !mayFail) throw new Error(`${cmd} ${args.join(' ')}: ${r.stderr.trim()}`);
    }
  };
  await apply('iptables', BLOCKED_V4);
  const v6 = existsSync('/proc/net/if_inet6')
    && readFileSync('/proc/net/if_inet6', 'utf8').split('\n').some((l) => l.trim() && !l.trim().endsWith(' lo'));
  if (v6) await apply('ip6tables', BLOCKED_V6);
}

/** A folder only [uid] (and, with [gid] 0, root here) can open. Mode first,
 * while root still owns it: there is no CAP_FOWNER. */
async function handOver(dir, mode, gid = UID) {
  await fs.mkdir(dir, { recursive: true });
  const st = await fs.stat(dir);
  if (st.uid === UID) return;
  await fs.chmod(dir, mode);
  await fs.chown(dir, UID, gid);
}

const state = { network: 'starting', browser: 'stopped', error: '' };
let screen = null;
let wm = null;
let chromium = null;
let starting = null;
let stopping = null;
const viewers = new Set();
let lastUsed = Date.now();

const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function connectScreen() {
  return new Promise((resolve, reject) => {
    const socket = net.connect(SCREEN_SOCKET);
    socket.once('connect', () => resolve(socket));
    socket.once('error', reject);
  });
}

/** The group that may use the GPU, or null to draw on the CPU. */
async function gpuGroup() {
  if (process.env.LUMA_ARENA_GPU === 'off') return null;
  const st = await fs.stat(GPU).catch(() => null);
  return st?.isCharacterDevice() && st.gid !== 0 ? st.gid : null;
}

async function launchChromium(url) {
  const gid = await gpuGroup();
  const child = gid === null
    ? spawnArena('chromium', browserArgs(url))
    : spawn(...withGpuGroup(gid, 'chromium', browserArgs(url, { gpu: true })),
      { cwd: '/', stdio: ['ignore', 'ignore', 'inherit'], env: ARENA_ENV });
  child.on('error', (e) => log('chromium did not start:', e.message));
  return child;
}

async function start(url) {
  state.browser = 'starting';
  state.error = '';
  // A killed container leaves its locks behind, under another hostname.
  await runArena('/bin/sh', ['-c',
    `rm -f ${PROFILE}/chromium/Singleton* /tmp/.X1-lock /tmp/.X11-unix/X1 ${SCREEN_SOCKET}`]);
  screen = spawnArena('Xtigervnc', screenArgs());
  const mine = screen;
  screen.on('error', (e) => log('the screen did not start:', e.message));
  screen.on('close', () => {
    if (screen === mine && !stopping) void stop('The virtual screen stopped.');
  });
  for (let i = 0; ; i++) {
    try {
      (await connectScreen()).destroy();
      break;
    } catch {
      if (i >= 60 || screen !== mine || mine.exitCode !== null) throw new Error('The virtual screen did not start.');
      await delay(250);
    }
  }
  wm = spawnArena('openbox', []);
  wm.on('error', (e) => log('openbox did not start:', e.message));
  watchChromium(await launchChromium(url));
  state.browser = 'running';
  log('browser started, drawing on the', (await gpuGroup()) === null ? 'CPU' : 'GPU');
}

/** Closing the last window ends Chromium; that stops the screen as well. */
function watchChromium(child) {
  chromium = child;
  child.on('close', (code) => {
    if (chromium === child && !stopping) void stop(code ? `Chromium stopped (code ${code}).` : '');
  });
}

function ensureRunning(url = PAGES.random) {
  if (state.network !== 'locked') return Promise.reject(new Error(state.error || 'The browser is still starting up.'));
  if (stopping) return stopping.then(() => ensureRunning(url));
  if (state.browser === 'running') return Promise.resolve(false);
  if (starting) return starting.then(() => false);
  starting = start(url).then(() => true).catch(async (e) => {
    await stop(String(e.message ?? e));
    throw e;
  }).finally(() => { starting = null; });
  return starting;
}

/** Asks Chromium to close first, so it writes the sign-in to the profile,
 * then ends everything the arena user still runs. */
function stop(reason = '') {
  stopping ??= (async () => {
    state.error = reason;
    if (chromium?.exitCode === null && chromium.pid) {
      const gone = new Promise((resolve) => chromium.once('close', resolve));
      await runArena('/bin/sh', ['-c', 'kill -TERM "$1"', 'sh', String(chromium.pid)]);
      await Promise.race([gone, delay(8000)]);
    }
    await runArena('/bin/sh', ['-c', 'kill -KILL -1']);
    for (const viewer of viewers) viewer.destroy();
    screen = null;
    wm = null;
    chromium = null;
    minimized = [];
    state.browser = 'stopped';
    log('browser stopped', reason);
  })().finally(() => { stopping = null; });
  return stopping;
}

let minimized = [];

/** Minimizes the browser while nobody watches and puts it back for the next
 * viewer. wmctrl only manages windows; it can't click or type in a page. */
async function parkWindows() {
  if (state.browser !== 'running') return;
  const setHidden = (ids, how) => Promise.all(
    ids.map((id) => runArena('wmctrl', ['-i', '-r', id, '-b', `${how},hidden`])));
  if (viewers.size > 0) {
    const ids = minimized;
    minimized = [];
    await setHidden(ids, 'remove');
  } else if (minimized.length === 0 && Date.now() - lastUsed > HIDE_AFTER_MS) {
    const list = await runArena('wmctrl', ['-l']);
    minimized = parseWindows(list.stdout.toString('utf8'));
    await setHidden(minimized, 'add');
  }
}

/** The dashboard's end of the stream. The first viewer starts the browser. */
async function serveViewer(client) {
  viewers.add(client);
  lastUsed = Date.now();
  client.on('error', () => {});
  client.on('close', () => {
    viewers.delete(client);
    lastUsed = Date.now();
  });
  try {
    await ensureRunning();
    const upstream = await connectScreen();
    upstream.on('error', () => client.destroy());
    upstream.on('close', () => client.destroy());
    client.on('close', () => upstream.destroy());
    if (client.destroyed) return upstream.destroy();
    client.pipe(upstream);
    upstream.pipe(client);
  } catch (e) {
    log('viewer turned away:', e.message);
    client.destroy();
  }
}

async function atomicWrite(file, data) {
  const tmp = `${file}.tmp`;
  await fs.writeFile(tmp, data, { mode: 0o644 });
  await fs.rename(tmp, file);
}

async function handleCommand() {
  const file = `${CONTROL}/command.json`;
  let command;
  try {
    const raw = await fs.readFile(file, 'utf8');
    await fs.rm(file, { force: true });
    command = JSON.parse(raw);
  } catch (e) {
    if (e.code !== 'ENOENT') log('unreadable command:', e.message);
    return;
  }
  lastUsed = Date.now();
  if (command.do === 'stop') {
    if (starting) await starting.catch(() => {});
    await stop();
    return;
  }
  const url = Object.hasOwn(PAGES, command.page) ? PAGES[command.page] : null;
  if (command.do !== 'open' || !url) return;
  // A second launch on the same profile opens a tab in the running browser.
  if (!(await ensureRunning(url))) await launchChromium(url);
}

const seen = new Map();

/** Copies what the operator downloaded into the shared folder. Read as the
 * arena user, so a planted link leads nowhere root could follow. */
async function collectDownloads() {
  const listing = await runArena('/usr/bin/find',
    [DOWNLOADS, '-maxdepth', '1', '-type', 'f', '-printf', '%s\\t%T@\\t%f\\0']);
  if (listing.code !== 0) return;
  const files = parseDownloads(listing.stdout.toString('utf8'));
  for (const file of files) {
    const key = `${file.size}:${file.mtime}`;
    // Only once it has stopped growing between two looks.
    if (seen.get(file.name) !== key) {
      seen.set(file.name, key);
      continue;
    }
    seen.delete(file.name);
    const full = `${DOWNLOADS}/${file.name}`;
    const meta = { name: file.name, size: file.size, atMs: Date.now() };
    if (file.size > MAX_FILE) {
      await offer(meta, null);
    } else {
      const r = await runArena('/bin/cat', ['--', full], { timeoutMs: 60000, maxBytes: MAX_FILE });
      if (r.code !== 0 || r.over) continue;
      await offer(meta, r.stdout);
    }
    await runArena('/bin/rm', ['-f', '--', full]);
  }
  const present = new Set(files.map((f) => f.name));
  for (const name of seen.keys()) if (!present.has(name)) seen.delete(name);
}

async function offer(meta, bytes) {
  const dir = `${CONTROL}/files`;
  const id = `${Date.now().toString(36)}${crypto.randomBytes(4).toString('hex')}`;
  if (bytes) await atomicWrite(path.join(dir, `${id}.bin`), bytes);
  await atomicWrite(path.join(dir, `${id}.json`), JSON.stringify(bytes ? meta : { ...meta, tooBig: true }));
  log('download ready:', meta.name, meta.size);
  const ids = (await fs.readdir(dir)).filter((f) => f.endsWith('.json')).sort();
  for (const old of ids.slice(0, Math.max(0, ids.length - KEEP_FILES))) {
    await fs.rm(path.join(dir, old), { force: true });
    await fs.rm(path.join(dir, old.replace(/json$/, 'bin')), { force: true });
  }
}

async function writeStatus() {
  await atomicWrite(`${CONTROL}/status.json`, JSON.stringify({
    atMs: Date.now(),
    network: state.network,
    browser: state.browser,
    error: state.error,
    viewers: viewers.size,
  }));
}

/** Runs [job] again [ms] after it finished, so slow rounds never overlap. */
function every(ms, job) {
  const round = async () => {
    try {
      await job();
    } catch (e) {
      log(String(e.message ?? e));
    }
    setTimeout(round, ms);
  };
  void round();
}

async function main() {
  await handOver(PROFILE, 0o700);
  await handOver(DOWNLOADS, 0o700);
  await handOver(SCREEN_DIR, 0o750, 0);
  // /control itself only opens for root here and luma-sync's user.
  await fs.mkdir(`${CONTROL}/files`, { recursive: true });
  await fs.chmod(`${CONTROL}/files`, 0o777).catch(() => {});
  every(2000, writeStatus);
  try {
    await lockNetwork();
    state.network = 'locked';
  } catch (e) {
    state.network = 'failed';
    state.error = `The firewall did not come up, so the browser stays off: ${e.message}`;
    log(state.error);
    return;
  }
  const socketPath = `${CONTROL}/screen.sock`;
  await fs.rm(socketPath, { force: true });
  const server = net.createServer((client) => void serveViewer(client));
  server.on('error', (e) => log('stream socket:', e.message));
  server.listen(socketPath, () => void fs.chmod(socketPath, 0o666));
  every(500, handleCommand);
  every(500, parkWindows);
  every(1500, async () => {
    if (state.browser === 'running') await collectDownloads();
  });
  every(30000, async () => {
    if (state.browser === 'running' && viewers.size === 0 && Date.now() - lastUsed > IDLE_MS) {
      await stop('Stopped after standing unused. Opening the screen starts it again.');
    }
  });
  for (const signal of ['SIGTERM', 'SIGINT']) {
    process.on(signal, () => void stop().finally(() => process.exit(0)));
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    log('fatal:', e.message);
    process.exit(1);
  });
}
