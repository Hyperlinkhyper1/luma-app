/* The 112 Notifications map. Dart sends the alerts in through window.A112 and
 * this page draws them: one symbol per service, larger when it is urgent,
 * fainter as it ages, plus the animation for an alert that just came in. */
(function () {
  'use strict';

  const light = new URLSearchParams(location.search).get('theme') === 'light';
  if (light) document.body.classList.add('light');

  const WHITE = '#ffffff';
  const DARK = '#221e2e';
  const SERVICES = {
    ambulance: { color: '#f5b700', ink: DARK, path: 'M10 3h4v7h7v4h-7v7h-4v-7H3v-4h7z' },
    fire: {
      color: '#e5383b', ink: WHITE,
      path: 'M19.48 12.35c-1.57-4.08-7.16-4.3-5.81-10.23.1-.44-.37-.78-.75-.55C9.29 3.71 6.68 8 8.87 13.62c.18.46-.36.89-.75.59-1.81-1.37-2-3.34-1.84-4.75.06-.52-.62-.77-.91-.34C4.69 10.16 4 11.84 4 14.37c.38 5.6 5.11 7.32 6.81 7.54 2.43.31 5.06-.14 6.95-1.87 2.08-1.93 2.84-5.01 1.72-7.69z',
    },
    police: { color: '#2f6fed', ink: WHITE, path: 'M12 2L4 5.5v5.5c0 5 3.4 9.7 8 11 4.6-1.3 8-6 8-11V5.5z' },
    helicopter: {
      color: '#9b5de5', ink: WHITE,
      path: 'M4 4h17v2h-7v2c4 0 7 2.5 7 6 0 1.7-1.3 3-3 3h-6c-2.8 0-4.6-1.6-5.2-4.2L2 11V7.5h2L5.5 10h6V6H4zM9 19h11v2H9z',
    },
    water: {
      color: '#0b9a9a', ink: WHITE,
      path: 'M2 6c2.5 0 2.5 2 5 2s2.5-2 5-2 2.5 2 5 2 2.5-2 5-2v3c-2.5 0-2.5 2-5 2s-2.5-2-5-2-2.5 2-5 2-2.5-2-5-2zM2 13c2.5 0 2.5 2 5 2s2.5-2 5-2 2.5 2 5 2 2.5-2 5-2v3c-2.5 0-2.5 2-5 2s-2.5-2-5-2-2.5 2-5 2-2.5-2-5-2z',
    },
  };
  const COUNTRY = [[3.25, 50.72], [7.25, 53.58]];
  const DROP_MS = 900;
  const ARRIVAL_MS = 7200;

  function sendToDart(name, args) {
    try {
      if (window.chrome && window.chrome.webview) {
        window.chrome.webview.postMessage(JSON.stringify({ name, args }));
      } else if (window.flutter_inappwebview) {
        window.flutter_inappwebview.callHandler('alerts_bridge', name, args);
      }
    } catch (e) { /* no host attached */ }
  }

  function drawSymbol(service) {
    const size = 76;
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = size;
    const ctx = canvas.getContext('2d');
    ctx.beginPath();
    ctx.arc(size / 2, size / 2, size / 2 - 5, 0, Math.PI * 2);
    ctx.fillStyle = service.color;
    ctx.fill();
    ctx.lineWidth = 5;
    ctx.strokeStyle = light ? WHITE : '#17141f';
    ctx.stroke();
    ctx.translate(size / 2 - 19.2, size / 2 - 19.2);
    ctx.scale(1.6, 1.6);
    ctx.fillStyle = service.ink;
    ctx.fill(new Path2D(service.path));
    return canvas;
  }

  const map = new maplibregl.Map({
    container: 'map',
    style: 'https://tiles.openfreemap.org/styles/' + (light ? 'positron' : 'dark'),
    bounds: COUNTRY,
    fitBoundsOptions: { padding: 24 },
    maxBounds: [[-1.5, 48.8], [12, 55.4]],
    attributionControl: false,
    dragRotate: false,
    pitchWithRotate: false,
  });
  map.touchZoomRotate.disableRotation();
  map.addControl(new maplibregl.NavigationControl({ showCompass: false }), 'bottom-left');
  map.addControl(new maplibregl.AttributionControl({ compact: true }), 'bottom-right');

  /* The Windows host forwards the wheel but never the mouse position, so it
     sends the pointer separately and scrolling zooms around that. */
  let hostPointer = null;
  map.scrollZoom.disable();
  map.getContainer().addEventListener('wheel', (e) => {
    e.preventDefault();
    const step = e.deltaMode === 1 ? e.deltaY * 0.08 : e.deltaY * 0.0035;
    const zoom = Math.max(map.getMinZoom(), Math.min(map.getMaxZoom(), map.getZoom() - step));
    const at = e.clientX || e.clientY ? { x: e.clientX, y: e.clientY } : hostPointer;
    map.easeTo({ zoom, duration: 90, ...(at && { around: map.unproject([at.x, at.y]) }) });
  }, { passive: false });

  let ready = false;
  let alerts = [];
  let selected = null;
  const landing = new Set();

  function render() {
    if (!ready) return;
    map.getSource('alerts').setData({
      type: 'FeatureCollection',
      features: alerts.filter((a) => !landing.has(a.id) && SERVICES[a.service]).map((a) => ({
        type: 'Feature',
        geometry: { type: 'Point', coordinates: [a.lon, a.lat] },
        properties: {
          id: a.id, service: a.service, size: a.urgent ? 1 : 0.76, age: a.age, selected: a.id === selected,
        },
      })),
    });
  }

  map.on('error', (e) => {
    sendToDart('mapError', [String((e && e.error && e.error.message) || 'unknown')]);
  });

  map.on('load', () => {
    for (const [name, service] of Object.entries(SERVICES)) {
      const canvas = drawSymbol(service);
      const image = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height);
      map.addImage('alert-' + name, image, { pixelRatio: 2 });
    }
    map.addSource('alerts', { type: 'geojson', data: { type: 'FeatureCollection', features: [] } });
    map.addLayer({
      id: 'alerts-selected',
      type: 'circle',
      source: 'alerts',
      filter: ['get', 'selected'],
      paint: {
        'circle-radius': ['interpolate', ['linear'], ['zoom'], 6, 15, 12, 25],
        'circle-color': light ? DARK : WHITE,
        'circle-opacity': 0.16,
        'circle-stroke-width': 2.5,
        'circle-stroke-color': light ? DARK : WHITE,
      },
    });
    map.addLayer({
      id: 'alerts-symbol',
      type: 'symbol',
      source: 'alerts',
      layout: {
        'icon-image': ['concat', 'alert-', ['get', 'service']],
        'icon-size': ['interpolate', ['linear'], ['zoom'],
          6, ['*', 0.5, ['get', 'size']],
          9, ['*', 0.78, ['get', 'size']],
          13, ['get', 'size']],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        'symbol-sort-key': ['-', 0, ['get', 'age']],
      },
      paint: {
        'icon-opacity': ['case', ['get', 'selected'], 1,
          ['interpolate', ['linear'], ['get', 'age'], 10, 1, 60, 0.7, 360, 0.4]],
      },
    });
    map.on('click', (e) => {
      const r = 8;
      const box = [[e.point.x - r, e.point.y - r], [e.point.x + r, e.point.y + r]];
      const hits = map.queryRenderedFeatures(box, { layers: ['alerts-symbol'] });
      sendToDart('select', [hits.length ? hits[0].properties.id : null]);
    });
    map.on('mouseenter', 'alerts-symbol', () => { map.getCanvas().style.cursor = 'pointer'; });
    map.on('mouseleave', 'alerts-symbol', () => { map.getCanvas().style.cursor = ''; });
    ready = true;
    render();
    sendToDart('mapReady', []);
  });

  function element(className, parent) {
    const node = document.createElement('div');
    node.className = className;
    parent.appendChild(node);
    return node;
  }

  function announce(alert) {
    const service = SERVICES[alert.service];
    if (!service) return;
    const root = document.createElement('div');
    root.style.setProperty('--service', service.color);
    element('ring', root);
    element('ring', root);
    element('ring glow', root);
    element('dot', root).appendChild(drawSymbol(service));
    const label = element('label', root);
    label.append(alert.title);
    label.appendChild(document.createElement('span')).textContent = alert.note;
    const marker = new maplibregl.Marker({ element: root, anchor: 'center' })
      .setLngLat([alert.lon, alert.lat]).addTo(map);
    root.classList.add('arrival');

    landing.add(alert.id);
    render();
    setTimeout(() => { landing.delete(alert.id); render(); }, DROP_MS);
    setTimeout(() => {
      root.classList.add('leaving');
      setTimeout(() => marker.remove(), 450);
    }, ARRIVAL_MS);
  }

  window.A112 = {
    map,
    setAlerts(list) { alerts = list; render(); },
    announce,
    select(id) { selected = id; render(); },
    focus(lat, lon, zoom) {
      map.flyTo({ center: [lon, lat], zoom: Math.max(map.getZoom(), zoom), speed: 1.6 });
    },
    home() { map.fitBounds(COUNTRY, { padding: 24, duration: 800 }); },
    setPointer(x, y) { hostPointer = { x, y }; },
  };
})();
