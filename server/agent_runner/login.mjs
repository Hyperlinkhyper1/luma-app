import { randomBytes } from 'node:crypto';
import fs from 'node:fs/promises';
import { createServer } from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { byId } from './harnesses.mjs';

const loginTimeMs = 10 * 60_000;
const idleTimeMs = 45_000;
const cols = 160;
const rows = 30;
const keys = new Map(Object.entries({
  Enter: '\r', Escape: '\x1b', Tab: '\t', Backspace: '\x7f', ' ': ' ',
  ArrowUp: '\x1b[A', ArrowDown: '\x1b[B', ArrowLeft: '\x1b[D', ArrowRight: '\x1b[C',
}));

export function loginInput({ key, text }) {
  if (keys.has(key) && text === undefined) return keys.get(key);
  if (key === undefined && typeof text === 'string' && text.length <= 2048 &&
      !/[\x00-\x1f\x7f-\x9f]/.test(text)) return text + '\r';
  return null;
}

export function credentialsFor(harness, { apiKey, baseUrl, model }) {
  if (typeof apiKey !== 'string' || !/^[\w.~+/=:-]{1,2048}$/.test(apiKey)) return null;
  if (harness === 'gemini') return { GEMINI_API_KEY: apiKey };
  if (harness !== 'qwen' || typeof model !== 'string' ||
      !/^[\w./:@+-]{1,200}$/.test(model) || typeof baseUrl !== 'string' ||
      !/^https?:\/\/[^\s'"`#$\\]{1,512}$/.test(baseUrl)) return null;
  const url = URL.parse(baseUrl);
  if (!url || url.username || url.password) return null;
  return { OPENAI_API_KEY: apiKey, OPENAI_BASE_URL: baseUrl, OPENAI_MODEL: model };
}

// Invoked as the harness user. Only these known variables are written to its
// existing dotenv file. The key is passed through stdin and the file is private.
async function saveEnv(harness, values) {
  const folder = path.join(process.env.HOME, harness === 'qwen' ? '.qwen' : '.gemini');
  const file = path.join(folder, '.env');
  const temp = path.join(folder, `.env.luma-${randomBytes(8).toString('hex')}`);
  await fs.mkdir(folder, { recursive: true, mode: 0o700 });
  const existing = await fs.readFile(file, 'utf8').catch((error) => {
    if (error.code === 'ENOENT') return '';
    throw error;
  });
  const names = new RegExp(`^\\s*(?:export\\s+)?(?:${Object.keys(values).join('|')})\\s*=`);
  const remaining = existing.split(/\r?\n/).filter((line) => !names.test(line)).join('\n').trimEnd();
  const updates = Object.entries(values).map(([name, value]) => `${name}=${value}`).join('\n');
  try {
    await fs.writeFile(temp, (remaining ? remaining + '\n' : '') + updates + '\n', { mode: 0o600, flag: 'wx' });
    await fs.rename(temp, file);
  } finally {
    await fs.rm(temp, { force: true });
  }
}

function screen(terminal) {
  const buffer = terminal.buffer.active;
  let output = '';
  for (let i = Math.max(0, buffer.baseY - 30); i < buffer.length; i++) {
    const line = buffer.getLine(i);
    output += (line.isWrapped || !output ? '' : '\n') + line.translateToString(!buffer.getLine(i + 1)?.isWrapped);
  }
  return output.trimEnd();
}

export function createLoginServer({ busy, available, active, spawnTerminal, configure, stop, cleanup }) {
  const sessions = new Map();
  const fail = (message) => ({ message });
  const view = (session) => ({
    session: session.id,
    state: session.state,
    output: session.terminal ? screen(session.terminal) : session.output,
    message: session.message,
  });

  async function finish(harness, session, code) {
    session.state = 'finishing';
    session.output = session.terminal ? screen(session.terminal) : '';
    session.terminal?.dispose();
    session.terminal = null;
    try {
      const signedIn = await cleanup(harness);
      session.state = session.cancelled ? 'stopped' : code === 0 && signedIn ? 'done' : 'failed';
      session.message = session.cancelled ? 'Sign-in session ended.'
        : code === 124 || code === 137 ? 'Sign-in timed out. Start a new session to try again.'
        : session.state === 'done' ? 'Sign-in completed.' : 'The sign-in command ended. Check the terminal output and try again.';
    } catch {
      session.state = 'failed';
      session.message = 'Could not refresh the harness after sign-in.';
    } finally {
      session.finishedAt = Date.now();
      active.delete(harness.id);
    }
  }

  function cancel(session) {
    if (session.state !== 'running' || session.cancelled) return;
    session.cancelled = true;
    session.child.stdin.write('\x03');
    // Some CLIs intercept Ctrl+C. End the PTY if it stays open.
    const timer = setTimeout(() => void stop(session.harness).catch(() => {}), 1500);
    session.child.once('close', () => clearTimeout(timer));
  }

  async function handle(request) {
    const harness = byId.get(request?.harness);
    if (!harness) return fail('Pick an installed agent harness.');
    const { action, owner } = request;
    if (typeof owner !== 'string' || !/^[a-f0-9]{64}$/.test(owner)) return fail('Sign in to the dashboard first.');
    if (action === 'start' || action === 'configure') {
      if (!available(harness)) return fail('The agent runner or this CLI is unavailable.');
      if (busy(harness) || active.has(harness.id)) return fail('This harness is busy. Try again when it is idle.');
      if (action === 'configure') {
        if (!credentialsFor(harness.id, request)) {
          return fail('Enter a valid API key and, for Qwen, an HTTP(S) base URL and model ID.');
        }
        active.add(harness.id);
        try {
          const { apiKey, baseUrl, model } = request;
          return await configure(harness, { apiKey, baseUrl, model }) ? { state: 'done', message: 'API key saved.' }
            : fail('Could not save the API key.');
        } finally {
          active.delete(harness.id);
        }
      }
      if (!harness.login.length) return fail('Configure this harness with an API key.');
      active.add(harness.id);
      try {
        const { default: { Terminal } } = await import('@xterm/headless');
        const terminal = new Terminal({ cols, rows, scrollback: 30, allowProposedApi: true });
        const child = spawnTerminal(harness, cols, rows);
        const now = Date.now();
        const session = {
          id: randomBytes(24).toString('hex'), owner, harness, child, terminal,
          startedAt: now, seenAt: now, state: 'running',
        };
        sessions.set(session.id, session);
        child.stdin.on('error', () => {});
        child.on('error', () => {});
        child.stdout.on('data', (data) => terminal.write(data));
        child.stderr.on('data', (data) => terminal.write(data));
        terminal.onData((data) => child.stdin.write(data));
        child.once('close', (code) => terminal.write('', () => void finish(harness, session, code)));
        return view(session);
      } catch {
        active.delete(harness.id);
        return fail('Could not start the sign-in command.');
      }
    }

    const session = sessions.get(request.session);
    if (!session || session.owner !== owner || session.harness !== harness) return fail('This sign-in session has expired.');
    session.seenAt = Date.now();
    if (action === 'cancel') cancel(session);
    else if (action === 'input') {
      const input = loginInput(request);
      if (input === null) return { ...view(session), message: 'Use a terminal key or enter a single line of text.' };
      if (session.state === 'running' && !session.cancelled) session.child.stdin.write(input);
    } else if (action !== 'status') return fail('Unknown sign-in action.');
    return view(session);
  }

  const server = createServer((connection) => {
    let input = '';
    connection.setEncoding('utf8');
    connection.setTimeout(20_000, () => connection.destroy());
    connection.on('error', () => {});
    connection.on('data', function read(chunk) {
      input += chunk;
      if (input.length > 8192) return connection.destroy();
      const newline = input.indexOf('\n');
      if (newline < 0) return;
      connection.off('data', read);
      Promise.resolve().then(() => handle(JSON.parse(input.slice(0, newline))))
        .catch(() => fail('The runner could not process the sign-in request.'))
        .then((response) => connection.end(JSON.stringify(response) + '\n'));
    });
  });
  const timer = setInterval(() => {
    const now = Date.now();
    for (const [id, session] of sessions) {
      if (session.finishedAt && now - session.finishedAt > idleTimeMs) sessions.delete(id);
      else if (now - session.seenAt > idleTimeMs || now - session.startedAt > loginTimeMs) cancel(session);
    }
  }, 3000);
  timer.unref();
  server.once('close', () => clearInterval(timer));
  return server;
}

export async function serveLogin({ socketPath, ...options }) {
  // Both containers mount this directory. The socket belongs to the sync
  // server's uid, and harness users cannot enter the directory or connect.
  const syncOwner = async () => {
    const owner = await fs.stat(path.dirname(socketPath));
    const socket = await fs.stat(socketPath);
    if (socket.uid !== owner.uid || socket.gid !== owner.gid) {
      await fs.chown(socketPath, owner.uid, owner.gid);
    }
  };
  await fs.rm(socketPath, { force: true });
  const server = createLoginServer(options);
  const previousMask = process.umask(0o077);
  try {
    await new Promise((resolve, reject) => {
      server.once('error', reject);
      server.listen(socketPath, resolve);
    });
    await fs.chmod(socketPath, 0o600);
    await syncOwner();
  } catch (error) {
    server.close();
    throw error;
  } finally {
    process.umask(previousMask);
  }
  // On first deploy, luma-sync can claim the shared directory after we bind.
  const timer = setInterval(() => syncOwner().catch(() => {}), 5000);
  timer.unref();
  server.once('close', () => clearInterval(timer));
  return server;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    let input = '';
    for await (const chunk of process.stdin) input += chunk;
    const harness = process.argv[2];
    const values = credentialsFor(harness, JSON.parse(input));
    if (!values) process.exitCode = 1;
    else await saveEnv(harness, values);
  } catch {
    process.exitCode = 1;
  }
}
