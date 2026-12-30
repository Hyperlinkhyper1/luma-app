// The report's line chart and what makes it answer to the mouse. Both functions
// also go into the report as text, so they may use nothing from outside.

/// spec: { series: [{ name, color, dash, values: [number|null] }], unit, zero, bands: [{ from, to, name }], height, width, labels, months }
export function drawLines(spec) {
  const W = spec.width ?? 760, H = spec.height ?? 300;
  const left = 46, right = spec.labels === false ? 10 : 118, top = 14, bottom = 26;
  const months = spec.months ?? 60;
  const all = spec.series.flatMap((s) => s.values.slice(0, months)).filter((v) => v !== null && v !== undefined);
  let low = spec.zero === false ? Math.min(...all) : Math.min(0, ...all), high = Math.max(...all, spec.zero === false ? -Infinity : 0);
  if (!Number.isFinite(low) || !Number.isFinite(high)) { low = 0; high = 1; }
  if (high - low < 1e-9) high = low + 1;
  const rough = (high - low) / (H < 200 ? 3 : 5);
  const power = 10 ** Math.floor(Math.log10(rough));
  const step = [1, 2, 2.5, 5, 10].map((k) => k * power).find((k) => k >= rough);
  low = Math.floor(low / step + 1e-9) * step;
  high = Math.ceil(high / step - 1e-9) * step;
  const x = (m) => left + (m - 0.5) / months * (W - left - right);
  const y = (v) => top + (high - v) / (high - low) * (H - top - bottom);
  const digits = step < 0.1 ? 2 : step < 1 ? 1 : step % 1 ? 1 : 0;
  const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
  let out = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(spec.title ?? 'Chart')}" data-left="${left}" data-right="${right}" data-months="${months}">`;
  for (const b of spec.bands ?? []) {
    const from = x(b.from) - (x(2) - x(1)) / 2, to = x(Math.min(months, b.to)) + (x(2) - x(1)) / 2;
    out += `<rect class="band" x="${from.toFixed(1)}" y="${top}" width="${Math.max(0, to - from).toFixed(1)}" height="${H - top - bottom}"><title>${esc(b.name)}</title></rect>`;
  }
  for (let v = low; v <= high + step / 2; v += step) {
    const zero = Math.abs(v) < step / 1000;
    out += `<line class="${zero ? 'zero' : 'grid'}" x1="${left}" x2="${W - right}" y1="${y(v).toFixed(1)}" y2="${y(v).toFixed(1)}"/><text x="${left - 7}" y="${(y(v) + 4).toFixed(1)}" text-anchor="end">${zero ? 0 : v.toFixed(digits)}</text>`;
  }
  const years = Math.round(months / 12);
  if (years > 1) for (let i = 0; i < years; i++) out += `<text x="${((x(i * 12 + 1) + x(i * 12 + 12)) / 2).toFixed(1)}" y="${H - 7}" text-anchor="middle">${W < 420 ? i + 1 : `Year ${i + 1}`}</text>`;
  else ['Jan', 'Mar', 'May', 'Jul', 'Sep', 'Nov'].forEach((n, i) => { out += `<text x="${x(i * 2 + 1).toFixed(1)}" y="${H - 7}" text-anchor="middle">${n}</text>`; });
  const ends = [];
  for (const s of spec.series) {
    let d = '', last = -1, open = false;
    s.values.slice(0, months).forEach((v, i) => {
      if (v === null || v === undefined) { open = false; return; }
      d += `${open ? 'L' : 'M'}${x(i + 1).toFixed(1)} ${y(v).toFixed(1)}`;
      open = true; last = i;
    });
    if (last < 0) continue;
    out += `<path d="${d}" fill="none" stroke="${s.color}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"${s.dash ? ' stroke-dasharray="6 4"' : ''}/>`;
    const px = x(last + 1), py = y(s.values[last]);
    out += `<circle cx="${px.toFixed(1)}" cy="${py.toFixed(1)}" r="4" fill="${s.color}" stroke="#fff" stroke-width="2"/>`;
    ends.push({ at: py, px, s, last });
  }
  if (spec.labels !== false) {
    ends.sort((a, b) => a.at - b.at);
    let floor = top + 2;
    const placed = ends.map((e) => { const at = Math.max(e.at, floor); floor = at + 15; return at; });
    for (let i = placed.length - 1, most = H - bottom; i >= 0; i--) { placed[i] = Math.min(placed[i], most); most = placed[i] - 15; }
    ends.forEach((e, i) => {
      const lx = W - right + 12;
      out += `<path class="lead" d="M${(e.px + 5).toFixed(1)} ${e.at.toFixed(1)}L${lx - 3} ${placed[i].toFixed(1)}"/><circle cx="${lx + 4}" cy="${placed[i].toFixed(1)}" r="4" fill="${e.s.color}"/><text class="name" x="${lx + 12}" y="${(placed[i] + 4).toFixed(1)}">${esc(e.s.name.length > 14 ? `${e.s.name.slice(0, 13)}…` : e.s.name)}</text>`;
    });
  }
  return `${out}<line class="cross" y1="${top}" y2="${H - bottom}" x1="0" x2="0" visibility="hidden"/></svg>`;
}

/// Hover read-outs, and the menu that puts another figure in the first chart.
export function wireReport(root, draw) {
  const doc = root.ownerDocument ?? root;
  const holder = root.querySelector('#airline-charts');
  if (!holder) return;
  const charts = JSON.parse(holder.textContent);
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const tip = doc.createElement('div');
  tip.className = 'tip';
  tip.hidden = true;
  (root.body ?? root).append(tip);
  for (const box of root.querySelectorAll('[data-chart]')) {
    let spec = charts[box.dataset.chart];
    const menu = box.querySelector('select');
    menu?.addEventListener('change', () => {
      spec = charts[menu.value];
      box.querySelector('.plot').innerHTML = draw(spec);
      box.querySelector('.unit').textContent = spec.unit;
    });
    const plot = box.querySelector('.plot');
    let month = null;
    const hide = () => { tip.hidden = true; month = null; plot.querySelector('.cross')?.setAttribute('visibility', 'hidden'); };
    const show = (m, clientX, clientY) => {
      const svg = plot.querySelector('svg');
      month = m;
      const left = +svg.dataset.left, right = +svg.dataset.right, months = +svg.dataset.months;
      const at = left + (m - 0.5) / months * (svg.viewBox.baseVal.width - left - right);
      const cross = svg.querySelector('.cross');
      cross.setAttribute('x1', at);
      cross.setAttribute('x2', at);
      cross.setAttribute('visibility', 'visible');
      tip.replaceChildren();
      const head = doc.createElement('b');
      const band = (spec.bands ?? []).filter((b) => m >= b.from && m <= b.to).map((b) => b.name).join(', ');
      head.textContent = `${names[(m - 1) % 12]}, year ${Math.floor((m - 1) / 12) + 1}${band ? ` · ${band}` : ''}`;
      tip.append(head);
      spec.series.map((s) => ({ s, v: s.values[m - 1] })).sort((a, b) => (b.v ?? -Infinity) - (a.v ?? -Infinity)).forEach(({ s, v }) => {
        const line = doc.createElement('span');
        const dot = doc.createElement('i');
        dot.style.background = s.color;
        const value = doc.createElement('em');
        value.textContent = v === null || v === undefined ? 'bankrupt' : v.toFixed(spec.digits ?? 1);
        line.append(dot, s.name, value);
        tip.append(line);
      });
      tip.hidden = false;
      const wide = (doc.defaultView ?? window).innerWidth;
      tip.style.left = `${Math.max(6, Math.min(wide - tip.offsetWidth - 8, clientX + 14))}px`;
      tip.style.top = `${Math.max(6, clientY - tip.offsetHeight - 12)}px`;
    };
    plot.addEventListener('pointermove', (e) => {
      const svg = plot.querySelector('svg');
      const r = svg.getBoundingClientRect();
      const left = +svg.dataset.left, right = +svg.dataset.right, months = +svg.dataset.months;
      const px = (e.clientX - r.left) / r.width * svg.viewBox.baseVal.width;
      show(Math.max(1, Math.min(months, Math.ceil((px - left) / (svg.viewBox.baseVal.width - left - right) * months))), e.clientX, e.clientY);
    });
    plot.addEventListener('pointerleave', hide);
    plot.addEventListener('blur', hide);
    plot.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
      e.preventDefault();
      const r = plot.getBoundingClientRect();
      show(Math.max(1, Math.min(spec.months ?? 60, (month ?? 0) + (e.key === 'ArrowRight' ? 1 : -1))), r.left + r.width / 2, r.top + 60);
    });
  }
  for (const b of root.querySelectorAll('[data-print]')) b.addEventListener('click', () => (doc.defaultView ?? window).print());
}
