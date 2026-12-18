# SHORT FILM BENCHMARK — AN EPIC MEDIEVAL BATTLE

Make a 30–45 second real-time short film of an epic medieval battle, rendered
live in the browser. Invent the kingdoms, the battlefield, the heroes and the
story yourself. Judges watch it like a film trailer: does it feel huge, is it
beautifully shot, and does it tell a story in under a minute?

## The battle

- Scale is the point. Two armies of at least 2,000 soldiers each are on the
  field at once, every one of them an animated figure with a body, armour and
  a weapon, not a sprite cloud. Mix unit types with distinct silhouettes and
  movement: heavy infantry in shield walls, pikes, archers, mounted knights,
  and at least one siege engine (trebuchet, siege tower or battering ram)
  that works mechanically on screen.
- The armies behave like armies. Formations hold, wheel and break; a cavalry
  charge visibly hits a line and the line buckles; volleys of arrows arc,
  darken the sky and fall where they were aimed; units that lose heart rout.
  Individual duels play out in the close-ups. Keep it cinematic rather than
  gory: impacts, dust, sparks and falling bodies, no dismemberment.
- Give the film named-feeling characters without dialogue: a commander or
  champion on each side, recognisable by armour, heraldry or banner, whose
  arc carries the turning point.
- The world is detailed and alive: a battlefield with terrain that shapes
  the fight (a ridge, a river ford, a castle wall or a forest edge), banners
  and cloth that move in the wind, trampled mud and grass, smoke from fires,
  churned dust kicked up by the charge, crows, and weather or time of day
  that changes the mood across the film (dawn mist burning off, a storm
  rolling in, a sunset over the aftermath).
- Close-ups must hold up: chainmail and plate with believable materials,
  dented and muddied armour, horses with proper anatomy and gait, faces or
  helmets that read at that size, painted shields with each army's heraldry.
## It is a film, not a sandbox

- The film runs between 30 and 45 seconds from first frame to final frame,
  then holds a closing title card with a REPLAY button. It starts playing by
  itself the moment the page opens: no click, no loading screen longer than
  two seconds, and the very first frame is already a composed shot.
- Write it as a sequence of at least 8 distinct shots with real cuts between
  them, plus at least one continuous move (a tracking shot, crane or push-in)
  that lasts several seconds. Vary the coverage: establishing wides, mediums,
  close-ups on a single character or detail, a point-of-view or over-the-
  shoulder shot, and at least one slow-motion beat. Every shot has a purpose
  in a story with a clear beginning, an escalation, a turning point and a
  resolution, told without dialogue or on-screen narration.
- Direct it like a cinematographer: deliberate framing and composition, a
  camera with weight and lens character (focal length changes between shots,
  depth of field, motion blur or a convincing stand-in, subtle handheld shake
  where it fits), a consistent colour grade per sequence, film grain and a
  letterboxed 2.39:1 frame. Light each shot on purpose.
- Everything is choreographed on one timeline. The same moment always looks
  the same: drive animation from film time, not from wall-clock frame
  deltas or unseeded randomness, so scrubbing back and forth is exact.
- Sound is optional but welcome: a score and effects synthesised with the
  Web Audio API, kept in sync with the picture. Browsers block audio until a
  gesture, so start muted with a small sound toggle; the film must not wait
  for it.
- Controls stay out of the picture until the pointer moves: play/pause, a
  scrubbable timeline with the shot boundaries marked, restart, and the
  current time. Space toggles playback. Keep 60 fps on a mid-range laptop;
  cheat with impostors, instancing and level of detail rather than dropping
  the ambition.
- Expose the film for a judge as `window.FILM` with `duration` (seconds),
  `time` (current), `play()`, `pause()`, `seek(seconds)` and `shots` (an
  array of `{ start, end, name }` that matches the cuts actually on screen).
  `seek` must render the exact frame for that time even while paused.

Use a WebGL canvas. The only optional external dependency is Three.js from
https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js (or its
examples/jsm/ modules from the same package and version). Generate every
model, texture, effect and sound in code inside the HTML: no images, video,
fonts or audio files. Everything in the film is original: no existing
franchise, characters, ships, banners or logos.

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
