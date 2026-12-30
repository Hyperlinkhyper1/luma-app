import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { freebuffOptions, freebuffReady, restoreSelection, selectModel } from '../agent_runner/freebuff.mjs';
import { credentialsFor, loginInput } from '../agent_runner/login.mjs';
import {
  AGENT_CONTRACT,
  HARNESSES,
  INSTRUCTION,
  REPAIR_INSTRUCTION,
  TOOL_INSTRUCTION,
  harnessEnv,
  parseAgentModel,
  parseClineFree,
  parseKimiConfig,
  parseModelList,
  parseModelNames,
  parseUsage,
  parseVibeCatalog,
  pickPage,
  validateJob,
} from '../agent_runner/harnesses.mjs';
import { parseCliArgs, postBridge } from '../agent_runner/luma-tool.mjs';
import {
  BLOCKED_V4,
  BLOCKED_V6,
  MODELS_EVERY_MS,
  MODELS_RETRY_MS,
  asUserCommand,
  firewallCommands,
  refreshHarnessModels,
  startToolBridge,
} from '../agent_runner/runner.mjs';

// Checked-out text files may have Windows line endings.
const read = (rel) => fs.readFileSync(new URL(rel, import.meta.url), 'utf8').replace(/\r\n/g, '\n');

test('every harness has its own unprivileged uid', () => {
  const uids = HARNESSES.map((h) => h.uid);
  assert.equal(new Set(uids).size, uids.length);
  for (const uid of uids) assert.ok(uid >= 2000 && uid < 65534, `uid ${uid}`);
});

test('login accepts terminal keys and single-line responses', () => {
  assert.equal(loginInput({ key: 'ArrowDown' }), '\x1b[B');
  assert.equal(loginInput({ text: 'device-code' }), 'device-code\r');
  assert.equal(loginInput({ key: 'Enter', text: 'extra' }), null);
  assert.equal(loginInput({ text: 'one\ntwo' }), null);
  assert.equal(loginInput({ text: '\x1b[A' }), null);
});

test('login credentials can set only the selected harness dotenv values', () => {
  const qwen = { apiKey: 'example-key', baseUrl: 'https://example.com/v1', model: 'vendor/model:free' };
  assert.deepEqual(credentialsFor('qwen', qwen), {
    OPENAI_API_KEY: qwen.apiKey,
    OPENAI_BASE_URL: qwen.baseUrl,
    OPENAI_MODEL: qwen.model,
  });
  assert.deepEqual(credentialsFor('gemini', qwen), { GEMINI_API_KEY: qwen.apiKey });
  assert.equal(credentialsFor('kimi', qwen), null);
  assert.equal(credentialsFor('qwen', { ...qwen, baseUrl: 'file:///etc/passwd' }), null);
  assert.equal(credentialsFor('qwen', { ...qwen, apiKey: 'example\nOTHER=value' }), null);
});

test('the Dart side knows the same harnesses, in the same order', () => {
  const dart = read('../lib/agent_jobs.dart');
  const block = /const kAgentHarnessIds = \[([\s\S]*?)\];/.exec(dart)[1];
  const ids = [...block.matchAll(/'([a-z0-9]+)'/g)].map((m) => m[1]);
  assert.deepEqual(ids, HARNESSES.map((h) => h.id));
});

test('a harness runs with none of the runner environment', () => {
  process.env.LUMA_SECRET_FOR_TEST = 'leak';
  for (const h of HARNESSES) {
    const env = harnessEnv(h, `/agents/${h.id}`);
    assert.equal(env.HOME, `/agents/${h.id}`);
    assert.ok(!('LUMA_SECRET_FOR_TEST' in env));
    assert.ok(Object.keys(env).every((k) => !k.startsWith('LUMA_')));
  }
});

test('commands carry the instruction, never the prompt itself', () => {
  for (const h of HARNESSES) {
    if (h.mode === 'tty') continue;
    const args = h.args('some/model', INSTRUCTION);
    assert.ok(args.includes(INSTRUCTION), h.id);
    assert.ok(args.includes('some/model'), h.id);
    assert.ok(!h.args('', INSTRUCTION).includes(''), `${h.id} passes an empty model`);
  }
  assert.match(AGENT_CONTRACT, /index\.html/);
});

test('passes a reasoning level only to CLIs that take one', () => {
  const by = Object.fromEntries(HARNESSES.map((h) => [h.id, h]));
  const tail = (id, effort) => by[id].args('m', INSTRUCTION, effort).join(' ');
  assert.match(tail('opencode', 'high'), /--variant high/);
  assert.match(tail('kilo', 'low'), /--variant low/);
  assert.match(tail('cline', 'xhigh'), /--thinking xhigh/);
  for (const h of HARNESSES) {
    if (h.mode === 'tty') continue;
    const plain = h.args('m', INSTRUCTION).join(' ');
    assert.equal(h.args('m', INSTRUCTION, '').join(' '), plain, `${h.id} adds a flag for no level`);
    assert.doesNotMatch(plain, /--variant|--thinking/, h.id);
  }
  for (const id of ['gemini', 'qwen', 'kimi', 'freebuff']) assert.equal(by[id].efforts, undefined, id);
});

test('Kimi uses Kimi Code CLI flags, credentials, and env', () => {
  const kimi = HARNESSES.find((h) => h.id === 'kimi');
  const args = kimi.args('kimi-code/k3', INSTRUCTION);
  assert.deepEqual(args, ['-p', INSTRUCTION, '--output-format', 'stream-json', '--model', 'kimi-code/k3']);
  assert.deepEqual(kimi.args('', INSTRUCTION), ['-p', INSTRUCTION, '--output-format', 'stream-json']);
  assert.deepEqual(kimi.login, ['login']);
  assert.equal(kimi.modelConfig, '.kimi-code/config.toml');
  assert.deepEqual(kimi.credentials, [
    '.kimi-code/credentials/kimi-code.json',
    '.kimi-code/credentials/kimi-code-env-0e4f99c69cc27850.json',
  ]);
  const env = harnessEnv(kimi, '/agents/kimi');
  assert.equal(env.KIMI_CODE_NO_AUTO_UPDATE, '1');
  assert.equal(env.KIMI_DISABLE_TELEMETRY, '1');
});

test('Kimi lists the models configured in config.toml', () => {
  const toml = `
default_model = "kimi-code/k3"

[providers."managed:kimi-code"]
type = "kimi"
display_name = "Ignored Provider Name"

[models."kimi-code/k3"]
provider = "managed:kimi-code"
model = "k3"
display_name = "K3" # inline comment

[models."kimi-code/kimi-for-coding"]
provider = "managed:kimi-code"
model = "kimi-for-coding"

[models."kimi-code/kimi-for-coding".overrides]
display_name = 'Kimi for Coding'

[models."kimi-code/k3".headers]
display_name = "Not a model name"

[models.bare-model]
model = "bare"

[models."bad model id"]
display_name = "Invalid"

[models.__proto__]
display_name = "Nope"
`;
  assert.deepEqual(parseKimiConfig(toml), {
    'kimi-code/k3': 'K3',
    'kimi-code/kimi-for-coding': 'Kimi for Coding',
    'bare-model': 'bare-model',
  });
  assert.deepEqual(parseKimiConfig(''), {});
});

test('parses harness:model ids', () => {
  assert.equal(parseAgentModel('opencode:opencode/big-pickle').model, 'opencode/big-pickle');
  assert.equal(parseAgentModel('opencode').model, 'opencode/big-pickle');
  assert.equal(parseAgentModel('kimi').model, '');
  assert.equal(parseAgentModel('kilo:kilo/x:free').harness.id, 'kilo');
  assert.equal(parseAgentModel('nope:x'), null);
  assert.equal(parseAgentModel('opencode:bad model'), null);
  assert.equal(parseAgentModel('opencode:$(rm -rf /)'), null);
});

test('reads model lists', () => {
  const text = 'opencode/big-pickle\nopencode/deepseek-v4.1-flash-free  (free)\n\nopenrouter/qwen/qwen3:free\nProviders:\n';
  assert.deepEqual(parseModelList(text), [
    'opencode/big-pickle',
    'opencode/deepseek-v4.1-flash-free',
    'openrouter/qwen/qwen3:free',
  ]);
});

test('names listed models from the cached models.dev catalog', () => {
  const catalog = JSON.stringify({
    opencode: { models: { 'deepseek-v4.1-flash-free': { name: 'DeepSeek V4.1 Flash 1214 Free' }, 'big-pickle': {} } },
    openrouter: { models: { 'qwen/qwen3:free': { name: 'Qwen3 (free)' } } },
  });
  assert.deepEqual(
    parseModelNames(catalog, ['opencode/deepseek-v4.1-flash-free', 'opencode/big-pickle', 'openrouter/qwen/qwen3:free', 'bare']),
    { 'opencode/deepseek-v4.1-flash-free': 'DeepSeek V4.1 Flash 1214 Free', 'openrouter/qwen/qwen3:free': 'Qwen3 (free)' },
  );
  assert.deepEqual(parseModelNames('not json', ['opencode/big-pickle']), {});
  const opencode = HARNESSES.find((h) => h.id === 'opencode');
  assert.equal(opencode.modelNames, '.cache/opencode/models.json');
});

test('refreshes CLI model catalogs with --refresh every 12 hours and retries after 1 hour on failure', async () => {
  assert.equal(MODELS_EVERY_MS, 12 * 60 * 60 * 1000);
  const opencode = HARNESSES.find((h) => h.id === 'opencode');
  const kilo = HARNESSES.find((h) => h.id === 'kilo');
  assert.deepEqual(opencode.refreshModels, ['models', '--refresh']);
  assert.deepEqual(kilo.refreshModels, ['models', '--refresh']);

  const calls = [];
  let state = { signedIn: false };
  const t0 = 1_000_000;

  // Cold start refreshes immediately via --refresh.
  let res = await refreshHarnessModels(opencode, state, {
    signedIn: false,
    now: t0,
    run: async (args) => {
      calls.push(args);
      return { code: 0, stdout: Buffer.from('opencode/big-pickle\nopencode/old-free\n') };
    },
  });
  assert.deepEqual(calls.at(-1), ['models', '--refresh']);
  assert.deepEqual(res.models, ['opencode/big-pickle', 'opencode/old-free']);
  assert.equal(res.modelsAt, t0);
  assert.equal(res.modelsNextAt, t0 + MODELS_EVERY_MS);
  state = { signedIn: false, ...res };

  // Before 12 hours, nothing runs.
  const beforeCalls = calls.length;
  res = await refreshHarnessModels(opencode, state, {
    signedIn: false,
    now: t0 + MODELS_EVERY_MS - 1,
    run: async (args) => {
      calls.push(args);
      return { code: 0, stdout: Buffer.from('') };
    },
  });
  assert.equal(calls.length, beforeCalls);
  assert.equal(res.refreshed, false);

  // At 12 hours, refreshes and reports newly added and removed models.
  const t1 = t0 + MODELS_EVERY_MS;
  res = await refreshHarnessModels(opencode, state, {
    signedIn: false,
    now: t1,
    run: async (args) => {
      calls.push(args);
      return { code: 0, stdout: Buffer.from('opencode/big-pickle\nopencode/new-free\n') };
    },
  });
  assert.deepEqual(calls.at(-1), ['models', '--refresh']);
  assert.deepEqual(res.models, ['opencode/big-pickle', 'opencode/new-free']);
  assert.deepEqual(res.added, ['opencode/new-free']);
  assert.deepEqual(res.removed, ['opencode/old-free']);
  state = { signedIn: false, ...res };

  // On failure, keeps the previous list and schedules a 1-hour retry.
  const t2 = t1 + MODELS_EVERY_MS;
  res = await refreshHarnessModels(opencode, state, {
    signedIn: false,
    now: t2,
    run: async (args) => {
      calls.push(args);
      return { code: 1, stdout: Buffer.from('') };
    },
  });
  assert.deepEqual(res.models, ['opencode/big-pickle', 'opencode/new-free']);
  assert.equal(res.modelsAt, t1);
  assert.equal(res.modelsNextAt, t2 + MODELS_RETRY_MS);
  assert.equal(res.failedCode, 1);

  // Cold-start failure falls back to the cached `models` command.
  const coldCalls = [];
  const cold = await refreshHarnessModels(opencode, { signedIn: false }, {
    signedIn: false,
    now: t0,
    run: async (args) => {
      coldCalls.push(args);
      if (args.includes('--refresh')) return { code: 1, stdout: Buffer.from('') };
      return { code: 0, stdout: Buffer.from('opencode/big-pickle\n') };
    },
  });
  assert.deepEqual(coldCalls, [['models', '--refresh'], ['models']]);
  assert.deepEqual(cold.models, ['opencode/big-pickle']);
  assert.equal(cold.modelsNextAt, t0 + MODELS_RETRY_MS);
});

test('Cline offers only the free models of its published list', async () => {
  const feed = JSON.stringify({
    recommended: [{ id: 'anthropic/claude-opus-5.5' }],
    free: [{ id: 'cline-free/nemotron-3.5-super-vl' }, { id: 'bad id' }, {}],
    clinePass: [{ id: 'cline-pass/kimi-k3' }],
  });
  assert.deepEqual(parseClineFree(feed), ['cline-free/nemotron-3.5-super-vl']);
  assert.equal(parseClineFree('<html>'), null);
  assert.equal(parseClineFree('{"error":"x"}'), null);

  const cline = HARNESSES.find((h) => h.id === 'cline');
  const fetched = (body, prev) => refreshHarnessModels(cline, prev, {
    signedIn: true,
    force: true,
    run: async (url) => {
      assert.equal(url, cline.modelFeed);
      return { code: 0, stdout: Buffer.from(body) };
    },
  });
  const first = await fetched(feed, { signedIn: true });
  assert.deepEqual(first.models, ['cline-free/nemotron-3.5-super-vl']);
  const broken = await fetched('<html>', { ...first, signedIn: true });
  assert.deepEqual(broken.models, first.models);
  assert.equal(broken.failedCode, -1);
  const gone = await fetched('{"free":[]}', { ...first, signedIn: true });
  assert.deepEqual(gone.models, []);
});

test('Freebuff uses the account catalog and reported hourly session prices', () => {
  const rows = [
    { key: 'm-8db1ccbba6', displayName: 'DeepSeek V4.1 Flash', access: 'open', handle: 'opaque-flash',
      efforts: ['low', 'high', 'max', 'brand-new'], defaultEffort: 'high' },
    { key: 'm-52d8f320d5', displayName: 'Solar Pro', access: 'open' },
    { key: 'plan-model', displayName: 'Locked model', access: 'locked' },
    { key: 'future-model', displayName: 'Future model', access: 'open', opensAt: 1001 },
    { key: 'stalled-model', displayName: 'Stalled model', access: 'open', badges: [{ kind: 'stalled' }] },
  ];
  const freebucks = {
    prices: { 'opaque-flash': 10, 'm-52d8f320d5': 0 },
    daily: { remaining: 75, limit: 150, resetAt: '2026-12-10T00:00:00.000Z' },
    wallet: { balance: 15 },
  };
  assert.deepEqual(freebuffOptions({ issuedAt: 1000, rows }, { freebucks }), {
    models: {
      'deepseek-v4.1-flash': {
        name: 'DeepSeek V4.1 Flash',
        key: 'm-8db1ccbba6',
        freebucks: 10,
        efforts: [{ value: 'low', label: 'Low' }, { value: 'high', label: 'High' }, { value: 'max', label: 'Max' }],
      },
      'solar-pro': { name: 'Solar Pro', key: 'm-52d8f320d5', freebucks: 0, efforts: [] },
    },
    dailyRemaining: 75,
    dailyLimit: 150,
    wallet: 15,
    resetsAt: '2026-12-10T00:00:00.000Z',
  });
  assert.deepEqual(freebuffOptions(null, { freebucks: {
    prices: { 'upstage/solar-pro4': 0, 'openai/gpt-6-luna': 20, 'archived/model': 1 },
    planRequiredModelIds: ['openai/gpt-6-luna'],
  } }).models, { 'upstage/solar-pro4': { name: 'Solar Pro 4', key: 'upstage/solar-pro4', freebucks: 0, efforts: [] } });
});

test('Freebuff model ids stay distinct and valid', () => {
  const rows = [
    { key: 'm-1111111111', displayName: 'Claude Haiku 5.5 · 100k context', access: 'open' },
    { key: 'm-2222222222', displayName: 'Flint 1.1', access: 'open' },
    { key: 'm-3333333333', displayName: 'Flint  1.1', access: 'open' },
    { key: 'm-4444444444', displayName: '通义', access: 'open' },
  ];
  const ids = Object.keys(freebuffOptions({ issuedAt: 1, rows }, {}).models);
  assert.deepEqual(ids, ['claude-haiku-5.5-100k-context', 'flint-1.1-m-2222222222', 'flint-1.1-m-3333333333', 'm-4444444444']);
  for (const id of ids) assert.equal(parseAgentModel(`freebuff:${id}`).model, id);
});

test('Freebuff runs at the picked level and gets its own settings back', async () => {
  const config = fs.mkdtempSync(path.join(os.tmpdir(), 'luma-freebuff-'));
  const file = path.join(config, 'settings.json');
  const settings = () => JSON.parse(fs.readFileSync(file, 'utf8'));
  const own = {
    mode: 'DEFAULT',
    freebuffModelKey: 'm-own',
    freebuffCatalogReasoningEfforts: { 'm-own': 'low', 'm-8db1ccbba6': 'low' },
  };
  try {
    fs.writeFileSync(file, JSON.stringify(own));
    await selectModel(config, 'm-8db1ccbba6', 'max');
    assert.equal(settings().freebuffModelKey, 'm-8db1ccbba6');
    assert.deepEqual(settings().freebuffCatalogReasoningEfforts, { 'm-own': 'low', 'm-8db1ccbba6': 'max' });
    // No level means the model's default, whatever was picked before.
    await selectModel(config, 'm-8db1ccbba6');
    assert.deepEqual(settings().freebuffCatalogReasoningEfforts, { 'm-own': 'low' });
    await assert.rejects(selectModel(config, 'm-8db1ccbba6', 'turbo'));
    await restoreSelection(config);
    assert.deepEqual(settings(), own);
  } finally {
    fs.rmSync(config, { recursive: true });
  }
});

test('Freebuff only types after the requested model opens in chat', () => {
  const footer = ' Claude Haiku 5.5 · 100k context • Medium · /work/freebuff/x · /model to change · Chat: New chat';
  assert.ok(freebuffReady(footer, 'Claude Haiku 5.5 · 100k context'));
  assert.ok(freebuffReady(footer, ''));
  assert.equal(freebuffReady(footer, 'Claude Haiku 5.5'), false);
  assert.equal(freebuffReady(footer, 'DeepSeek V4.1 Flash'), false);
  assert.ok(freebuffReady(footer, 'Claude Haiku 5.5 · 100k context', 'medium'));
  assert.equal(freebuffReady(footer, 'Claude Haiku 5.5 · 100k context', 'high'), false);
  assert.equal(freebuffReady('› Claude Haiku 5.5 · 100k context', 'Claude Haiku 5.5 · 100k context'), false);
});

test('sums token usage from JSON event streams and summaries', () => {
  const stream = [
    '{"type":"step_start"}',
    '{"type":"step_finish","part":{"tokens":{"input":1000,"output":200,"reasoning":50},"cost":0}}',
    'not json',
    '{"type":"step_finish","part":{"tokens":{"input":1500,"output":300,"reasoning":0},"cost":0.01}}',
  ].join('\n');
  assert.deepEqual(parseUsage(stream), { input: 2500, output: 550, cached: 0, total: 3050, cost: 0.01 });

  const gemini = JSON.stringify({
    response: 'done',
    stats: { models: { 'gemini-x': { tokens: { prompt: 4000, candidates: 900, total: 5100, thoughts: 200 } } } },
  });
  assert.deepEqual(parseUsage(gemini), { input: 4000, output: 1100, cached: 0, total: 5100, cost: 0 });
  assert.deepEqual(parseUsage('plain text only'), { input: 0, output: 0, cached: 0, total: 0, cost: 0 });
  assert.deepEqual(
    parseUsage('{"tokens":{"input":100,"output":40,"reasoning":10,"cache":{"read":900,"write":50}}}'),
    { input: 1050, output: 50, cached: 900, total: 1100, cost: 0 });
});

test('picks index.html, else the biggest page', () => {
  assert.equal(pickPage([{ path: 'a.html', size: 9 }, { path: 'index.html', size: 3 }]), 'index.html');
  assert.equal(pickPage([{ path: 'a.html', size: 9 }, { path: 'out/b.htm', size: 90 }]), 'out/b.htm');
  assert.equal(pickPage([{ path: 'notes.md', size: 9 }, { path: 'empty.html', size: 0 }]), null);
});

test('rejects malformed jobs', () => {
  const ok = { id: 'abc123def', model: 'opencode', prompt: 'build it', timeoutSec: 600 };
  assert.equal(validateJob(ok).harness.id, 'opencode');
  assert.equal(validateJob({ ...ok, id: '../etc' }), null);
  assert.equal(validateJob({ ...ok, model: 'bash:x' }), null);
  assert.equal(validateJob({ ...ok, prompt: '' }), null);
  assert.equal(validateJob({ ...ok, timeoutSec: 1e9 }).timeoutSec, 4 * 3600);
  assert.equal(validateJob(ok).effort, '');
  assert.equal(validateJob({ ...ok, effort: 'high' }).effort, 'high');
  assert.equal(validateJob({ ...ok, effort: 'turbo' }), null);
  assert.equal(validateJob({ ...ok, effort: '--yolo' }), null);
  assert.equal(validateJob({ ...ok, model: 'gemini', effort: 'high' }), null);
  const freebuff = validateJob({ ...ok, model: 'freebuff:solar-pro', timeoutSec: 4500 });
  assert.equal(freebuff.model, 'solar-pro');
  assert.equal(freebuff.timeoutSec, 3600);
  assert.equal(validateJob({ ...ok, model: 'freebuff:solar-pro', effort: 'max' }).effort, 'max');
  assert.equal(validateJob({ ...ok, model: 'freebuff:solar-pro', effort: 'turbo' }), null);
});

test('the firewall shuts private ranges and keeps loopback for DNS', () => {
  const cmds = firewallCommands('iptables', BLOCKED_V4).map(([, args]) => args.join(' '));
  for (const net of ['10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', '100.64.0.0/10']) {
    assert.ok(cmds.some((c) => c.includes(`-d ${net} -j REJECT`)), net);
  }
  const lo = cmds.findIndex((c) => c.includes('-o lo -j RETURN'));
  const firstReject = cmds.findIndex((c) => c.includes('REJECT'));
  assert.ok(lo >= 0 && lo < firstReject, 'loopback goes first');
  assert.ok(cmds.at(-1).startsWith('-w -I OUTPUT 1'), 'the chain is hooked into OUTPUT');
  assert.ok(BLOCKED_V6.includes('fc00::/7') && BLOCKED_V6.includes('fe80::/10'));
});

test('a harness command changes directory only once it is that user', () => {
  const [bin, argv] = asUserCommand('/work/opencode/job1', 'opencode', ['run', 'a "quoted" $(arg)']);
  assert.equal(bin, '/bin/sh');
  // The folder and every argument travel as positional parameters, never
  // spliced into the script, so nothing in them is ever parsed by the shell.
  assert.deepEqual(argv, ['-c', 'cd "$0" && exec "$@"', '/work/opencode/job1', 'opencode', 'run', 'a "quoted" $(arg)']);
});

test('compose keeps agent-runner apart from the rest of luma', () => {
  const compose = read('../docker-compose.yml');
  const start = compose.indexOf('\n  agent-runner:');
  // The section ends at the next service or the comment above it.
  const end = start + 1 + compose.slice(start + 1).search(/\n  [#\w]/);
  const svc = compose.slice(start, end);
  assert.ok(start > 0 && end > start);
  assert.doesNotMatch(svc, /luma-sync-data|\/data\b|env_file|docker\.sock|privileged/);
  assert.match(svc, /read_only: true/);
  assert.match(svc, /no-new-privileges:true/);
  assert.match(svc, /- ALL/);
  const caps = /cap_add:\n((?:\s+- \w+\n)+)/.exec(svc)[1].match(/[A-Z_]+/g);
  assert.deepEqual(caps.sort(), ['CHOWN', 'NET_ADMIN', 'SETGID', 'SETUID']);
  const nets = [.../networks:\n((?:\s+- [\w-]+\n?)+)/.exec(svc)[1].matchAll(/- ([\w-]+)/g)].map((m) => m[1]);
  assert.deepEqual(nets, ['agents']);
  // No other service sits on the agents network.
  const others = compose.slice(0, start) + compose.slice(end);
  assert.doesNotMatch(others.split('\nnetworks:')[0], /- agents\b/);
});

test('Mistral Vibe runs on an account sign-in, never an API key', () => {
  const vibe = HARNESSES.find((h) => h.id === 'vibe');
  assert.deepEqual(vibe.credentials, ['.vibe/oidc_tokens.json']);
  const env = harnessEnv(vibe, '/agents/vibe');
  assert.equal(env.VIBE_CLI_OIDC_FLOW, 'device');
  assert.equal(env.MISTRAL_API_KEY, undefined);
  assert.match(vibe.files['.vibe/config.toml'], /enable_connectors = false/);
  assert.deepEqual(vibe.args('m', 'go', 'none').slice(-4), ['--model', 'm', '--thinking', 'off']);
  assert.ok(!vibe.args('', 'go', '').includes('--model'));
  assert.deepEqual(parseUsage('{"outcome":"finished","usage":{"input_tokens":10,"output_tokens":4,"cached_input_tokens":3,"total_tokens":14}}'),
    { input: 10, output: 4, cached: 3, total: 14, cost: 0 });
});

test('Mistral Vibe lists only the models the plan includes', () => {
  const tools = { function_calling: true };
  const catalog = (models, at) => ({ stored_at_timestamp: at, payload: { models } });
  assert.deepEqual(parseVibeCatalog(JSON.stringify({
    old: catalog([{ id: 'retired', capabilities: tools }], 1),
    now: catalog([
      { id: 'mistral-large-4-0', label: 'Mistral Large 4', capabilities: tools, requires: null, provider: 'mistral' },
      { id: 'zai-glm-5-3', capabilities: tools },
      { id: 'paid', capabilities: tools, requires: { kind: 'higher_plan' } },
      { id: 'chat-only', capabilities: {} },
      { id: 'elsewhere', capabilities: tools, provider: 'other' },
      { id: 'bad id', capabilities: tools },
    ], 2),
  })), { 'mistral-large-4-0': 'Mistral Large 4', 'zai-glm-5-3': 'zai-glm-5-3' });
  assert.deepEqual(parseVibeCatalog('not json'), {});
  assert.deepEqual(parseVibeCatalog('{"k":{}}'), {});
  assert.match(read('../agent_runner/Dockerfile'), /^COPY .*\bvibe_models\.py\b/m);
});

test('validateJob supports tools and repair modes and rejects unknown modes', () => {
  const base = { id: 'abc123def', model: 'opencode:opencode/big-pickle', prompt: 'Launch Longitude' };
  assert.equal(validateJob(base).mode, 'page');
  assert.equal(validateJob({ ...base, mode: 'tools' }).mode, 'tools');
  const rep = validateJob({ ...base, mode: 'repair', html: '<html></html>' });
  assert.equal(rep.mode, 'repair');
  assert.equal(rep.html, '<html></html>');
  assert.equal(validateJob({ ...base, mode: 'repair' }), null);
  assert.equal(validateJob({ ...base, mode: 'repair', html: '' }), null);
  assert.equal(validateJob({ ...base, mode: 'shell' }), null);
  assert.match(TOOL_INSTRUCTION, /luma-tool/);
  assert.match(REPAIR_INSTRUCTION, /index\.html/);
});

test('luma-tool parses direct tool calls and ScaleDown steps', async () => {
  assert.deepEqual(await parseCliArgs(['node', 'luma-tool', '--help']), { help: true });
  assert.deepEqual(
    await parseCliArgs(['node', 'luma-tool', 'list_sources'], { readStdinFn: async () => '' }),
    { type: 'tool', name: 'list_sources', argsRaw: '{}' },
  );
  assert.deepEqual(
    await parseCliArgs(['node', 'luma-tool', 'read_source', '{"name":"company"}']),
    { type: 'tool', name: 'read_source', argsRaw: '{"name":"company"}' },
  );
  assert.deepEqual(
    await parseCliArgs(['node', 'luma-tool', 'create_file', '--file', 'args.json'], {
      readFile: async (p) => `{"from":"${p}"}`,
    }),
    { type: 'tool', name: 'create_file', argsRaw: '{"from":"args.json"}' },
  );
  assert.deepEqual(
    await parseCliArgs(['node', 'luma-tool', 'step', '@step.md'], {
      readFile: async () => '### Step\nList sources.',
    }),
    { type: 'step', text: '### Step\nList sources.' },
  );
});

test('tool bridge authenticates calls, exchanges treq/tres files, and cleans up', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'luma-tool-bridge-'));
  const run = { stopped: false, toolFinished: false };
  const bridge = await startToolBridge('job12345', run, { controlDir: dir, pollMs: 15, timeoutMs: 5000 });
  try {
    await assert.rejects(
      () => postBridge(bridge.url, 'wrong-token', { type: 'tool', name: 'list_sources', argsRaw: '{}' }),
      /Unauthorized/,
    );
    const pending = postBridge(bridge.url, bridge.token, {
      type: 'tool',
      name: 'finish',
      argsRaw: '{"summary":"All done."}',
    });
    const reqPath = path.join(dir, 'job12345.treq.1.json');
    for (let i = 0; i < 50 && !fs.existsSync(reqPath); i++) {
      await new Promise((r) => setTimeout(r, 15));
    }
    assert.ok(fs.existsSync(reqPath));
    const req = JSON.parse(fs.readFileSync(reqPath, 'utf8'));
    assert.deepEqual(req, { seq: 1, type: 'tool', name: 'finish', argsRaw: '{"summary":"All done."}' });
    fs.writeFileSync(
      path.join(dir, 'job12345.tres.1.json'),
      JSON.stringify({ ok: true, answer: 'The job is done.', finished: true }),
    );
    const reply = await pending;
    assert.deepEqual(reply, { ok: true, answer: 'The job is done.', finished: true });
    assert.equal(run.toolFinished, true);
    assert.equal(bridge.count, 1);
  } finally {
    await bridge.close();
    assert.deepEqual(
      fs.readdirSync(dir).filter((f) => f.includes('.treq.') || f.includes('.tres.')),
      [],
    );
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
