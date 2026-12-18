# WEATHER SIMULATION BENCHMARK — SUPERCELLS, TORNADOES AND BEYOND

Create an interactive 3D weather simulator that looks like a beautifully
photographed landscape and behaves like an evolving atmosphere. Design the
landscapes, cloud systems, lighting, cameras and interface yourself. Generate
the scenery and effects in code. The scene must render immediately on open,
with a mature supercell in view and the simulation already running.

## The signature scene: a tornadic supercell

- Simulate a storm building from growing cumulus into a tilted, rotating
  updraft with an anvil, wall cloud, distinct rain and hail cores, and an
  outflow boundary. Show inflow and downdraft in the motion of the clouds,
  precipitation and surface winds. Include a separate supercell replay that
  produces hail and strong winds without forming a tornado.
- In the tornadic replay, let the low-level circulation develop from a rotating
  wall cloud to an elevated funnel, ground contact, a mature tornado, roping
  out and dissipation. Use a localized, moving vortex with swirling dust and
  debris near the surface. Keep the visible condensation funnel separate from
  the underlying circulation, so a partially condensed funnel can coexist
  with surface rotation. Include slender, wedge, rain-wrapped and multi-vortex
  tornado variants with visibly distinct behavior.
- Offer reflectivity and radial velocity views from a virtual radar, derived
  from the same precipitation and wind fields that drive the scene. The hook
  echo should emerge from precipitation wrapping around the updraft. Use
  opposing inbound and outbound velocity colors for concentrated rotation.

## Weather library

Provide playable presets for each family below. Presets should initialize
distinct environments that evolve over time. Give each event its own cloud
structure, motion, visibility and surface effects.

- Fair weather: clear skies, fair-weather cumulus, high cirrus and overcast.
- Cool or damp weather: ground fog, drizzle and widespread frontal rain.
- Convective weather: pulse thunderstorms, squall lines with shelf clouds,
  downbursts, lightning, heavy hail, and both supercell replays above.
- Tropical weather: a coastal cyclone with an eye, eyewall, spiral rainbands,
  strong onshore winds and rising water along the coast.
- Winter weather: steady snow, blizzard with blowing snow, sleet and freezing
  rain. Use a vertical temperature profile to distinguish precipitation types.
  Show snow accumulation and ice glazing where appropriate.
- Dry or windy weather: heat haze and a dust storm with a moving dust front.
- Transitions and aftermath: a passing front, flash flooding under sustained
  heavy rain, and a rainbow when sunlight returns behind receding showers.

## Simulation and presentation

- Track enough atmospheric state to show why events differ: temperature,
  humidity, pressure, wind by height, cloud water and precipitation. A stable,
  simplified time-stepped model is sufficient. Drive wind shear, cloud growth,
  storm motion, precipitation and surface response from shared state. Snow,
  water and ice should accumulate over time in the appropriate scenarios.
- Use layered or volumetric clouds with depth and self-shadowing, atmospheric
  perspective, cloud shadows on the ground, sunlight that changes with cloud
  cover, and precipitation that moves through world space. Show how trees,
  grass, water and visibility respond to local conditions. Make both a ground
  camera and a movable aerial camera available so the viewer can read the storm
  structure and see the landscape from useful angles.
- Include a compact preset picker, pause, replay, time speed and time-of-day
  controls. Provide a timeline for jumping to major phases in the supercell and
  tornado replays. Show simulated local readings with units for temperature,
  wind, pressure, visibility and precipitation. Keep the viewport clear and
  support both mouse and touch. Provide a reduced-flash setting for lightning.

Use a WebGL canvas. The only optional external dependency is Three.js from
https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js (or its
examples/jsm/ modules from the same package and version). Keep all assets and
other code in the HTML. The simulator runs entirely from its own weather state.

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
