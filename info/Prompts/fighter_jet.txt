# SIXTH-GENERATION FIGHTER JET BENCHMARK

Build a playable 3D flight simulator around an original fictional
sixth-generation fighter jet. Invent the entire aircraft and its identity.
Choose its silhouette, wing planform, fuselage, intakes, propulsion layout,
control surfaces, cockpit and finish yourself. Model all geometry and scenery
procedurally. Use coherent proportions, believable materials and fine details
that hold up in both exterior and cockpit views.

## Aircraft and cockpit

- Start with a clear exterior view of the aircraft on a runway, ready to fly.
  Allow switching between a chase camera and a seated first-person cockpit
  without interrupting flight. The cockpit has a modeled canopy, controls and
  instruments, with a HUD driven by the simulator's actual state: airspeed,
  altitude, heading, attitude, vertical speed, throttle and gear status.
- Animate control surfaces as the player commands pitch, roll and yaw. Animate
  gear doors, struts and wheels through extension, retraction and touchdown.
  Tie other effects such as exhaust glow to the aircraft's current state.
- Provide a runway with readable markings, terrain and a visible horizon.
  Use lighting, shadows and atmospheric depth to communicate scale and speed.

## Flight simulation

- The player controls throttle, pitch, roll, yaw, gear and brakes. Support
  keyboard and touch, show the bindings in the page, and offer pause and reset.
  A complete flight must support taxi, takeoff, maneuvering, approach and
  landing. Include an optional airborne start for quick evaluation.
- Integrate aircraft position, velocity, attitude and angular motion with a
  fixed simulation timestep. Use coherent units and derive flight from lift,
  drag, thrust and gravity. Use air-relative velocity and angle of attack to
  vary aerodynamic forces. Model stall and recovery, speed-dependent control
  authority, engine response and sustained energy loss through tight turns.
- The aircraft should accelerate during the takeoff roll and lift off only
  when it has enough airspeed and rotates. Banking should tilt the lift vector
  and turn the aircraft. A hard touchdown should have a different outcome from
  a stabilized touchdown, with wheel contact, braking and friction on the runway.

## Fictional aerial training

- Include a repeatable air-to-air exercise against uncrewed virtual drones in
  an invented range. Invent two distinct, non-destructive tagging tools with
  different game rules, readable feedback and visible animations. Use
  abstract game mechanics for tags, cooldowns and scoring. Keep the aircraft,
  flight dynamics and audiovisual presentation believable. Use fictional
  effects and game rules for all engagements.
- Make the drones move, show the exercise objective and progress in the
  cockpit, and allow restarting the exercise. Free flight should also be
  available for testing takeoff, stall recovery and landing.

Use a WebGL canvas. The only optional external dependency is Three.js from
https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js (or its
examples/jsm/ modules from the same package and version). Keep all assets and
other code in the HTML. Make the initial runway scene render without any
interaction so it appears in the benchmark preview.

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
