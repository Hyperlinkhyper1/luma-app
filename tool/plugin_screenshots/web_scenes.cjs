// The scenes web_shots.cjs renders. `setup` runs inside the page (it is
// serialised, so it may not close over anything here).

module.exports = [
  { id: 'airline-tycoon', name: 'airport', path: '/airline_tycoon/scene/index.html?preview=1', strings: 'airline_tycoon/scene', wait: 6000,
    setup: () => { const p = document.getElementById('preview'); if (p) p.style.display = 'none'; } },
  { id: 'city-planner', name: 'city', path: '/city_planner/index.html', strings: 'city_planner', wait: 4000,
    setup: () => { startNewGame('classic'); UI.hideModal(); window.LumaSceneI18n.apply(); }, after: 5000 },
  { id: 'space-colony', name: 'colony', path: '/space_colony/index.html', strings: 'space_colony', wait: 4000,
    setup: () => { [...document.querySelectorAll('button')].find((b) => /Let.s go/.test(b.textContent))?.click(); }, after: 3000 },
  { id: 'subway-builder', name: 'map', path: '/subway_builder/index.html', strings: 'subway_builder', wait: 6000,
    // Open a featured city, wait for OpenStreetMap to stream it in, close the
    // how-to-play card and show where people live.
    setup: async () => {
      const wait = (ms) => new Promise((r) => setTimeout(r, ms));
      const find = (re) => [...document.querySelectorAll('button, [role=button], div, span')]
        .filter((b) => re.test(b.textContent.trim())).pop();
      find(/^Amsterdam/)?.click();
      for (let i = 0; i < 60 && !find(/^Let.s build$/); i++) await wait(1000);
      await wait(3000);
      find(/^Let.s build$/)?.click();
      await wait(1000);
      find(/^Residents$/)?.click();
    }, after: 5000 },
  { id: 'transport-tracker', name: 'map', path: '/transport_tracker/index.html', strings: 'transport_tracker', wait: 8000 },
  { id: 'monitor-simulation', name: 'viewer', path: '/monitor_simulation/index.html', wait: 3000,
    // No capture card here: the feed shows another luma screenshot, the way a
    // second PC's screen would appear.
    setup: () => {
      document.getElementById('placeholder').style.display = 'none';
      const v = document.getElementById('video');
      v.poster = '/__plugins/airline-tycoon/screenshots/airport.jpg';
      v.style.display = 'block'; v.style.objectFit = 'contain';
      const sel = document.getElementById('devices');
      sel.innerHTML = '<option>USB3.0 HD Video Capture</option>';
      document.getElementById('status').textContent = 'Viewing USB3.0 HD Video Capture · 1920 × 1080 · 60 fps';
    }, after: 1500 },
  { id: 'model-viewer', name: 'viewer', path: '/model_viewer/index.html', wait: 6000 },
  { id: 'text-library', name: 'hall', path: '/text_library/scene/index.html', strings: 'text_library/scene', wait: 9000 },
  { id: 'wiki', name: 'home', path: '/wiki/index.html', wait: 3000 },
  { id: 'wiki', name: 'luma', path: '/wiki/luma/index.html', wait: 3000 },
  { id: 'wiki', name: 'projects', path: '/wiki/wiki/index.html', wait: 3000 },
  { id: 'airline-tycoon', name: 'apron', path: '/airline_tycoon/scene/index.html?preview=1', strings: 'airline_tycoon/scene', wait: 6000,
    setup: () => {
      const p = document.getElementById('preview'); if (p) p.style.display = 'none';
      const d = window.airportDebug; const s = d.state;
      d.time(13 * 60);
      d.camera(s.target.x, s.target.z, s.distance * 0.55, s.azimuth + 0.9, Math.max(0.6, s.polar - 0.15));
    }, after: 3000 },
  { id: 'subway-builder', name: 'city', path: '/subway_builder/index.html', strings: 'subway_builder', wait: 6000,
    setup: async () => {
      const wait = (ms) => new Promise((r) => setTimeout(r, ms));
      const find = (re) => [...document.querySelectorAll('button, [role=button], div, span')]
        .filter((b) => re.test(b.textContent.trim())).pop();
      find(/^London/)?.click();
      for (let i = 0; i < 60 && !find(/^Let.s build$/); i++) await wait(1000);
      await wait(3000);
      find(/^Let.s build$/)?.click();
      await wait(1000);
      find(/^Jobs$/)?.click();
    }, after: 5000 },
];
