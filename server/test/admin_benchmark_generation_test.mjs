import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import test from 'node:test';

const source = readFileSync(new URL('../lib/api_benchmark_generate.dart', import.meta.url), 'utf8');
const script = source.match(/const _bgScript = r'''([\s\S]*?)''';/)[1];

async function render(jobs, now = Date.now(), unfinished = []) {
  const elements = new Map();
  function element(id) {
    if (id === 'aiPickerData') return null;
    if (!elements.has(id)) elements.set(id, {
      value: '', innerHTML: '', textContent: '',
      addEventListener() {},
      showModal() {},
    });
    return elements.get(id);
  }
  runInNewContext(script, {
    Date: { now: () => now },
    document: { getElementById: element, addEventListener() {}, querySelector() { return null; }, querySelectorAll() { return []; } },
    window: { addEventListener() {} },
    setTimeout() {}, clearTimeout() {},
    fetch: async () => ({ text: async () => JSON.stringify({ jobs, unfinished }) }),
  });
  await new Promise(setImmediate);
  return element('bgRuns').innerHTML;
}

const job = {
  id: 'run1', name: 'Gemini', kindLabel: 'Pagoda', sceneId: 'pagoda_demo',
  upstreamLabel: 'Google AI Studio', model: 'gemini-demo', status: 'failed',
  startedAtMs: 1, finishedAtMs: 1001, chars: 12200, outputTokens: 6900,
  tokens: 8000, inputTokens: 1100, cachedTokens: 500, maxTokens: 7000, outputCapSent: true,
};

test('truncated run exposes reason, usage, validation, finish reason and raw result', async () => {
  const html = await render([{
    ...job, resultStatus: 'TRUNCATED', resultReason: 'Output limit reached',
    validation: 'Missing closing </html>', finishReason: 'length', nativeFinishReason: 'MAX_TOKENS',
    hasOutput: true, hasResult: true,
  }]);
  assert.match(html, /badge warn">TRUNCATED/);
  assert.match(html, /is-truncated/);
  assert.match(html, /Reason: Output limit reached/);
  assert.match(html, /Generated: 12.2k chars/);
  assert.match(html, /Tokens: 600 input \/ 6.9k output \/ 500 cache/);
  assert.match(html, /Output cap: 7k/);
  assert.match(html, /Validation: Missing closing &lt;\/html&gt;/);
  assert.match(html, /Finish reason: length · Provider finish reason: MAX_TOKENS/);
  assert.match(html, /\/run1\/result/);
  assert.match(html, />Reply</);
  assert.doesNotMatch(html, />Failed</);
});

test('every outcome renders independently of lifecycle and escapes provider details', async () => {
  for (const resultStatus of ['PROVIDER_BUSY', 'PROVIDER_ERROR', 'RATE_LIMITED', 'MODEL_ERROR', 'INVALID_OUTPUT', 'CONTENT_FILTERED']) {
    const html = await render([{ ...job, resultStatus, resultReason: '<img onerror=alert(1)>',
      outputCapSent: false, batch: true, batchId: 'batch1' }]);
    assert.match(html, new RegExp('>' + resultStatus + '</span>'));
    assert.match(html, /Finish reason: Unknown/);
    assert.match(html, /Output cap: provider default \(requested 7k\)/);
    assert.match(html, /&lt;img onerror=alert\(1\)&gt;/);
    assert.doesNotMatch(html, /<img/);
    assert.match(html, /Check again/);
  }
  assert.match(await render([{ ...job, status: 'done', resultStatus: 'PASS' }]), /badge ok">PASS/);
  assert.match(await render([{ ...job, status: 'running', phase: 'writing' }]), />Writing</);
  const retrying = await render([{ ...job, status: 'running', phase: 'retrying', upstreamRetries: 1,
    upstreamRetryLimit: 2, retryReason: 'Upstream idle timeout exceeded' }]);
  assert.match(retrying, />Upstream failed, retrying</);
  assert.match(retrying, /Upstream retries: 1 \/ 2/);
  assert.match(retrying, /Last upstream failure: Upstream idle timeout exceeded/);
  assert.match(await render([{ ...job, status: 'stopped' }]), />Stopped</);
});

test('a rate limited run shows the cooldown and the provider detail', async () => {
  const now = 1760000000000;
  const html = await render([{ ...job, status: 'running', phase: 'rate_limited',
    upstreamRetries: 2, upstreamRetryLimit: 2, retryAtMs: now + 120000,
    retryReason: 'HTTP 429: Rate limit exceeded: free-models-per-min.',
  }], now);
  assert.match(html, />Rate limited, waiting to retry</);
  assert.match(html, /Retry in 2m 00s/);
  assert.match(html, /Last upstream failure: HTTP 429: Rate limit exceeded: free-models-per-min\./);
});

// Drives the run list like a page would: listeners are kept, fetch answers
// from a mutable job list, and polls only run when the test calls them.
function livePage(initialJobs, dismissReply = { ok: true }, confirmReply = () => true) {
  let jobs = initialJobs;
  const posts = [];
  const confirms = [];
  const timers = [];
  const listeners = new Map();
  const on = (owner) => (type, fn) => listeners.set(owner + ':' + type, fn);
  const elements = new Map();
  function element(id) {
    if (id === 'aiPickerData') return null;
    if (!elements.has(id)) elements.set(id, {
      value: '', innerHTML: '', textContent: '',
      addEventListener: on(id),
      showModal() {},
    });
    return elements.get(id);
  }
  runInNewContext(script, {
    Date: { now: () => 5000 },
    document: { getElementById: element, addEventListener() {}, querySelector() { return null; }, querySelectorAll() { return []; } },
    window: { addEventListener: on('window') },
    confirm(msg) { confirms.push(msg); return confirmReply(msg); },
    setTimeout(fn) { timers.push(fn); return timers.length; }, clearTimeout() {},
    fetch: async (url, init) => {
      if (init && init.method === 'POST') {
        posts.push(url);
        return { text: async () => JSON.stringify(url.endsWith('/dismiss') ? dismissReply : {}) };
      }
      return { text: async () => JSON.stringify({ jobs }) };
    },
  });
  const fire = (key, event) => listeners.get(key)(event);
  const card = (id) => ({ dataset: { id }, remove() {} });
  const button = (id, act) => {
    const c = card(id);
    const b = { dataset: { act }, disabled: false, closest: (s) => s === '.bg-run' ? c : s === 'button[data-act]' || s === 'button, a' ? b : null };
    return b;
  };
  return {
    html: () => element('bgRuns').innerHTML,
    setJobs(next) { jobs = next; },
    posts,
    confirms,
    async flush() { await new Promise(setImmediate); },
    async runTimers() { const due = timers.splice(0); due.forEach((fn) => fn()); await new Promise(setImmediate); },
    press(id, act) { fire('bgRuns:pointerdown', { target: button(id, act) }); },
    release() { fire('window:pointerup', {}); },
    click(id, act, extra = {}) { fire('bgRuns:click', { target: button(id, act), ...extra }); },
  };
}

test('dismiss hides the card at once and a poll does not bring it back', async () => {
  const running = { ...job, id: 'run2', status: 'running', phase: 'writing' };
  const page = livePage([job, running]);
  await page.flush();
  assert.match(page.html(), /data-id="run1"/);
  page.click('run1', 'dismiss');
  assert.deepEqual(page.posts, ['/admin/benchmarks/generate/run1/dismiss']);
  await page.runTimers();
  assert.doesNotMatch(page.html(), /data-id="run1"/);
  assert.match(page.html(), /data-id="run2"/);
});

test('a poll landing while a button is held waits until it is let go', async () => {
  const running = { ...job, id: 'run2', status: 'running', phase: 'writing' };
  const page = livePage([job, running]);
  await page.flush();
  const before = page.html();
  page.press('run1', 'dismiss');
  page.setJobs([job, { ...running, chars: 99000 }]);
  await page.runTimers();
  assert.equal(page.html(), before);
  page.release();
  await page.runTimers();
  assert.match(page.html(), /99k chars/);
});

test('a failed dismiss brings the card back', async () => {
  const page = livePage([job], { error: 'not_found', message: 'No finished run with that id.' });
  await page.flush();
  page.click('run1', 'dismiss');
  await page.flush();
  await page.flush();
  assert.match(page.html(), /data-id="run1"/);
});

test('an agent run shows its output and no output cap', async () => {
  const html = await render([{
    ...job, id: 'run2', agent: true, upstreamLabel: 'Agent harness', model: 'opencode:opencode/big-pickle',
    status: 'running', phase: 'agent_working', finishedAtMs: null, agentLog: 'Writing index.html <script>',
  }]);
  assert.match(html, /Agent working/);
  assert.match(html, /Agent output/);
  assert.match(html, /Writing index.html &lt;script&gt;/);
  assert.doesNotMatch(html, /Output cap/);
});

test('polling goes on after an error page', async () => {
  const page = livePage(undefined);
  await page.flush();
  page.setJobs([{ ...job, id: 'run9', status: 'running', phase: 'writing' }]);
  await page.runTimers();
  assert.match(page.html(), /data-id="run9"/);
});

// What markTested writes on the test cards for the picked levels.
function testCards({ name, models, tested, kinds, multi = false, effort = '', efforts = [''] }) {
  const part = script.slice(script.indexOf('  const MODEL_KEY_NOISE'),
    script.indexOf('  // The estimate for what Start would queue'));
  const cards = kinds.map((kind) => {
    const sub = {}, classes = new Set();
    return {
      kind, sub, classes, dataset: { value: kind }, setAttribute() {}, querySelector: () => sub,
      classList: {
        toggle: (c, on) => { on ? classes.add(c) : classes.delete(c); },
        remove: (...cs) => cs.forEach((c) => classes.delete(c)),
      },
    };
  });
  runInNewContext(part + '\nmarkTested();', {
    ENTRY_EFFORT: { minimal: 'Minimal', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh', max: 'Max', ultra: 'Ultra' },
    state: { tested, tests: kinds.map((kind) => ({ kind, prompt: 'x' })) },
    lastJobs: [], allModels: models.map((m) => ({ name: m })), cardName: (m) => m.name,
    nameBox: { value: name }, multi, effort: { value: effort }, effortsInOrder: () => efforts,
    cantRun: () => false, replace: null, key: 'openai', AGENT: 'agent', pickedKinds: new Set(),
    kfmt: String, skipTested: { checked: true },
    testsBox: { querySelectorAll: () => cards }, $: () => ({ querySelector: () => ({}) }),
  });
  return Object.fromEntries(cards.map((c) => [c.kind, [c.sub.textContent, ...c.classes].join(' | ')]));
}

test('a test card names the levels it was run at when the picked one has none', () => {
  const terra = {
    models: ['GPT-5.6 Terra'], kinds: ['pagoda', 'lego'],
    tested: ['pagoda|gpt 5.6 terra xhigh', 'pagoda|gpt 5.6 terra low', 'lego|gpt 6.1 terra low'],
  };
  const other = { pagoda: 'Only tested at Low, Xhigh | is-tested-other', lego: '1 character prompt' };
  assert.deepEqual(testCards({ ...terra, name: 'GPT-5.6 Terra' }), other);
  assert.deepEqual(testCards({ ...terra, name: 'GPT-5.6 Terra (High)', effort: 'high' }), other);
  assert.deepEqual(testCards({ ...terra, name: 'GPT-5.6 Terra', multi: true }), other);
  assert.equal(testCards({ ...terra, name: 'GPT-5.6 Terra (Xhigh)', effort: 'xhigh' }).pagoda, 'Already tested | is-tested');
  assert.equal(testCards({ ...terra, name: 'GPT-5.6 Terra', multi: true, efforts: ['', 'xhigh'] }).pagoda,
    'Tested at 1 of 2 picked levels');
});

test('a model whose name ends in a level is not another model at that level', () => {
  const qwen = { models: ['Qwen 3.7', 'Qwen 3.7 Max'], kinds: ['pagoda'] };
  assert.equal(testCards({ ...qwen, name: 'Qwen 3.7', tested: ['pagoda|qwen 3.7 max'] }).pagoda, '1 character prompt');
  assert.equal(testCards({ ...qwen, name: 'Qwen 3.7 Max', tested: ['pagoda|qwen 3.7'] }).pagoda, '1 character prompt');
});

test('a stopped Longitude run can be resumed from its card or from the list', async () => {
  const kept = { id: 'run2', name: '<b>Old', kindLabel: 'Longitude', upstreamLabel: 'OpenRouter', model: 'm', sceneId: 'transit_launch_old', files: ['a.docx'], calls: 7, why: 'Server restarted', savedAtMs: 1 };
  const html = await render([{ ...job, tools: true, resumable: true }], undefined, [{ ...kept, id: job.id }, kept]);
  assert.equal(html.match(/data-act="resume"/g).length, 2);
  assert.equal(html.match(/data-act="discard"/g).length, 1);
  assert.match(html, /<b>1<\/b> unfinished Longitude run /);
  assert.match(html, /&lt;b&gt;Old/);
  assert.match(html, /Server restarted · 1 of 5 files started · 7 calls made/);
  assert.doesNotMatch(await render([job]), /data-act="resume"/);
  assert.match(await render([{ ...job, status: 'done', resultStatus: 'INCOMPLETE' }]), /badge warn">INCOMPLETE/);
});

// The dialog's estimate of one run.
function estimateOf(model, t, { effort = '', cap = '', scale } = {}) {
  const part = script.slice(script.indexOf('  const EFFORT_COLS'), script.indexOf('  function currentTest()'))
    + script.slice(script.indexOf('  const MODEL_KEY_NOISE'), script.indexOf('  // The estimate for what Start would queue'));
  const costModel = {
    promptCharsPerToken: 4, efforts: { low: 1, medium: 1.15, xhigh: 1.4 }, plainScale: 0.33,
    known: [0.45, 2.1], unknown: [0.3, 2.7], models: { 'wordy 2': 2 },
  };
  return runInNewContext(part + '\nestimate(m, eff, t, scale);', {
    m: model, eff: effort, t, scale, state: { costModel }, allModels: [], multi: false, kind: 'other',
    prompt: { value: '' }, maxTokens: { value: cap }, BATCH: ':batch', isBatch: (id) => id.endsWith(':batch'),
  });
}
const scene = { kind: 'pagoda', prompt: 'x'.repeat(4000), typicalOutput: 20000 };

test('a run is priced from the test, the level and how much the model writes', () => {
  const m = { id: 'a/new', input: 1, output: 10 };
  const low = estimateOf(m, scene, { effort: 'low' });
  assert.equal(low.input, 1000);
  assert.equal(low.out, 20000);
  assert.ok(Math.abs(low.cost - 0.201) < 1e-9);
  assert.ok(low.low < low.cost && low.cost < low.high && !low.known);
  assert.equal(estimateOf(m, scene, { effort: 'xhigh' }).out, 28000);
  assert.equal(estimateOf({ ...m, id: 'a/wordy-2:free' }, scene, { effort: 'low' }).out, 40000);
  assert.equal(estimateOf({ ...m, efforts: [] }, scene, { effort: 'xhigh' }).out, 6600);
  assert.equal(estimateOf({ id: 'a/new' }, scene).cost, null);
});

test('only a batch stops at the output cap', () => {
  const at = (id) => estimateOf({ id, input: 1, output: 10 }, scene, { effort: 'low', cap: '8000' });
  assert.deepEqual([at('a/new').out, at('a/new').continued], [20000, true]);
  assert.deepEqual([at('a/new:batch').out, at('a/new:batch').capped], [8000, true]);
});

test('what a tool run reads again is billed at the cache price', () => {
  const loop = { ...scene, loopInput: { fresh: 200000, cached: 3000000 } };
  const m = { id: 'a/new', input: 1, output: 10, cacheRead: 0.1 };
  assert.ok(Math.abs(estimateOf(m, loop, { effort: 'low' }).cost - 0.7) < 1e-9);
  assert.ok(Math.abs(estimateOf({ ...m, cacheRead: null }, loop, { effort: 'low' }).cost - 3.4) < 1e-9);
});

test('shift+click stops a run without asking for confirmation', async () => {
  const running = { ...job, id: 'run2', status: 'running', phase: 'rate_limited' };
  const page = livePage([running], { ok: true }, () => false);
  await page.flush();
  assert.match(page.html(), /title="Shift\+click to stop without confirmation"/);
  page.click('run2', 'stop');
  assert.equal(page.confirms.length, 1);
  assert.deepEqual(page.posts, []);
  page.click('run2', 'stop', { shiftKey: true });
  assert.equal(page.confirms.length, 1);
  assert.deepEqual(page.posts, ['/admin/benchmarks/generate/run2/stop']);
});
