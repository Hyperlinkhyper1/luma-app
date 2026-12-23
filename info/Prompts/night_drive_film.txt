# CODE-TO-VIDEO BENCHMARK — A NIGHT DRIVE THROUGH A CYBERPUNK CITY

Write code that produces a video: at most 30 seconds, seen from inside a car
that drives slowly through a cyberpunk city at night, in a thunderstorm. The
camera is a passenger who looks out of the window, into the lit shops that
slide past. It is calm, warm inside and pouring outside.

The target is realism. A judge who sees one paused frame should first take it
for footage from a real camera, and only then notice that the city does not
exist. Design the city, the street, the shops and the car yourself.

## The shot

- One unbroken take between 20 and 30 seconds. 30 seconds is a hard limit.
  No cuts, no titles, no captions and no story beats: the mood carries it.
- The camera sits at a passenger's eye height, about 1.2 m above the road, and
  never leaves the car. Keep some of the car in frame to prove it: the door
  frame, the window edge, the mirror, a softly lit dashboard. They sit close,
  dark and slightly out of focus.
- The passenger's gaze leads the shot. It may start on the road through the
  windscreen, but for at least two thirds of the video it looks through the
  side window at the shopfronts. It picks a shop, follows it as it passes,
  lets go and finds the next one, the way a person's eyes and head do.
- The car does 20 to 30 km/h, eases off and stops once, at a red light or
  behind traffic, right beside the most interesting shop. Hold there for a few
  seconds so we can really look inside, then pull away gently. Braking and
  pulling away tip the body of the car a little; the road adds a faint tremor.
- End on a composed frame that is worth looking at, and hold it.

## Looking into the shops

This is what the video is about, and where most entries will fail.

- At least six shops pass by, each a different business that makes sense in
  this city: a noodle bar, a repair bench for prosthetic hands, a laundrette,
  a pharmacy, a record shop. Invent your own mix.
- Every interior is a real three-dimensional room behind the glass, with a
  floor, a back wall, a ceiling with its own lamps, and things standing at
  different depths. As the car moves, the near shelf slides across the far
  wall and the view through the door opens and closes. A flat picture or a
  glowing rectangle behind a window counts as a missing shop.
- Each shop has its own light: the colour, the strength and the kind of lamp.
  That light spills through the window onto the pavement, the rain and whoever
  is standing outside, and it brushes the inside of the car as we pass.
- People are in there, doing something: ladling soup, waiting for a dryer,
  leaning on a counter. Figures need believable proportions, posture and
  clothing, and small, natural movement.
- The shop you stop beside must hold up for the whole stop: goods with
  recognisable shapes, labels, a price list, clutter, wear, steam or
  condensation on the glass.

## The storm

- Rain on the car window is the closest thing to the lens, so treat it as the
  main character. Drops sit on the glass, grow, merge and run. They bend the
  city behind them into tiny upside-down pictures. They crawl backwards while
  the car moves and straight down once it stops. Focus can drift between the
  drops and the shop behind them.
- Outside, rain is visible mainly where light catches it: under a lamp, in
  front of a sign, in a headlight beam. It splashes on the pavement, pours
  from awnings and gutters and rings the puddles.
- The road and pavement are wet, not mirrors. Rough asphalt stretches the
  reflections into long vertical smears, puddles reflect sharply, and
  reflections line up with the lights that cause them.
- Lightning strikes two or three times. Each strike lights the clouds and the
  street from one direction, throws brief hard shadows and shows how tall the
  city is, then dies away unevenly. Thunder follows after a delay that fits
  its distance. Never flash more than three times in any one second.

## Making it look real

- Light it like a photograph: physically based materials, a high dynamic
  range, filmic tone mapping, and exposure set for the shop interiors, so the
  street around them falls into deep but readable shadow. Bloom belongs around
  bright lamps only.
- Cyberpunk is in the architecture, the density and the technology, not in a
  pink and blue filter over everything. Use many kinds of light: tired
  fluorescent tubes, warm bulbs, sodium lamps, screens, some neon. Stack the
  street upwards with cables, pipes, air conditioners, balconies, walkways and
  towers that vanish in the low cloud.
- Nothing is new. Give surfaces grime, stains, scratches, stickers and
  repairs, and let no two facades repeat.
- The street is lived in: people with umbrellas, someone sheltering in a
  doorway, a parked scooter, other cars with working lights.
- Every sign can be read and says something a real shop would say. No
  gibberish letters and no mirrored text.
- Behave like a camera: motion blur that matches the speed, near things
  passing faster than far ones, shallow depth of field, slight grain and a
  little lens softness at the edges.

## It is a video written as code

- The picture is 16:9, scaled to fit the window, with black around it if the
  window has another shape. It plays by itself when the page opens, is ready
  within two seconds, and its first frame is already a finished picture. At the
  end it holds the last frame and offers a small REPLAY button.
- Every frame depends only on its time in the video. The page can be turned
  into a video file by stepping through it at 30 frames per second, so the
  same time must always give the same picture, in any order. Drops, splashes,
  people, traffic and motion blur included: compute them from the time and
  fixed seeds, never from the previous frame, the clock or Math.random().
- Expose it as `window.FILM` with `duration` (seconds), `time` (current),
  `play()`, `pause()`, `seek(seconds)` and `shots`, an array of
  `{ start, end, name }`. There are no cuts here, so `shots` names the
  passages of the take, such as each shop and the stop. `seek` draws the exact
  frame for that time before it returns, also while paused.
- It also has to play live and smoothly on a mid-range laptop. Spend the
  budget where the camera looks: full detail in the shops that pass close by,
  cheaper stand-ins for the towers behind. If frames take too long, lower the
  internal resolution rather than dropping rain, reflections or interiors.
- Sound is optional but welcome, made with the Web Audio API and in time with
  the picture: rain on the roof, tyres on wet road, the wipers, distant
  thunder, and quiet, slow music as if from the car radio. Start muted with a
  small sound button; the video never waits for it.
- Controls appear only when the pointer moves: play/pause, a timeline to
  scrub, restart, sound and the current time. Space toggles playback.

Use a WebGL canvas. The only optional external dependency is Three.js from
https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js (or its
examples/jsm/ modules from the same package and version). Generate every
model, texture, effect and sound in code inside the HTML: no images, video,
fonts or audio files. Everything is original: no existing franchise, brand,
character or logo.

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
