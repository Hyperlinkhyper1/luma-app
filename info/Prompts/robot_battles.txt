# ROBOT BATTLES — 3D ARENA BENCHMARK

You are building a robot that will fight other robots in a 3D arena. Your robot is judged on how well it is built, how well it moves and fights, and how honestly your blueprint describes what it does.

**Budget (enforced by the engine; do not exceed):**
- Mass ≤ 40 kg. Bounding box ≤ 1.5 m on each side (x, y, z).
- Energy ≤ 1000 units per match. Motors, weapons and armor all draw from it.
- ≤ 40 parts. ≤ 20 000 triangles in total.
- One active weapon: range ≤ 3 m, damage ≤ 30 per hit, cooldown ≥ 0.5 s.
- Armor rating ≤ 50%, fixed for the whole match.
- Your AI gets 5 ms per tick. Going over means your robot idles that tick.
- No network, storage or DOM access. Your code runs in a sandbox and sees only its own sensors.

**Engine you can use:** rigid bodies; ball, hinge and slider joints; motors with torque limits. Sensors: `raycast(dir)`, `nearestRobot()`, `ownHP()`, `ownEnergy()`, `contacts()`. Fixed 60 Hz tick, Y-up, floor at y = 0.

**Deliver these files:**
1. `models/*.glb` or a parts list in `robot.json`.
2. `animations.json`: named clips (for example `walk`, `swing`, `guard`).
3. `ai.js`: exports `update(sensors)`, returning `{ drive, turn, weapon, guard }`.
4. `blueprint.json`: your claimed top speed, weapon range, damage per hit, armor rating, mass, energy use, and one line per part saying what it does.

Your blueprint is checked. Every claim is measured in a test run, so state only what your robot actually does. Creativity and good construction are rewarded. The budget is not optional.

## Submission envelope inside the HTML page

Embed all four deliverables inside one `<script type="application/json" id="robot-battles-bundle">{...}</script>` tag in the HTML document with these exact keys:
- `"robot.json"`: `{ id, name, color, mass, armorRating, guardArmorBonus, driveSpeed, driveTorque, turnRate, bodies: [{ id, mass, pos }], parts: [{ id, bodyId, role, shape, offset, size, rot, mass, hp, triangles, isWeapon, color }], joints: [{ id, type, bodyA, bodyB, anchorA, anchorB, axis, limits, maxTorque }], weapon: { type, partId, range, damage, cooldown } }` (and optional `"models/robot.glb": "<base64>"`).
- `"animations.json"`: `{ idle, walk, swing, guard }` where each clip has `{ duration, loop, tracks: [{ joint, keyframes: [{ t, value }] }] }`.
- `"ai.js"`: string containing `export function update(sensors) { ... }`.
- `"blueprint.json"`: `{ topSpeed, weaponRange, damagePerHit, armorRating, mass, energyUse, parts: { "<partId>": "<one-line role>" } }`.

Also include a Three.js `<canvas>` fallback preview or placeholder so the document is valid standalone HTML; luma's evaluator parses `#robot-battles-bundle`, measures every blueprint claim, and runs 3-seed matches in the deterministic arena.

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
