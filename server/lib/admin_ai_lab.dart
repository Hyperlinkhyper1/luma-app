/// The admin dashboard's AI Lab tab: datasets, training runs and the test
/// chat. Talks to `/admin/ai-lab` (see `api_ai_lab.dart`).
///
/// Everything a run shows (logs, samples, names) comes from datasets and
/// models, so the script only ever writes it as text, never as HTML.
class AdminAiLab {
  static const html = '''
<section class="tab-panel" id="panel-ailab" aria-labelledby="lab-title">
  <div class="panel-head">
    <div>
      <h2 class="panel-title" id="lab-title">AI Lab</h2>
      <p>Make your own language model, up to 8B parameters, that reads text and can learn to take in images and audio. You set it up here, a Google Colab notebook trains it, and the result is saved to your private Hugging Face account.</p>
    </div>
    <div class="panel-head-extra">
      <div class="lab-switch" role="group" aria-label="Section">
        <button type="button" data-lab-view="models" aria-pressed="true">Models</button>
        <button type="button" data-lab-view="datasets" aria-pressed="false">Datasets</button>
      </div>
    </div>
  </div>
  <p class="lab-status" id="lab-status" role="status"></p>
  <div id="lab-view"></div>
</section>
''';

  static const css = r'''
#panel-ailab [hidden]{display:none!important}
.lab-switch{display:inline-flex;gap:3px;background:#161225;border:1px solid #262038;border-radius:10px;padding:3px}
.lab-switch button{background:transparent;border:0;border-radius:7px;color:#9b94b3;font:inherit;font-size:13px;font-weight:500;min-height:34px;padding:6px 14px;cursor:pointer}
.lab-switch button:hover{color:#ece8f7}
.lab-switch button[aria-pressed=true]{background:#2d2645;color:#ece8f7}
.lab-switch button:focus-visible,.lab-row:focus-visible,.lab-link:focus-visible,#panel-ailab summary:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.lab-status{margin:0 0 14px;font-size:13px;color:#c5bed9;overflow-wrap:anywhere}
.lab-status:empty{display:none}
.lab-status[data-kind=error],.lab-note[data-kind=error]{color:#f2a3a3}
.lab-status[data-kind=success],.lab-note[data-kind=success]{color:#8fe0aa}
#panel-ailab h3{margin:0 0 6px;font-size:16px;font-weight:650;color:#ece8f7;letter-spacing:-.01em}
#panel-ailab .card>p.muted{margin:0 0 16px;max-width:72ch;line-height:1.6}
.lab-bar{display:flex;align-items:center;justify-content:space-between;gap:10px 16px;flex-wrap:wrap;margin:0 0 14px}
.lab-bar h3{margin:0!important}
.lab-actions{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
.lab-list{display:grid;gap:8px;margin:0;padding:0;list-style:none}
.lab-row{display:grid;grid-template-columns:minmax(0,1fr) 190px 110px;align-items:center;gap:16px;width:100%;text-align:left;background:#12101e;border:1px solid #241e36;border-radius:11px;padding:13px 16px;color:#ece8f7;font:inherit;cursor:pointer;transition:border-color .15s,background .15s}
.lab-row:hover{border-color:#463d6b;background:#161225}
.lab-row strong{display:block;font-size:14px;font-weight:600;overflow-wrap:anywhere}
.lab-row .muted{font-size:12.5px;overflow-wrap:anywhere}
.lab-row .badge{justify-self:end}
.lab-row.lab-row-data{grid-template-columns:minmax(0,1fr) auto}
.lab-item{display:grid;grid-template-columns:minmax(0,1fr) auto;gap:8px;align-items:center}
.lab-item .btn{min-height:40px}
.lab-filters{display:grid;grid-template-columns:minmax(0,1fr) auto 190px 150px;gap:8px;margin:0 0 14px}
.lab-filters .btn{min-height:40px}
.lab-found{border:1px solid #241e36;border-radius:11px;background:#12101e}
.lab-found:has(>.lab-row[aria-expanded=true]){border-color:#554b70}
.lab-found>.lab-row{border:0;background:transparent}
.lab-found>.lab-row:hover{background:#161225}
.lab-detail{display:grid;gap:14px;padding:4px 16px 16px}
.lab-tags{display:flex;flex-wrap:wrap;gap:2px 14px;margin-top:5px;font-size:12px;color:#9b94b3;font-variant-numeric:tabular-nums}
.lab-tags .added{color:#8fe0aa}
.lab-count{color:#b4addc;font-size:13px;font-variant-numeric:tabular-nums;white-space:nowrap}
.lab-progress{height:6px;border-radius:99px;background:#241f38;overflow:hidden}
.lab-progress>i{display:block;height:100%;background:#8a7ee0;border-radius:99px;transition:width .4s ease-out}
.lab-mini{font-size:12px;color:#9b94b3;font-variant-numeric:tabular-nums;margin-top:5px}
.lab-form{display:grid;gap:22px;max-width:860px}
.lab-field{display:grid;gap:7px;min-width:0;align-content:start}
.lab-field>label,.lab-legend{font-size:13px;font-weight:600;color:#d9d3eb}
.lab-hint{margin:0;font-size:12.5px;color:#9b94b3;line-height:1.55;max-width:72ch}
.lab-note{margin:0;font-size:12.5px;color:#c5bed9;line-height:1.55;overflow-wrap:anywhere}
.lab-note:empty{display:none}
#panel-ailab input[type=text],#panel-ailab input[type=search],#panel-ailab input[type=number],#panel-ailab input[type=file],#panel-ailab select,#panel-ailab textarea{width:100%;min-width:0;background:#110e1c;color:#ece8f7;border:1px solid #39314d;border-radius:9px;padding:9px 12px;font:inherit;font-size:13.5px;line-height:1.5;color-scheme:dark}
#panel-ailab input::placeholder,#panel-ailab textarea::placeholder{color:#9188a9;opacity:1}
#panel-ailab input:focus-visible,#panel-ailab select:focus-visible,#panel-ailab textarea:focus-visible{outline:2px solid #8a7ee0;outline-offset:1px}
#panel-ailab textarea{resize:vertical;min-height:76px}
.lab-fieldset{border:0;margin:0;padding:0;min-width:0;display:grid;gap:8px}
.lab-fieldset legend{padding:0;margin:0 0 8px}
.lab-choices{display:grid;gap:8px}
.lab-choices.two{grid-template-columns:repeat(2,minmax(0,1fr))}
.lab-choices.three{grid-template-columns:repeat(3,minmax(0,1fr))}
.lab-choice:has(input:disabled){cursor:default}
.lab-data{display:grid;gap:22px;min-width:0}
.lab-group{display:grid;gap:8px;margin-bottom:10px}
.lab-group>h4,.lab-data h4{margin:0;font-size:13px;font-weight:600;color:#c5bed9}
#panel-ailab .lab-group details{border:0;padding:4px 0 0}
.lab-group details>.lab-choices{margin-top:10px}
.lab-media{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 8px;align-items:center}
.lab-media img{display:block;max-width:100%;max-height:160px;border-radius:8px;border:1px solid #2b2440}
.lab-media audio{height:40px;max-width:100%;color-scheme:dark}
.lab-attached{display:flex;align-items:center;gap:10px;background:#12101e;border:1px solid #2b2440;border-radius:10px;padding:6px 8px}
.lab-attached img{max-height:56px}
.lab-choice{display:grid;grid-template-columns:auto minmax(0,1fr) auto;align-items:start;gap:4px 11px;padding:11px 14px;background:#12101e;border:1px solid #2b2440;border-radius:10px;cursor:pointer;transition:border-color .15s,background .15s}
.lab-choice:hover{border-color:#554b70}
.lab-choice:has(input:checked){border-color:#7668bc;background:#1f1936}
.lab-choice:focus-within{outline:2px solid #8a7ee0;outline-offset:2px}
.lab-choice input{margin:3px 0 0;width:15px;height:15px;accent-color:#a89bf0}
.lab-choice b{font-size:13.5px;font-weight:600;color:#ece8f7;overflow-wrap:anywhere}
.lab-choice small{grid-column:2/-1;font-size:12.5px;color:#9b94b3;line-height:1.5}
.lab-choice .lab-count{font-size:12.5px}
.lab-inline{display:flex;gap:8px;align-items:center}
.lab-inline input{flex:1}
.lab-inline .btn{flex:none;min-height:40px}
#panel-ailab details{border-top:1px solid #2b233d;padding-top:14px}
#panel-ailab summary{cursor:pointer;font-size:13px;font-weight:600;color:#c5bed9}
.lab-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(210px,1fr));gap:16px;margin-top:16px}
.lab-link{background:none;border:0;padding:4px 0;color:#b9b0f5;font:inherit;font-size:13px;cursor:pointer;text-decoration:none}
.lab-link:hover{color:#ece8f7;text-decoration:underline}
.lab-steps{margin:0 0 18px;padding-left:20px;display:grid;gap:9px;font-size:13.5px;line-height:1.6;color:#c5bed9;max-width:74ch}
.lab-steps::marker,.lab-steps li::marker{color:#8d86a8}
.lab-steps a{color:#b9b0f5}
.lab-code{display:flex;gap:8px;align-items:center;max-width:720px;margin-bottom:14px}
.lab-code code{flex:1;min-width:0;background:#110e1c;border:1px solid #39314d;border-radius:9px;padding:10px 12px;font-size:12.5px;overflow-wrap:anywhere;user-select:all}
.lab-facts{display:flex;flex-wrap:wrap;gap:14px 34px;margin:16px 0 0}
.lab-facts dt{font-size:12px;color:#9b94b3}
.lab-facts dd{margin:2px 0 0;font-size:17px;font-weight:650;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
.lab-chart{position:relative;margin-top:6px}
.lab-chart svg{display:block;width:100%;height:240px;overflow:visible}
.lab-chart .grid{stroke:#241e36;stroke-width:1}
.lab-chart .tick{fill:#9b94b3;font-size:11px;font-variant-numeric:tabular-nums}
.lab-chart .train{stroke:#8a7ee0}.lab-chart .val{stroke:#e0c87e}
.lab-chart .line{fill:none;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}
.lab-chart .dot-train{fill:#8a7ee0;stroke:#151122;stroke-width:2}.lab-chart .dot-val{fill:#e0c87e;stroke:#151122;stroke-width:2}
.lab-chart .cross{stroke:#554b70;stroke-width:1}
.lab-tip{position:absolute;top:8px;pointer-events:none;background:#191428;border:1px solid #39314d;border-radius:8px;padding:7px 10px;font-size:12px;line-height:1.6;white-space:nowrap;font-variant-numeric:tabular-nums}
.lab-tip[hidden]{display:none}
.lab-legend-row{display:flex;gap:16px;font-size:12.5px;color:#c5bed9}
.lab-legend-row i{display:inline-block;width:14px;height:3px;border-radius:2px;margin-right:7px;vertical-align:middle;background:#8a7ee0}
.lab-legend-row i.val{background:#e0c87e}
.lab-sample{border-top:1px solid #241e36;padding:14px 0}
.lab-sample:first-of-type{border-top:0;padding-top:4px}
.lab-sample h4{white-space:pre-line;margin:0 0 10px;font-size:13.5px;font-weight:600;color:#ece8f7;overflow-wrap:anywhere}
.lab-pair{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px}
.lab-pair.one{grid-template-columns:minmax(0,1fr)}
.lab-pair h5{margin:0 0 4px;font-size:12px;font-weight:600;color:#9b94b3}
.lab-text{margin:0;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13.5px;line-height:1.6;color:#d9d3eb;max-width:75ch}
.lab-log{max-height:260px;overflow:auto;margin:14px 0 0;background:#0f0d17;border:1px solid #241e36;border-radius:9px;padding:12px 14px;font:12px/1.65 ui-monospace,Consolas,monospace;color:#c5bed9;white-space:pre-wrap;overflow-wrap:anywhere}
.lab-chat-log{display:grid;gap:18px;max-height:520px;overflow:auto;margin:0 0 14px}
.lab-chat-log:empty{display:none}
.lab-ask{margin:0 0 10px;padding:9px 13px;background:#241c3c;border-radius:10px;width:fit-content;max-width:75ch;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13.5px}
.lab-chat-form{display:grid;gap:10px}
.lab-chat-form textarea{min-height:58px!important}
.lab-check{display:inline-flex;align-items:center;gap:8px;font-size:13px;color:#c5bed9;cursor:pointer}
.lab-check input{width:15px;height:15px;margin:0;accent-color:#a89bf0}
.lab-example{border-top:1px solid #241e36;padding:12px 0;display:grid;grid-template-columns:minmax(0,1fr) auto;gap:12px;align-items:start}
.lab-turn{margin:0 0 6px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px;line-height:1.55;color:#d9d3eb;max-width:80ch}
.lab-turn b{color:#9b94b3;font-weight:600}
.lab-empty{display:grid;gap:14px;justify-items:start;padding:8px 0}
.lab-empty p{margin:0;max-width:62ch;color:#aaa3c4;line-height:1.6}
@media(max-width:740px){
  .lab-row{grid-template-columns:minmax(0,1fr) auto}
  .lab-row>.lab-cell-progress{grid-column:1/-1;grid-row:2}
  .lab-filters{grid-template-columns:minmax(0,1fr) auto}
  .lab-filters select{grid-column:1/-1}
  .lab-choices.two,.lab-choices.three,.lab-pair{grid-template-columns:minmax(0,1fr)}
  .lab-switch button,.lab-actions .btn-sm{min-height:40px}
}
@media(prefers-reduced-motion:reduce){.lab-progress>i{transition:none}}
''';

  static const script = r'''
(function () {
  const endpoint = '/admin/ai-lab';
  const panel = document.getElementById('panel-ailab');
  const view = document.getElementById('lab-view');
  const status = document.getElementById('lab-status');
  const switches = panel.querySelectorAll('[data-lab-view]');
  const notebookServer = 'https://sync.luma-app.cc';
  const statusNames = {
    waiting: ['Not started', ''], preparing: ['Preparing', 'warn'],
    training: ['Training', 'warn'], saving: ['Saving', 'warn'],
    done: ['Ready', 'ok'], paused: ['Paused', 'warn'], stopped: ['Stopped', 'warn'],
    failed: ['Failed', 'err'], lost: ['Disconnected', 'err'],
  };
  const working = new Set(['preparing', 'training', 'saving']);
  const chats = new Map();
  const codes = new Map();
  let state = null;
  let page = {name: 'models'};
  let refreshers = [];
  let loading = false;

  // ---- helpers

  function el(tag, props, ...children) {
    const svg = ['svg', 'path', 'line', 'circle', 'text', 'rect'].includes(tag);
    const node = svg ? document.createElementNS('http://www.w3.org/2000/svg', tag)
      : document.createElement(tag);
    for (const [key, value] of Object.entries(props || {})) {
      if (value === undefined || value === null || value === false) continue;
      if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
      else if (key === 'text') node.textContent = value;
      else if (key === 'value') node.value = value;
      else node.setAttribute(key, value === true ? '' : value);
    }
    node.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
    return node;
  }
  const number = new Intl.NumberFormat();
  function params(n) {
    if (!n) return '';
    return n >= 1e9 ? (n / 1e9).toFixed(1) + 'B' : (n / 1e6).toFixed(n < 1e7 ? 1 : 0) + 'M';
  }
  function size(bytes) {
    return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + ' MB'
      : Math.max(1, Math.round(bytes / 1024)) + ' KB';
  }
  function duration(seconds) {
    if (!Number.isFinite(seconds)) return '';
    const minutes = Math.round(seconds / 60);
    if (minutes < 1) return 'under a minute';
    if (minutes < 60) return minutes + ' min';
    return Math.floor(minutes / 60) + ' h ' + (minutes % 60) + ' min';
  }
  function say(message, kind) {
    status.textContent = message || '';
    status.dataset.kind = kind || '';
  }
  async function request(path, options) {
    let response;
    try {
      response = await fetch(endpoint + path, options);
    } catch (_) {
      throw new Error('The server could not be reached. Try again.');
    }
    if (response.redirected) throw new Error('Your admin session ended. Reload the page.');
    let body = {};
    try { body = await response.json(); } catch (_) {}
    if (!response.ok) throw new Error(body.message || 'The request failed (' + response.status + ').');
    return body;
  }
  const post = (path, body) => request(path, {
    method: 'POST', headers: {'Content-Type': 'application/json'},
    body: JSON.stringify(body || {}),
  });
  async function act(button, work, output) {
    const tell = output ? (text, kind) => {
      output.textContent = text || '';
      output.dataset.kind = kind || '';
    } : say;
    if (button) button.disabled = true;
    tell('');
    try {
      await work(tell);
    } catch (error) {
      tell(error.message, 'error');
    } finally {
      if (button) button.disabled = false;
    }
  }
  function badge(name) {
    const [label, tone] = statusNames[name] || [name, ''];
    return el('span', {class: 'badge ' + tone, text: label});
  }
  function field(label, control, hint) {
    control.id = control.id || 'lab-f' + Math.random().toString(36).slice(2, 9);
    const parts = [el('label', {for: control.id, text: label}), control];
    if (hint) {
      const note = el('p', {class: 'lab-hint', id: control.id + '-hint', text: hint});
      control.setAttribute('aria-describedby', note.id);
      parts.push(note);
    }
    return el('div', {class: 'lab-field'}, parts);
  }
  function select(options, chosen) {
    const node = el('select', {}, options.map(([value, label]) => el('option', {value, text: label})));
    node.value = chosen;
    return node;
  }
  const numeric = (value, min, max, step) =>
    el('input', {type: 'number', min, max, step: step || 1, value, inputmode: 'decimal'});
  const senseNames = {image: 'images', audio: 'audio'};
  const named = (senses) => (senses || []).map((s) => senseNames[s]).join(' and ');
  function describe(run) {
    return (run.config.kind === 'finetune'
      ? 'Fine-tuned from ' + run.config.baseModel
      : 'From scratch, ' + (run.config.grownFrom ? 'grown from ' + params(run.config.grownFrom) + ' to ' : '')
        + params(run.info.params || run.config.shape.params) + ' parameters')
      + (run.config.senses ? ', takes in ' + named(run.config.senses) : '');
  }
  function go(next) {
    page = next;
    say('');
    draw();
    panel.scrollIntoView({block: 'nearest'});
  }

  // ---- pages

  function draw() {
    refreshers = [];
    const section = ['datasets', 'dataset', 'teach'].includes(page.name) ? 'datasets' : 'models';
    switches.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.labView === section)));
    const pages = {models, create, run: runPage, datasets, dataset: datasetPage, teach};
    view.replaceChildren(...[pages[page.name]()].flat());
  }

  function models() {
    const list = el('ul', {class: 'lab-list'});
    for (const run of state.runs) {
      const share = run.status === 'done' ? 100
        : run.totalSteps ? Math.min(100, run.step * 100 / run.totalSteps) : 0;
      list.append(el('li', {}, el('button', {
        type: 'button', class: 'lab-row', onclick: () => go({name: 'run', id: run.id}),
      },
      el('span', {}, el('strong', {text: run.config.name}), el('span', {class: 'muted', text: describe(run)})),
      el('span', {class: 'lab-cell-progress'}, run.totalSteps ? [
        el('span', {class: 'lab-progress', style: 'display:block'}, el('i', {style: 'width:' + share + '%'})),
        el('span', {class: 'lab-mini', style: 'display:block',
          text: 'Step ' + number.format(run.step) + ' of ' + number.format(run.totalSteps)}),
      ] : null),
      badge(run.status))));
    }
    return el('div', {class: 'card'},
      el('div', {class: 'lab-bar'}, el('h3', {text: 'Your models'}),
        el('button', {type: 'button', class: 'btn btn-primary', text: 'New model', onclick: () => go({name: 'create'})})),
      state.runs.length ? list : el('div', {class: 'lab-empty'},
        el('p', {text: state.datasets.length
          ? 'No models yet. Make one from the data you have added.'
          : 'A model learns from examples, so start with a dataset: upload a file, pick one from Hugging Face, or write some yourself.'}),
        state.datasets.length ? null : el('button', {type: 'button', class: 'btn btn-ghost',
          text: 'Add a dataset', onclick: () => go({name: 'datasets'})})));
  }

  function choice(type, name, value, title, detail, count, checked, onchange) {
    return el('label', {class: 'lab-choice'},
      el('input', {type, name, value, checked, onchange}),
      el('b', {text: title}), count ? el('span', {class: 'lab-count', text: count}) : el('span'),
      detail ? el('small', {text: detail}) : null);
  }

  function create() {
    const own = state.runs.filter((r) => r.status === 'done' && r.config.kind === 'scratch' && r.info.repo);
    const name = el('input', {type: 'text', maxlength: 60, required: true, placeholder: 'Luma Mini'});
    const custom = el('input', {type: 'text', placeholder: 'owner/name', spellcheck: 'false', autocapitalize: 'off', maxlength: 200});
    const customNote = el('p', {class: 'lab-note', role: 'status'});
    const bases = el('fieldset', {class: 'lab-fieldset'},
      el('legend', {class: 'lab-legend', text: 'Start from'}),
      el('div', {class: 'lab-choices'},
        state.baseModels.map((m, i) => choice('radio', 'lab-base', m.id, m.id.split('/')[1], m.note, params(m.params), i === 2)),
        own.map((r) => choice('radio', 'lab-base', r.info.repo, r.config.name, 'Your own model, made from scratch.', params(r.info.params))),
        choice('radio', 'lab-base', '', 'Another model on Hugging Face', 'Any text model of up to 8B.')));
    const checkButton = el('button', {type: 'button', class: 'btn btn-ghost', text: 'Check', onclick: () =>
      act(checkButton, async (tell) => {
        const found = await request('/hub?' + new URLSearchParams({type: 'model', id: custom.value.trim()}));
        const facts = [found.params ? params(found.params) + ' parameters' : 'Size unknown',
          'licence ' + (found.license || 'not stated')];
        if (found.gated) facts.push('you have to accept its terms on Hugging Face first');
        tell(found.tooBig ? facts[0] + ' is over the 8B limit.' : facts.join(', ') + '.',
          found.tooBig ? 'error' : 'success');
      }, customNote)});
    const customField = el('div', {class: 'lab-field', hidden: true},
      el('label', {for: 'lab-custom', text: 'Model name'}),
      el('div', {class: 'lab-inline'}, custom, checkButton), customNote);
    custom.id = 'lab-custom';
    bases.append(customField);
    bases.addEventListener('change', () => {
      customField.hidden = bases.querySelector('input:checked').value !== '';
    });

    const sizes = el('fieldset', {class: 'lab-fieldset'},
      el('legend', {class: 'lab-legend', text: 'Size'}),
      el('div', {class: 'lab-choices two'}, state.shapes.map((s) =>
        choice('radio', 'lab-size', s.id, s.label, s.layers + ' layers, ' + s.width + ' wide', params(s.params), s.id === 'small'))),
      el('p', {class: 'lab-hint', text: 'These models pick up grammar and the style of their data. They know too little to work as an assistant.'}));

    const persona = el('textarea', {maxlength: 4000, rows: 3, placeholder: 'You are Luma, a friendly assistant who gives short, clear answers.'});
    const personaField = field('Personality', persona, 'Optional. Added to every example during training, and used again in the test chat.');
    const picks = dataChoices(new Set());
    const prompts = el('textarea', {rows: 4, maxlength: 6000, placeholder: 'Who are you?\nExplain gravity to a ten-year-old.'});

    const epochs = numeric(3, 0.1, 20, 0.1);
    const steps = numeric(5000, 100, 200000);
    const rate = el('input', {type: 'text', inputmode: 'decimal', placeholder: 'Automatic'});
    const context = el('span');
    const rank = select([[8, '8'], [16, '16'], [32, '32'], [64, '64']], 16);
    const minutes = numeric(180, 10, 1440);
    const checkpoint = numeric(250, 10, 10000);
    const chat = numeric(15, 0, 120);
    const epochsField = field('Passes over the data', epochs, 'More passes copy the data more closely. Too many and it only repeats it.');
    const stepsField = field('Training steps', steps, 'Each step reads 64 pieces of text.');
    const follow = numeric(100, 0, 100);
    const followField = field('Follow the teacher (%)', follow, 'For answers written by a bigger model. 100 learns how likely it found every word, 0 only the words it picked.');
    const rankField = field('Adapter rank', rank, 'How much the model can change. Higher needs more data.');
    const contexts = {
      finetune: select([256, 512, 1024, 2048, 4096].map((n) => [n, number.format(n) + ' tokens']), 1024),
      scratch: select([128, 256, 512, 1024].map((n) => [n, number.format(n) + ' tokens']), 512),
    };
    const contextField = field('Context length', context, 'The most it sees at once. Longer needs more GPU memory. An image takes 64 tokens, a second of audio about 6.');
    let kind = 'finetune';
    const kinds = el('fieldset', {class: 'lab-fieldset'},
      el('legend', {class: 'lab-legend', text: 'How to make it'}),
      el('div', {class: 'lab-choices two'},
        choice('radio', 'lab-kind', 'finetune', 'Fine-tune an open model', 'Teach an existing model your style, facts or tasks. The way to get something useful.', '', true, sync),
        choice('radio', 'lab-kind', 'scratch', 'From scratch', 'A new tokenizer and a small model with every weight trained by you.', '', false, sync)));
    function sync() {
      kind = kinds.querySelector('input:checked').value;
      const tune = kind === 'finetune';
      bases.hidden = epochsField.hidden = rankField.hidden = !tune;
      sizes.hidden = stepsField.hidden = tune;
      followField.hidden = !tune || !picks.chosen()
        .some((i) => ((state.datasets.find((d) => d.id === i.value) || {}).teacher || {topTokens: 0}).topTokens !== 0);
      contexts[kind].id = context.id;
      contextField.querySelector('select,span').replaceWith(contexts[kind]);
    }
    picks.addEventListener('change', sync);
    const submit = el('button', {type: 'submit', class: 'btn btn-primary', text: 'Create model'});
    const note = el('p', {class: 'lab-note', role: 'status'});
    const form = el('form', {class: 'lab-form', novalidate: true, onsubmit: (event) => {
      event.preventDefault();
      act(submit, async () => {
        const learningRate = rate.value.trim().replace(',', '.');
        if (learningRate && !Number.isFinite(Number(learningRate))) {
          throw new Error('Enter the learning rate as a number, such as 0.0002.');
        }
        const body = {
          name: name.value, kind, systemPrompt: persona.value,
          senses: picks.senses(), datasetIds: await picks.ids(),
          testPrompts: prompts.value.split('\n').map((p) => p.trim()).filter(Boolean).slice(0, 6),
          learningRate: learningRate ? Number(learningRate) : null,
          contextLength: Number(contexts[kind].value),
          maxMinutes: minutes.valueAsNumber, checkpointSteps: checkpoint.valueAsNumber,
          chatMinutes: chat.valueAsNumber,
        };
        if (kind === 'finetune') {
          const picked = bases.querySelector('input:checked').value;
          Object.assign(body, {baseModel: picked || custom.value.trim(),
            epochs: epochs.valueAsNumber, loraRank: Number(rank.value), teacherPercent: follow.valueAsNumber});
        } else {
          Object.assign(body, {size: sizes.querySelector('input:checked').value,
            maxSteps: steps.valueAsNumber});
        }
        const made = await post('/runs', body);
        await load();
        go({name: 'run', id: made.run.id});
      }, note);
    }},
    field('Name', name), kinds, bases, sizes, picks, personaField,
    field('Test prompts', prompts, 'Optional, one per line, up to 6. The model answers them before and after training so you can compare.'),
    el('details', {}, el('summary', {text: 'Training settings'}),
      el('div', {class: 'lab-grid'}, epochsField, stepsField, contextField, rankField, followField,
        field('Learning rate', rate, 'Leave empty unless training is unstable.'),
        field('Minutes per session', minutes, 'It saves and pauses at this limit, so Colab does not cut it off.'),
        field('Steps between checkpoints', checkpoint, 'What you can lose at most when Colab disconnects. Training waits during each upload, so a low number makes it slower.'),
        field('Test chat minutes', chat, 'How long Colab stays open for the test chat with no messages. 0 turns it off. Free Colab may end sessions that are mostly used from outside the notebook.'))),
    note,
    el('div', {class: 'lab-actions'}, submit,
      el('button', {type: 'button', class: 'btn btn-ghost', text: 'Cancel', onclick: () => go({name: 'models'})})));
    sync();
    return el('div', {class: 'card'}, el('div', {class: 'lab-bar'}, el('h3', {text: 'New model'})), form);
  }

  // ---- one model

  function runPage() {
    const summary = state.runs.find((r) => r.id === page.id);
    if (!summary) return models();
    const id = summary.id;
    const head = el('div', {class: 'lab-actions'});
    const progress = el('div', {'aria-live': 'off'});
    const connect = el('div', {class: 'card'});
    const data = el('div', {class: 'card', hidden: true});
    const further = el('div', {class: 'card', hidden: true});
    const chartCard = el('div', {class: 'card', hidden: true});
    const samples = el('div', {class: 'card', hidden: true});
    const chatCard = chatPanel(summary);
    const log = el('pre', {class: 'lab-log', tabindex: 0});
    const logs = el('div', {class: 'card', hidden: true},
      el('details', {style: 'border:0;padding:0'}, el('summary', {text: 'Colab log'}), log));
    const about = el('p', {class: 'muted'});
    let shown = '';
    let sampleCount = -1;

    function update(now) {
      const run = now.run;
      const busy = working.has(run.status);
      about.textContent = describe(run);
      const headKey = run.status + run.stopRequested;
      if (headKey !== shown) {
        shown = headKey;
        head.replaceChildren(...[badge(run.status),
          busy || run.status === 'lost' ? el('button', {type: 'button', class: 'btn btn-ghost btn-sm',
            disabled: run.stopRequested, text: run.stopRequested ? 'Stopping…' : 'Stop',
            onclick: (e) => act(e.currentTarget, async () => {
              await post('/runs/' + id + '/stop');
              await load();
            })}) : null,
          busy ? null : el('button', {type: 'button', class: 'btn btn-danger btn-sm', text: 'Delete',
            onclick: (e) => {
              const extra = run.info.repo ? ' The model on Hugging Face stays.' : '';
              if (!confirm('Delete "' + run.config.name + '" and its history from the dashboard?' + extra)) return;
              act(e.currentTarget, async () => {
                await post('/runs/' + id + '/delete');
                codes.delete(id);
                chats.delete(id);
                await load();
                go({name: 'models'});
              });
            }})].filter(Boolean));
        connectCard(connect, run);
        dataCard(data, run);
        furtherCard(further, run, now.growth || []);
      }
      progress.replaceChildren(...progressParts(run, now.metrics));
      drawChart(chartCard, now.metrics);
      if (now.samples.length !== sampleCount) {
        sampleCount = now.samples.length;
        drawSamples(samples, run, now.samples);
      }
      logs.hidden = !now.logs.length;
      const text = now.logs.map((l) => new Date(l.at).toLocaleTimeString() + '  ' + l.text).join('\n');
      if (text !== log.textContent) {
        const atEnd = log.scrollTop + log.clientHeight >= log.scrollHeight - 20;
        log.textContent = text;
        if (atEnd) log.scrollTop = log.scrollHeight;
      }
      chatCard.sync(run, now.chatOpen);
    }
    const fetchRun = async () => update(await request('/runs/' + id));
    refreshers.push(fetchRun);
    fetchRun().catch((e) => say(e.message, 'error'));
    return [
      el('div', {}, el('button', {type: 'button', class: 'lab-link', text: 'Back to all models', onclick: () => go({name: 'models'})})),
      el('div', {class: 'card'}, el('div', {class: 'lab-bar', style: 'margin-bottom:4px'},
        el('h3', {text: summary.config.name}), head), about, progress),
      data, connect, further, chartCard, samples, chatCard.node, settings(summary), logs,
    ];
  }

  function progressParts(run, metrics) {
    if (run.status === 'waiting') return [];
    const parts = [];
    if (run.error) parts.push(el('p', {class: 'lab-note', 'data-kind': 'error', text: run.error}));
    if (run.status === 'lost') {
      parts.push(el('p', {class: 'lab-note', text: 'Colab stopped reporting. Run the notebook again: it carries on from the last checkpoint'
        + (run.info.checkpointStep ? ', step ' + number.format(run.info.checkpointStep) + '.' : '.')}));
    }
    const train = metrics.filter((m) => m.loss !== undefined);
    const checks = metrics.filter((m) => m.valLoss !== undefined);
    const last = train[train.length - 1];
    if (run.totalSteps) {
      const share = run.status === 'done' ? 100 : Math.min(100, run.step * 100 / run.totalSteps);
      parts.push(el('div', {class: 'lab-progress', role: 'progressbar', 'aria-label': 'Training progress',
        'aria-valuenow': Math.round(share), 'aria-valuemin': 0, 'aria-valuemax': 100, style: 'margin-top:10px'},
      el('i', {style: 'width:' + share + '%'})));
    }
    const facts = [];
    if (run.totalSteps) facts.push(['Step', number.format(run.step) + ' of ' + number.format(run.totalSteps)]);
    if (run.status === 'training') {
      const left = timeLeft(run);
      if (left) facts.push(['Time left', left]);
    }
    if (last) facts.push(['Training loss', last.loss.toFixed(3)]);
    if (checks.length) facts.push(['Validation loss', checks[checks.length - 1].valLoss.toFixed(3)]);
    if (last && last.tokensPerSecond && run.status === 'training') facts.push(['Speed', number.format(last.tokensPerSecond) + ' tokens/s']);
    if (run.info.taughtPercent !== undefined) facts.push(['Teacher odds used', run.info.taughtPercent + '%']);
    if (run.info.gpu) facts.push(['Hardware', run.info.gpu]);
    if (facts.length) {
      parts.push(el('dl', {class: 'lab-facts'}, facts.map(([k, v]) => el('div', {}, el('dt', {text: k}), el('dd', {text: v})))));
    }
    if (run.info.repo) {
      parts.push(el('p', {style: 'margin:16px 0 0'}, el('a', {class: 'lab-link', target: '_blank', rel: 'noopener noreferrer',
        href: 'https://huggingface.co/' + run.info.repo, text: 'Open ' + run.info.repo + ' on Hugging Face'})));
    }
    return parts;
  }

  // Steps per second as this page has watched them go by, so a resumed run
  // isn't judged by the hours it was switched off.
  const pace = new Map();
  function timeLeft(run) {
    const now = Date.now();
    const first = pace.get(run.id);
    if (!first || run.step < first.step) {
      pace.set(run.id, {step: run.step, at: now});
      return '';
    }
    const done = run.step - first.step;
    if (done < 2) return '';
    return duration((run.totalSteps - run.step) * (now - first.at) / done / 1000);
  }

  function connectCard(card, run) {
    card.hidden = working.has(run.status);
    if (card.hidden) {
      codes.delete(run.id);
      return;
    }
    const titles = {waiting: 'Start training in Colab', done: 'Open it again in Colab'};
    const intro = {
      waiting: run.trained ? 'Run the notebook again to start the next training.' : 'The run code lets one notebook work on this model. It is shown once and works for 14 days.',
      done: 'The model is trained. Run the notebook again to open the test chat.',
    };
    const code = codes.get(run.id);
    const note = el('p', {class: 'lab-note', role: 'status'});
    const body = [];
    if (!code) {
      body.push(el('button', {type: 'button', class: 'btn btn-primary', text: 'Get a run code',
        onclick: (e) => act(e.currentTarget, async () => {
          codes.set(run.id, (await post('/runs/' + run.id + '/code')).code);
          connectCard(card, run);
        }, note)}), note);
    } else {
      const copy = el('button', {type: 'button', class: 'btn btn-primary', text: 'Copy', onclick: async () => {
        try {
          await navigator.clipboard.writeText(code);
          copy.textContent = 'Copied';
        } catch (_) {
          copy.textContent = 'Select and copy it';
        }
        setTimeout(() => { copy.textContent = 'Copy'; }, 2500);
      }});
      const server = state.server !== notebookServer;
      body.push(el('div', {class: 'lab-code'}, el('code', {text: code}), copy),
        el('ol', {class: 'lab-steps'},
          el('li', {}, el('a', {href: state.notebookUrl, target: '_blank', rel: 'noopener noreferrer', text: 'Open the notebook in Colab'}),
            ' and choose a GPU under Runtime, Change runtime type. The free T4 is enough.'),
          el('li', {}, 'In Colab, click the key icon and add a secret named HF_TOKEN: a ',
            el('a', {href: 'https://huggingface.co/settings/tokens', target: '_blank', rel: 'noopener noreferrer', text: 'Hugging Face token'}),
            ' with write access. You do this once.'),
          el('li', {text: 'Paste the run code' + (server ? ', set SERVER to ' + state.server : '') + ' and choose Runtime, Run all. Keep the Colab tab open.'})),
        el('button', {type: 'button', class: 'lab-link', text: 'Download the notebook with the code filled in',
          onclick: (e) => act(e.currentTarget, () => download(code), note)}), note);
    }
    card.replaceChildren(el('h3', {text: titles[run.status] || 'Carry on in Colab'}),
      el('p', {class: 'muted', text: intro[run.status] || 'Training carries on from the last checkpoint.'}), ...body);
  }

  async function download(code) {
    const notebook = await request('/notebook');
    for (const cell of notebook.cells) {
      cell.source = cell.source.map((line) => line
        .replace('RUN_CODE = ""', 'RUN_CODE = ' + JSON.stringify(code))
        .replace(JSON.stringify(notebookServer), JSON.stringify(state.server)));
    }
    const url = URL.createObjectURL(new Blob([JSON.stringify(notebook, null, 1)], {type: 'application/x-ipynb+json'}));
    el('a', {href: url, download: 'luma_ai_lab.ipynb'}).click();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
  }

  // Until a model has trained a step its data can still be swapped, so one
  // that failed on a bad dataset doesn't have to be set up again.
  function dataCard(card, run) {
    card.hidden = working.has(run.status) || run.status === 'done' || run.step > 0 || !!run.trained;
    if (card.hidden) return;
    const picks = dataChoices(new Set(run.datasetIds), run.config.senses);
    const note = el('p', {class: 'lab-note', role: 'status'});
    const save = el('button', {type: 'submit', class: 'btn btn-ghost', text: 'Save data'});
    const form = el('form', {class: 'lab-form', onsubmit: (event) => {
      event.preventDefault();
      act(save, async () => {
        await post('/runs/' + run.id + '/datasets', {senses: picks.senses(), datasetIds: await picks.ids()});
        await load();
        go({name: 'run', id: run.id});
        say(run.status === 'waiting' ? 'Data saved.'
          : 'Data saved. In Colab, choose Runtime, Run all to try again.', 'success');
      }, note);
    }}, picks, note, el('div', {}, save));
    card.replaceChildren(el('h3', {style: 'margin-bottom:14px', text: 'Data'}),
      run.status === 'failed'
        ? el('p', {class: 'lab-hint', style: 'margin-bottom:14px', text: 'If a dataset caused the problem, untick it here and try again.'}) : '',
      form);
  }

  // The same model again, on other data and, when it was made from scratch,
  // with more parameters.
  function furtherCard(card, run, growth) {
    const next = !!run.trained;
    card.hidden = working.has(run.status) || !(next || (run.status === 'done' && run.info.repo));
    if (card.hidden) return;
    const scratch = run.config.kind === 'scratch';
    const was = next ? run.trained : run;
    const note = el('p', {class: 'lab-note', role: 'status'});
    const reload = async () => {
      await load();
      go({name: 'run', id: run.id});
    };
    const open = el('button', {type: 'button', class: 'btn btn-ghost', text: next ? 'Change it' : 'Train further',
      onclick: () => {
        editor.hidden = false;
        actions.hidden = true;
        picks.querySelector('input:not(:disabled),button').focus();
      }});
    const cancel = next ? el('button', {type: 'button', class: 'btn btn-danger', text: 'Cancel this training', onclick: () => {
      if (run.step && !confirm('Throw away the new training of "' + run.config.name + '"? The model goes back to how it was before.')) return;
      act(cancel, async () => {
        await post('/runs/' + run.id + '/further-cancel');
        await reload();
        say('Cancelled. The model is as it was.', 'success');
      }, note);
    }}) : null;
    const actions = el('div', {class: 'lab-actions'}, next && run.step ? null : open, cancel);
    const picks = dataChoices(new Set(next ? run.datasetIds : []), run.config.senses, was.config.senses, true);
    const adder = datasetAdder(picks.add);
    const current = was.info.params || (scratch ? was.config.shape.params : 0);
    const sizes = scratch && growth.length ? el('fieldset', {class: 'lab-fieldset'},
      el('legend', {class: 'lab-legend', text: 'Parameters'}),
      el('div', {class: 'lab-choices two'},
        choice('radio', 'lab-grow', '', 'Keep its size', '', params(current), !run.config.grownFrom || !next),
        growth.map((s) => choice('radio', 'lab-grow', s.id, 'Grow to ' + params(s.params), s.layers + ' layers, ' + s.width + ' wide', '',
          next && !!run.config.grownFrom && run.config.shape.id === s.id))),
      el('p', {class: 'lab-hint', text: 'It keeps what it learned and gets room to learn more. A bigger model needs more data and more steps, and every step takes longer. From about 0.9B a free T4 trains a few layers at a time.'})) : null;
    const amount = scratch ? numeric(run.config.maxSteps, 100, 200000) : numeric(run.config.epochs, 0.1, 20, 0.1);
    const save = el('button', {type: 'submit', class: 'btn btn-primary', text: 'Save'});
    const form = el('form', {class: 'lab-form', novalidate: true, onsubmit: (event) => {
      event.preventDefault();
      const size = sizes ? sizes.querySelector('input:checked').value : '';
      // An adapter only fits the exact model it was trained on.
      const built = state.runs.filter((r) => r.config.baseModel === run.info.repo && r.info.params > 4e8)
        .map((r) => '"' + r.config.name + '"');
      if (size && built.length && !confirm(built.join(', ') + ' was fine-tuned from this model and stops working when it grows. Continue?')) return;
      act(save, async () => {
        await post('/runs/' + run.id + '/further', {
          senses: picks.senses(), datasetIds: await picks.ids(),
          size, [scratch ? 'maxSteps' : 'epochs']: amount.valueAsNumber});
        await reload();
        say('Saved. Run the notebook in Colab to start.', 'success');
      }, note);
    }}, el('p', {class: 'lab-hint', text: 'A model slowly forgets what it no longer sees. Tick its earlier data as well to prevent that.'}), sizes,
    field(scratch ? 'Training steps' : 'Passes over the data', amount, scratch ? 'Each step reads 64 pieces of text.' : ''),
    el('div', {class: 'lab-actions'}, save, el('button', {type: 'button', class: 'btn btn-ghost', text: 'Back', onclick: () => {
      editor.hidden = true;
      actions.hidden = false;
      open.focus();
    }})));
    // The adder has forms of its own, so it can't be inside this one.
    const editor = el('div', {class: 'lab-form', hidden: true}, picks, adder, form);
    const names = run.datasetIds.map((id) => (state.datasets.find((d) => d.id === id) || {name: 'deleted dataset'}).name);
    const gained = (run.config.senses || []).filter((s) => !(was.config.senses || []).includes(s));
    card.replaceChildren(el('h3', {text: next ? 'Next training' : 'Train it further'}),
      el('p', {class: 'muted', text: next
        ? 'Learns from ' + names.join(', ') + (gained.length ? ', and to take in ' + named(gained) : '') + (run.config.grownFrom ? ', and grows from ' + params(run.config.grownFrom) + ' to ' + params(run.config.shape.params) + ' parameters' : '')
          + '. The model you already trained stays on Hugging Face until this is done.'
        : 'Teach the same model other datasets' + ((was.config.senses || []).length < 2 ? ', or to take in images and audio.' : '.')
          + (scratch && growth.length ? ' It can also get more parameters each time, up to 3B.' : '')}),
      actions, editor, note);
  }

  const isAdded = (p) => state.datasets.some((mine) => mine.hubId === p.id && (!p.config || mine.hubConfig === p.config));
  async function addPicked(p) {
    const {dataset} = await post('/datasets/hub', {hubId: p.id, hubConfig: p.config, hubSplit: p.split, name: p.name,
      maxExamples: p.limit, senses: p.senses});
    state.datasets.unshift(dataset);
    return dataset.id;
  }

  // What the model takes in, and the datasets to learn that from. The
  // recommended ones are only added once the form is sent. `on` are the
  // senses that start switched on, `known` those the model already has.
  // With `adds`, the form has a datasetAdder that hands new ones to `add`.
  function dataChoices(chosen, on, known, adds) {
    on = on || [];
    known = known || [];
    const about = {
      image: ['PNG images', 'JPG and WebP work too.'],
      audio: ['Audio', 'Up to 30 seconds at a time.'],
    };
    const own = (d) => choice('checkbox', 'lab-data', d.id, d.name, d.kind === 'hub' ? 'Hugging Face: ' + d.hubId
      : d.teacher ? teacherLine(d) : '', amount(d), chosen.has(d.id));
    const offerId = (p) => 'picked:' + state.pickedDatasets.indexOf(p);
    const offer = (p) => choice('checkbox', 'lab-data', offerId(p), p.name,
      p.about + ' Licence: ' + p.license + '.', amount({kind: 'hub', maxExamples: p.limit}), chosen.has(offerId(p)));
    function fill(box) {
      const sense = box.dataset.sense || '';
      const fits = (d) => sense ? (d.senses || []).includes(sense) : !(d.senses || []).length;
      const mine = state.datasets.filter(fits);
      const offers = state.pickedDatasets.filter((p) => fits(p) && !isAdded(p));
      box.replaceChildren(...[el('h4', {text: {image: 'Images', audio: 'Audio'}[sense] || 'Text'}),
        mine.length ? el('div', {class: 'lab-choices'}, mine.map(own)) : null,
        offers.length ? el('details', {open: !mine.length || offers.some((p) => chosen.has(offerId(p)))}, el('summary', {text: 'Recommended'}),
          el('div', {class: 'lab-choices'}, offers.map(offer))) : null].filter(Boolean));
      return box;
    }
    const groups = ['', 'image', 'audio'].map((sense) => fill(el('div',
      {class: 'lab-group', hidden: !!sense && !on.includes(sense), 'data-sense': sense})));
    const inputs = el('fieldset', {class: 'lab-fieldset'},
      el('legend', {class: 'lab-legend', text: 'Input'}),
      el('div', {class: 'lab-choices three'},
        choice('checkbox', 'lab-sense', '', 'Text', 'Always on.', '', true),
        Object.entries(about).map(([sense, [title, detail]]) =>
          choice('checkbox', 'lab-sense', sense, title, known.includes(sense) ? 'Your model can already do this.' : detail, '',
            on.includes(sense) || known.includes(sense), (event) => {
              const box = groups.find((g) => g.dataset.sense === sense);
              box.hidden = !event.target.checked;
              // One to start with, so switching it on is enough.
              const first = box.querySelector('input');
              if (!box.hidden && first && !box.querySelector('input:checked')) first.checked = true;
            }))),
      el('p', {class: 'lab-hint', text: 'What you can give the model. It always answers in text. It learns to use images and audio from the datasets you pick for them below.'}));
    for (const input of inputs.querySelectorAll('input')) {
      input.disabled = !input.value || known.includes(input.value);
    }
    const node = el('div', {class: 'lab-data'}, inputs,
      el('fieldset', {class: 'lab-fieldset'}, el('legend', {class: 'lab-legend', text: 'Learn from'}), groups,
        el('div', {class: 'lab-actions', style: 'gap:4px 18px'},
          adds ? null : el('button', {type: 'button', class: 'lab-link', text: 'Find more datasets', onclick: () => go({name: 'datasets'})}),
          el('button', {type: 'button', class: 'lab-link', text: 'Learn from a bigger model', onclick: () => go({name: 'teach'})}))));
    node.senses = () => Array.from(inputs.querySelectorAll('input:checked'), (i) => i.value).filter(Boolean);
    node.chosen = () => groups.filter((g) => !g.hidden).flatMap((g) => Array.from(g.querySelectorAll('input:checked')));
    node.add = (dataset) => {
      chosen = new Set(node.chosen().map((i) => i.value)).add(dataset.id);
      const senses = dataset.senses || [];
      for (const input of inputs.querySelectorAll('input')) {
        if (senses.includes(input.value)) input.checked = true;
      }
      for (const box of groups) {
        fill(box);
        if (senses.includes(box.dataset.sense)) box.hidden = false;
      }
    };
    node.ids = async () => {
      const ids = new Set();
      for (const input of node.chosen()) {
        if (input.value.startsWith('picked:')) input.value = await addPicked(state.pickedDatasets[Number(input.value.slice(7))]);
        ids.add(input.value);
      }
      return Array.from(ids);
    };
    return node;
  }

  function settings(run) {
    const c = run.config;
    const names = run.datasetIds.map((id) => (state.datasets.find((d) => d.id === id) || {name: 'deleted dataset'}).name);
    const rows = [['Data', names.join(', ')], ['Input', ['text', ...(c.senses || []).map((s) => senseNames[s])].join(', ')]];
    (c.history || []).forEach((h, i) => rows.push(['Training ' + (i + 1),
      [h.data.join(', ') || 'deleted dataset', h.params ? params(h.params) + ' parameters' : '',
        h.maxSteps ? number.format(h.maxSteps) + ' steps' : h.epochs + ' passes'].filter(Boolean).join(', ')]));
    if (c.systemPrompt) rows.push(['Personality', c.systemPrompt]);
    if (c.kind === 'finetune') rows.push(['Passes over the data', c.epochs], ['Adapter rank', c.loraRank]);
    else rows.push(['Size', c.shape.label + ', ' + c.shape.layers + ' layers']);
    rows.push(['Context length', number.format(c.contextLength) + ' tokens'],
      ['Learning rate', c.learningRate === null ? 'Automatic' : c.learningRate],
      ['Minutes per session', c.maxMinutes], ['Hugging Face repo', c.repoName]);
    return el('div', {class: 'card'}, el('details', {style: 'border:0;padding:0'}, el('summary', {text: 'Settings'}),
      el('dl', {class: 'lab-grid', style: 'margin-bottom:0'}, rows.map(([k, v]) => el('div', {},
        el('dt', {class: 'lab-mini', text: k}), el('dd', {class: 'lab-text', style: 'margin:2px 0 0', text: String(v)}))))));
  }

  function drawSamples(card, run, samples) {
    card.hidden = !samples.length;
    if (card.hidden) return;
    const byPrompt = new Map();
    for (const s of samples) {
      const entry = byPrompt.get(s.prompt) || {};
      entry[s.label] = s;
      byPrompt.set(s.prompt, entry);
    }
    card.replaceChildren(el('h3', {text: 'Test prompts'}), ...Array.from(byPrompt, ([prompt, s]) => {
      const now = s.after || s.during;
      const sides = [];
      if (s.before) sides.push(['Before training', s.before.text]);
      if (now) sides.push([s.after ? 'After training' : 'At step ' + number.format(now.step), now.text]);
      return el('div', {class: 'lab-sample'}, el('h4', {text: prompt}),
        el('div', {class: 'lab-pair' + (sides.length < 2 ? ' one' : '')}, sides.map(([title, text]) =>
          el('div', {}, el('h5', {text: title}), el('p', {class: 'lab-text', text: text || '(no answer)'})))));
    }));
  }

  function drawChart(card, metrics) {
    const train = metrics.filter((m) => m.loss !== undefined).map((m) => [m.step, m.loss]);
    const val = metrics.filter((m) => m.valLoss !== undefined).map((m) => [m.step, m.valLoss]);
    card.hidden = train.length < 2;
    if (card.hidden) return;
    if (!card.firstChild) {
      card.append(el('div', {class: 'lab-bar'}, el('h3', {text: 'Loss'}), el('div', {class: 'lab-legend-row'},
        el('span', {}, el('i'), 'Training'), el('span', {}, el('i', {class: 'val'}), 'Validation'))),
      el('p', {class: 'muted', text: 'Lower is better. If validation climbs while training keeps falling, the model is memorising: use fewer passes or more data.'}),
      el('div', {class: 'lab-chart'}));
    }
    const box = card.querySelector('.lab-chart');
    if (box.matches(':hover')) return;
    const width = Math.max(280, box.clientWidth || 800);
    const height = 240, left = 44, right = 12, top = 8, bottom = 24;
    const all = train.concat(val);
    const maxX = Math.max(...all.map((p) => p[0]));
    const minX = Math.min(...all.map((p) => p[0]));
    let minY = Math.min(...all.map((p) => p[1]));
    let maxY = Math.max(...all.map((p) => p[1]));
    const pad = (maxY - minY) * 0.08 || 0.1;
    minY = Math.max(0, minY - pad);
    maxY += pad;
    const x = (s) => left + (s - minX) / Math.max(1, maxX - minX) * (width - left - right);
    const y = (v) => top + (maxY - v) / (maxY - minY) * (height - top - bottom);
    const path = (points) => points.map((p, i) => (i ? 'L' : 'M') + x(p[0]).toFixed(1) + ' ' + y(p[1]).toFixed(1)).join('');
    const svg = el('svg', {viewBox: '0 0 ' + width + ' ' + height, role: 'img',
      'aria-label': 'Training loss went from ' + train[0][1].toFixed(2) + ' to ' + train[train.length - 1][1].toFixed(2)});
    for (let i = 0; i <= 4; i++) {
      const value = minY + (maxY - minY) * i / 4;
      svg.append(el('line', {class: 'grid', x1: left, x2: width - right, y1: y(value), y2: y(value)}),
        el('text', {class: 'tick', x: left - 8, y: y(value) + 4, 'text-anchor': 'end', text: value.toFixed(2)}));
    }
    for (const [step, anchor] of [[minX, 'start'], [maxX, 'end']]) {
      svg.append(el('text', {class: 'tick', x: x(step), y: height - 4, 'text-anchor': anchor, text: 'Step ' + number.format(step)}));
    }
    svg.append(el('path', {class: 'line train', d: path(train)}));
    if (val.length > 1) svg.append(el('path', {class: 'line val', d: path(val)}));
    val.forEach((p) => svg.append(el('circle', {class: 'dot-val', cx: x(p[0]), cy: y(p[1]), r: 4})));
    const cross = el('line', {class: 'cross', y1: top, y2: height - bottom, visibility: 'hidden'});
    const dot = el('circle', {class: 'dot-train', r: 4, visibility: 'hidden'});
    svg.append(cross, dot);
    const tip = el('div', {class: 'lab-tip', hidden: true});
    const nearest = (points, step) => points.reduce((best, p) => Math.abs(p[0] - step) < Math.abs(best[0] - step) ? p : best);
    svg.addEventListener('pointermove', (event) => {
      const rect = svg.getBoundingClientRect();
      const at = minX + ((event.clientX - rect.left) * width / rect.width - left) / (width - left - right) * (maxX - minX);
      const point = nearest(train, at);
      const lines = ['Step ' + number.format(point[0]), 'Training ' + point[1].toFixed(3)];
      if (val.length) {
        const check = nearest(val, point[0]);
        lines.push('Validation ' + check[1].toFixed(3) + (check[0] === point[0] ? '' : ' (step ' + number.format(check[0]) + ')'));
      }
      tip.replaceChildren(...lines.map((t) => el('div', {text: t})));
      tip.hidden = false;
      for (const mark of [cross, dot]) mark.setAttribute('visibility', 'visible');
      cross.setAttribute('x1', x(point[0]));
      cross.setAttribute('x2', x(point[0]));
      dot.setAttribute('cx', x(point[0]));
      dot.setAttribute('cy', y(point[1]));
      const spot = x(point[0]) * rect.width / width;
      tip.style.left = (spot + tip.offsetWidth + 24 > rect.width ? spot - tip.offsetWidth - 12 : spot + 12) + 'px';
    });
    svg.addEventListener('pointerleave', () => {
      tip.hidden = true;
      for (const mark of [cross, dot]) mark.setAttribute('visibility', 'hidden');
    });
    box.replaceChildren(svg, tip);
  }

  // ---- test chat

  function asDataUrl(blob) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result);
      reader.onerror = () => reject(new Error('The file could not be read.'));
      reader.readAsDataURL(blob);
    });
  }
  // The model sees images at 256 pixels, so more than this is never used.
  async function smallImage(file) {
    let picture;
    try { picture = await createImageBitmap(file); } catch (_) { throw new Error('That image can’t be opened. Use a PNG, JPG or WebP file.'); }
    const scale = Math.min(1, 512 / Math.max(picture.width, picture.height));
    const canvas = el('canvas', {width: Math.max(1, Math.round(picture.width * scale)), height: Math.max(1, Math.round(picture.height * scale))});
    canvas.getContext('2d').drawImage(picture, 0, 0, canvas.width, canvas.height);
    return canvas.toDataURL('image/png');
  }
  // Any audio the browser can play, as a WAV the trainer can always read.
  async function smallAudio(file) {
    const rate = 16000;
    const player = new AudioContext();
    let sound;
    try {
      sound = await player.decodeAudioData(await file.arrayBuffer());
    } catch (_) {
      throw new Error('That audio can’t be opened. Try a WAV or MP3 file.');
    } finally {
      player.close();
    }
    const mono = new OfflineAudioContext(1, Math.max(1, Math.ceil(Math.min(30, sound.duration) * rate)), rate);
    const source = mono.createBufferSource();
    source.buffer = sound;
    source.connect(mono.destination);
    source.start();
    const samples = (await mono.startRendering()).getChannelData(0);
    const wav = new DataView(new ArrayBuffer(44 + samples.length * 2));
    const word = (at, text) => Array.from(text).forEach((c, i) => wav.setUint8(at + i, c.charCodeAt(0)));
    word(0, 'RIFF'); wav.setUint32(4, 36 + samples.length * 2, true); word(8, 'WAVEfmt ');
    wav.setUint32(16, 16, true); wav.setUint16(20, 1, true); wav.setUint16(22, 1, true);
    wav.setUint32(24, rate, true); wav.setUint32(28, rate * 2, true); wav.setUint16(32, 2, true); wav.setUint16(34, 16, true);
    word(36, 'data'); wav.setUint32(40, samples.length * 2, true);
    samples.forEach((s, i) => wav.setInt16(44 + i * 2, Math.max(-1, Math.min(1, s)) * 32767, true));
    return {url: await asDataUrl(new Blob([wav], {type: 'audio/wav'})), cut: sound.duration > 30};
  }
  const showMedia = (media) => el('div', {class: 'lab-media'}, media.map((m) => m.kind === 'image'
    ? el('img', {src: m.url, alt: m.name || 'Image', loading: 'lazy'})
    : el('audio', {src: m.url, controls: true, preload: 'none', 'aria-label': m.name || 'Audio'})));

  function chatPanel(run) {
    const id = run.id;
    const chat = chats.get(id) || {turns: [], busy: false};
    chats.set(id, chat);
    const log = el('div', {class: 'lab-chat-log'});
    const input = el('textarea', {id: 'lab-chat-input', rows: 2, maxlength: 20000, placeholder: 'Ask your model something'});
    const compare = el('input', {type: 'checkbox', id: 'lab-chat-compare'});
    const send = el('button', {type: 'submit', class: 'btn btn-primary', text: 'Send'});
    const stop = el('button', {type: 'button', class: 'btn btn-ghost', text: 'Stop', hidden: true, onclick: () =>
      post('/runs/' + id + '/chat-cancel', {ids: chat.waiting || []}).catch(() => {})});
    const clear = el('button', {type: 'button', class: 'btn btn-ghost', text: 'Clear', onclick: () => {
      chat.turns = [];
      paint();
    }});
    const note = el('p', {class: 'lab-note', role: 'status'});
    const tune = run.config.kind === 'finetune';
    const senses = run.config.senses || [];
    let attached = [];
    const tray = el('div', {class: 'lab-media', style: 'margin:0', hidden: true});
    function paintTray() {
      tray.hidden = !attached.length;
      // The original model has nothing to look or listen with.
      compare.disabled = attached.length > 0;
      tray.replaceChildren(...attached.map((m) => el('div', {class: 'lab-attached'}, showMedia([m]).firstChild,
        el('button', {type: 'button', class: 'lab-link', text: 'Remove', 'aria-label': 'Remove ' + m.name, onclick: () => {
          attached = attached.filter((other) => other !== m);
          paintTray();
        }}))));
    }
    const attach = senses.map((kind) => {
      const file = el('input', {type: 'file', hidden: true, accept: kind === 'image' ? 'image/png,image/jpeg,image/webp' : 'audio/*'});
      const button = el('button', {type: 'button', class: 'btn btn-ghost', text: kind === 'image' ? 'Add image' : 'Add audio', onclick: () => file.click()});
      file.addEventListener('change', () => {
        const picked = file.files[0];
        file.value = '';
        if (!picked) return;
        act(button, async (tell) => {
          if (attached.length >= 4) throw new Error('Four files is the most for one question.');
          const made = kind === 'image' ? {url: await smallImage(picked)} : await smallAudio(picked);
          attached.push({kind, url: made.url, name: picked.name});
          paintTray();
          if (made.cut) tell('The model hears the first 30 seconds.');
        }, note);
      });
      return [button, file];
    });
    const closed = el('p', {class: 'muted', style: 'margin:0', text: 'The test chat opens when Colab has finished training, and stays open until it goes quiet.'});
    const form = el('form', {class: 'lab-chat-form', onsubmit: (event) => {
      event.preventDefault();
      const text = input.value.trim();
      if (!(text || attached.length) || chat.busy) return;
      const media = attached;
      input.value = '';
      attached = [];
      paintTray();
      ask(text, tune && compare.checked && !media.length, media);
    }},
    el('label', {for: 'lab-chat-input', class: 'lab-legend', text: 'Message'}), input, tray,
    el('div', {class: 'lab-bar', style: 'margin:0'},
      tune ? el('label', {class: 'lab-check'}, compare, 'Also ask the original model') : el('span'),
      el('div', {class: 'lab-actions'}, attach.flat(), clear, stop, send)));
    input.addEventListener('keydown', (event) => {
      if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
        event.preventDefault();
        form.requestSubmit();
      }
    });
    const node = el('div', {class: 'card'}, el('h3', {text: 'Test chat'}), closed, log, form, note);

    function paint() {
      const atEnd = log.scrollTop + log.clientHeight >= log.scrollHeight - 30;
      log.replaceChildren(...chat.turns.map((turn) => el('div', {}, turn.media.length ? showMedia(turn.media) : null,
        turn.ask ? el('p', {class: 'lab-ask', text: turn.ask}) : null,
        el('div', {class: 'lab-pair' + (turn.answers.length < 2 ? ' one' : '')}, turn.answers.map((answer, i) => {
          const speed = answer.done && answer.tokens && answer.seconds
            ? ', ' + (answer.tokens / answer.seconds).toFixed(1) + ' tokens/s' : '';
          return el('div', {},
            el('h5', {text: (i ? 'Original model' : run.config.name) + speed}),
            el('p', {class: 'lab-text', text: answer.text || (answer.done ? (answer.error ? '' : '(no answer)') : 'Thinking…')}),
            answer.error ? el('p', {class: 'lab-note', 'data-kind': 'error', text: answer.error}) : null);
        })))));
      send.disabled = chat.busy;
      stop.hidden = !chat.busy;
      clear.hidden = chat.busy || !chat.turns.length;
      if (atEnd) log.scrollTop = log.scrollHeight;
    }
    chat.paint = paint;

    async function ask(text, both, media) {
      const files = (list) => list.map((m) => ({kind: m.kind, data: m.url.slice(m.url.indexOf(',') + 1)}));
      // Files go along again with every question, so only the latest ones do.
      const history = chat.turns.filter((t) => t.answers[0].text && !t.answers[0].error).slice(-10)
        .map((t, i, all) => ({...t, media: i >= all.length - 1 ? t.media : []})).filter((t) => t.ask || t.media.length)
        .flatMap((t) => [{role: 'user', content: t.ask, media: files(t.media)}, {role: 'assistant', content: t.answers[0].text}]);
      const turn = {ask: text, media, answers: both ? [{text: ''}, {text: ''}] : [{text: ''}]};
      chat.turns.push(turn);
      chat.busy = true;
      note.textContent = '';
      chat.paint();
      log.scrollTop = log.scrollHeight;
      try {
        const {ids} = await post('/runs/' + id + '/chat',
          {messages: [...history, {role: 'user', content: text, media: files(media)}], compare: both});
        chat.waiting = ids;
        let misses = 0;
        for (let i = 0; i < ids.length;) {
          await new Promise((resolve) => setTimeout(resolve, 1000));
          try {
            turn.answers[i] = await request('/runs/' + id + '/chat/' + ids[i]);
            misses = 0;
          } catch (error) {
            if (++misses > 5) throw error;
            continue;
          }
          if (turn.answers[i].done) i++;
          else if (!(await stillOpen(i, ids))) throw new Error('Colab stopped answering.');
          chat.paint();
        }
      } catch (error) {
        turn.answers = turn.answers.map((a) => a.done ? a : {...a, done: true, error: error.message});
      } finally {
        chat.busy = false;
        chat.waiting = [];
        chat.paint();
      }
    }
    let checks = 0;
    async function stillOpen() {
      if (++checks % 15) return true;
      return (await request('/runs/' + id)).chatOpen;
    }

    paint();
    return {node, sync(current, open) {
      node.hidden = current.status !== 'done' && !chat.turns.length;
      closed.hidden = open;
      form.hidden = !open && !chat.busy;
      if (!open && current.status === 'done') {
        closed.textContent = 'No Colab session is open. Get a run code and run the notebook again to chat.';
      }
    }};
  }

  // ---- datasets

  function amount(d) {
    if (d.kind === 'hub') return d.maxExamples ? 'first ' + number.format(d.maxExamples) : 'all rows';
    return number.format(d.examples) + (d.examples === 1 ? ' example' : ' examples');
  }

  const teaching = (d) => !!d.teacher && ['reading', 'asking'].includes(d.teacher.status);
  const money = new Intl.NumberFormat('en', {minimumFractionDigits: 2, maximumFractionDigits: 4});
  const dollars = (n) => '$' + (n < 0.1 ? money.format(n) : n.toFixed(2));
  function teacherLine(d) {
    const t = d.teacher;
    return 'Taught by ' + t.model + ({
      reading: ', reading the questions', asking: ', ' + number.format(t.asked) + ' of ' + number.format(t.total) + ' asked',
      stopped: ', not finished', failed: ', not finished',
    }[t.status] || '');
  }

  function deleteDataset(d, button) {
    const users = state.runs.filter((r) => r.datasetIds.includes(d.id) && r.status !== 'done');
    const cutOff = users.filter((r) => r.step > 0).map((r) => '"' + r.config.name + '"');
    const untrained = users.filter((r) => r.step === 0).map((r) => '"' + r.config.name + '"');
    const warnings = [];
    if (untrained.length) warnings.push('It is also taken out of ' + untrained.join(', ') + '.');
    if (cutOff.length) warnings.push(cutOff.join(', ') + ' stopped halfway and cannot be trained further without it.');
    if (!confirm(['Delete the dataset "' + d.name + '"? This cannot be undone.', ...warnings].join('\n\n'))) return;
    act(button, async () => {
      await post('/datasets/' + d.id + '/delete');
      await load();
      go({name: 'datasets'});
      say('Deleted "' + d.name + '".', 'success');
    });
  }

  function uploadForm(done) {
    const file = el('input', {type: 'file', accept: '.jsonl,.ndjson,.json,.csv,.txt,.md', required: true});
    const note = el('p', {class: 'lab-note', role: 'status'});
    const button = el('button', {type: 'submit', class: 'btn btn-ghost', text: 'Upload'});
    return el('form', {class: 'lab-form', onsubmit: (event) => {
      event.preventDefault();
      const picked = file.files[0];
      if (!picked) return;
      act(button, async (tell) => {
        if (picked.size > 25 * 1024 * 1024) throw new Error('The file is over 25 MB. Split it.');
        tell('Uploading…');
        const added = await request('/datasets/upload?' + new URLSearchParams({
          name: picked.name.replace(/\.[^.]+$/, ''), file: picked.name,
        }), {method: 'POST', headers: {'Content-Type': 'application/octet-stream'}, body: picked});
        await load();
        file.value = '';
        tell('');
        done(added.dataset, 'Added ' + number.format(added.dataset.examples) + ' examples.'
          + (added.skipped ? ' Skipped ' + number.format(added.skipped) + ' rows without a question and answer.' : ''));
      }, note);
    }}, field('File', file, 'JSONL, JSON or CSV with prompt and response columns, a messages list, or a text column. Or a plain .txt or .md file. Up to 25 MB.'),
    note, el('div', {}, button));
  }

  // Adds datasets without leaving the form they are for. `added` gets each
  // new one.
  function datasetAdder(added) {
    const note = el('p', {class: 'lab-note', role: 'status'});
    const done = (dataset, message) => {
      added(dataset);
      note.textContent = message + ' It is ticked above.';
      note.dataset.kind = 'success';
    };
    const body = el('div', {class: 'lab-data', style: 'margin-top:14px'});
    return el('details', {ontoggle: () => {
      if (body.childNodes.length) return;
      // The recommended ones are already in the list above.
      if (browse.topic === 'picked') browse.topic = 'all';
      body.append(note, el('div', {}, el('h4', {style: 'margin-bottom:10px', text: 'From Hugging Face'}), datasetBrowser(done)),
        el('div', {}, el('h4', {style: 'margin-bottom:10px', text: 'From a file'}), uploadForm(done)));
    }}, el('summary', {text: 'Add a new dataset'}), body);
  }

  function datasets() {
    const rows = () => state.datasets.map((d) =>
      el('li', {class: 'lab-item'}, el('button', {type: 'button', class: 'lab-row lab-row-data', onclick: () => go({name: 'dataset', id: d.id, offset: 0})},
        el('span', {}, el('strong', {text: d.name}), el('span', {class: 'muted',
          text: d.kind === 'hub' ? (d.senses ? 'Text and ' + named(d.senses) + ', from ' : 'Hugging Face: ') + d.hubId : d.teacher ? teacherLine(d) : {chat: 'Chats', text: 'Plain text', mixed: 'Chats and text'}[d.format] + ', ' + size(d.bytes)})),
        el('span', {class: 'lab-count', text: amount(d)})),
      el('button', {type: 'button', class: 'btn btn-danger btn-sm', text: 'Delete', 'aria-label': 'Delete ' + d.name,
        onclick: (e) => deleteDataset(d, e.currentTarget)})));
    const list = state.datasets.length ? el('ul', {class: 'lab-list'}, rows())
      : el('p', {class: 'muted', style: 'margin:0', text: 'No datasets yet. Add one below.'});
    refreshers.push(async () => {
      if (!state.datasets.some(teaching)) return;
      await load();
      if (!list.contains(document.activeElement)) list.replaceChildren(...rows());
    });

    const upload = uploadForm((dataset, message) => {
      go({name: 'datasets'});
      say(message, 'success');
    });

    const blank = el('input', {type: 'text', maxlength: 80, required: true, placeholder: 'How Luma talks'});
    const blankNote = el('p', {class: 'lab-note', role: 'status'});
    const blankButton = el('button', {type: 'submit', class: 'btn btn-ghost', text: 'Start writing'});
    const write = el('form', {class: 'lab-form', onsubmit: (event) => {
      event.preventDefault();
      act(blankButton, async () => {
        const made = await post('/datasets/new', {name: blank.value});
        await load();
        go({name: 'dataset', id: made.dataset.id, offset: 0});
      }, blankNote);
    }}, field('Dataset name', blank, 'A few dozen good examples are enough to change a model’s style and what it calls itself.'),
    blankNote, el('div', {}, blankButton));

    return [el('div', {class: 'card'}, el('h3', {style: 'margin-bottom:14px', text: 'Your datasets'}), list),
      el('div', {class: 'card'}, el('h3', {text: 'Learn from a bigger model'}),
        el('p', {class: 'muted', text: 'A model behind one of your server’s AI keys answers your questions. Yours learns its answers, and how likely it found the other words it could have used.'}),
        el('button', {type: 'button', class: 'btn btn-ghost', text: 'Choose a teacher', onclick: () => go({name: 'teach'})})),
      el('div', {class: 'card'}, el('h3', {style: 'margin-bottom:14px', text: 'Browse datasets'}), datasetBrowser()),
      el('div', {class: 'card'}, el('h3', {style: 'margin-bottom:14px', text: 'Upload a file'}), upload),
      el('div', {class: 'card'}, el('h3', {style: 'margin-bottom:14px', text: 'Write your own'}), write)];
  }

  // ---- a teacher

  let teachers = null;
  function teach() {
    const sources = state.datasets.filter((d) => !teaching(d) && !d.senses && (d.kind === 'hub' || (d.examples && d.format !== 'text')));
    const model = el('select', {required: true, disabled: true}, el('option', {value: '', text: 'Loading models…'}));
    const price = el('p', {class: 'lab-note', role: 'status'});
    const alone = el('input', {type: 'checkbox'});
    const aloneField = el('div', {class: 'lab-field'},
      el('label', {class: 'lab-check'}, alone, 'Learn from the answers alone'),
      el('p', {class: 'lab-hint', text: 'For a teacher that doesn’t say how likely it found other words. This works, but teaches less per question.'}));
    const source = select([...sources.map((d) => [d.id, d.name + ' (' + amount(d) + ')']), ['', 'Type them myself']],
      sources.length ? sources[0].id : '');
    const count = numeric(500, 1, 5000);
    const typed = el('textarea', {rows: 6, maxlength: 2000000, placeholder: 'What is a black hole?\nWrite a birthday wish for my sister.'});
    const name = el('input', {type: 'text', maxlength: 80, required: true, placeholder: 'Taught answers'});
    const told = el('textarea', {rows: 3, maxlength: 4000, placeholder: 'Answer in short, friendly sentences.'});
    const longest = numeric(512, 32, 4096);
    const limit = numeric(2, 0.01, 500, 0.01);
    const countField = field('How many questions', count, 'Taken from the start of the dataset, without doubles. Its own answers are not used. Up to 5,000.');
    const typedField = field('Questions, one per line', typed);
    const cost = el('p', {class: 'lab-note', role: 'status'});
    const note = el('p', {class: 'lab-note', role: 'status'});
    const limitField = field('Spending limit, in dollars', limit, 'The teacher stops before it goes over. You can raise it later and carry on.');
    const picked = () => (teachers || []).find((t) => t.upstream + '|' + t.id === model.value);
    const questions = () => typed.value.split('\n').map((q) => q.trim()).filter(Boolean);
    function sync() {
      countField.hidden = !source.value;
      typedField.hidden = !!source.value;
      const m = picked();
      const priced = !m || m.output !== undefined;
      limitField.hidden = !priced;
      aloneField.hidden = !m || !m.odds || m.upstream === 'openrouter';
      price.textContent = !m ? '' : priced
        ? 'Per million tokens: ' + dollars(m.input * 1e6) + ' in, ' + dollars(m.output * 1e6) + ' out.'
          + (m.estimate ? ' That is OpenRouter’s price for this model: what ' + m.provider + ' charges you can differ.' : '')
        : m.free ? 'Free. OpenRouter allows a limited number of free questions per day: when they run out it stops, and you can carry on the next day.'
        : 'Uses your ' + m.provider + ' key. Its price isn’t known, so there is no estimate and no spending limit: check your plan there.';
      if (m) price.textContent += m.odds ? (m.upstream === 'openrouter' ? '' : ' One small question first finds out whether it gives odds.')
        : ' It gives answers only, without odds, so your model learns less per question.';
      const asks = questions();
      const n = source.value ? count.valueAsNumber : asks.length;
      const rate = (answer) => m.input * (told.value.length / 4 + (source.value ? 300 : asks.join('').length / 4 / n)) + m.output * answer;
      cost.textContent = '';
      if (m && priced && n > 0 && longest.valueAsNumber > 0) {
        const usual = rate(Math.min(300, longest.valueAsNumber));
        const most = rate(longest.valueAsNumber);
        const fits = Math.floor(limit.valueAsNumber / usual);
        cost.textContent = 'Estimated cost for ' + number.format(n) + (n === 1 ? ' question' : ' questions') + ': about ' + dollars(usual * n)
          + (most > usual ? ', or ' + dollars(most * n) + ' if every answer is as long as allowed.' : '.')
          + (fits < n ? ' Your limit is enough for about ' + number.format(fits) + '.' : '');
      }
    }
    const submit = el('button', {type: 'submit', class: 'btn btn-primary', text: 'Start', disabled: true});
    const form = el('form', {class: 'lab-form', novalidate: true, oninput: sync, onchange: sync, onsubmit: (event) => {
      event.preventDefault();
      act(submit, async () => {
        const made = await post('/datasets/teacher', {
          name: name.value, model: (picked() || {}).id, upstream: (picked() || {}).upstream, answersOnly: alone.checked || (picked() || {}).odds === false, source: source.value, questions: count.valueAsNumber,
          prompts: source.value ? [] : questions(), instructions: told.value,
          maxTokens: longest.valueAsNumber, maxUsd: limit.valueAsNumber,
        });
        await load();
        go({name: 'dataset', id: made.dataset.id, offset: 0});
      }, note);
    }},
    el('div', {class: 'lab-field'}, field('Teacher', model, 'Only models whose makers allow training on their answers. It works best when the teacher and your model come from the same family, such as Qwen and Qwen.'), price), aloneField,
    field('Questions', source), countField, typedField, field('Name of the new dataset', name),
    field('Instructions for the teacher', told, 'Optional. Your model learns to answer this way without being told.'),
    el('div', {class: 'lab-grid', style: 'margin-top:0'},
      field('Longest answer, in tokens', longest, 'Keep it under the context length you train with.'),
      limitField),
    cost, note, el('div', {class: 'lab-actions'}, submit,
      el('button', {type: 'button', class: 'btn btn-ghost', text: 'Cancel', onclick: () => go({name: 'datasets'})})));
    sync();
    (async () => {
      try {
        teachers = teachers || (await request('/teachers')).models;
        const makers = new Map();
        for (const m of teachers) {
          const maker = m.free ? 'OpenRouter: free' : m.upstream === 'openrouter' ? 'OpenRouter: ' + m.id.split('/')[0] : m.provider;
          makers.set(maker, [...(makers.get(maker) || []), m]);
        }
        model.replaceChildren(el('option', {value: '', text: 'Choose a model'}),
          ...Array.from(makers).sort((a, b) => b[0].startsWith('OpenRouter') - a[0].startsWith('OpenRouter') || b[0].endsWith(': free') - a[0].endsWith(': free') || a[0].localeCompare(b[0])).map(([maker, list]) =>
            el('optgroup', {label: maker}, list.map((m) => el('option', {value: m.upstream + '|' + m.id,
              text: (m.upstream === 'openrouter' ? m.name.replace(/^[^:]+: /, '') : m.name)
                + (m.output === undefined ? '' : (m.estimate ? ', about ' : ', ') + dollars(m.output * 1e6) + ' per million')
                + (m.odds ? '' : ', answers only')})))));
        model.disabled = submit.disabled = false;
      } catch (error) {
        model.replaceChildren(el('option', {value: '', text: 'No models'}));
        note.textContent = error.message;
        note.dataset.kind = 'error';
      }
    })();
    return el('div', {class: 'card'}, el('div', {class: 'lab-bar'}, el('h3', {text: 'Learn from a bigger model'})), form);
  }

  function teacherCard(d, changed) {
    const card = el('div', {class: 'card'});
    let drawn = '';
    function paint() {
      const t = d.teacher;
      const key = JSON.stringify(t);
      if (key === drawn) return;
      drawn = key;
      const busy = teaching(d);
      const share = t.total ? Math.min(100, t.asked * 100 / t.total) : 0;
      const note = el('p', {class: 'lab-note', role: 'status', 'data-kind': t.status === 'failed' ? 'error' : '', text: t.note || ''});
      const facts = [['Asked', t.status === 'reading' ? 'Reading the questions…' : number.format(t.asked) + ' of ' + number.format(t.total)],
        ...(t.maxUsd ? [[t.estimate ? 'Spent, estimated' : 'Spent', dollars(t.costUsd) + ' of ' + dollars(t.maxUsd)]] : [])];
      if (t.free) facts.push(['Spent', 'Nothing, it’s free']);
      if (t.maxUsd && t.costUsd && t.asked < t.total) facts.push(['All questions would cost', 'About ' + dollars(t.costUsd / t.asked * t.total)]);
      if (t.failed) facts.push(['Not answered', number.format(t.failed)]);
      if (t.topTokens === 0) facts.push(['Learns from', 'Answers only']);
      else if (t.plain) facts.push(['Without odds', number.format(t.plain)]);
      const limit = t.maxUsd && numeric(t.costUsd * 2 > t.maxUsd ? t.maxUsd * 2 : t.maxUsd, 0.01, 500, 0.01);
      const work = (path, body) => (e) => act(e.currentTarget, async () => {
        await post('/datasets/' + d.id + path, body && body());
        await refresh();
      }, note);
      card.replaceChildren(el('div', {class: 'lab-bar'}, el('h3', {text: 'Teacher: ' + t.model}),
        busy ? el('button', {type: 'button', class: 'btn btn-ghost btn-sm', text: 'Stop', onclick: work('/teacher-stop')})
          : el('span', {class: 'badge ' + ({done: 'ok', failed: 'err'}[t.status] || 'warn'), text: {done: 'Ready', failed: 'Failed'}[t.status] || 'Stopped'})),
      el('div', {class: 'lab-progress', role: 'progressbar', 'aria-label': 'Questions asked', 'aria-valuenow': Math.round(share),
        'aria-valuemin': 0, 'aria-valuemax': 100}, el('i', {style: 'width:' + share + '%'})),
      el('dl', {class: 'lab-facts', style: 'margin-bottom:14px'}, facts.map(([k, v]) => el('div', {}, el('dt', {text: k}), el('dd', {text: v})))),
      note,
      busy || t.status === 'done' ? '' : el('div', {class: 'lab-form', style: 'margin-top:14px;gap:12px;max-width:320px'},
        limit ? field('Spending limit, in dollars', limit) : null,
        el('div', {}, el('button', {type: 'button', class: 'btn btn-primary', text: 'Carry on',
          onclick: work('/teacher-resume', () => limit ? {maxUsd: limit.valueAsNumber} : {})}))));
    }
    async function refresh() {
      const before = d.examples;
      await load();
      const now = state.datasets.find((item) => item.id === d.id);
      if (!now) return;
      Object.assign(d, now);
      paint();
      if (d.examples !== before) await changed();
    }
    refreshers.push(async () => { if (teaching(d)) await refresh(); });
    paint();
    return card;
  }

  // What was searched stays when the page is redrawn after adding one.
  const browse = {q: '', topic: 'picked', sort: 'likes', limit: 30};
  let browseTurn = 0;
  const short = new Intl.NumberFormat(undefined, {notation: 'compact', maximumFractionDigits: 1});

  function datasetBrowser(done) {
    const query = el('input', {type: 'search', value: browse.q, maxlength: 80, spellcheck: 'false', autocapitalize: 'off',
      placeholder: 'Search, or paste owner/name', 'aria-label': 'Search datasets'});
    const topic = select([['picked', 'Recommended'], ['all', 'All topics'], ['questions', 'Questions and answers'],
      ['instructions', 'Instructions'], ['text', 'Plain text'], ['code', 'Code'], ['math', 'Maths'], ['dutch', 'Dutch'],
      ['pictures', 'Questions about images'], ['captions', 'Described images'], ['speech', 'Speech']], browse.topic);
    topic.setAttribute('aria-label', 'Topic');
    const sort = select([['likes', 'Most liked'], ['downloads', 'Most downloaded'], ['trending', 'Trending']], browse.sort);
    sort.setAttribute('aria-label', 'Order');
    const note = el('p', {class: 'lab-note', role: 'status', style: 'margin-bottom:12px'});
    const results = el('ul', {class: 'lab-list'});
    const more = el('button', {type: 'button', class: 'btn btn-ghost', text: 'Show more', hidden: true, style: 'margin-top:12px',
      onclick: () => { browse.limit += 30; show(); }});

    async function show() {
      const turn = ++browseTurn;
      const picked = browse.topic === 'picked' && !browse.q;
      sort.disabled = picked;
      note.dataset.kind = '';
      if (picked) {
        note.textContent = 'The trainer can read all of these. Open one to see what is in it.';
        results.replaceChildren(...state.pickedDatasets.map((d) => found(d, done)));
        more.hidden = true;
        return;
      }
      note.textContent = 'Searching…';
      more.disabled = true;
      try {
        const data = await request('/hub/browse?' + new URLSearchParams(
          {q: browse.q, topic: browse.topic, sort: browse.sort, limit: browse.limit}));
        if (turn !== browseTurn) return;
        const list = data.datasets;
        const exact = /^[\w.\-]+\/[\w.\-]+$/.test(browse.q);
        if (exact && !list.some((d) => d.id.toLowerCase() === browse.q.toLowerCase())) list.unshift({id: browse.q, about: ''});
        note.textContent = list.length ? 'Not every dataset works for training. Open one to check it.'
          : 'Nothing found. Try another word or topic.';
        results.replaceChildren(...list.map((d) => found(d, done)));
        more.hidden = !data.more;
      } catch (error) {
        if (turn !== browseTurn) return;
        note.textContent = error.message;
        note.dataset.kind = 'error';
        results.replaceChildren();
        more.hidden = true;
      } finally {
        more.disabled = false;
      }
    }
    function search() {
      browse.q = query.value.trim().replace(/^https:\/\/huggingface\.co\/datasets\//, '').replace(/\/$/, '');
      browse.topic = topic.value;
      browse.sort = sort.value;
      browse.limit = 30;
      if (browse.q && browse.topic === 'picked') browse.topic = topic.value = 'all';
      show();
    }
    topic.addEventListener('change', () => {
      if (topic.value === 'picked') query.value = '';
      search();
    });
    sort.addEventListener('change', search);
    show();
    return el('div', {}, el('form', {class: 'lab-filters', role: 'search', onsubmit: (event) => {
      event.preventDefault();
      search();
    }}, query, el('button', {type: 'submit', class: 'btn btn-ghost', text: 'Search'}), topic, sort), note, results, more);
  }

  function found(d, done) {
    const added = isAdded(d);
    const tags = [
      d.senses && d.senses.length ? 'For ' + named(d.senses) : null,
      d.name ? d.id : null,
      d.likes !== undefined ? short.format(d.likes) + ' likes' : null,
      d.downloads !== undefined ? short.format(d.downloads) + ' downloads' : null,
      d.rows ? d.rows.replace('n<1K', 'under 1K').replace('n>1T', 'over 1T').replace('<n<', ' to ') + ' rows' : null,
      d.license ? 'Licence: ' + d.license : null,
      d.gated ? 'Asks you to accept terms first' : null,
    ].filter(Boolean);
    const detail = el('div', {class: 'lab-detail', hidden: true});
    const toggle = el('span', {class: 'lab-count', text: 'Open'});
    const row = el('button', {type: 'button', class: 'lab-row lab-row-data', 'aria-expanded': 'false', onclick: () => {
      const open = detail.hidden;
      toggle.textContent = open ? 'Close' : 'Open';
      detail.hidden = !open;
      row.setAttribute('aria-expanded', String(open));
      if (open && !detail.childNodes.length) foundDetail(detail, d, done && ((dataset, message) => {
        const fresh = found(d, done);
        item.replaceWith(fresh);
        fresh.querySelector('button').focus();
        done(dataset, message);
      }));
    }}, el('span', {}, el('strong', {text: d.name || d.id}), d.about ? el('span', {class: 'muted', text: d.about}) : null,
      el('span', {class: 'lab-tags'}, added ? el('span', {class: 'added', text: 'Added'}) : null, tags.map((text) => el('span', {text})))),
    toggle);
    const item = el('li', {class: 'lab-found'}, row, detail);
    return item;
  }

  function foundDetail(box, d, done) {
    const part = el('select');
    const limit = numeric(d.limit === undefined ? 20000 : d.limit || '', 1, 100000000);
    limit.placeholder = 'All of it';
    const likely = (d.senses || [])[0] || {pictures: 'image', captions: 'image', speech: 'audio'}[browse.topic] || '';
    const contains = select([['', 'Text only'], ['image', 'Images and text'], ['audio', 'Audio and text']], likely);
    const containsField = field('What is in it', contains, 'This could not be checked, so look on its page.');
    containsField.hidden = true;
    let senses = null;
    const fields = el('div', {class: 'lab-grid', hidden: true, style: 'margin-top:0'},
      field('Part', part), field('Use at most', limit, 'Rows to read from the start. Leave empty for all of it.'), containsField);
    const verdict = el('p', {class: 'lab-note', role: 'status', text: 'Checking…'});
    const examples = el('div');
    const add = el('button', {type: 'button', class: 'btn btn-primary', text: 'Add dataset', hidden: true, onclick: () => act(add, async () => {
      const chosen = JSON.parse(part.value);
      const {dataset} = await post('/datasets/hub', {hubId: d.id, hubConfig: chosen.config, hubSplit: chosen.split, name: d.name,
        maxExamples: limit.value ? limit.valueAsNumber : null, senses: senses || [contains.value].filter(Boolean)});
      await load();
      const message = 'Added "' + (d.name || d.id) + '". Colab reads it straight from Hugging Face.';
      if (done) return done(dataset, message);
      go({name: 'datasets'});
      say(message, 'success');
    }, verdict)});
    let turn = 0;
    async function check() {
      const mine = ++turn;
      const chosen = JSON.parse(part.value);
      const tell = (text, kind) => { verdict.textContent = text; verdict.dataset.kind = kind || ''; };
      tell('Checking the first rows…');
      examples.replaceChildren();
      add.hidden = true;
      senses = null;
      containsField.hidden = true;
      try {
        const seen = await request('/hub/preview?' + new URLSearchParams({id: d.id, ...chosen}));
        if (mine !== turn) return;
        if (seen.verdict === 'no') {
          tell('This one will not work. ' + seen.problem, 'error');
          return;
        }
        if (seen.verdict === 'unknown') {
          tell('The rows are too long to check here, so it may still turn out not to work.');
          containsField.hidden = false;
        } else {
          senses = seen.senses;
          tell(senses.length ? 'Works. It teaches a model to take in ' + named(senses) + '.' : {chat: 'Works. These are chats, good for fine-tuning.', text: 'Works. This is plain text, best for a model from scratch.',
            mixed: 'Works. It has both chats and plain text.'}[seen.format]
            + (seen.usable < seen.judged ? ' ' + seen.usable + ' of the first ' + seen.judged + ' rows can be used.' : ''), 'success');
        }
        examples.replaceChildren(...seen.examples.map((example) => el('div', {class: 'lab-example', style: 'grid-template-columns:minmax(0,1fr)'},
          el('div', {}, turnLines(example, 400)))));
      } catch (error) {
        if (mine !== turn) return;
        tell('Hugging Face could not show examples of this one, so it is unchecked. ' + error.message);
        containsField.hidden = false;
      }
      add.hidden = false;
    }
    part.addEventListener('change', check);
    box.append(fields, verdict, examples, el('div', {class: 'lab-actions'}, add,
      el('a', {class: 'lab-link', target: '_blank', rel: 'noopener noreferrer', href: 'https://huggingface.co/datasets/' + d.id, text: 'Open on Hugging Face'})));
    request('/hub?' + new URLSearchParams({type: 'dataset', id: d.id})).then((result) => {
      part.replaceChildren(...result.splits.map((s) => el('option', {value: JSON.stringify(s),
        text: s.config === 'default' ? s.split : s.config + ', ' + s.split})));
      const best = result.splits.find((s) => s.config === d.config && s.split === d.split)
        || result.splits.find((s) => s.split === 'train') || result.splits[0];
      part.value = JSON.stringify(best);
      fields.hidden = false;
      return check();
    }).catch((error) => {
      verdict.textContent = error.message;
      verdict.dataset.kind = 'error';
    });
  }

  function turnLines(example, longest) {
    const turns = example.messages
      ? example.messages.map((m) => [{system: 'Instructions', user: 'Question', assistant: 'Answer'}[m.role], m.content])
      : [['Text', example.text]];
    const media = (example.media || []).map((m) => ({kind: m.kind, url: endpoint + '/hub/media?' + new URLSearchParams({src: m.src})}));
    return [media.length ? showMedia(media) : null, ...turns.map(([who, text]) => el('p', {class: 'lab-turn'},
      el('b', {text: who + ': '}), !text ? '(in the audio)' : text.length > longest ? text.slice(0, longest) + '…' : text))];
  }

  function datasetPage() {
    const d = state.datasets.find((item) => item.id === page.id);
    if (!d) return datasets();
    const remove = el('button', {type: 'button', class: 'btn btn-danger btn-sm', text: 'Delete', onclick: () => deleteDataset(d, remove)});
    const count = el('p', {class: 'muted', text: amount(d)});
    const top = [
      el('div', {}, el('button', {type: 'button', class: 'lab-link', text: 'Back to all datasets', onclick: () => go({name: 'datasets'})})),
      el('div', {class: 'card'}, el('div', {class: 'lab-bar', style: 'margin-bottom:4px'}, el('h3', {text: d.name}), remove), count,
        d.kind === 'hub' ? el('p', {style: 'margin:0'}, el('a', {class: 'lab-link', target: '_blank', rel: 'noopener noreferrer',
          href: 'https://huggingface.co/datasets/' + d.hubId, text: 'Open ' + d.hubId + ' on Hugging Face'})) : null),
    ];
    if (d.kind === 'hub') return top;

    const question = el('textarea', {rows: 2, maxlength: 20000});
    const answer = el('textarea', {rows: 4, maxlength: 60000});
    const note = el('p', {class: 'lab-note', role: 'status'});
    const add = el('button', {type: 'submit', class: 'btn btn-primary', text: 'Add example'});
    const form = el('form', {class: 'lab-form', onsubmit: (event) => {
      event.preventDefault();
      act(add, async () => {
        await post('/datasets/' + d.id + '/add', {example: {prompt: question.value, response: answer.value}});
        question.value = answer.value = '';
        question.focus();
        await load();
        await show(Math.floor(Math.max(0, d.examples) / 20) * 20);
      }, note);
    }}, field('Someone asks', question), field('Your model answers', answer), note, el('div', {}, add));
    const rows = el('div');
    const pager = el('div', {class: 'lab-bar', style: 'margin:14px 0 0'});

    async function show(offset) {
      const data = await request('/datasets/' + d.id + '?offset=' + offset);
      if (!data.examples.length && offset > 0) return show(Math.max(0, offset - 20));
      page.offset = offset;
      d.examples = data.dataset.examples;
      count.textContent = amount(d);
      rows.replaceChildren(...(data.examples.length ? data.examples.map((example, i) => {
        const index = offset + i;
        const drop = el('button', {type: 'button', class: 'btn btn-ghost btn-sm', text: 'Remove',
          'aria-label': 'Remove example ' + (index + 1), onclick: () => act(drop, async () => {
            await post('/datasets/' + d.id + '/remove', {index});
            await show(offset);
          })});
        return el('div', {class: 'lab-example'}, el('div', {}, turnLines(example, 1200)), drop);
      }) : [el('p', {class: 'muted', style: 'margin:0', text: d.teacher ? 'The first answers show up here.' : 'Nothing here yet. Add your first example above.'})]));
      pager.replaceChildren(...(d.examples > 20 ? [
        el('span', {class: 'lab-count', text: number.format(offset + 1) + ' to ' + number.format(offset + data.examples.length) + ' of ' + number.format(d.examples)}),
        el('div', {class: 'lab-actions'},
          el('button', {type: 'button', class: 'btn btn-ghost btn-sm', text: 'Previous', disabled: offset === 0,
            onclick: (e) => act(e.currentTarget, () => show(offset - 20))}),
          el('button', {type: 'button', class: 'btn btn-ghost btn-sm', text: 'Next', disabled: offset + 20 >= d.examples,
            onclick: (e) => act(e.currentTarget, () => show(offset + 20))})),
      ] : []));
    }
    show(page.offset || 0).catch((e) => say(e.message, 'error'));
    if (d.teacher) {
      top.push(teacherCard(d, () => show(page.offset || 0)));
      return [...top, el('div', {class: 'card'}, el('h3', {text: 'Answers'}), rows, pager)];
    }
    return [...top, el('div', {class: 'card'}, el('h3', {style: 'margin-bottom:14px', text: 'Add an example'}), form),
      el('div', {class: 'card'}, el('h3', {text: 'Examples'}), rows, pager)];
  }

  // ---- keeping up to date

  async function load() {
    state = await request('');
  }
  async function start() {
    if (loading) return;
    loading = true;
    try {
      if (!state) say('Loading…');
      const first = !state;
      await load();
      say('');
      if (first || page.name === 'models') draw();
    } catch (error) {
      say(error.message, 'error');
    } finally {
      loading = false;
    }
  }
  switches.forEach((b) => b.addEventListener('click', () => {
    if (state) go({name: b.dataset.labView});
  }));
  document.querySelector('#project-luma [data-tab="ailab"]').addEventListener('click', start);
  let ticks = 0;
  setInterval(() => {
    if (!state || document.hidden || !panel.classList.contains('active')) return;
    ticks++;
    if (page.name !== 'models') {
      refreshers.forEach((refresh) => refresh().catch(() => {}));
    } else if (page.name === 'models' && ticks % 3 === 0 && !view.contains(document.activeElement)) {
      load().then(draw).catch(() => {});
    }
  }, 5000);
  const startIfShown = () => { if (panel.classList.contains('active')) start(); };
  window.addEventListener('hashchange', startIfShown);
  startIfShown();
})();
''';
}
