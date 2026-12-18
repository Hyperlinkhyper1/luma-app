# SHORT FILM BENCHMARK — A HYPERDETAILED SPACE BATTLE

Make a 30–45 second real-time short film of a hyperdetailed, realistic space
battle between MEGA capital ships, surrounded by swarms of smaller craft,
rendered live in the browser. Invent the factions, ship designs and story
yourself. Judges watch it like a film trailer: does the scale feel immense,
is it beautifully shot, and does it tell a story in under a minute?

## The battle

- At least two MEGA ships, each several kilometres long, from two clearly
  different design languages. Their hulls carry layered greebling and real
  structure: armour plates with panel lines and scorch marks, superstructure,
  hangar bays with lit interiors, radiators, docking arms, rows of turrets
  that track their targets, engine blocks with glowing exhaust, thousands of
  tiny lit windows that give away their size. Close passes must reveal more
  detail, not blurrier texture.
- Lots of smaller ships: at least 300 fighters, bombers and frigates in the
  fight at once, in squadrons that fly in formation, break, dogfight, strafe
  the capital ships and launch from the hangars. Give the small craft their
  own silhouettes per faction and visible manoeuvring thrusters.
- Make the scale readable: a fighter skimming a hull should look like a gnat
  on a cliff face. Use atmospheric haze from debris and gas, depth of field
  and slow, heavy motion for the giants against fast, nimble motion for the
  fighters.
- Make it feel physically real. Ships move with inertia and turn by firing
  thrusters; projectiles and missiles travel at believable speeds and leave
  trails; there are no sounds of explosions in the vacuum unless they are
  heard through a hull. Explosions in space are spherical, flash and fade,
  throw out glowing debris that keeps drifting, and do not billow like fire
  on Earth. Shields, point-defence fire, flak bursts, beam weapons and
  hull breaches venting atmosphere are all welcome, each with a distinct look.
- The setting is a place, not a black void: a planet or moon with an
  atmosphere and a terminator line, a star that lights everything from one
  side with hard shadows, a nebula or galactic band, a ring system or an
  asteroid field. Lighting from engines, explosions and weapons lights up
  nearby hulls.
- The story has a turning point the scale makes epic: one MEGA ship's death
  (breaking apart along its spine, falling into the planet's atmosphere, or
  its reactor going critical) or a decisive manoeuvre. Make the destruction
  structural: pieces separate along the hull's own sections, not a sphere
  of particles.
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
