/* Embedded webviews can report the page as hidden, which freezes
 * requestAnimationFrame and with it MapLibre's whole render loop. Use the real
 * one when it ticks and a timer when it doesn't, as Transport Tracker does. */
(function () {
  'use strict';
  const native = window.requestAnimationFrame.bind(window);
  const waiting = new Map();
  let nextId = 1;
  let scheduled = false;

  function flush(time) {
    scheduled = false;
    const callbacks = [...waiting.values()];
    waiting.clear();
    for (const callback of callbacks) {
      try { callback(time); } catch (e) { setTimeout(() => { throw e; }); }
    }
  }

  window.requestAnimationFrame = (callback) => {
    const id = nextId++;
    waiting.set(id, callback);
    if (!scheduled) {
      scheduled = true;
      let done = false;
      const once = (time) => { if (!done) { done = true; flush(time); } };
      native(once);
      setTimeout(() => once(performance.now()), 90);
    }
    return id;
  };
  window.cancelAnimationFrame = (id) => { waiting.delete(id); };
})();
