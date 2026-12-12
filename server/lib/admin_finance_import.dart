part of 'api.dart';

extension AdminFinanceImport on Api {
  String _adminFinanceImportCard() {
    final model = financeImport.configuredModel;
    final keyConfigured = _financeImportKey != null;
    final keyClass = keyConfigured ? ' ok' : '';
    final keyLabel = keyConfigured ? 'Key set' : 'No key';
    return '''
<section class="ai-sec" id="ai-sec-finance-import">
  <div class="card">
    ${Api._cardHead('download', 'Bank import decision model')}
    <div class="maint-desc">
      Use a model to suggest pots from transaction notes when users choose
      model-assisted import. Transactions no pot is meant for go to the main
      balance, and answers below 75% confidence go to review.
      Keep input and output logging disabled in the OpenRouter account.
    </div>
    <div class="form-foot">
      <button type="button" class="btn btn-primary" id="finance-model-open"
        aria-haspopup="dialog">${Api._ico('sparkles')}Choose model…</button>
      <span class="muted" aria-live="polite">
        Active model
        <strong id="finance-model-active">${Api._htmlEscape(model ?? 'Local rules')}</strong>
      </span>
    </div>
  </div>
  <dialog id="finance-model-picker" class="bn-dialog bg-dialog"
    aria-labelledby="finance-model-title" aria-describedby="finance-model-intro">
    <form>
      <div class="bn-dlg-head">
        <div>
          <h2 id="finance-model-title">Choose a bank import model</h2>
          <div class="bn-dlg-sub" id="finance-model-intro">
            Only OpenRouter models with strict Zero Data Retention routes are listed.
          </div>
        </div>
        <button type="button" class="bn-icon-btn" data-finance-model-close
          aria-label="Close">${Api._bnCloseIcon}</button>
      </div>
      <div class="bg-body">
        <div class="finance-model-options" role="group" aria-labelledby="finance-model-source">
          <div class="bg-step-head">
            <h3 id="finance-model-source">Processing options</h3>
          </div>
          <div class="bg-keys">
            <label class="bg-opt finance-model-option">
              <span class="bg-opt-title">
                <input type="radio" name="finance-source" value="local">
                Local rules
              </span>
              <span class="bg-opt-sub">Processes transaction notes on the device</span>
            </label>
            <label class="bg-opt finance-model-option">
              <span class="bg-opt-title">
                <input type="radio" name="finance-source" value="openrouter"${keyConfigured ? '' : ' disabled data-no-key'}>
                <span class="bg-dot$keyClass" aria-hidden="true"></span>OpenRouter
              </span>
              <span class="bg-opt-sub">$keyLabel · Zero Data Retention required</span>
            </label>
          </div>
        </div>
        <section aria-labelledby="finance-model-heading">
          <div class="bg-step-head">
            <h3 id="finance-model-heading">Model</h3>
            <span id="finance-model-count" class="bg-step-hint"></span>
          </div>
          <div class="bg-model-tools">
            <input id="finance-model-search" class="bn-input" type="search"
              placeholder="Search name or model ID" aria-label="Search models"
              autocomplete="off" autofocus>
            <button type="button" class="btn btn-ghost" id="finance-model-retry" hidden>Retry</button>
          </div>
          <div id="finance-model-list" class="bg-models finance-model-list"
            role="group" aria-labelledby="finance-model-heading"></div>
          <div id="finance-model-catalog-status" class="bg-empty" role="status"></div>
        </section>
      </div>
      <div class="bn-dlg-foot">
        <span id="finance-model-status" class="bn-foot-note" role="status"></span>
        <button type="button" class="btn btn-ghost" data-finance-model-close>Cancel</button>
        <button type="submit" class="btn btn-primary" disabled>Save model</button>
      </div>
    </form>
  </dialog>
  <style>
    .finance-model-option input{margin:0;accent-color:#8a7ee0;flex:none}
    .finance-model-option:has(input:checked){border-color:#8a7ee0;background:#1a1530;box-shadow:inset 0 0 0 1px #8a7ee0}
    .finance-model-option:focus-within{outline:2px solid #8a7ee0;outline-offset:2px}
    .finance-model-option:has(input:disabled){opacity:.5;cursor:default}
    .finance-model-option .bg-opt-title,.finance-model-list .bg-opt-title span{min-width:0;overflow-wrap:anywhere}
    .finance-model-list[data-inactive] .finance-model-option{opacity:.6}
    .finance-model-list{grid-template-columns:repeat(auto-fill,minmax(min(100%,220px),1fr))}
    #finance-model-active,#finance-model-status{overflow-wrap:anywhere;min-width:0}
    #finance-model-search{min-width:0}
    #finance-model-status[data-error]{color:#e07e7e}
  </style>
  <script>$_financeImportPickerScript</script>
</section>
''';
  }
}

const _financeImportPickerScript = r'''
(() => {
  const byId = id => document.getElementById('finance-model-' + id);
  const open = byId('open');
  const dialog = byId('picker');
  const form = dialog.querySelector('form');
  const submit = form.querySelector('[type=submit]');
  const local = form.querySelector('input[name=finance-source][value=local]');
  const openRouter = form.querySelector('input[name=finance-source][value=openrouter]');
  const closeButtons = dialog.querySelectorAll('[data-finance-model-close]');
  const search = byId('search');
  const retry = byId('retry');
  const list = byId('list');
  const count = byId('count');
  const catalogStatus = byId('catalog-status');
  const active = byId('active');
  const status = byId('status');
  const localLabel = 'Local rules';
  const route = '/admin/ai-finance-import';
  let saved = active.textContent === localLabel ? '' : active.textContent;
  let selected = saved;
  let useOpenRouter = saved !== '';
  let models = new Map();
  let catalogRequest;
  let catalogMessage = '';
  let failed = false;
  let saving = false;

  async function json(url, options = {}) {
    const response = await fetch(url, {
      credentials: 'same-origin',
      ...options,
      headers: {Accept: 'application/json', ...options.headers},
    });
    const data = await response.json().catch(() => null);
    if (!response.ok || !data) {
      throw new Error(data?.message || 'The server could not complete this request.');
    }
    return data;
  }

  function choice() {
    return useOpenRouter ? selected : '';
  }

  function showSelection() {
    const value = choice();
    local.checked = !useOpenRouter;
    openRouter.checked = useOpenRouter;
    if (useOpenRouter) list.removeAttribute('data-inactive');
    else list.setAttribute('data-inactive', '');
    for (const radio of list.querySelectorAll('input[type=radio]')) {
      radio.checked = useOpenRouter && radio.value === selected;
    }
    submit.disabled = saving || value === saved ||
      (useOpenRouter && !models.has(value));
    status.removeAttribute('data-error');
    status.textContent = !useOpenRouter
      ? 'Selected: ' + localLabel
      : value === ''
        ? 'Choose an OpenRouter model below.'
        : 'Selected: ' + (models.get(value) || value);
  }

  function showModels() {
    const query = search.value.trim().toLowerCase();
    const visible = [...models].filter(([id, name]) =>
      (name + ' ' + id).toLowerCase().includes(query));
    const rows = document.createDocumentFragment();
    for (const [id, name] of visible) {
      const option = document.createElement('label');
      option.className = 'bg-opt finance-model-option';
      const title = document.createElement('span');
      title.className = 'bg-opt-title';
      const radio = document.createElement('input');
      radio.type = 'radio';
      radio.name = 'finance-model';
      radio.value = id;
      radio.checked = selected === id;
      radio.disabled = saving;
      const nameText = document.createElement('span');
      nameText.textContent = name;
      title.append(radio, nameText);
      const idText = document.createElement('span');
      idText.className = 'bg-model-id';
      idText.textContent = id;
      option.append(title, idText);
      rows.append(option);
    }
    list.replaceChildren(rows);
    count.textContent = models.size ? visible.length + ' of ' + models.size : '';
    catalogStatus.hidden = visible.length > 0;
    catalogStatus.textContent = models.size ? 'No model matches your search.' : catalogMessage;
    retry.hidden = !failed;
    showSelection();
  }

  function setSaved(value) {
    saved = value || '';
    active.textContent = saved || localLabel;
  }

  async function loadModels() {
    catalogRequest?.abort();
    const controller = new AbortController();
    catalogRequest = controller;
    models.clear();
    failed = false;
    catalogMessage = 'Loading models…';
    showModels();
    try {
      const data = await json(route + '/models', {signal: controller.signal});
      if (controller.signal.aborted) return;
      const followedSaved = selected === saved && useOpenRouter === (saved !== '');
      setSaved(data.model);
      if (followedSaved) {
        selected = saved;
        useOpenRouter = saved !== '';
      }
      models = new Map(data.models.map(model => [model.id, model.name]));
      catalogMessage = 'No eligible models are available.';
    } catch (error) {
      if (controller.signal.aborted) return;
      failed = true;
      catalogMessage = error.message;
    }
    showModels();
  }

  function lockChoices(locked) {
    saving = locked;
    for (const control of [...closeButtons, search, retry, ...form.elements]) {
      control.disabled = locked;
    }
    if (openRouter.hasAttribute('data-no-key')) openRouter.disabled = true;
    showSelection();
  }

  open.addEventListener('click', () => {
    selected = saved;
    useOpenRouter = saved !== '';
    search.value = '';
    dialog.showModal();
    loadModels();
  });
  closeButtons.forEach(button => button.addEventListener('click', () => dialog.close()));
  dialog.addEventListener('cancel', event => { if (saving) event.preventDefault(); });
  dialog.addEventListener('close', () => catalogRequest?.abort());
  search.addEventListener('input', showModels);
  retry.addEventListener('click', loadModels);
  form.addEventListener('change', event => {
    if (event.target.name === 'finance-source') {
      useOpenRouter = event.target.value === 'openrouter';
      if (useOpenRouter && !models.has(selected)) search.focus();
    } else if (event.target.name === 'finance-model') {
      selected = event.target.value;
      useOpenRouter = true;
    } else {
      return;
    }
    showSelection();
  });
  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (submit.disabled) return;
    catalogRequest?.abort();
    lockChoices(true);
    status.textContent = 'Saving model…';
    try {
      const result = await json(route, {
        method: 'PUT',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({model: choice() || null}),
      });
      setSaved(result.model);
      dialog.close();
    } catch (error) {
      lockChoices(false);
      failed = true;
      if (models.size === 0) catalogMessage = 'Reload the model list to try again.';
      showModels();
      status.setAttribute('data-error', '');
      status.textContent = error.message;
      return;
    }
    lockChoices(false);
  });
})();
''';
