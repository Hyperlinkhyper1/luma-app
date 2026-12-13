# 3D SHOWCASE WEBSITE BENCHMARK — MERIDIAN LIFT, THE SPACE ELEVATOR

Build the launch website for Meridian Lift, a fictional passenger elevator
that climbs a cable from a platform in the open ocean to a station in orbit.
Scrolling the page IS the ride: the visitor starts under the waves and ends
among the stars. Pack it with animation and real-time 3D. This is the kind of
site people send to each other because of how it moves, and it still has to
work as a website: readable, navigable and bookable.

Every model receives this same brief. Build the finished site, not a tech
demo with a heading on top, and not a template with one spinning object.

## Runtime

- One self-contained HTML page with inline CSS and JavaScript, shown in an
  embedded browser. Nothing to click before it starts.
- The only external dependency allowed is Three.js from
  https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js and its
  examples/jsm/ modules from the same package and version. Write scroll
  handling, easing, timelines and text effects yourself. No GSAP, Lenis or
  other libraries, and no external fonts, images, models, video or audio:
  generate every mesh, texture and shader in code.
- Headings, copy, navigation, forms and prices are real semantic HTML above
  or beside the WebGL canvas. Never draw readable text only into the canvas.
- The first screen is composed and moving within three seconds of opening,
  with no "loading" text left on screen.

## The ride: seven chapters, in this order

Use normal vertical document scrolling, at least 8 screens tall on desktop.
Do not hijack the wheel or snap against the visitor. Scroll position drives
one continuous 3D world and one continuous camera path; between chapters the
scene travels, it does not swap behind a fade. Scrolling back up plays it all
exactly in reverse. A visible altitude readout counts with the ride and must
match the chapter.

1. **Departure, -40 m.** The hero. Headline "Take the long way up." exactly.
   Seen from underwater, the cable rises through moving light shafts toward
   the surface. Primary action "Reserve a cabin", secondary "See the route".
2. **The Platform, 0 km.** Break the surface into the open air: animated
   ocean with real wave displacement, the anchor platform, boats or drones at
   work, spray, a sky with a sun.
3. **The Climber, 12 km.** The cabin among the clouds. It comes apart into an
   exploded view of at least 8 labelled parts as you scroll, then reassembles.
   HTML labels stay attached to their 3D parts.
4. **The Cabins, 100 km.** The edge of space, with three cabin classes to
   choose from: Window Berth 420 credits, Observation Suite 1,150 credits,
   Night Deck 2,400 credits. Choosing one changes the 3D interior or cabin
   visibly and animates the change.
5. **The Route, 2,000 km.** Pull back until the whole Earth turns below, with
   the cable drawn to scale in spirit, the atmosphere glowing at the limb, and
   a day/night terminator with city lights. The visitor can drag to rotate it.
6. **The Station, 35,786 km.** Arrival at the orbital station: a large,
   detailed structure with moving parts (rings, docking arms, solar wings)
   and other traffic. The cabin docks.
7. **Boarding.** A booking form, a short FAQ with at least four questions and
   a footer, with the 3D world still alive behind them.

## How much motion

Aim for abundance with direction. The minimums:

- At least 6 clearly different real-time 3D set pieces across the chapters,
  each modelled in real detail. Bare primitives do not count.
- At least 20 distinct animations, spread over all seven chapters and at
  least these kinds: scroll-driven camera moves, exploding or assembling
  geometry, custom vertex or fragment shaders, instanced particles (2,000 or
  more in at least one chapter), headline text that animates by word or
  letter, number counters, line or path drawing, pointer parallax, magnetic
  or tilting controls, hover states with depth, and a shared-element
  transition from one layout to another.
- At least 5 things the visitor can directly play with, one of them in 3D by
  dragging.
- One signature moment that nobody would expect from a web page. Place it
  where the ride has earned it.
- Idle life everywhere: with the page untouched, every chapter still moves.

Motion has hierarchy. One thing leads at a time, easing has weight, related
elements share a rhythm, and text holds still while it is being read. A page
where everything wiggles at once scores lower than one with half the effects
and better timing.

## Design

Choose a strong, specific art direction and hold it from the sea floor to
orbit. Let colour, light and typography change with altitude, so that each
chapter has its own mood and they clearly belong to one journey. Use lighting,
fog, shadows, reflections and tone mapping on purpose. Avoid the default look
of AI-made sites: purple gradients on black, glass cards in a grid, a floating
blob or wireframe sphere, and neon on everything. Write the copy in the voice
of a confident travel company; no lorem ipsum and no invented awards, real
companies or customer counts.

## It must still work as a website

- A header with links to The climber, Cabins, Route and Boarding plus a
  "Reserve a cabin" button. Links travel to the right chapter, and a progress
  indicator shows where you are. On narrow screens the menu is a real button
  that reports its expanded state and closes on Escape.
- The booking form asks for name, email, cabin class and passengers (1 to 4)
  and shows a live total of cabin price times passengers. The cabin picked in
  chapter 4 carries over. Validate with a message at each field, then show a
  confirmation with the chosen cabin, passengers and total, celebrated by an
  animation. State plainly: "Demo only: nothing was booked and nothing was
  sent." Send no requests and store nothing.
- Text stays readable over the 3D world at every scroll position. Check it
  against the brightest clouds and the sunlit ocean too.
- Works at 1440, 1024, 768, 390 and 320 CSS pixels wide with no horizontal
  scrolling. Re-frame the camera for portrait instead of cropping the subject.
  Touch scrolling always moves the page; dragging the globe must not trap it.
- Keyboard focus is visible, controls have accessible names, and there is a
  skip link. With prefers-reduced-motion the camera jumps between still
  compositions, ambient motion stops, and all content is visible.
- If WebGL is missing, the page falls back to a designed static version with
  all the content.

## Performance

Hold 60 fps on a mid-range laptop and stay smooth on a phone. Use one
renderer and one animation loop, cap the pixel ratio at 2, use instancing and
level of detail, build chapters ahead of time so none of them stutters in, and
pause rendering while the tab is hidden. Handle resize without distortion.

## Hook for judges

Expose `window.SITE` with:

- `chapters`: an array of seven `{ id, name, altitudeKm, start, end }`, where
  start and end are scroll progress from 0 to 1
- `progress`: the current scroll progress from 0 to 1
- `goTo(id)`: jumps to a chapter's composed view immediately
- `stats()`: `{ fps, drawCalls, triangles, particles, animations }`, read from
  the running page. `animations` is the list of names of the distinct
  animations you built, so a judge can look for each one.

Only report what is really there. A claimed animation a judge cannot find
counts against the page.

## Judging

3D craft and detail 30%, animation quality and timing 30%, art direction and
typography 15%, the ride as one continuous journey 15%, usability and
performance 10%. Before replying, go through the ride from top to bottom and
back, open the page at 390 pixels, complete the booking once, and check that
no shader or script fails.

============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
- Use normal vertical document scrolling for the landing page, with no
  horizontal overflow. It must work when opened in an app's embedded browser.

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
