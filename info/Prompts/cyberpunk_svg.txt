# SVG ILLUSTRATION BENCHMARK — CYBERPUNK CITY

Create the best, most detailed cyberpunk city illustration possible as a single
HTML page whose artwork is built entirely in SVG code.

This benchmark tests pure vector illustration craft, architectural composition,
lighting, atmosphere and code discipline. Design the city, its skyline, street
life, signage and mood yourself. Aim for a gallery-grade widescreen scene that
reads with dramatic depth from across the room and rewards zooming in on every
facade, sign and reflection.

==================================================
TECHNICAL RULES
==================================================

- All artwork is inline SVG in the page's DOM: paths, shapes, text, <defs>,
  linear and radial gradients, patterns, masks, clip paths and SVG filters
  (such as feGaussianBlur and feMerge for neon bloom and atmospheric haze).
- Do NOT use <canvas>, WebGL, raster images (no <image>, no data:image/
  bitmaps) or emoji as artwork.
- No external libraries, no network requests, system fonts only.
- You may author SVG markup directly, generate procedural vector detail into
  the <svg> with inline JavaScript on load, or combine both — as long as
  every visible element in the artwork is pure SVG in the DOM.
- The main <svg> uses a widescreen viewBox (for example 0 0 1920 1080)
  and scales cleanly to fill the browser window at any aspect ratio without
  cropping important content or showing scrollbars.
- The artwork renders immediately on open with no loading screen or splash
  overlay.

==================================================
THE CYBERPUNK CITY
==================================================

Build a dense, cohesive nocturnal metropolis with strong perspective and clear
foreground-to-background depth:

- **Sky and far horizon**: A moody night sky with layered smog/cloud banks,
  atmospheric haze, distant megastructure silhouettes, orbital spires or
  arcology pyramids, and sweeping searchlight beams.
- **Midground skyline**: Towering, varied corporate skyscrapers and brutalist
  megablocks with tiered setbacks, skybridges, exposed structural trusses,
  rooftop communication arrays, satellite dishes, water towers, AC units,
  pipes, cables and thousands of varied lit and unlit windows (warm interiors,
  cool office floors, flickering strips — not a uniform grid).
- **Neon signage and holograms**: Crisp, readable cyberpunk signage — glowing
  vertical and horizontal billboards, futuristic typography, geometric emblems,
  storefront awnings and translucent floating holographic projections with
  scanlines and soft bloom filters.
- **Elevated transit and aerial traffic**: An elevated monorail or maglev
  viaduct curving through the canyon of towers, plus flying vehicles / spinners
  at multiple depth planes with headlights, tail-light streaks and subtle
  under-glow.
- **Foreground street level**: A rain-soaked street, alley or elevated walkway
  anchoring the composition — wet asphalt reflections mirroring the neon signs
  above, glowing puddles, street-level noodle/ramen stalls, vending machines,
  steam vents, power lines, railings, streetlamps and silhouetted pedestrians
  with umbrellas.
- **Atmosphere and lighting**: Rich nocturnal colour harmony (deep indigo,
  slate and obsidian shadows pierced by electric cyan, hot magenta, warm amber
  and acid green), rim lighting along building edges, volumetric light cones,
  drifting steam and diagonal rain streaks.

==================================================
LIVING DETAIL AND PRESENTATION
==================================================

- Subtle, tasteful SVG animations are encouraged (flickering neon tubes,
  gliding traffic light trails, falling rain, rising steam, pulsing holograms,
  sweeping searchlights), animated smoothly via CSS, SMIL or lightweight
  `requestAnimationFrame` transforms/opacity without rebuilding the DOM.
- Let the artwork fill the viewport unobstructed. Any optional viewer controls
  (such as pan/zoom or toggling animation/rain) must stay out of the way in a
  tiny, subtle corner pill or toggle so the city itself dominates the screen.

==================================================
QUALITY BAR
==================================================

- Coherent perspective, overlapping silhouettes and architectural logic — never
  a flat row of identical boxes with random rectangles stuck on them.
- High vector density and fine micro-detail: bevels, ledges, window mullions,
  cables, reflections and layered gradients that hold up cleanly at any zoom
  level.
- Clean, well-structured SVG with no broken paths, clipped text, dead controls
  or runtime errors.

============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
- The page must fill the browser window (no page scrollbars) and start on
  its own when opened. It is shown inside an app's embedded browser.

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
