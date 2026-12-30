// The coding-agent CLIs the agent runner can drive, and how to drive each.
//
// Every harness runs as its own Linux user (uid) with its own home, so one
// provider's agent can never read another's sign-in or work. A job's folder
// holds only PROMPT.md; nothing of luma's ever sits next to it.
//
// `args(model, instruction, effort)` builds the one-shot command line.
// `efforts` maps the reasoning levels a CLI can be told to use to their
// labels; the dashboard offers only those, and '' (no flag) always works.
// `modelEfforts` is for a CLI whose levels differ per model: the runner checks
// the picked model's own list when the job starts. `mode: 'tty'`
// marks a CLI with no non-interactive mode (Freebuff): the runner types the
// instruction into a pseudo-terminal and stops it once the page has settled.

export const INSTRUCTION =
  'Read PROMPT.md in the current folder and do exactly what it asks. ' +
  'Write the finished page to ./index.html (one self-contained HTML file). ' +
  'Work only inside the current folder. When index.html is complete, stop.';

export const TOOL_INSTRUCTION =
  'Read PROMPT.md in the current folder and complete the task using the `luma-tool` command as instructed in PROMPT.md. ' +
  'Work only inside the current folder. When `luma-tool finish` succeeds, stop.';

export const REPAIR_INSTRUCTION =
  'Read PROMPT.md in the current folder and fix the render error in ./index.html in place. ' +
  'Keep the scene\'s design, content, behaviour, controls, model identity and assets: change only what stops it rendering. ' +
  'Work only inside the current folder. When ./index.html is fixed, stop.';

/** Appended to the benchmark prompt in PROMPT.md: an agent writes a file
 * instead of replying with the page. */
export const AGENT_CONTRACT = `

AGENT MODE
You are running as a coding agent in an empty folder. Instead of replying
with the page, write the complete page to ./index.html in this folder. It
must be one self-contained HTML file (inline CSS and JS; CDN script tags the
prompt allows are fine). You may test and revise it as you like. Your chat
reply is not used; only index.html counts.`;

const opencodeConfig = JSON.stringify(
  {
    $schema: 'https://opencode.ai/config.json',
    autoupdate: false,
    share: 'disabled',
    permission: { edit: 'allow', bash: 'allow', webfetch: 'allow' },
  },
  null,
  2,
);

// Vibe signs in with the user's own Mistral account, so its connectors (mail,
// files) stay off: an agent must not reach them.
const vibeConfig = `enable_telemetry = false
enable_update_checks = false
enable_auto_update = false
enable_connectors = false
`;

// OpenCode and its fork Kilo pick reasoning effort as a model "variant"
// (`--variant`). Which variants exist depends on the model.
const VARIANT_EFFORTS = { minimal: 'Minimal', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh' };

// Freebuff's account catalog says which of these each of its models takes.
export const FREEBUFF_EFFORTS = { minimal: 'Minimal', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh', max: 'Max', ultra: 'Ultra' };

export const HARNESSES = [
  {
    id: 'opencode',
    name: 'OpenCode',
    uid: 2101,
    bin: 'opencode',
    args: (model, instruction, effort) => [
      'run',
      ...(model ? ['--model', model] : []),
      ...(effort ? ['--variant', effort] : []),
      '--format',
      'json',
      instruction,
    ],
    efforts: VARIANT_EFFORTS,
    models: ['models'],
    refreshModels: ['models', '--refresh'],
    // `models` prints bare ids; the full names ("DeepSeek V4.1 Flash 1214
    // Free") are in the models.dev catalog it caches here.
    modelNames: '.cache/opencode/models.json',
    defaultModel: 'opencode/big-pickle',
    credentials: ['.local/share/opencode/auth.json'],
    needsLogin: false,
    login: ['auth', 'login'],
    files: { '.config/opencode/opencode.json': opencodeConfig },
    env: { OPENCODE_DISABLE_AUTOUPDATE: '1' },
    free: "OpenCode Zen's free models (opencode/…-free, big-pickle) need no key. Other providers via `auth login`.",
  },
  {
    id: 'kilo',
    name: 'Kilo',
    uid: 2102,
    bin: 'kilo',
    args: (model, instruction, effort) => [
      'run',
      '--auto',
      ...(model ? ['--model', model] : []),
      ...(effort ? ['--variant', effort] : []),
      '--format',
      'json',
      instruction,
    ],
    efforts: VARIANT_EFFORTS,
    models: ['models'],
    refreshModels: ['models', '--refresh'],
    modelNames: '.cache/kilo/models.json',
    defaultModel: '',
    credentials: ['.local/share/kilo/auth.json', '.config/kilo/kilo.jsonc'],
    needsLogin: true,
    login: ['auth', 'login'],
    free: 'Free models through the Kilo Gateway with a Kilo account.',
  },
  {
    id: 'cline',
    name: 'Cline',
    uid: 2103,
    bin: 'cline',
    args: (model, instruction, effort) => [
      '--json',
      '--auto-approve',
      'true',
      ...(model ? ['--model', model] : []),
      ...(effort ? ['--thinking', effort] : []),
      instruction,
    ],
    efforts: { none: 'Off', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh' },
    models: null,
    // The CLI can't list models. Cline publishes its list; only the free
    // group of it is offered, so picking a model here never costs credits.
    modelFeed: 'https://api.cline.bot/api/v1/ai/cline/recommended-models',
    defaultModel: '',
    credentials: ['.cline'],
    needsLogin: true,
    login: ['auth'],
    free: "Cline's rotating free models with a Cline account, or your own key.",
  },
  {
    id: 'gemini',
    name: 'Gemini CLI',
    uid: 2104,
    bin: 'gemini',
    args: (model, instruction) => [
      '-p',
      instruction,
      '--yolo',
      ...(model ? ['-m', model] : []),
      '--output-format',
      'json',
    ],
    models: null,
    defaultModel: '',
    credentials: ['.gemini/oauth_creds.json', '.gemini/.env'],
    needsLogin: true,
    login: [],
    free: 'Google moved free sign-in to Antigravity CLI in June 2026; needs a Gemini API key in ~/.gemini/.env (AI Studio free tier) or a Code Assist licence.',
  },
  {
    id: 'qwen',
    name: 'Qwen Code',
    uid: 2105,
    bin: 'qwen',
    args: (model, instruction) => [
      '-p',
      instruction,
      '--yolo',
      ...(model ? ['-m', model] : []),
      '--output-format',
      'json',
    ],
    models: null,
    defaultModel: '',
    credentials: ['.qwen/oauth_creds.json', '.qwen/.env', '.qwen/settings.json'],
    needsLogin: true,
    login: [],
    free: 'Qwen OAuth free tier ended in April 2026; point it at any OpenAI-compatible key (OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL in ~/.qwen/.env), e.g. OpenRouter :free models.',
  },
  {
    id: 'kimi',
    name: 'Kimi CLI',
    uid: 2106,
    bin: 'kimi',
    args: (model, instruction) => [
      '-p',
      instruction,
      '--output-format',
      'stream-json',
      ...(model ? ['--model', model] : []),
    ],
    models: null,
    // Kimi Code CLI has no command that lists models; `kimi login` writes
    // the signed-in account's models into `[models."..."]` in config.toml.
    modelConfig: '.kimi-code/config.toml',
    defaultModel: '',
    // OAuth tokens live under credentials/: kimi-code.json for mainland-cn
    // (kimi.com) and the scoped hash for global (kimi.ai). config.toml is
    // created before sign-in so it must not count as signed in.
    credentials: [
      '.kimi-code/credentials/kimi-code.json',
      '.kimi-code/credentials/kimi-code-env-0e4f99c69cc27850.json',
    ],
    needsLogin: true,
    login: ['login'],
    env: { KIMI_CODE_NO_AUTO_UPDATE: '1', KIMI_DISABLE_TELEMETRY: '1' },
    free: 'Kimi Code sign-in (device code via `kimi login`; use `agent-login kimi -- login --region global` for kimi.ai accounts).',
  },
  {
    id: 'freebuff',
    name: 'Freebuff',
    uid: 2107,
    bin: 'freebuff',
    mode: 'tty',
    args: () => [],
    modelEfforts: FREEBUFF_EFFORTS,
    models: null,
    defaultModel: '',
    credentials: ['.config/manicode/credentials.json'],
    needsLogin: true,
    login: ['login'],
    free: 'Freebuff charges metered models against your account allowance when a one-hour session starts. Each model has its own rate. Open Freebuff once after signing in to handle its first-run prompts.',
  },
  {
    id: 'vibe',
    name: 'Mistral Vibe',
    uid: 2108,
    bin: 'vibe',
    args: (model, instruction, effort) => [
      '-p',
      instruction,
      '--auto-approve',
      '--output',
      'streaming',
      '--output-dir',
      '../run-export',
      ...(model ? ['--model', model] : []),
      ...(effort ? ['--thinking', effort === 'none' ? 'off' : effort] : []),
    ],
    efforts: { none: 'Off', low: 'Low', medium: 'Medium', high: 'High' },
    models: null,
    // Vibe has no command that lists models. It saves the account's catalog
    // here when a session starts, and vibe_models.py does so without one.
    modelCache: '.vibe/model_catalog_cache.json',
    // Its output has no token counts; they are in this file, next to the
    // job's folder (see --output-dir above).
    usageFile: 'run-export/export.json',
    defaultModel: '',
    // The account sign-in only: a saved API key must not count as signed in.
    credentials: ['.vibe/oidc_tokens.json'],
    needsLogin: true,
    login: ['--setup'],
    files: { '.vibe/config.toml': vibeConfig },
    env: { VIBE_CLI_OIDC_ENABLED: '1', VIBE_CLI_OIDC_FLOW: 'device', VIBE_TOKEN_STORE: 'file' },
    free: "Mistral's free Vibe allowance with a Mistral account, no API key: pick the browser sign-in, not \"Use an API key\". The models your plan includes are listed once you are signed in.",
  },
];

export const byId = new Map(HARNESSES.map((h) => [h.id, h]));

const modelPattern = /^[A-Za-z0-9._:/@+-]{1,200}$/;

/** The free models in Cline's published list, or null when the reply is not
 * that list. An empty list means nothing is free right now. */
export function parseClineFree(text) {
  let feed;
  try {
    feed = JSON.parse(text);
  } catch {
    return null;
  }
  if (!Array.isArray(feed?.free)) return null;
  return feed.free.map((m) => m?.id).filter((id) => typeof id === 'string' && modelPattern.test(id));
}

/** Splits the dashboard's `harness:model` id. The model may be empty (the
 * harness's own default). Null when the id names no known harness. */
export function parseAgentModel(raw) {
  if (typeof raw !== 'string') return null;
  const at = raw.indexOf(':');
  const id = at < 0 ? raw : raw.slice(0, at);
  const model = at < 0 ? '' : raw.slice(at + 1);
  const harness = byId.get(id);
  if (!harness) return null;
  if (model && !modelPattern.test(model)) return null;
  return { harness, model: model || harness.defaultModel };
}

/** Model ids out of a `models` command's output: one id per line, the
 * first word of each, provider/model style or bare. */
export function parseModelList(text) {
  const out = new Set();
  for (const line of String(text).split(/\r?\n/)) {
    const word = line.trim().split(/\s+/)[0] ?? '';
    if (word && modelPattern.test(word) && /[a-z]/i.test(word) && !word.endsWith(':')) {
      out.add(word);
    }
  }
  return [...out].slice(0, 500);
}

/** Full names for [models] (`provider/id`), out of a models.dev catalog as
 * OpenCode caches it: `{ provider: { models: { id: { name } } } }`. Only
 * listed models with a name are kept. */
export function parseModelNames(text, models) {
  const catalog = tryJson(String(text).trim());
  const names = {};
  if (!catalog || typeof catalog !== 'object') return names;
  for (const id of models) {
    const at = id.indexOf('/');
    if (at < 0) continue;
    const name = catalog[id.slice(0, at)]?.models?.[id.slice(at + 1)]?.name;
    if (typeof name === 'string' && name.trim()) names[id] = name.trim().slice(0, 120);
  }
  return names;
}

/** The models a Mistral account can run (`{ id: name }`), from Vibe's saved
 * catalog: the newest account's entries, minus those that need a higher plan
 * or that Vibe itself won't offer. */
export function parseVibeCatalog(text) {
  const saved = tryJson(String(text).trim());
  if (!saved) return {};
  const newest = Object.values(saved)
    .filter((e) => Array.isArray(e?.payload?.models))
    .sort((a, b) => (b.stored_at_timestamp ?? 0) - (a.stored_at_timestamp ?? 0))[0];
  const models = {};
  for (const m of newest?.payload.models ?? []) {
    if (!m || m.requires != null || (m.provider != null && m.provider !== 'mistral') || !m.capabilities?.function_calling) continue;
    if (typeof m.id !== 'string' || !modelPattern.test(m.id)) continue;
    models[m.id] = typeof m.label === 'string' && m.label.trim() ? m.label.trim().slice(0, 120) : m.id;
  }
  return models;
}

function parseTomlString(raw) {
  const s = raw.trim();
  if (s.startsWith('"')) {
    let i = 1;
    while (i < s.length) {
      if (s[i] === '\\') i += 2;
      else if (s[i] === '"') {
        try {
          return JSON.parse(s.slice(0, i + 1));
        } catch {
          return null;
        }
      } else i++;
    }
    return null;
  }
  if (s.startsWith("'")) {
    const end = s.indexOf("'", 1);
    return end > 0 ? s.slice(1, end) : null;
  }
  return null;
}

function parseTomlTableHeader(line) {
  const trimmed = line.trim();
  if (!trimmed.startsWith('[') || trimmed.startsWith('[[')) return null;
  const parts = [];
  let i = 1;
  while (i < trimmed.length) {
    while (i < trimmed.length && (trimmed[i] === ' ' || trimmed[i] === '\t')) i++;
    if (i >= trimmed.length) return null;
    let seg;
    if (trimmed[i] === '"') {
      let j = i + 1;
      while (j < trimmed.length && trimmed[j] !== '"') {
        if (trimmed[j] === '\\') j += 2;
        else j++;
      }
      if (j >= trimmed.length) return null;
      try {
        seg = JSON.parse(trimmed.slice(i, j + 1));
      } catch {
        return null;
      }
      i = j + 1;
    } else if (trimmed[i] === "'") {
      const j = trimmed.indexOf("'", i + 1);
      if (j < 0) return null;
      seg = trimmed.slice(i + 1, j);
      i = j + 1;
    } else {
      const m = /^[A-Za-z0-9_-]+/.exec(trimmed.slice(i));
      if (!m) return null;
      seg = m[0];
      i += seg.length;
    }
    parts.push(seg);
    while (i < trimmed.length && (trimmed[i] === ' ' || trimmed[i] === '\t')) i++;
    if (trimmed[i] === '.') {
      i++;
      continue;
    }
    if (trimmed[i] === ']') {
      const rest = trimmed.slice(i + 1).trim();
      if (rest && !rest.startsWith('#')) return null;
      return parts;
    }
    return null;
  }
  return null;
}

/** The models configured in Kimi Code CLI's `config.toml` (`{ id: name }`):
 * every `[models."..."]` section, with its `display_name` when present. */
export function parseKimiConfig(text) {
  const models = {};
  let current = null;
  for (const rawLine of String(text).split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    if (line.startsWith('[')) {
      const parts = parseTomlTableHeader(line);
      current = null;
      const id = parts?.[1];
      if (
        parts &&
        parts[0] === 'models' &&
        parts.length === 2 &&
        typeof id === 'string' &&
        id !== '__proto__' &&
        id !== 'constructor' &&
        id !== 'prototype' &&
        modelPattern.test(id)
      ) {
        current = id;
        if (!Object.hasOwn(models, current)) models[current] = current;
      } else if (
        parts &&
        parts[0] === 'models' &&
        parts.length === 3 &&
        parts[2] === 'overrides' &&
        typeof id === 'string' &&
        Object.hasOwn(models, id)
      ) {
        current = id;
      }
      continue;
    }
    if (!current) continue;
    const m = /^display_name\s*=\s*(.+)$/.exec(line);
    if (m) {
      const name = parseTomlString(m[1])?.replace(/[\u0000-\u001f\u007f-\u009f]/g, '').trim();
      if (name) models[current] = name.slice(0, 120);
    }
  }
  return models;
}

/** Token and cost totals out of a CLI's machine-readable output, whatever
 * shape it uses: every JSON line (or the whole text as one document) is
 * walked for `tokens`/`usage`/`stats` objects. Counts are summed per event
 * for streams; a single summary document is read once. `input` includes
 * `cached`, which some CLIs (OpenCode, Claude's shape) report beside it. */
export function parseUsage(text) {
  const docs = [];
  const whole = tryJson(String(text).trim());
  if (whole !== undefined) docs.push(whole);
  else {
    for (const line of String(text).split(/\r?\n/)) {
      const j = tryJson(line.trim());
      if (j !== undefined) docs.push(j);
    }
  }
  let input = 0;
  let output = 0;
  let cached = 0;
  let total = 0;
  let cost = 0;
  const seen = new Set();
  const visit = (node, depth) => {
    if (!node || typeof node !== 'object' || depth > 12 || seen.has(node)) return;
    seen.add(node);
    const t = node.tokens ?? node.usage;
    if (t && typeof t === 'object' && !Array.isArray(t)) {
      const i = num(t.input) ?? num(t.prompt) ?? num(t.input_tokens) ?? num(t.prompt_tokens) ?? num(t.promptTokenCount);
      const o =
        num(t.output) ?? num(t.candidates) ?? num(t.output_tokens) ?? num(t.completion_tokens) ?? num(t.candidatesTokenCount);
      const r = num(t.reasoning) ?? num(t.thoughts) ?? 0;
      const all = num(t.total) ?? num(t.total_tokens) ?? num(t.totalTokenCount);
      if (i != null || o != null || all != null) {
        const beside = (num(t.cache?.read) ?? num(t.cache_read_input_tokens) ?? 0)
          + (num(t.cache?.write) ?? num(t.cache_creation_input_tokens) ?? 0);
        const within = num(t.cached) ?? num(t.cached_input_tokens) ?? num(t.cachedContentTokenCount)
          ?? num(t.prompt_tokens_details?.cached_tokens) ?? num(t.input_tokens_details?.cached_tokens);
        input += (i ?? 0) + beside;
        cached += num(t.cache?.read) ?? num(t.cache_read_input_tokens) ?? within ?? 0;
        output += (o ?? 0) + r;
        total += all ?? (i ?? 0) + beside + (o ?? 0) + r;
        if (num(node.cost) != null) cost += num(node.cost);
        return;
      }
    }
    if (num(node.cost) != null && node.tokens != null) cost += num(node.cost);
    for (const v of Array.isArray(node) ? node : Object.values(node)) visit(v, depth + 1);
  };
  for (const d of docs) visit(d, 0);
  return { input, output, cached, total, cost: Math.round(cost * 1e6) / 1e6 };
}

function tryJson(s) {
  if (!s || (s[0] !== '{' && s[0] !== '[')) return undefined;
  try {
    return JSON.parse(s);
  } catch {
    return undefined;
  }
}

function num(v) {
  return typeof v === 'number' && Number.isFinite(v) ? v : null;
}

/** The page a run produced, picked from the files it left: index.html when
 * there is one, else the biggest .html. `files` is [{path, size}]. */
export function pickPage(files) {
  const html = files.filter((f) => /\.html?$/i.test(f.path) && f.size > 0);
  const index = html.find((f) => f.path === 'index.html');
  if (index) return index.path;
  html.sort((a, b) => b.size - a.size);
  return html[0]?.path ?? null;
}

const jobIdPattern = /^[a-z0-9]{6,32}$/;

/** A job file from luma-sync, checked; null when it is not one. */
export function validateJob(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const { id, model, prompt, timeoutSec, html } = raw;
  const effort = raw.effort ?? '';
  const mode = raw.mode ?? 'page';
  if (typeof id !== 'string' || !jobIdPattern.test(id)) return null;
  const parsed = parseAgentModel(model);
  if (!parsed) return null;
  if (typeof prompt !== 'string' || prompt.length < 1 || prompt.length > 400000) return null;
  if (mode !== 'page' && mode !== 'tools' && mode !== 'repair') return null;
  if (mode === 'repair' && (typeof html !== 'string' || html.length < 1 || html.length > 2 * 1024 * 1024)) return null;
  if (effort !== '' && !Object.hasOwn(parsed.harness.efforts ?? parsed.harness.modelEfforts ?? {}, effort)) return null;
  const maxTimeout = parsed.harness.id === 'freebuff' ? 3600 : 4 * 3600;
  const timeout = Number.isFinite(timeoutSec) ? Math.min(Math.max(timeoutSec, 60), maxTimeout) : 3600;
  return { id, harness: parsed.harness, model: parsed.model, effort, mode, prompt, ...(mode === 'repair' ? { html } : {}), timeoutSec: timeout };
}

/** The environment a harness runs with: nothing from the runner's own. */
export function harnessEnv(harness, home) {
  return {
    HOME: home,
    USER: harness.id,
    LOGNAME: harness.id,
    PATH: '/usr/local/bin:/usr/bin:/bin',
    LANG: 'C.UTF-8',
    SHELL: '/bin/sh',
    TERM: harness.mode === 'tty' ? 'xterm-256color' : 'dumb',
    NO_COLOR: '1',
    XDG_CONFIG_HOME: `${home}/.config`,
    XDG_DATA_HOME: `${home}/.local/share`,
    XDG_CACHE_HOME: `${home}/.cache`,
    XDG_STATE_HOME: `${home}/.local/state`,
    NPM_CONFIG_UPDATE_NOTIFIER: 'false',
    DO_NOT_TRACK: '1',
    ...(harness.env ?? {}),
  };
}
