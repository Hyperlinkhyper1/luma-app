part of 'api.dart';

final _benchmarkEditHtml = '''
<dialog id="beDialog" class="bn-dialog be-dialog" aria-labelledby="beTitle"
    data-kinds="${Api._htmlEscape(jsonEncode(Api._bmKindShort))}">
  <div class="bn-dlg-head">
    <div><h2 id="beTitle" tabindex="-1">Select a benchmark to edit</h2>
      <div id="beSubtitle" class="bn-dlg-sub" hidden></div></div>
    <button type="button" class="bn-icon-btn" data-be-close aria-label="Close">
      ${Api._bnCloseIcon}</button>
  </div>
  <div id="beSelect" class="be-step">
    <div class="bn-toolbar">
      <input id="beSearch" class="bn-input" type="search" aria-label="Search benchmarks"
          placeholder="Search by test, model or ID" autocomplete="off">
    </div>
    <div class="bn-dlg-body bn-dlg-scroll">
      <div id="beCatalogStatus" class="muted" role="status"></div>
      <button id="beRetryCatalog" type="button" class="btn btn-ghost btn-sm" hidden>Retry</button>
      <section id="beReportedSection" class="be-list-section" aria-labelledby="beReportedTitle" hidden>
        <h3 id="beReportedTitle" class="bn-dlg-sec">Reported benchmarks</h3>
        <ul id="beReported" class="be-list"></ul>
      </section>
      <section id="beOtherSection" class="be-list-section" aria-labelledby="beOtherTitle" hidden>
        <h3 id="beOtherTitle" class="bn-dlg-sec">Other benchmarks</h3>
        <ul id="beOther" class="be-list"></ul>
      </section>
    </div>
  </div>
  <div id="beConfigure" class="be-step" hidden>
    <div class="bn-dlg-body bn-dlg-scroll">
      <div class="be-config">
        <div class="be-current">
          <figure class="be-preview">
            <figcaption class="bn-dlg-sec">Current version</figcaption>
            <iframe id="beCurrentFrame" title="Current benchmark"
                sandbox="allow-scripts allow-pointer-lock" referrerpolicy="no-referrer"></iframe>
          </figure>
          <div id="beTokens" class="bn-tokens"></div>
          <details id="beReportDetails" class="be-report-details" hidden>
            <summary id="beReportSummary"></summary>
            <ul id="beReportNotes"></ul>
          </details>
        </div>
        <form id="beForm" class="be-form">
          <label class="bn-field">Server API key
            <select id="beKey" class="bn-input" required></select>
          </label>
          <label id="beFilterWrap" class="bn-field" hidden>Find a model
            <input id="beFilter" type="search" class="bn-input" autocomplete="off">
          </label>
          <label id="beModelWrap" class="bn-field">Model
            <select id="beModel" class="bn-input" required></select>
          </label>
          <label id="beManualModelWrap" class="bn-field" hidden>Model ID
            <input id="beManualModel" class="bn-input" maxlength="200" autocomplete="off" disabled>
          </label>
          <div id="beModelStatus" class="muted" role="status" hidden></div>
          <button id="beRetryModels" type="button" class="btn btn-ghost btn-sm" hidden>Retry model list</button>
          <label class="bn-field">Reasoning level
            <select id="beEffort" class="bn-input"></select>
          </label>
          <label class="bn-field">What should the model fix?
            <textarea id="bePrompt" class="bn-input" rows="4" maxlength="$_benchmarkEditMaxPrompt" required
                placeholder="Example: Fix the reset button so it restores the initial camera."></textarea>
          </label>
          <p class="muted">Describe a specific issue or small change.</p>
        </form>
      </div>
    </div>
    <div class="bn-dlg-foot">
      <button id="beBack" type="button" class="btn btn-ghost">Back</button>
      <span id="beSubmitStatus" class="bn-foot-note" role="status"></span>
      <button id="beStart" type="submit" form="beForm" class="btn btn-primary" disabled>Generate edit</button>
    </div>
  </div>
</dialog>
<dialog id="beReview" class="bn-dialog bn-dialog--wide" aria-labelledby="beReviewTitle">
  <div class="bn-dlg-head">
    <div><h2 id="beReviewTitle">Review benchmark edit</h2>
      <div id="beReviewSubtitle" class="bn-dlg-sub"></div></div>
    <button type="button" class="bn-icon-btn" data-be-close aria-label="Close">
      ${Api._bnCloseIcon}</button>
  </div>
  <div class="bn-dlg-body bn-dlg-scroll">
    <div class="be-compare">
      <figure class="be-preview">
        <figcaption class="bn-dlg-sec">Original</figcaption>
        <iframe id="beOriginal" title="Original benchmark"
            sandbox="allow-scripts allow-pointer-lock" referrerpolicy="no-referrer"></iframe>
      </figure>
      <figure class="be-preview">
        <figcaption class="bn-dlg-sec">Edited</figcaption>
        <iframe id="beEdited" title="Edited benchmark"
            sandbox="allow-scripts allow-pointer-lock" referrerpolicy="no-referrer"></iframe>
      </figure>
    </div>
  </div>
  <div class="bn-dlg-foot">
    <span id="beReviewStatus" class="bn-foot-note" role="status"></span>
    <button id="beStillNotFixed" type="button" class="btn btn-ghost">Still not fixed</button>
    <button id="beKeepOriginal" type="button" class="btn btn-ghost">Keep original</button>
    <button id="beKeepEdited" type="button" class="btn btn-primary">Keep edited</button>
  </div>
</dialog>
''';

const _benchmarkEditCss = r'''
.be-dialog{width:min(1020px,calc(100vw - 32px))}
.be-step{display:flex;flex-direction:column;min-height:0}
.be-dialog .bn-dlg-scroll{padding-top:12px}
.be-list-section{display:grid;gap:8px}
.be-list{display:grid;gap:5px;list-style:none;padding:0;margin:0}
.be-choice{width:100%;text-align:left;display:flex;align-items:center;justify-content:space-between;gap:8px 14px;padding:8px 12px;color:#ece8f7;background:#12101e;border:1px solid #2d2645;border-radius:9px;font:inherit;cursor:pointer}
.be-choice:not(:disabled):hover{background:#1c1730;border-color:#55497e}
.be-choice:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px}
.be-choice:disabled{opacity:.7;cursor:default}
.be-choice-text{min-width:0;display:grid;gap:2px;overflow-wrap:anywhere}
.be-choice-text strong{font-size:13px;font-weight:600}
.be-choice-text span{font-size:11.5px;color:#9b94b3}
.be-choice-tags{display:flex;flex-wrap:wrap;justify-content:flex-end;gap:5px}
.be-config,.be-compare{display:grid;gap:18px;align-items:start}
.be-config{grid-template-columns:minmax(0,1.7fr) minmax(0,1fr)}
.be-compare{grid-template-columns:repeat(2,minmax(0,1fr))}
.be-form,.be-current,.be-preview{display:grid;gap:10px;min-width:0}
.be-preview{margin:0}
.be-preview iframe{display:block;width:100%;aspect-ratio:16/10;border:1px solid #2d2645;border-radius:10px;background:#0e0c18;box-sizing:border-box}
.bn-tokens{display:flex;flex-wrap:wrap;gap:3px 12px;font-size:11.5px;color:#9b94b3;font-variant-numeric:tabular-nums}
.bn-tokens b{color:#ece8f7;font-weight:600}
.be-form textarea{resize:vertical;min-height:76px}
#beBack{margin-right:auto}
#beSubmitStatus:empty{display:none}
.be-report-details{padding:9px 12px;border:1px solid #2d2645;border-radius:9px;color:#cdc7e2;font-size:12.5px}
.be-report-details summary{cursor:pointer}
.be-report-details ul{margin:8px 0 0;padding-left:17px}
.be-report-details li{margin-top:5px;overflow-wrap:anywhere;white-space:pre-wrap}
#beJobsStatus[hidden]{display:none}
@media(max-width:700px){
  .be-config,.be-compare{grid-template-columns:1fr}
  .be-choice{align-items:flex-start}
  .be-dialog .bn-dlg-head,.be-dialog .bn-dlg-body,.be-dialog .bn-toolbar,
  .be-dialog .bn-dlg-foot,#beReview .bn-dlg-head,#beReview .bn-dlg-body,
  #beReview .bn-dlg-foot{padding-left:14px;padding-right:14px}
  #beReview .bn-dlg-foot{justify-content:flex-end}
  #beReviewStatus{flex-basis:100%}
}
''';

/// What making a benchmark used, as the dashboard's scripts show it.
const _benchmarkTokensScript = r'''
window.benchmarkTokens = function (use) {
  if (!use) return '<span>Token use not recorded</span>';
  const item = (label, n) => '<span title="' + n.toLocaleString() + ' tokens">' + label + ' <b>'
    + (n < 1000 ? n : n < 1e6 ? (n / 1000).toFixed(n < 1e4 ? 1 : 0) + 'k' : (n / 1e6).toFixed(1) + 'M') + '</b></span>';
  return item('Input', use.input) + item('Output', use.output) + item('Cache', use.cached)
    + (use.estimated ? '<span>estimated</span>' : '');
};
''';

const _benchmarkEditScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const dialog = $('beDialog'), review = $('beReview'), jobsBox = $('beJobs');
  if (!dialog || typeof dialog.showModal !== 'function') return;
  const base = '/admin/benchmarks/edit';
  const kinds = JSON.parse(dialog.dataset.kinds);
  const search = $('beSearch'), catalogStatus = $('beCatalogStatus');
  const key = $('beKey'), model = $('beModel'), effort = $('beEffort');
  const manualModel = $('beManualModel');
  const filter = $('beFilter'), form = $('beForm'), prompt = $('bePrompt');
  const start = $('beStart'), submitStatus = $('beSubmitStatus');
  const jobStatus = $('beJobsStatus'), reviewStatus = $('beReviewStatus');
  const reviewActions = [
    [$('beStillNotFixed'), 'still_not_fixed'],
    [$('beKeepOriginal'), 'original'],
    [$('beKeepEdited'), 'edited'],
  ];
  const reasons = {
    broken: 'Broken / won’t load', blank: 'Blank or unfinished',
    offensive: 'Offensive content', off_prompt: 'Doesn’t match the test', other: 'Other',
  };
  const jobStates = {
    running: ['Editing', 'warn'], ready: ['Ready to review', 'ok'],
    failed: ['Edit failed', 'err'], kept_original: ['Kept original', ''],
    kept_edited: ['Kept edited', 'ok'], still_not_fixed: ['Still not fixed', 'warn'],
  };
  let catalog = null, catalogRevision = 0, selected = null, reviewing = null;
  let models = [], modelRevision = 0, submitting = false, deciding = false;
  let jobs = [], jobRevision = 0, polling = false;
  const modelCache = new Map();
  const pendingDismissals = new Set();
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) =>
    ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'})[c]);
  const frame = (id, path) => {
    if (path) $(id).src = path;
    else $(id).removeAttribute('src');
  };
  const reportCount = (n) => n + (n === 1 ? ' report' : ' reports');
  const testName = (kind) => kinds[kind] || kind;
  const reportReason = (reason) => reasons[reason] || reason;
  const endpoint = (id, tail) => base + '/' + encodeURIComponent(id) + '/' + tail;
  const option = (value, label) => new Option(label, value);

  async function request(path, data) {
    const response = await fetch(path, data === undefined ? undefined : {
      method: 'POST', headers: {'Content-Type':'application/json'}, body: JSON.stringify(data),
    });
    const result = await response.json().catch(() => null);
    if (!response.ok || !result) throw new Error(result?.message || 'Request failed. Try again.');
    return result;
  }

  function drawCatalog() {
    if (!catalog) return;
    const q = search.value.trim().toLowerCase();
    const terms = q.split(/\s+/);
    const matches = catalog.entries.filter((e) => {
      const label = [e.id, e.model, e.kind, testName(e.kind)].join(' ').toLowerCase();
      return terms.every((term) => label.includes(term));
    });
    const reported = matches.filter((e) => e.reports.length)
      .sort((a, b) => b.reports.length - a.reports.length);
    const other = matches.filter((e) => !e.reports.length);
    const row = (e) => '<li><button type="button" class="be-choice" data-scene="' + esc(e.id)
      + '"' + (e.editable ? '' : ' disabled') + '><span class="be-choice-text"><strong>'
      + esc(e.model) + '</strong><span>' + esc(testName(e.kind)) + ' · ' + esc(e.id)
      + '</span><span class="bn-tokens">' + benchmarkTokens(e.tokenUse) + '</span></span><span class="be-choice-tags">'
      + (e.reports.length ? '<span class="badge warn">' + reportCount(e.reports.length) + '</span>' : '')
      + (e.editable ? '' : '<span class="badge">Manual edit only</span>')
      + '</span></button></li>';
    $('beReported').innerHTML = reported.map(row).join('');
    $('beOther').innerHTML = other.map(row).join('');
    $('beReportedSection').hidden = !reported.length;
    $('beOtherSection').hidden = !other.length;
    $('beOtherTitle').textContent = reported.length ? 'Other benchmarks' : 'Available benchmarks';
    catalogStatus.hidden = matches.length > 0;
    catalogStatus.textContent = matches.length ? '' : q ? 'No matching benchmarks.' : 'No benchmarks are available.';
  }

  async function loadCatalog() {
    const revision = ++catalogRevision;
    catalogStatus.hidden = false;
    catalogStatus.textContent = 'Loading benchmarks…';
    $('beRetryCatalog').hidden = true;
    try {
      const result = await request(base + '/catalog');
      if (revision !== catalogRevision) return;
      catalog = result;
      catalog.entries.sort((a, b) => testName(a.kind).localeCompare(testName(b.kind))
        || a.model.localeCompare(b.model));
      drawCatalog();
    } catch (error) {
      if (revision !== catalogRevision) return;
      catalogStatus.textContent = error.message || 'Could not load benchmarks.';
      $('beRetryCatalog').hidden = false;
    }
  }

  function selectStep() {
    selected = null;
    ++modelRevision;
    frame('beCurrentFrame');
    $('beTitle').textContent = 'Select a benchmark to edit';
    $('beSubtitle').hidden = true;
    $('beSelect').hidden = false;
    $('beConfigure').hidden = true;
    search.focus();
  }

  function configure(entry) {
    selected = entry;
    $('beTitle').textContent = 'Edit benchmark';
    $('beSubtitle').textContent = testName(entry.kind) + ' · ' + entry.model;
    $('beSubtitle').hidden = false;
    $('beSelect').hidden = true;
    $('beConfigure').hidden = false;
    const details = $('beReportDetails');
    details.open = false;
    details.hidden = !entry.reports.length;
    $('beReportSummary').textContent = reportCount(entry.reports.length);
    $('beReportNotes').replaceChildren(...entry.reports.map((report) => {
      const li = document.createElement('li');
      li.textContent = reportReason(report.reason) + (report.note ? ' · ' + report.note : '');
      return li;
    }));
    $('beTokens').innerHTML = benchmarkTokens(entry.tokenUse);
    frame('beCurrentFrame', base + '/current/' + encodeURIComponent(entry.id));
    key.replaceChildren(...catalog.keys.map((item) => option(item.upstream, item.label)));
    key.disabled = !catalog.keys.length;
    effort.replaceChildren(...catalog.efforts.map((item) => option(item.value, item.label)));
    prompt.value = '';
    submitStatus.textContent = '';
    $('beTitle').focus();
    loadModels();
  }

  function updateStart() {
    start.disabled = submitting || !selected || !key.value || !modelValue() || !prompt.value.trim();
  }

  function modelValue() {
    return manualModel.disabled ? model.value : manualModel.value.trim();
  }

  function useManualModel(enabled) {
    $('beModelWrap').hidden = enabled;
    $('beManualModelWrap').hidden = !enabled;
    manualModel.disabled = !enabled;
    updateStart();
  }

  function drawModels() {
    const keep = model.value;
    const q = filter.value.trim().toLowerCase();
    const visible = models.filter((id) => id.toLowerCase().includes(q));
    const placeholder = visible.length ? 'Select a model' : q ? 'No matching models' : 'No models available';
    model.replaceChildren(option('', placeholder), ...visible.map((id) => option(id, id)));
    model.disabled = !visible.length;
    if (visible.includes(keep)) model.value = keep;
    updateStart();
  }

  async function loadModels() {
    const revision = ++modelRevision;
    const upstream = key.value, status = $('beModelStatus');
    $('beFilterWrap').hidden = true;
    $('beRetryModels').hidden = true;
    status.hidden = false;
    filter.value = '';
    manualModel.value = '';
    model.disabled = true;
    model.replaceChildren(option('', upstream ? 'Loading models…' : 'No models available'));
    useManualModel(false);
    if (!upstream) {
      status.textContent = 'The server has no configured API key for editing benchmarks.';
      return;
    }
    status.textContent = 'Loading models…';
    try {
      if (!modelCache.has(upstream)) {
        const result = await request(base + '/models?upstream=' + encodeURIComponent(upstream));
        if (revision !== modelRevision) return;
        modelCache.set(upstream, [...new Set(result.models)].sort((a, b) => a.localeCompare(b)));
      }
      models = modelCache.get(upstream);
      $('beFilterWrap').hidden = models.length < 16;
      status.hidden = !!models.length;
      status.textContent = models.length ? '' : 'No models were listed for this key. Enter a model ID or retry.';
      $('beRetryModels').hidden = !!models.length;
      if (!models.length) modelCache.delete(upstream);
      drawModels();
      useManualModel(!models.length);
    } catch (error) {
      if (revision !== modelRevision) return;
      model.replaceChildren(option('', 'Could not load models'));
      status.textContent = error.message;
      $('beRetryModels').hidden = false;
      useManualModel(true);
    }
  }

  function drawJobs() {
    const active = document.activeElement;
    const focusId = jobsBox.contains(active) ? active.dataset.editJob : null;
    jobsBox.innerHTML = jobs.map((job) => {
      const [label, tone] = jobStates[job.state] || [job.state, ''];
      const action = job.state === 'ready'
        ? '<button type="button" class="btn btn-ghost btn-sm" data-edit-job="' + esc(job.id) + '">Review edit</button>'
        : job.state === 'running' ? ''
          : '<button type="button" class="btn btn-ghost btn-sm" data-edit-job="' + esc(job.id)
          + '"' + (pendingDismissals.has(job.id) ? ' disabled' : '') + '>Dismiss</button>';
      return '<div class="bg-run' + (job.state === 'failed' ? ' is-failed' : '') + '">'
        + '<div><div class="bg-run-name">' + esc(job.name) + ' <span class="badge '
        + tone + '">' + esc(label) + '</span></div><div class="bg-run-meta">'
        + esc([testName(job.kind), job.upstream, job.model, job.effort].filter(Boolean).join(' · '))
        + '</div></div><div class="bg-run-actions">' + action + '</div>'
        + (job.detail ? '<div class="' + (job.state === 'failed' ? 'bg-run-err' : 'bg-run-line')
          + '">' + esc(job.detail) + '</div>' : '') + '</div>';
    }).join('');
    if (focusId) {
      Array.from(jobsBox.querySelectorAll('button')).find((b) => b.dataset.editJob === focusId)?.focus();
    }
  }

  function jobsError(message) {
    jobStatus.textContent = message;
    jobStatus.hidden = !message;
  }

  function replaceJob(job) {
    ++jobRevision;
    if (jobs.some((item) => item.id === job.id)) {
      jobs = jobs.map((item) => item.id === job.id ? job : item);
    } else jobs = [job, ...jobs];
    drawJobs();
  }

  async function pollJobs() {
    if (polling) return;
    polling = true;
    const revision = jobRevision;
    try {
      const result = await request(base);
      if (revision !== jobRevision) return;
      if (JSON.stringify(jobs) !== JSON.stringify(result.jobs)) {
        jobs = result.jobs;
        drawJobs();
      }
    } catch (_) {
      if (jobs.some((job) => job.state === 'running')) jobsError('Could not refresh edits. Retrying…');
      return;
    } finally {
      polling = false;
    }
    if (jobStatus.textContent === 'Could not refresh edits. Retrying…') jobsError('');
  }

  function openReview(job) {
    reviewing = job;
    $('beReviewSubtitle').textContent = testName(job.kind) + ' · ' + job.name;
    reviewStatus.textContent = 'Marking an edit as still not fixed discards it.';
    frame('beOriginal', endpoint(job.id, 'preview/original'));
    frame('beEdited', endpoint(job.id, 'preview/edited'));
    review.showModal();
  }

  async function decide(keep) {
    if (!reviewing || deciding) return;
    deciding = true;
    const id = reviewing.id;
    for (const [button] of reviewActions) button.disabled = true;
    reviewStatus.textContent = 'Saving your choice…';
    try {
      const {job} = await request(endpoint(id, 'decide'), {keep});
      review.close();
      replaceJob(job);
      if (keep === 'edited') {
        document.dispatchEvent(new CustomEvent('bm-uploaded', {detail: {id: job.sceneId}}));
      }
    } catch (error) {
      reviewStatus.textContent = error.message;
    } finally {
      deciding = false;
      for (const [button] of reviewActions) button.disabled = false;
    }
  }

  $('bmEditBtn').addEventListener('click', () => {
    catalog = null;
    modelCache.clear();
    search.value = '';
    $('beReportedSection').hidden = $('beOtherSection').hidden = true;
    dialog.showModal();
    selectStep();
    loadCatalog();
  });
  $('beSelect').addEventListener('click', (event) => {
    const clicked = event.target.closest('[data-scene]');
    if (!clicked || !catalog) return;
    const entry = catalog.entries.find((item) => item.id === clicked.dataset.scene);
    if (entry?.editable) configure(entry);
  });
  search.addEventListener('input', drawCatalog);
  $('beRetryCatalog').addEventListener('click', loadCatalog);
  $('beBack').addEventListener('click', selectStep);
  key.addEventListener('change', loadModels);
  model.addEventListener('change', updateStart);
  manualModel.addEventListener('input', updateStart);
  prompt.addEventListener('input', updateStart);
  filter.addEventListener('input', drawModels);
  $('beRetryModels').addEventListener('click', loadModels);
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (start.disabled) return;
    submitting = true;
    updateStart();
    $('beBack').disabled = true;
    submitStatus.textContent = 'Starting edit…';
    try {
      const {job} = await request(base, {
        sceneId: selected.id, upstream: key.value, model: modelValue(),
        effort: effort.value, prompt: prompt.value.trim(),
      });
      jobsError('');
      replaceJob(job);
      dialog.close();
    } catch (error) {
      submitStatus.textContent = error.message;
    } finally {
      submitting = false;
      $('beBack').disabled = false;
      updateStart();
    }
  });
  jobsBox.addEventListener('click', async (event) => {
    const button = event.target.closest('[data-edit-job]');
    if (!button) return;
    const job = jobs.find((item) => item.id === button.dataset.editJob);
    if (!job) return;
    if (job.state === 'ready') { openReview(job); return; }
    if (pendingDismissals.has(job.id)) return;
    pendingDismissals.add(job.id);
    button.disabled = true;
    jobsError('');
    try {
      await request(endpoint(job.id, 'dismiss'), {});
      ++jobRevision;
      jobs = jobs.filter((item) => item.id !== job.id);
    } catch (error) {
      jobsError(error.message);
    } finally {
      pendingDismissals.delete(job.id);
      drawJobs();
    }
  });
  for (const [button, keep] of reviewActions) {
    button.addEventListener('click', () => decide(keep));
  }
  for (const [popup, busy] of [[dialog, () => submitting], [review, () => deciding]]) {
    popup.addEventListener('click', (event) => {
      if (event.target.closest('[data-be-close]') && !busy()) popup.close();
    });
    popup.addEventListener('cancel', (event) => { if (busy()) event.preventDefault(); });
  }
  dialog.addEventListener('close', () => {
    selected = null;
    ++catalogRevision;
    ++modelRevision;
    frame('beCurrentFrame');
  });
  review.addEventListener('close', () => {
    reviewing = null;
    frame('beOriginal');
    frame('beEdited');
  });
  pollJobs();
  setInterval(() => {
    if (!document.hidden && $('panel-tests').classList.contains('active')) pollJobs();
  }, 3000);
})();
''';
