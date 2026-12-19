// The admin dashboard's arena.ai screen. The browser on the left is a VNC
// stream that the operator clicks and types in; nothing here reads or drives
// the page in it. The right side opens Arena, puts a benchmark's prompt on
// that browser's clipboard, and files what the operator downloaded.

import RFB from './novnc.js';

const $ = (id) => document.getElementById(id);
const RETRY_MS = 3000;
const POLL_MS = 2000;
// How long this tab may be in the background before the stream is dropped, so
// the server stops drawing and sending a screen nobody sees.
const AWAY_MS = 20000;

const HINTS = {
  random: 'Arena draws two hidden models. Choose Battle under Model on their page if it isn’t on already.',
  choose: 'Pick both models under Model on their page, and switch the modality to Code.',
  agent: 'One model works in its own folder. Pick it on Arena’s page and fill it in here. Download its workspace when it is done.',
};

async function api(path, body) {
  const response = await fetch(`/admin/arena/${path}`, {
    method: body ? 'POST' : 'GET',
    credentials: 'same-origin',
    ...(body ? { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) } : {}),
  });
  if (response.redirected) {
    location.href = '/admin/login';
    throw new Error('Signed out.');
  }
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.message || 'The server did not answer properly.');
  return data;
}

function options(select, items) {
  const keep = select.value;
  select.replaceChildren(...items.map((item) => new Option(item.label, item.value)));
  if (items.some((item) => item.value === keep)) select.value = keep;
}

// ---- the stream

let rfb = null;
let connected = false;
let wanted = true;
let retry = 0;
let away = false;
let awayTimer = 0;
let status = {};
let copiedText = '';
const sent = new Set();

function drawState() {
  const problem = status.configured === false
    ? 'The arena.ai browser isn’t set up on this server.'
    : status.online === false
      ? 'The arena-browser container isn’t running.'
      : status.network === 'failed' ? status.error : '';
  const running = connected && status.browser !== 'stopped';
  $('state').textContent = problem ? 'Off' : connected ? 'Live' : wanted ? 'Connecting…' : 'Stopped';
  $('state').dataset.tone = problem ? 'bad' : connected ? 'good' : '';
  $('cover').hidden = connected;
  $('coverText').textContent = problem
    || (wanted ? 'Starting the browser…' : status.error || 'The browser is stopped.');
  $('start').hidden = Boolean(problem) || wanted;
  $('stop').disabled = !running;
  $('prompt').disabled = !connected || !$('kind').value;
  $('promptHere').disabled = !$('kind').value;
  $('send').disabled = !connected;
}

function connect() {
  clearTimeout(retry);
  if (rfb || !wanted || away || status.configured === false || status.online === false) return;
  const scheme = location.protocol === 'https:' ? 'wss' : 'ws';
  rfb = new RFB($('screen'), `${scheme}://${location.host}/admin/arena/socket`, { shared: true });
  rfb.scaleViewport = true;
  rfb.background = 'transparent';
  rfb.addEventListener('connect', () => {
    connected = true;
    rfb.focus();
    drawState();
  });
  rfb.addEventListener('disconnect', () => {
    rfb = null;
    connected = false;
    drawState();
    if (wanted) retry = setTimeout(connect, RETRY_MS);
  });
  rfb.addEventListener('clipboard', (event) => {
    const text = event.detail.text;
    if (sent.has(text) || text.length < 200) return;
    copiedText = text;
    const kb = Math.max(1, Math.round(text.length / 1024));
    $('copiedText').textContent = `You copied ${kb} KB of text in the browser.`;
    $('copied').hidden = false;
  });
}

document.addEventListener('visibilitychange', () => {
  clearTimeout(awayTimer);
  if (document.hidden) {
    awayTimer = setTimeout(() => {
      away = true;
      clearTimeout(retry);
      rfb?.disconnect();
    }, AWAY_MS);
  } else if (away) {
    away = false;
    connect();
  }
});

function toBrowser(text) {
  sent.add(text);
  rfb.clipboardPasteFrom(text);
  rfb.focus();
}

$('start').addEventListener('click', () => {
  wanted = true;
  drawState();
  connect();
});

$('stop').addEventListener('click', async () => {
  wanted = false;
  drawState();
  try {
    await api('stop', {});
  } catch (e) {
    $('promptNote').textContent = e.message;
  }
});

$('full').addEventListener('click', () => {
  if (document.fullscreenElement) document.exitFullscreen();
  else document.querySelector('.stage').requestFullscreen().catch(() => {});
});

// ---- the match

const mode = () => document.querySelector('input[name=mode]:checked').value;

function drawMode() {
  $('modeHint').textContent = HINTS[mode()];
  const solo = mode() === 'agent';
  $('voteField').hidden = solo;
  $('solo').hidden = !solo;
  sides.b.root.hidden = solo;
}

// ---- what the chosen model still needs (Agent)

let setup = { models: [], efforts: [] };
let todoTimer = 0;
let todoAsked = 0;

const levelName = (value) => setup.efforts.find((e) => e.value === value)?.label || value;

function todoItem(test) {
  const item = document.createElement('li');
  const button = document.createElement('button');
  button.type = 'button';
  button.dataset.kind = test.value;
  button.append(test.label);
  if (!test.done && test.levels.length) {
    const other = document.createElement('small');
    other.textContent = `done: ${test.levels.map((l) => (l ? levelName(l) : 'level not shown')).join(', ')}`;
    button.append(other);
  }
  button.addEventListener('click', () => {
    $('kind').value = test.value;
    $('kind').dispatchEvent(new Event('change'));
  });
  item.append(button);
  return item;
}

function markKind() {
  for (const button of document.querySelectorAll('.todo button')) {
    button.setAttribute('aria-pressed', String(button.dataset.kind === $('kind').value));
  }
}

function drawTodo(tests, note) {
  const open = tests.filter((t) => !t.done);
  const done = tests.filter((t) => t.done);
  $('todoNote').textContent = note;
  $('todo').replaceChildren(...open.map(todoItem));
  $('todo').hidden = open.length === 0;
  $('done').replaceChildren(...done.map(todoItem));
  $('doneCount').textContent = `Already done (${done.length})`;
  $('doneBox').hidden = done.length === 0;
  markKind();
}

async function loadTodo() {
  clearTimeout(todoTimer);
  const asked = ++todoAsked;
  const model = $('model').value.trim();
  if (!model) {
    drawTodo([], 'Fill in the model to see which benchmarks it still needs.');
    return;
  }
  try {
    const { tests } = await api(`todo?${new URLSearchParams({ model, effort: $('effort').value })}`);
    if (asked !== todoAsked) return;
    const left = tests.filter((t) => !t.done).length;
    drawTodo(tests, left
      ? `${left} of ${tests.length} benchmarks still to run. Click one to pick it.`
      : `All ${tests.length} benchmarks are done at this level.`);
  } catch (e) {
    if (asked === todoAsked) drawTodo([], e.message);
  }
}

/** The result below is about the same model. */
function fillSolo() {
  const name = $('model').value.trim();
  sides.a.name.value = name;
  sides.a.effort.value = $('effort').value;
  const known = setup.models.find((m) => m.name.toLowerCase() === name.toLowerCase());
  sides.a.vendor.value = known ? known.vendor : '';
}

$('model').addEventListener('input', () => {
  fillSolo();
  clearTimeout(todoTimer);
  todoTimer = setTimeout(loadTodo, 250);
});
$('effort').addEventListener('change', () => {
  fillSolo();
  loadTodo();
});

$('open').addEventListener('click', async () => {
  wanted = true;
  $('promptNote').textContent = '';
  try {
    await api('open', { mode: mode() });
    connect();
  } catch (e) {
    $('promptNote').textContent = e.message;
  }
  drawState();
});

$('prompt').addEventListener('click', async () => {
  const kind = $('kind').value;
  try {
    const { prompt } = await api(`prompt/${kind}`);
    if (!connected) return;
    toBrowser(prompt);
    $('promptNote').textContent = 'The prompt is on the browser’s clipboard. Click Arena’s text box and press Ctrl+V.';
  } catch (e) {
    $('promptNote').textContent = e.message;
  }
});

// navigator.clipboard is missing when the dashboard is opened over plain http.
async function toThisComputer(text) {
  try {
    await navigator.clipboard.writeText(text);
    return;
  } catch { /* the older way below */ }
  const area = document.createElement('textarea');
  area.value = text;
  area.readOnly = true;
  area.style.cssText = 'position:fixed;top:0;opacity:0';
  document.body.append(area);
  area.select();
  const done = document.execCommand('copy');
  area.remove();
  $('promptHere').focus();
  if (!done) throw new Error('Your browser blocked the copy. Try again.');
}

$('promptHere').addEventListener('click', async () => {
  const select = $('kind');
  const name = select.selectedOptions[0].label;
  try {
    const { prompt } = await api(`prompt/${select.value}`);
    await toThisComputer(prompt);
    $('promptNote').textContent = `The ${name} prompt is on your own clipboard. Paste it anywhere.`;
  } catch (e) {
    $('promptNote').textContent = e.message;
  }
});

$('send').addEventListener('click', () => {
  const text = $('text').value;
  if (!text) return;
  toBrowser(text);
  $('text').value = '';
  $('promptNote').textContent = 'The text is on the browser’s clipboard. Press Ctrl+V there.';
});

// ---- files

let files = null;
const offered = new Set();

const size = (bytes) => (bytes < 1048576
  ? `${Math.max(1, Math.round(bytes / 1024))} KB`
  : `${(bytes / 1048576).toFixed(1)} MB`);

/** What became of a project that has to be built: its zip goes to the
 * repository's broken folder. */
function brokenLine(file) {
  const line = document.createElement('span');
  line.className = 'file-broken';
  const { state, url, error } = file.broken;
  if (state === 'committed') {
    const link = document.createElement('a');
    link.href = url;
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    link.textContent = 'See the commit';
    line.append('The zip is in the repo’s broken folder. ', link);
  } else if (state === 'failed') {
    const again = document.createElement('button');
    again.type = 'button';
    again.className = 'link';
    again.textContent = 'Try again';
    again.addEventListener('click', () => {
      again.disabled = true;
      api(`files/${file.id}/broken`, {}).then(poll, poll);
    });
    line.append(`Committing the zip failed: ${error} `, again);
  } else {
    line.textContent = state === 'committing'
      ? 'Committing the zip to the repo’s broken folder…'
      : 'GitHub isn’t set up on this server, so the zip was not committed.';
  }
  return line;
}

function drawFiles(next) {
  const changed = JSON.stringify(next) !== JSON.stringify(files);
  files = next;
  if (!changed) return;
  $('noFiles').hidden = files.length > 0;
  $('files').replaceChildren(...files.map((file) => {
    const item = document.createElement('li');
    const name = document.createElement('span');
    name.className = 'file-name';
    name.textContent = file.name;
    const about = document.createElement('span');
    about.className = file.problem ? 'file-about bad' : 'file-about';
    about.textContent = file.problem || `${size(file.size)} · ${file.page ? 'one page, ready' : 'text'}`;
    const remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'btn small';
    remove.textContent = 'Remove';
    remove.setAttribute('aria-label', `Remove ${file.name}`);
    remove.addEventListener('click', () => {
      remove.disabled = true;
      api(`files/${file.id}/delete`, {}).then(poll, poll);
    });
    item.append(name, about, remove);
    if (file.broken) item.append(brokenLine(file));
    return item;
  }));
  const choices = [
    { value: '', label: files.length ? 'Pick a file' : 'Nothing downloaded yet' },
    ...files.filter((f) => !f.problem).map((f) => ({
      value: f.id,
      label: `${f.name} (${size(f.size)}, ${new Date(f.atMs).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })})`,
    })),
  ];
  for (const side of Object.values(sides)) options(side.file, choices);
  // Files fill the empty sides in the order they were downloaded.
  for (const file of [...files].reverse()) {
    if (file.problem || offered.has(file.id)) continue;
    offered.add(file.id);
    const open = [sides.a, sides.b].find((s) => !s.root.hidden && !s.file.value);
    if (open) open.file.value = file.id;
  }
}

$('keepCopied').addEventListener('click', async () => {
  const text = copiedText;
  $('keepCopied').disabled = true;
  try {
    await api('copied', { text });
    $('copied').hidden = true;
    await poll();
  } catch (e) {
    $('copiedText').textContent = e.message;
  }
  $('keepCopied').disabled = false;
});

// ---- the result

const sides = {};
for (const key of ['a', 'b']) {
  const root = $('side').content.firstElementChild.cloneNode(true);
  root.querySelector('legend').textContent = key === 'a' ? 'Model A (left)' : 'Model B (right)';
  const side = { root };
  for (const el of root.querySelectorAll('[data-f]')) side[el.dataset.f] = el;
  side.keep.addEventListener('change', () => root.classList.toggle('off', !side.keep.checked));
  sides[key] = side;
  $('sides').append(root);
}

$('result').addEventListener('submit', async (event) => {
  event.preventDefault();
  const note = $('saveNote');
  const body = {
    kind: $('kind').value,
    mode: mode(),
    result: mode() === 'agent' ? '' : document.querySelector('input[name=vote]:checked').value,
  };
  for (const [key, side] of Object.entries(sides)) {
    if (side.root.hidden) continue;
    body[key] = {
      keep: side.keep.checked,
      file: side.file.value,
      name: side.name.value.trim(),
      effort: side.effort.value,
      vendor: side.vendor.value,
    };
  }
  $('save').disabled = true;
  note.className = 'note';
  note.textContent = 'Saving…';
  try {
    const { saved } = await api('import', body);
    note.textContent = saved.map((s) => {
      const github = s.github === 'committed' ? ' and committed to GitHub'
        : s.github === 'failed' ? `, but the GitHub commit failed: ${s.githubError}` : '';
      return `${s.name} is live${github}.`;
    }).join(' ');
    for (const side of Object.values(sides)) {
      side.name.value = '';
      side.effort.value = '';
      side.vendor.value = '';
      side.file.value = '';
    }
    if (mode() === 'agent') fillSolo();
    loadTodo();
    document.querySelector('input[name=vote][value=""]').checked = true;
  } catch (e) {
    note.className = 'note bad';
    note.textContent = e.message;
  }
  $('save').disabled = false;
  await poll();
});

// ---- upkeep

async function poll() {
  try {
    status = await api('state');
    drawFiles(status.files || []);
    // Stopped from another window, or after standing unused.
    if (connected === false && rfb === null && status.browser === 'stopped' && status.error) wanted = false;
  } catch (e) {
    status = { ...status, online: undefined };
  }
  drawState();
}

async function loop() {
  await poll();
  setTimeout(loop, POLL_MS);
}

for (const input of document.querySelectorAll('input[name=mode]')) {
  input.addEventListener('change', () => {
    drawMode();
    if (mode() === 'agent' && $('model').value.trim()) fillSolo();
  });
}
$('kind').addEventListener('change', () => {
  $('promptNote').textContent = '';
  markKind();
  drawState();
});
drawMode();
drawState();

setup = await api('setup');
options($('kind'), setup.tests);
options($('effort'), setup.efforts);
$('models').replaceChildren(...setup.models.map((m) => new Option('', m.name)));
loadTodo();
for (const side of Object.values(sides)) {
  options(side.effort, setup.efforts);
  options(side.vendor, setup.vendors);
}
await loop();
connect();
