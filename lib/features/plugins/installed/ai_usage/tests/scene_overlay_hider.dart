/// A script run in a benchmark scene before its own, that keeps everything
/// the scene draws over itself hidden: headings, stats, control panels,
/// tooltips, toasts, loading and error screens. The arena runs it so voters
/// judge the scenes and nothing else, whatever the model put on top.
///
/// "The scene" is every canvas covering at least 15% of the page and at
/// least half as much as the largest canvas, so a minimap is not one. Each
/// of them, and the elements holding it, stay; any other element whose box
/// overlaps one of them is hidden with `display: none !important`, so it
/// takes no clicks either. A panel beside the canvas, not over it, stays.
/// A page with no canvas that large is left alone: there the page is the
/// scene. The arena doesn't run this on the website tests at all, since
/// some of them draw their background on a canvas.
///
/// Scenes add their overlays late and move them around, so the page is
/// checked again on every DOM change outside what is already hidden (at most
/// every 100 ms), on resize, and once a second. Something hidden stays
/// hidden, even if the scene later moves it off the canvas, for as long as
/// the canvas it covered is still part of the scene.
const sceneOverlayHider = r'''
(() => {
  if (window.__lumaOverlayHider) return;
  window.__lumaOverlayHider = true;
  const MARK = 'data-luma-overlay-hidden';
  const SKIP = new Set(['SCRIPT', 'STYLE', 'LINK', 'META', 'TEMPLATE',
    'NOSCRIPT', 'TITLE', 'BASE']);
  const hidden = new Map();
  let style = null;

  const ensureStyle = () => {
    if (style && style.isConnected) return;
    style = document.createElement('style');
    style.textContent = '[' + MARK + ']{display:none!important}';
    (document.head || document.documentElement).appendChild(style);
  };

  const overlap = (a, b) =>
    Math.max(0, Math.min(a.right, b.right) - Math.max(a.left, b.left)) *
    Math.max(0, Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top));

  const sceneCanvases = () => {
    const view = { left: 0, top: 0, right: innerWidth, bottom: innerHeight };
    const all = [];
    let largest = 0;
    for (const canvas of document.getElementsByTagName('canvas')) {
      if (canvas.closest('[' + MARK + ']')) continue;
      const rect = canvas.getBoundingClientRect();
      const area = overlap(rect, view);
      largest = Math.max(largest, area);
      all.push({ canvas, rect, area });
    }
    const least = Math.max(innerWidth * innerHeight * 0.15, largest / 2);
    return all.filter(c => c.area > 0 && c.area >= least);
  };

  const hide = (el, canvas) => {
    hidden.set(el, canvas);
    el.setAttribute(MARK, '');
  };

  // Lets go of whatever was hidden for a canvas that is no longer part of
  // the scene, such as a full-size canvas a scene drew a texture on and
  // then dropped. True when anything was let go.
  const release = scenes => {
    const live = new Set(scenes.map(s => s.canvas));
    let released = false;
    for (const [el, canvas] of hidden) {
      if (!el.isConnected) {
        hidden.delete(el);
      } else if (!live.has(canvas)) {
        hidden.delete(el);
        el.removeAttribute(MARK);
        released = true;
      } else if (!el.hasAttribute(MARK)) {
        el.setAttribute(MARK, '');
      }
    }
    return released;
  };

  const scan = () => {
    if (!document.body) return;
    ensureStyle();
    let scenes = sceneCanvases();
    if (release(scenes)) scenes = sceneCanvases();
    if (!scenes.length) return;
    const keep = new Set();
    for (const { canvas } of scenes) {
      for (let n = canvas; n; n = n.parentElement) keep.add(n);
    }
    const covered = el => {
      const rect = el.getBoundingClientRect();
      return scenes.find(s => overlap(rect, s.rect) > 4);
    };
    const visit = parent => {
      for (const child of parent.children) {
        if (SKIP.has(child.tagName) || child.hasAttribute(MARK)) continue;
        if (keep.has(child)) {
          visit(child);
          continue;
        }
        const scene = covered(child);
        if (scene) hide(child, scene.canvas);
        else visit(child);
      }
    };
    visit(document.body);
  };

  let queued = false;
  let last = 0;
  const schedule = () => {
    if (queued) return;
    queued = true;
    setTimeout(() => {
      queued = false;
      last = Date.now();
      scan();
    }, Math.max(0, 100 - (Date.now() - last)));
  };

  // A canvas added to, or resized inside, something hidden may be the real
  // scene arriving late, e.g. into a container that looked empty while a
  // smaller canvas stood in for the scene. Shows its hidden ancestors again
  // so the next scan can judge it. True when anything was shown.
  const free = canvas => {
    let freed = false;
    for (let n = canvas; n; n = n.parentElement) {
      if (hidden.has(n)) {
        hidden.delete(n);
        n.removeAttribute(MARK);
        freed = true;
      }
    }
    return freed;
  };

  const start = () => {
    scan();
    new MutationObserver(records => {
      let freed = false;
      let dirty = false;
      for (const r of records) {
        const target =
          r.target.nodeType === 1 ? r.target : r.target.parentElement;
        if (!target) continue;
        const canvases = target.tagName === 'CANVAS' ? [target] : [];
        for (const n of r.addedNodes) {
          if (n.nodeType !== 1) continue;
          if (n.tagName === 'CANVAS') canvases.push(n);
          else canvases.push(...n.getElementsByTagName('canvas'));
        }
        for (const canvas of canvases) {
          if (canvas.closest('[' + MARK + ']') && free(canvas)) freed = true;
        }
        if (!target.closest('[' + MARK + ']')) dirty = true;
      }
      if (freed) scan();
      else if (dirty) schedule();
    }).observe(document.documentElement, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['style', 'class', 'hidden', 'width', 'height'],
    });
    addEventListener('resize', schedule);
    addEventListener('load', schedule);
    setInterval(schedule, 1000);
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  } else {
    start();
  }
})();
''';
