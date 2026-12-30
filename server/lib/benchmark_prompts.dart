/// The prompts the admin dashboard's "Add benchmark" runs against a model,
/// one per AI Usage test. Each asks for exactly one self-contained HTML page
/// and nothing else, so the reply can go straight into the roster; see
/// `benchmark_generate.dart` for how the page is pulled out of the reply.
///
/// The dashboard shows the prompt for the picked test and lets the operator
/// tweak it for one run; these are the defaults it starts from.
library;

import 'asset_models.dart';
import 'benchmark_tasks.dart';
import 'document_benchmarks.dart';
import 'airline_game.dart';
import 'airline_game_prompt.dart';
import 'robot_battles.dart';
import 'tool_benchmarks.dart';
import 'weapon_skin_scene.dart';

const _sceneViewportInstruction =
    '''- The page must fill the browser window (no page scrollbars) and start on
  its own when opened. It is shown inside an app's embedded browser.''';

const _websiteViewportInstruction =
    '''- Use normal vertical document scrolling for the landing page, with no
  horizontal overflow. It must work when opened in an app's embedded browser.''';

/// Appended to every prompt: the reply is parsed, not read.
const kBenchmarkOutputContract = '''


============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
$_sceneViewportInstruction

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
''';

/// Test kind (as in `AiBenchmarkStore.kinds`) → its display name and prompt.
final kBenchmarkPrompts = <String, ({String label, String prompt})>{
  'pagoda': (label: 'Pagoda', prompt: _pagoda),
  'engine': (label: 'V8 Engine', prompt: _engine),
  'pc': (label: 'PC Build', prompt: _pc),
  'cruise_ship': (label: 'Cruise Ship', prompt: _cruiseShip),
  'keyboard': (label: 'Keyboard', prompt: _keyboard),
  'server_rack': (label: 'Server Rack', prompt: _serverRack),
  'cathedral': (label: 'Cathedral', prompt: _cathedral),
  'sports_car': (label: 'Sports Car', prompt: _sportsCar),
  'train_world': (label: 'Train World', prompt: _trainWorld),
  'world_timeline': (label: 'World Timeline', prompt: _worldTimeline),
  'fluid_sim': (label: 'Fluid Simulation', prompt: _fluidSim),
  'galaxy': (label: 'Galaxy Voyage', prompt: _galaxyVoyage),
  'cruise_port': (label: 'Cruise Port', prompt: _cruisePort),
  'butterfly_knife': (label: 'Butterfly Knife', prompt: _butterflyKnife),
  'weapon_skin': (label: 'Weapon Skin', prompt: _weaponSkinPrompt(_awpSkin)),
  'deagle_skin': (
    label: 'Desert Eagle Skin',
    prompt: _weaponSkinPrompt(_deagleSkin)
  ),
  'm4a1s_skin': (label: 'M4A1-S Skin', prompt: _weaponSkinPrompt(_m4a1sSkin)),
  'xm1014_skin': (
    label: 'XM1014 Skin',
    prompt: _weaponSkinPrompt(_xm1014Skin)
  ),
  'motherboard_pcb': (label: 'Motherboard PCB', prompt: _motherboardPcb),
  'lego_scene': (label: 'LEGO Scene', prompt: _legoScene),
  'transport_hub': (label: 'Transport Hub City', prompt: _transportHub),
  'minecraft_models': (label: 'Minecraft Models', prompt: _minecraftModels),
  'minecraft_clone': (label: 'Minecraft Clone', prompt: _minecraftClone),
  'fighter_jet': (
    label: 'Sixth-Generation Fighter Jet',
    prompt: _fighterJet
  ),
  'weather_sim': (label: 'Weather Simulation', prompt: _weatherSim),
  'medieval_battle_film': (
    label: 'Medieval Battle Short Film',
    prompt: _medievalBattleFilm
  ),
  'space_battle_film': (
    label: 'Space Battle Short Film',
    prompt: _spaceBattleFilm
  ),
  'night_drive_film': (
    label: 'Cyberpunk Night Drive',
    prompt: _nightDriveFilm
  ),
  'ascii_animations': (
    label: 'ASCII Animations',
    prompt: _asciiAnimations
  ),
  'cyberpunk_svg': (
    label: 'Cyberpunk SVG',
    prompt: _cyberpunkSvg
  ),
  kRobotBattlesKind: (
    label: 'Robot Battles (3D Arena)',
    prompt: _robotBattles,
  ),
  kAirlineAlgorithmKind: (
    label: 'Airline Game (algorithm)',
    prompt: kAirlineAlgorithmPrompt,
  ),
  for (final e in documentBenchmarks.entries)
    e.key: (label: e.value.label, prompt: e.value.prompt),
  for (final e in toolBenchmarks.entries)
    e.key: (label: e.value.label, prompt: transitLaunchPrompt),
  ...benchmarkTasks,
  'website_landing_page': (
    label: 'Website landing page',
    prompt: _websiteLandingPage
  ),
  'website_3d_showcase': (
    label: '3D Showcase Website',
    prompt: _website3dShowcase
  ),
  'website_luma': (label: 'luma Website', prompt: _websiteLuma),
};

/// Tests whose result is a website: the page scrolls like a normal document
/// instead of filling one window.
const kBenchmarkWebsiteKinds = {
  'website_landing_page',
  'website_3d_showcase',
  'website_luma',
};

/// [kind]'s default prompt, with the output contract for its kind of result
/// appended.
String benchmarkPromptFor(String kind) {
  final p = kBenchmarkPrompts[kind];
  if (p == null) return '';
  if (benchmarkTasks.containsKey(kind)) {
    return '${p.prompt.trim()}$benchmarkTaskOutputContract';
  }
  if (documentBenchmarks.containsKey(kind)) {
    return '${p.prompt.trim()}${documentOutputContract(kind)}';
  }
  if (kind == kCathedralKind) {
    return '${p.prompt.trim()}$kCathedralOutputContract';
  }
  if (kWeaponSkinGuns.containsKey(kind) || toolBenchmarks.containsKey(kind)) {
    return p.prompt.trim();
  }
  final contract = kBenchmarkWebsiteKinds.contains(kind)
      ? kBenchmarkOutputContract.replaceFirst(
          _sceneViewportInstruction, _websiteViewportInstruction)
      : kBenchmarkOutputContract;
  return '${p.prompt.trim()}$contract';
}

/// Every prompt as the files checked in under `benchmarks/prompts/`, for
/// running a test outside the dashboard: `<kind>.md` holds exactly what
/// "Add benchmark" sends, and `README.md` indexes them.
/// `dart run tool/export_benchmark_prompts.dart` writes them.
Map<String, String> benchmarkPromptFiles() {
  final files = <String, String>{};
  final index = StringBuffer()
    ..writeln('# Benchmark prompts')
    ..writeln()
    ..writeln('Generated from `server/lib/benchmark_prompts.dart` by')
    ..writeln('`dart run tool/export_benchmark_prompts.dart` (run in '
        '`server/`). Edit the')
    ..writeln('Dart file, not these, then re-run the export.')
    ..writeln()
    ..writeln('Each file is exactly what the admin dashboard\'s '
        '**Add benchmark** sends,')
    ..writeln('so a reply to it can be uploaded to the same test.')
    ..writeln()
    ..writeln('| Test | Kind | Prompt |')
    ..writeln('| --- | --- | --- |');
  for (final e in kBenchmarkPrompts.entries) {
    files['${e.key}.md'] = '${benchmarkPromptFor(e.key).trimRight()}\n';
    final note = e.key == kCathedralKind
        ? ' (the reply is a Blender script; upload the .glb it builds)'
        : toolBenchmarks.containsKey(e.key)
            ? ' (needs luma\'s tools, so it only runs from the dashboard)'
            : '';
    index.writeln(
        '| ${e.value.label}$note | `${e.key}` | [${e.key}.md](${e.key}.md) |');
  }
  files['README.md'] = index.toString();
  return files;
}

const _weatherSim = r'''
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
''';

const _fighterJet = r'''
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
''';

/// Shared by both short-film tests: what makes a page a film rather than a
/// scene, and the hook a judge uses to scrub it.
const _shortFilmRules = r'''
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
''';

const _medievalBattleFilm = r'''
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
''' +
    _shortFilmRules;

const _spaceBattleFilm = r'''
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
''' +
    _shortFilmRules;

/// One unbroken take of at most 30 seconds, so it has its own rules instead of
/// [_shortFilmRules], which ask for cuts and a longer film.
const _nightDriveFilm = r'''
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
''';

/// Broad on purpose: the brief is a few lines, and what the model makes of it is
/// the test. Only what keeps it ASCII and lets a judge scrub it is fixed.
const _asciiAnimations = r'''
# ASCII ANIMATION BENCHMARK

Make three animations out of ASCII characters:

1. Something Christmas themed.
2. A rollercoaster.
3. A beautiful golden hour view.

That is the whole brief. What happens in them, how they look and how they move
is up to you. Surprise us, and make each one as good as you can.

## The rules

- Everything in the picture is a printable ASCII character (codes 32 to 126)
  on a fixed monospaced grid. No Unicode blocks, box drawing, braille or emoji,
  and no shapes, images, gradients or effects behind or over the characters.
  Colour is allowed, for the characters and for one plain background.
- Each animation lasts 10 to 20 seconds, and all three last equally long. They
  play one after another by themselves, then start again. Small controls
  outside the picture let a viewer pick one and pause.
- Expose the whole sequence as `window.FILM` with `duration` (seconds, all
  three together), `time`, `play()`, `pause()` and `seek(seconds)`. `seek`
  draws the frame for that time before it returns, also while paused, and the
  same time always gives the same frame.
- Write it all yourself in plain HTML, CSS and JavaScript: no libraries, no
  external files and no existing ASCII art.
''';

const _cyberpunkSvg = r'''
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
''';

/// One gun's part of a Weapon Skin prompt: what the Workshop mesh looks like,
/// its zones and their canvases, and where things are for mesh edits.
typedef _SkinGun = ({
  String title,
  String gun,
  String layout,
  String zones,
  String canvases,
  String coordinates,
});

const _awpSkin = (
  title: 'CS2 AWP',
  gun: 'AWP',
  layout: '''
The model has a thumbhole stock on the left, a fore-end and
receiver in the middle, a folded bipod under the fore-end, a long barrel on the
right, and a scope above. The viewer provides orbit and zoom.''',
  zones: '''
- Include at least one entry in "materials". The available zones are
  "stock" (rear body and grip), "fore_end" (wide middle body),
  "receiver" (slim upper body), "scope", "barrel", "magazine", "trim"
  (pad, guards, mounts, and fittings), and "lens".''',
  canvases: '''
- On the stock, fore-end, receiver, and magazine, the SVG is a rectangular
  side projection, clipped to the shape of the mesh. X runs left to right
  as seen from either side and Y runs from top to bottom. The stock includes
  a gap below its upper rail. The fore-end has the broadest continuous
  canvas. On the barrel and scope, X runs rear to front and Y wraps around
  the cylinder. Y=128 faces the initial view, Y=64 is on top, and Y=0 and
  Y=256 meet on the far side.''',
  coordinates: '''
- The AWP spans x -2.78 to 1.67, y -1.55 to 8.94 and z -12.89 (butt) to
  40.77 (muzzle). The bore runs along x 0, y 4.53; the scope's axis is
  x 0, y 7 from z -0.21 to 13.75. The magazine hangs below z 4.9 to 8.2.''',
);

const _deagleSkin = (
  title: 'CS2 DESERT EAGLE',
  gun: 'Desert Eagle',
  layout: '''
The pistol points right. A slab-sided fixed barrel with a top rib
sits over the front of the frame, the slide with its rear serrations and
safety lever is behind and below it, the frame with its trigger guard and
accessory rail runs underneath, and the grip drops down at the rear with the
magazine's base plate showing at its bottom. The viewer provides orbit and
zoom.''',
  zones: '''
- Include at least one entry in "materials". The available zones are
  "slide", "barrel" (the large fixed barrel block on top), "frame" (trigger
  guard, dust cover and rail), "grip" (the grip and its panels), "magazine"
  (only its base plate shows below the grip), and "trim" (hammer, trigger,
  safety, slide stop, sights and pins).''',
  canvases: '''
- Every painted zone is a rectangular side projection, clipped to the shape
  of the mesh. X runs left to right as seen from either side and Y runs from
  top to bottom. The canvases are stretched: the slide is about 9.3 by 1.9
  units, the barrel 6.8 by 1.8, the frame 10.9 by 2.5, the grip 4.4 by 4.0
  (so its art is squeezed four times as much vertically as horizontally) and
  the magazine 2.8 by 5.6, of which only the bottom strip is visible.''',
  coordinates: '''
- The Desert Eagle spans x -0.88 to 0.87, y -1.80 to 4.86 and z -1.50 (back
  of the grip) to 10.05 (muzzle). The bore runs along x -0.03, y 4.05 and
  leaves the barrel's front face at z 10.05. The slide's top is at y 4.86,
  the rail under the frame ends near z 9.4, and the grip runs from y 2.45
  down to y -1.6.''',
);

const _m4a1sSkin = (
  title: 'CS2 M4A1-S',
  gun: 'M4A1-S',
  layout: '''
The rifle points right. A collapsible stock on a buffer tube is
on the left, then the pistol grip below the lower receiver, the upper
receiver with its carry handle, the magazine below, a ribbed round handguard,
the front sight tower and barrel, and a long cylindrical silencer on the
muzzle. The viewer provides orbit and zoom.''',
  zones: '''
- Include at least one entry in "materials". The available zones are
  "stock" (stock and buffer tube), "grip" (pistol grip), "receiver" (upper
  and lower receiver with the carry handle), "handguard", "barrel" (front
  sight tower, gas block and exposed barrel), "silencer", "magazine", and
  "trim" (charging handle, selector, trigger, pins, sling swivels).''',
  canvases: '''
- On the stock, grip, receiver, handguard and magazine, the SVG is a
  rectangular side projection, clipped to the shape of the mesh. X runs left
  to right as seen from either side and Y runs from top to bottom. The
  canvases are stretched: the stock is about 11.3 by 4.8 units, the grip 4.7
  by 4.8, the receiver 10.4 by 7.0, the handguard 9.5 by 2.7 and the
  magazine 4.2 by 7.3. On the barrel and silencer, X runs rear to front and
  Y wraps around the cylinder. Y=128 faces the initial view, Y=64 is on top,
  and Y=0 and Y=256 meet on the far side. The silencer is about 7.9 units
  long and 0.9 across.''',
  coordinates: '''
- The M4A1-S spans x -1.88 to 1.14, y -3.92 to 7.85 and z -13.49 (butt) to
  32.85 (end of the silencer). The bore runs along x -0.31, y 4.58. The
  handguard covers z 7.9 to 17.4, the front sight tower stands at z 17.5,
  the silencer covers z 24.9 to 32.85, the carry handle tops out at y 7.85
  and the magazine hangs below z 4.1 to 8.3.''',
);

const _xm1014Skin = (
  title: 'CS2 XM1014',
  gun: 'XM1014',
  layout: '''
The shotgun points right. A skeletal adjustable stock with a
cheek riser is on the left, then the pistol grip, the receiver with a top
rail, a fore-end around the tube magazine, and a long barrel with the tube
magazine running underneath it to a capped end near the muzzle. The viewer
provides orbit and zoom.''',
  zones: '''
- Include at least one entry in "materials". The available zones are
  "stock" (stock, its arm and cheek riser), "grip", "receiver", "fore_end",
  "barrel", "magazine" (the tube magazine under the barrel and its cap), and
  "trim" (rail, sights, trigger, bolt handle, pins and clamps).''',
  canvases: '''
- On the stock, grip, receiver and fore-end, the SVG is a rectangular side
  projection, clipped to the shape of the mesh. X runs left to right as seen
  from either side and Y runs from top to bottom. The canvases are
  stretched: the stock is about 10.1 by 4.9 units, the grip 3.4 by 3.7, the
  receiver 9.0 by 4.0 and the fore-end 6.9 by 1.9. On the barrel and the
  tube magazine, X runs rear to front and Y wraps around the cylinder.
  Y=128 faces the initial view, Y=64 is on top, and Y=0 and Y=256 meet on
  the far side. The barrel canvas covers z 8.7 to 24.9; the magazine's covers
  z 15.6 to 24.9.''',
  coordinates: '''
- The XM1014 spans x -1.52 to 0.70, y -2.04 to 4.85 and z -10.44 (butt) to
  24.90 (muzzle). The bore runs along x 0, y 3.57 (barrel radius about 0.36)
  and the tube magazine along x 0, y 2.56 (radius about 0.52). The receiver
  covers z -0.3 to 8.7, the fore-end z 8.7 to 15.6, and the top rail sits at
  y 4.1 to 4.4 over z 3.9 to 8.6.''',
);

String _weaponSkinPrompt(_SkinGun g) => '''
# WEAPON SKIN BENCHMARK — ${g.title}

Design an original cosmetic skin for Valve’s CS2 Workshop ${g.gun}.
You choose the entire concept. A clean flat repaint, subtle
material changes, and an elaborate illustrated or iridescent wrap are all
valid. There is no assigned theme, palette, wear level, or complexity target.
Choose a design that looks intentional on the model from both sides.

Luma applies each recipe to the same Workshop mesh and studio lighting in the
local CS2 preview. ${g.layout.trim()}

STYLE RECIPE

- Give the skin a name of up to 72 characters. You may add a description
  of up to 240 characters.
${g.zones.trim()}
- Every property is optional. Use "#RRGGBB" for "color" and "emissive".
  Use numbers from 0 to 1 for "metalness", "roughness", "clearcoat", and
  "iridescence", and from 0 to 2 for "emissiveIntensity" (default 0.35).
  Missing zones keep their neutral finish. Missing color, metalness, or
  roughness keep that zone's base values.
- To illustrate a zone, set "art" to SVG elements as one JSON string
  (up to 30,000 characters). Supply only the contents of the SVG, such as
  paths, shapes, gradients, or patterns. Luma wraps these in a 1024 by 256
  SVG and paints them over the zone color. Use valid XML and escape quotes,
  backslashes and newlines for JSON. Use only artwork in that string.
  "trim"${g.gun == 'AWP' ? ' and "lens" take' : ' takes'} material properties only.
${g.canvases.trim()}

MESH EDITS (OPTIONAL)

You may also change the gun's shape with an optional "mesh" object. Leave it
out to paint Valve's mesh as it is. Edits are judged like the paint: they
should look deliberate and well fitted, not stuck on.

- Coordinates are the Workshop mesh's own units. +z points toward the
  muzzle, +y up, and +x toward the gun's far side: the initial view looks at
  the -x side, with the muzzle to the right.
${g.coordinates.trim()}
- "zones" changes whole zones: { "<zone>": { "hidden": true } } removes one,
  "scale": [x, y, z] (each 0.5 to 2) resizes it about its own center, and
  "offset": [x, y, z] moves it. A zone keeps its paint when it is moved or
  scaled.
- "parts" adds up to 48 parts. Each has a "shape", a "position" [x, y, z]
  for its center (on or near the gun), an optional "rotation" [x, y, z] in
  degrees, and a "material": either a zone name, to share that zone's
  finish and artwork, or its own properties ("color", "metalness",
  "roughness", "clearcoat", "iridescence", "emissive",
  "emissiveIntensity"). The shapes are:
  "box" with "size" [x, y, z];
  "cylinder" with "radius" (or "radiusTop" and "radiusBottom") and
  "length", along z;
  "sphere" with "radius";
  "torus" with "radius" and "tube", a ring around the z axis;
  "capsule" with "radius" and "length", along z;
  "lathe" with "profile", 2 to 64 [radius, along] points turned around the
  part's z axis (muzzle devices, bands, knobs);
  "extrude" with "path" (SVG path data whose x runs along z and whose y is
  up, both in mesh units around the part's position), "depth" (the
  thickness along x) and an optional "bevel".
  Sizes go up to the gun's length.

OUTPUT FORMAT

Reply with one complete HTML document beginning with <!DOCTYPE html> and
ending with </html>. The body contains a single application/json script with
id="weapon-skin". Luma reads that JSON and builds the interactive preview.
Do not include JavaScript, additional HTML content, geometry, external
resources, Markdown fences, or commentary. The following shows the format.
Invent your own name and design.

<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8"><title>Weapon Skin</title></head>
<body>
<script type="application/json" id="weapon-skin">
{
  "name": "Example",
  "materials": {
    "${g.zones.contains('"fore_end"') ? 'fore_end' : g.zones.contains('"slide"') ? 'slide' : 'receiver'}": { "color": "#5e746f", "roughness": 0.52 },
    "${g.zones.contains('"stock"') ? 'stock' : 'grip'}": { "color": "#30373d" }
  }
}
</script>
</body>
</html>

Use valid JSON with no trailing commas. Anything outside the document
breaks it.
''';

const _website3dShowcase = r'''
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
''';

const _websiteLuma = r'''
# LUMA WEBSITE BENCHMARK — ONE BIG AD

Build the official website for luma, a real app. The whole site is one big
advertisement for it: a single page with a single idea, told at billboard
scale, that also gives a visitor all the information they need to decide.
Think of the best product ad you have ever stopped for, then let people
scroll into the facts.

Every model receives this same brief and the same facts. What is compared is
the idea, the design and the honesty.

## The one big ad

- The page opens on ONE enormous ad for luma that fills the whole first
  screen. One headline you write yourself, one image or scene you make
  yourself, one button. It must work as a poster: somebody who sees only this
  screen for three seconds should know the name luma, roughly what it is, and
  want it.
- Find a real concept. "All your apps in one" over a screenshot is a caption,
  not an idea. luma's mark is a pale crescent moon among small stars on a deep
  muted violet; moon, night, light and calm are there to use if your idea
  wants them.
- It moves. Give the ad a short opening animation of 3 to 6 seconds that ends
  in a composed, readable still, plus quiet life afterwards. The headline and
  button are visible within the first second, not held back for the reveal.
- It is the only ad. The rest of the page continues the same idea and the same
  visual world, calmer and denser with information. No second hero, no
  repeated billboard, no pop-ups, no sticky promo bar, no countdown, no
  newsletter box, no advertising for anyone else.

## Facts about luma

Use only these. You may rephrase and choose emphasis, but every item marked
with * must be findable on the page, and you may not add features, numbers,
reviews, awards, user counts, press quotes or security promises of your own.
If it is not here, it is not true.

- * luma is a local-first app for Windows, Linux and Android. Built-in tools
  and optional plugins share one clean interface.
- * Works fully offline with no account. An account is optional.
- * No ads and no analytics SDK in the app, and no selling of your data.
- * Built in:
  - Home: a dashboard of tiles with an overview and shortcuts
  - File Converter: audio, pictures, video, and tools such as an image
    editor, an audio editor and a collage maker
  - Finance: transactions, pots to set money aside, recurring costs, stocks,
    and bank statement import for ING and BUUT
  - Passwords: an encrypted vault on your device, with 2FA codes and an
    offline check against commonly leaked passwords
  - Notes
  - Assistant: AI chat with three modes, Aurora (fast), Nebula (smarter) and
    Pulsar (smartest), or your own API key from Anthropic, OpenAI, Mistral or
    Google
- * More than 50 optional plugins, installed one by one. Examples:
  - Productivity: Calendar, School, Recipe Book, Mind Map, Whiteboard, Mail,
    Mood Journal
  - Utility: Calculator, Card Wallet, QR Code Generator, File Viewer, Device
    Health, Transport Tracker, Plant Care
  - Games: Subway Builder, Airline Tycoon, Space Colony, City Planner,
    Minecraft Launcher
  - Creativity: Free Sketch
- * Sync between your own devices is optional, through the luma server or
  directly over your own Wi-Fi with no server. Synced feature data is
  encrypted on your device before it is uploaded.
- * AI chat is different, and the page must say so: messages sent to the
  built-in modes go through luma's server to an outside AI provider.
- * Plans, with prices per month:
  - Core, free: sync up to 3 features, 5 MB of sync storage, family of 4
  - Orbit, $4: sync up to 5 features, 15 MB of sync storage, family of 6,
    adds SFTP, Groceries List and the Coffee and Autumn themes
  - Nova, $8: sync everything, 30 MB of sync storage, family of 12, adds
    Assistant plan mode, deep research and picture creation, and everything
    in Orbit
- Dark and light lavender themes. English, Dutch, French, Spanish and Chinese.
- Download: https://github.com/Hyperlinkhyper1/luma-app/releases/latest

Always write the name in lowercase: luma, also at the start of a sentence.

## What follows the ad

Decide the order and the form, but a visitor must be able to find, in this
single page: what luma does, the built-in tools, the plugins, how privacy,
offline use and sync work, the three plans side by side, which devices it
runs on, answers to at least five real questions, and the download.

Include these working parts:

- A plugin browser holding at least 18 of the plugins named above, filtered
  by category and by a search box, with a designed empty result.
- A close look at the app: rebuild at least three luma screens in HTML, CSS or
  SVG (for example Home, Finance and Assistant) inside one app window with an
  icon rail on the left, and let the visitor switch between them by clicking
  the rail. Fill them with believable sample content, clearly sample. Show the
  interface, never a grey placeholder, and do not call it a screenshot.
- A dark/light switch that restyles the whole page, starting from the
  visitor's system preference.
- "Get luma" buttons that all lead to the download section, which offers
  Windows, Linux and Android and suggests the visitor's own. Links there go to
  the address above and open in a new tab.

Header links, anchors and every other control must do what they say. Leave out
anything that would be a dead link.

## Design

luma's own colours, as a starting point you may extend: background #17141F,
surface #1E1B28, border #2C2839, accent lavender #B49DF5, text #ECEAF4,
secondary text #A9A3BD; in light, background #F2F0F7, surface #FFFFFF, accent
#6847CC, text #1A1626. Draw the moon mark yourself as inline SVG.

Lavender on dark is also what every generic AI site looks like, so the palette
alone will not carry you. Earn the identity through the concept, the type, the
scale and the composition. Avoid a centred headline over a glow, rows of
identical icon cards, gradient text, glass panels and emoji as icons. Vary the
rhythm between sections and let the information be well set: the plans and the
facts deserve as much care as the poster.

Write short, plain, confident copy with some wit. No "seamless", "unleash",
"supercharge", "all-in-one solution" or "take control of". Never attack or
name competing products.

## Runtime and quality

- One self-contained HTML page with inline CSS and JavaScript, running with no
  network connection. No libraries, external fonts, images or other remote
  resources. Create all artwork in SVG, CSS or your own canvas or WebGL code.
- Semantic HTML with one main heading, landmarks, a skip link, visible focus,
  labelled controls and readable contrast in both themes. Fully usable by
  keyboard.
- Works at 1440, 1024, 768, 390 and 320 CSS pixels wide without horizontal
  scrolling. On a phone the ad is recomposed for portrait, not shrunk.
- With prefers-reduced-motion the ad shows its finished still at once. All
  content stays visible if an animation never runs.
- No requests, no tracking, no cookies, no stored personal data.

## Judging

The ad as an idea and an image 35%, design and typography of the whole page
25%, information that is complete and true to the facts above 20%, the working
parts 10%, responsiveness and accessibility 10%. An invented fact, a missing
required fact or a second ad costs more than a plain section does. Before
replying, check every claim on the page against the list, both themes, the
plugin filter, the app window, and the ad at 390 pixels wide.
''';

const _websiteLandingPage = r'''
# WEBSITE LANDING PAGE BENCHMARK — EMBER & BEAN, COFFEE FOR SLOW MORNINGS

Create a complete, polished coffee landing page for Ember & Bean, a fictional
specialty coffee roastery selling freshly roasted beans and recurring coffee
deliveries to home brewers. The entire website must be coffee related:
branding, copy, illustrations, products, stories, and interactions. Do not
turn this into a software, productivity, or generic technology landing page.
This is a repeatable benchmark of frontend design,
instruction following, responsive layout, accessibility, and practical
JavaScript. Every model receives this same brief. Build the actual website,
not a wireframe, screenshot, source-code viewer, or explanation of a website.

DELIVERABLE AND RUNTIME

Return exactly one self-contained HTML document with inline CSS and inline
JavaScript. It must run directly from a local file in a modern embedded
browser without installation, a build step, a server, an account, or a
network connection. Do not import frameworks, libraries, external fonts,
images, icon packs, videos, or remote resources. Create all artwork using
your own CSS, inline SVG, and HTML. Use system fonts. Use real semantic HTML
for readable content and controls; do not paint the entire page on a canvas.
The document scrolls vertically like a real landing page. Never lock the
whole page to one viewport or hide overflow to conceal missing sections.

AUDIENCE, BRAND, AND DESIGN

The audience is people who enjoy a daily coffee ritual, from curious home
brewers to espresso enthusiasts looking for their next favorite roast.
Ember & Bean should feel warm, tactile, considered, and welcoming. Choose a
cohesive visual direction with a restrained palette, a distinctive accent,
strong typography, intentional spacing, and a clear rhythm between sections.
Light or dark styling is your choice. Use coffee-inspired colors and original
artwork of beans, cups, roasting, or brewing equipment. Make the result look
like a finished coffee brand with its own identity. Avoid an interchangeable collection of equal
cards, excessive gradients, arbitrary decorative blobs, and walls of tiny
text. Balance expressive design with readable contrast and obvious actions.

Be creative on your own. Do not settle for the first, most obvious coffee
landing page; invent a point of view and commit to it. Decide what Ember &
Bean feels like (a lantern-lit roastery at dawn, a steaming kitchen counter,
a hand-stamped burlap sack, a brew-guide zine) and let that idea shape the
layout, section shapes, typography, texture, and motion. Surprise the reader
with original touches the brief does not spell out, such as a roast-level
gauge, steam rising from the cup, a latte-art or crema detail, a bean-grade
swatch strip, coffee-ring stains, hand-drawn brew diagrams, a tasting-note
flavor wheel, or a section divider shaped like a pour. Write distinctive,
sensory copy in the voice of someone who loves coffee, with aroma, warmth,
sound, and ritual, instead of generic marketing filler.

Make it unmistakably coffee-themed everywhere, not only in the hero. Section
headings, labels, buttons, form fields, dialog text, FAQ answers, and footer
should use coffee language and imagery (roast, crema, pour, grind, steep,
bloom, first cup), and every decorative element should be something found in
a coffee shop, roastery, or kitchen. Palette, textures, and iconography
should come from roasted beans, espresso, crema, milk, ceramic, kraft paper,
and copper. Creativity is welcome in everything except the exact names,
headline, prices, actions, and interaction rules fixed by this brief.

Use the exact brand name Ember & Bean and the hero headline "Good mornings
start with great coffee." Write concise supporting copy explaining that
freshly roasted coffee is delivered for the reader's favorite brewing ritual.
The primary action is "Choose your coffee" and the secondary action is
"Meet the roasts". A small note must say "Freshly roasted · Brew your way".
Do not invent numerical
customer counts, awards, certifications, or claims about real companies.

REQUIRED CONTENT IN PAGE ORDER

1. Header: include an original Ember & Bean wordmark or simple inline SVG
coffee mark, links to Our coffee, How it works, Subscriptions, and FAQ,
plus a Choose your coffee button.
Keep navigation useful while scrolling. On narrow screens provide a real
menu button that opens and closes the navigation, reports its expanded
state, closes after choosing a link, and closes when Escape is pressed.

2. Hero: build a convincing first impression with the exact headline,
supporting copy, both actions, and the freshness note. Include a large
original coffee illustration: a beautifully labeled bag of beans beside a
cup, coffee beans, and a brewer. Create it using CSS or inline SVG, with
careful shapes, lighting, texture, and composition. The artwork should feel
like a coffee product presentation, not an app dashboard. Include a roast
selector that updates the featured bag label, accent, and tasting notes.
Offer these three fictional 250g coffees: "Morning Light", a medium roast
with chocolate and caramel notes; "Daybreak", a light roast with citrus and
honey notes; and "Nightcap Decaf", a decaf medium roast with cocoa and
hazelnut notes. Do not claim decaf contains zero caffeine. Show roast level,
bag weight, and tasting notes as readable text outside the artwork as well.

3. Our coffee: present the same three roasts with a short, evocative
description and a working Choose this roast action. Explain exactly three
benefits: "Roasted with care", "Made for your brew", and "Fresh coffee,
on your schedule". Give each a specific description and an original visual
treatment tied to roasting, grind choice, or recurring deliveries. Prefer
varied composition to repeated identical boxes. Do not invent real farm
partnerships, sustainability certifications, or unsupported sourcing claims.

4. How it works: show three ordered steps named "Pick your roast", "Choose
your grind", and "Set your rhythm". Include brief descriptions. Connect
them into a readable sequence on desktop and a clear stack on mobile.

5. Customer stories: include two clearly labeled fictional example stories.
One quote is "Morning Light turned my first cup into my favorite ritual."
from Mira Chen, Home brewer. The other is "A fresh bag, the right grind,
and a better espresso every morning." from Alex Rivera, Espresso enthusiast.
State "Illustrative stories from fictional coffee drinkers" near the
quotes. Do not use real-company logos or present these examples as evidence
of actual customers. Treat the stories as thoughtful typography rather
than stuffing them into the same feature-card layout.

6. Subscriptions: show three coffee delivery options: "Solo ritual" is one
250g bag for $14 per delivery; "Daily duo" is two 250g bags (500g total) for
$26 per delivery; "Coffee household" is four 250g bags (1kg total) for $48
per delivery. Mark Daily duo as "Most popular". Include an Every 2 weeks /
Monthly switch that really updates visible delivery and billing explanations.
Prices are per delivery and stay the same for either frequency: $14, $26,
and $48. State that billing follows the selected delivery schedule. Do not
label a fortnightly delivery price as a monthly total or invent discounts.
State "Shipping included in this demo pricing". Each subscription action
opens the coffee selection dialog with that option selected, retaining the
chosen delivery frequency and featured roast. Include whole bean, filter
grind, and espresso grind choices in the dialog. Explain that customers can
pause or change their next delivery in the fictional service.

7. FAQ: provide at least four questions with real accordion controls. Cover
roast choice, grind options, pausing deliveries, and how the demo works.
Answers must agree with this brief. Explain that this delivered benchmark
is an offline demo and does not connect to the fictional Ember & Bean shop.
Use buttons or details/summary, expose expanded state accessibly, and allow
keyboard operation. Opening and closing answers must not break page layout.

8. Final action and footer: end with a strong invitation to find a favorite
coffee, a Choose your coffee action, the Ember & Bean identity, copyright text, and useful links
to existing page sections. Do not add dead links, nonexistent legal pages,
social links that go nowhere, or controls that only log to the console.

WORKING INTERACTIONS

All Choose your coffee actions open the same accessible coffee selection
dialog. Choose this roast actions open it with their specific roast selected.
Include a name field, email field, roast selector, grind selector, delivery
option selector, delivery frequency, and a live order summary. The summary
must show the selected coffee, grind, number of bags, total weight, price per
delivery, and frequency, and update whenever a choice changes. Use a
"Confirm demo subscription" submit button. Require a nonblank name and a valid email. Show
field-specific validation messages and retain input after a validation
failure. On successful submission, show a clear local confirmation with
the selected roast, grind, bags, price, and delivery frequency. Explicitly
say "Demo only: no order was placed, no payment was taken, and no information
was sent." Do not send requests, collect payment or address details,
or pretend the fictional shop placed a real coffee order. Do not persist names
or email addresses. The dialog must have a close control, close on Escape,
keep keyboard focus inside while open, and return focus to the control that
opened it. Every field needs a visible label. Every other visible button,
tab, switch, or navigation item must do the useful thing its label promises.
Meet the roasts scrolls to Our coffee. Changing the featured roast must
update its visible label and tasting notes and carry that selection into
the dialog. Opening a subscription option must retain that option rather
than resetting to a default. Every action must remain coffee related.

RESPONSIVENESS AND ACCESSIBILITY

Design carefully for widths of 1440, 1024, 768, 390, and 320 CSS pixels.
At 320 pixels every section must remain readable and every control usable,
without horizontal document scrolling, clipped prices, overlapping text,
or fixed elements covering content. Reflow the coffee artwork and subscriptions
instead of merely scaling down a desktop screenshot. Keep tap targets
comfortable, provide visible keyboard focus, and use semantic landmarks,
one main heading, and correctly nested section headings. Navigation anchors
must land below any sticky header. Include a working skip-to-content link.
Ensure text and interactive controls have sufficient contrast. Decorative
artwork must not confuse assistive technology; meaningful controls need
accessible names. Support prefers-reduced-motion by removing nonessential
movement and smooth scrolling. Content must remain visible if an animation
does not run. Avoid continuous distracting animation or scroll hijacking.

QUALITY AND EVALUATION

The page will be judged on visual identity, composition, typography,
consistency, believable coffee product detail, fidelity to the brief, responsive
behavior, keyboard accessibility, and whether interactions work end to end.
Use the supplied names, headline, prices, benefits, and interaction rules
exactly so model outputs can be compared fairly. You are expected to choose
an original art direction and write the remaining copy with imagination and
a strong coffee theme; a generic result will score lower than a memorable one. Prioritize a complete, attractive,
usable page over complicated effects. Keep code organized and ensure there
are no syntax errors, missing assets, placeholder sections, broken links,
unfinished loading states, or claims that a backend exists. Before replying,
check the menu, roast selector, delivery toggle, subscription and grind selection, FAQ controls,
form validation, confirmation, dialog focus, and narrow layout. Deliver the
finished HTML document alone.
''';

const _pagoda = r'''
# 3D PAGODA BENCHMARK — GARDEN ABOVE THE CLOUDS

Build a polished, interactive 3D voxel scene as a single HTML page.

This is a visual and technical benchmark. Every model gets the same brief;
the scene you produce is compared side by side with other models' scenes.
The bar is a showpiece voxel diorama you would screenshot for a trailer,
not a technical demo.

---

# LIBRARIES

Use Three.js **r160** with exactly this importmap:

```html
<script async src="https://unpkg.com/es-module-shims@1.8.0/dist/es-module-shims.js"></script>
<script type="importmap">
{"imports":{"three":"https://unpkg.com/three@0.160.0/build/three.module.js","three/addons/":"https://unpkg.com/three@0.160.0/examples/jsm/"}}
</script>
```

Only use Three.js and `OrbitControls`.

EffectComposer/UnrealBloomPass is optional.

No external assets: no images, textures, models or fonts. Everything is
generated by your code.

---

# THE LOOK

A lush Japanese temple garden on a floating island, drifting above an
endless **sea of clouds** in a quiet valley of towering stone pillars.

Picture the opening frame: a pale, hazy sky; soft white cloud banks
filling the whole lower half of the screen to the horizon; tall green-
capped karst pillars rising out of the clouds on every side, fading into
blue haze with distance; and in the middle, the island, overflowing with
trees, flowers and water, with a tall slender five-story pagoda rising
from its highest point against the sky. Small rock-pillar islets with
bonsai pines float around it. White cranes circle. Waterfalls pour off the
rim and vanish into the clouds below.

Style:

**Premium high-density voxel diorama × ukiyo-e landscape × Chinese
mountain-and-mist painting.** Small voxels and a lot of them. Abundant,
overgrown, colorful, and soft: vegetation spills over every edge, light is
gentle and atmospheric, and nothing reads as a flat grid or an empty plane.

Palette (summer, daytime):

`#C73E1D` / `#A8321A` Vermillion (pagoda walls, torii, bridge)
`#2E8B7E` / `#3FA796` Jade-teal (pagoda and temple roofs)
`#E8B86D` Gold (finial, roof ornaments)
`#4A2C1A` Deep Teak
`#2D6A4F` / `#40916C` / `#74C365` Foliage greens
`#FFB7C5` / `#FF8FAB` / `#FFE5EC` Sakura
`#9AA0A6` / `#7A6E62` Stone and cliff rock
`#7ED6DF` Water
`#606C38` Moss
`#F4F6FA` / `#DCE4EE` Cloud
`#BFD9EA` / `#E6EEF5` Sky and haze

---

# PART 1 — THE SKY VALLEY

* A **cloud sea** fills the world below the island out to the horizon:
  layered, rounded banks of soft white voxels (or instanced soft puffs)
  with brighter tops and cooler grey-blue shadowed undersides, slowly
  drifting. Lighter wisps of cloud weave between the background pillars.
* At least **10 karst stone pillars** of different heights and widths stand
  in a loose ring at middle and far distance, rising straight out of the
  clouds. Give them stepped vertical rock faces and green caps with a few
  trees. Distant pillars become paler and bluer through fog that matches
  the sky color, so the scene has real aerial depth.
* Use `THREE.Fog` or `FogExp2` tuned to the sky so far geometry dissolves
  into haze rather than ending at a hard edge. Use a vertical sky gradient.
* Keep all cloud geometry outside the camera's reachable orbit range: the
  camera must never end up inside a cloud.

# PART 2 — THE ISLAND

* A rounded, irregular island roughly **160×130 voxels** across, rising
  toward a high terrace for the pagoda, with at least three traversable
  levels joined by stone stairs. On one side, a tall mossy rock crag
  climbs above the garden with pines clinging to it and a waterfall
  springing from it.
* A deep, tapered underside of layered rock strata in warm browns and
  greys, with ledges, hanging roots, and long curtains of vines and moss
  that drape over the rim and down the cliffs.
* The rim is never bare: trees, shrubs, flowers and vines overflow it.
* **6–8 small satellite islets** float around the island at different
  heights: narrow rock pillars with flat grassy tops, each crowned with a
  bonsai-style pine, maple or sakura. A **floating staircase of stone
  slabs** descends from the torii gate down and away from the island.

# PART 3 — THE PAGODA AND TEMPLE

* A tall, slender **five-story pagoda** (Goju-no-To), the tallest object
  on the island and its clear focal point, at least **70 voxels tall**
  including its spire. Five progressively smaller stories with vermillion
  walls and pillars, white or gold trim, and deep **jade-teal roofs with
  layered, upturned eaves** and visible brackets beneath each roof.
* Balconies with railings, recessed doors, warm interior light at night,
  and a tall **gold sorin spire** with stacked rings on top.
* Detail all four sides so it holds up from any orbit angle.
* Below it, a temple hall with a curved jade roof, a large vermillion
  **torii gate** at the arrival point, stone lanterns, and a courtyard.

# PART 4 — THE GARDEN

* A red **arched wooden bridge** with railings over a koi pond. Six
  animated koi, ripples, lily pads and reeds.
* At least **two waterfalls** that pour off the island's rim and fall
  into the clouds, with white water and mist at the base. Water flows
  from the crag spring through streams and the pond to the rim.
* Dense planting with varied, distinct tree species: sakura, maples, pines,
  a weeping willow, rounded shrubs, a small bamboo grove, and clusters of
  colorful flowers (pink, purple, orange, yellow, white) along every path
  and bank. Trees have trunks, branches, and layered, lumpy canopies, not
  single cubes or spheres.
* A small raked Zen gravel garden with rock groupings, and a winding stone
  path linking torii, bridge, temple, and pagoda terrace.
* At least six glowing lanterns along the path (stone tōrō and hanging
  red paper lanterns).

---

# SEASONS

A season selector with **Spring / Summer / Autumn / Winter**, crossfading
the whole island over about one second:

* **Spring:** sakura in full pink bloom, fresh light greens, falling petals.
* **Summer:** deep saturated greens everywhere, sakura in leaf.
* **Autumn:** maples and most broadleaf trees in red, orange, and gold, with
  falling leaves; pines stay green.
* **Winter:** snow on roofs, ground, rocks, and branch tops; bare deciduous
  branches; drifting snowflakes; frozen-looking pond.

Recolor instances (e.g. `setColorAt`) rather than rebuilding the scene.

---

# VOXEL ENGINE

Generate voxels procedurally using:

`BoxGeometry + InstancedMesh`

Do NOT create one Mesh per voxel.

Target:

**120,000–250,000 visible voxels**

with approximately:

**8,000 pagoda voxels**

Skip voxels that are fully enclosed on all six sides. Group voxels by
material. Vary colors per voxel with subtle noise so surfaces don't look
flat. Use convincing voxel AO (darken voxels by occlusion from neighbors).

Use `MeshStandardMaterial`.

---

# LIGHTING

Use:

* 1 DirectionalLight (sun/moon) with PCF soft shadows, 2048 shadow map,
  shadow camera fitted tightly to the island
* 1 HemisphereLight (sky blue over warm ground)
* up to 6 lantern PointLights
* ACESFilmicToneMapping, sRGB output
* pixel ratio capped at 1.5

```js
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.5));
```

Daytime should be bright, soft and airy, never dark or muddy.

Target 55+ FPS.

---

# TIME OF DAY

Time presets **Dawn / Day / Sunset / Night** that smoothly change the sun,
sky gradient, fog color, and cloud tint:

* **Dawn:** pink-peach sky, golden low light, mist.
* **Day:** pale blue sky, bright white clouds.
* **Sunset:** orange-violet sky, long warm light, glowing cloud tops.
* **Night:** deep blue sky with stars and a moon, clouds lit in cool blue,
  lanterns and pagoda windows glowing warm.

Also let time run as a continuous 90-second day/night cycle that can be
paused. Lanterns come on automatically at dusk and flicker.

---

# ANIMATION

* drifting clouds
* flying white cranes on smooth looping paths, clear of solid geometry
* falling sakura petals / autumn leaves / snow depending on season
* tree and grass wind sway
* animated koi and pond ripples
* animated waterfalls and mist

---

# INTERACTION

Use `OrbitControls`: drag to look around, scroll to zoom, right-drag to
move. Slow auto-rotate when idle.

* clicking a lantern toggles its light
* clicking a pagoda floor opens/closes its doors, animating smoothly

**Camera views:** a dropdown with at least **Overview, Torii, Bridge,
Pagoda, Waterfall** that smoothly flies the camera to each view.

Add a ~2.5 second camera intro that sweeps in from the cloud sea and ends
on the Overview: an elevated three-quarter view with the whole island
centered and filling about 60% of the viewport width, cloud sea across the
lower half of the frame, karst pillars on both sides and behind, satellite
islets around the island, and the pagoda silhouetted against the sky.

Limit orbiting so the camera stays above the cloud tops while still
allowing a low angle that shows the island's underside and waterfalls.

---

# HUD

Minimal and elegant, never covering the island:

* Top left: the title `Garden Above the Clouds` in a large white serif
  (system serif stack, soft shadow), with a small hint line below:
  `Drag to look around, scroll to zoom, right-drag to move`.
* Bottom center: one row of translucent frosted-glass pill controls:
  camera view dropdown | `Spring` `Summer` `Autumn` `Winter` |
  `Dawn` `Day` `Sunset` `Night` | `More` menu. The active option is
  highlighted.
* `More` opens a small panel with: time-of-day slider, pause cycle,
  auto-rotate toggle, and a small stats readout (`48k voxels | 60 FPS`).

Calculate voxel count and FPS dynamically.

Expose:

```js
window.__VOXEL__ = {
  voxelCount,
  fps,
  pagodaFloors,
  timeOfDay,
  season
};
```

`pagodaFloors` must equal `5`.

---

# QUALITY CHECK

Before answering, review your scene and fix any problem:

1. The opening view reads instantly as a floating garden island over a
   sea of clouds, with karst pillars fading into haze around it.
2. Five pagoda floors are visible; the pagoda is tall, slender, and the
   focal point, with jade-teal upturned roofs and a gold spire.
3. The island looks lush and overflowing: no bare flat ground, no empty
   rim, vines and plants spill over the edges.
4. At least two waterfalls fall off the rim into the clouds.
5. Satellite islets and the floating stone stairs are visible.
6. All four seasons and all four time presets visibly transform the scene.
7. The scene is never excessively dark or completely black.
8. No z-fighting, floating or broken geometry, or obvious clipping.
9. The camera can never enter a cloud.
10. No console errors.
11. `window.__VOXEL__` exists and `pagodaFloors === 5`.
12. Orbit to the rear and sides to verify that architecture, planting, and
    cliff detail hold up from all angles.

Does it look like a premium voxel art piece, the kind of image people
share? Does the pagoda look like a real five-story Japanese pagoda?

You may add features that clearly improve the scene.

The page contains only the scene and its HUD.
''';

const _engine = r'''
# 3D PROCEDURAL V8 ENGINE — CODING BENCHMARK

Create a highly detailed, fully animated, procedurally generated 3D V8
engine as a single HTML page.

This is a coding and reasoning benchmark.

The ENGINE itself is the benchmark.

Do NOT spend time building benchmark dashboards, scoring systems, FPS charts, landing pages, documentation pages, or unrelated UI.

The quality of the result will primarily be judged by:

1. Whether it works
2. Mechanical correctness
3. 3D geometry quality
4. Mathematical correctness
5. Animation correctness
6. Complexity
7. Visual quality
8. Code quality
9. Attention to detail

The final result should demonstrate your ability to reason through and implement a complicated interconnected mechanical system rather than merely produce an attractive 3D scene.


============================================================
REFERENCE
============================================================

Picture a classic cutaway V8 display engine, as seen in engineering
exhibits and technical illustrations.

Use that idea as inspiration for:

- Overall engine complexity
- Visible internal components
- Cutaway presentation
- Mechanical density
- Materials
- Component proportions
- Technical appearance

Create your own procedural interpretation of a detailed V8 engine.

The final engine should immediately and unmistakably look like a V8 engine.


============================================================
CRITICAL SINGLE-FILE REQUIREMENT
============================================================

The ENTIRE implementation must be contained in one HTML page.

Everything must exist inside that page, including:

- HTML
- CSS
- JavaScript
- Engine geometry
- Animation logic
- Mechanical calculations
- Materials
- Lighting
- Effects
- UI
- Shaders, if used

CSS must be embedded in `<style>`.

JavaScript must be embedded in `<script>` or `<script type="module">`.

The result must require NO build step.

Do NOT simplify the engine merely because it must fit inside one file.


============================================================
LIBRARIES
============================================================

Three.js may be imported from a public CDN (unpkg.com or cdn.jsdelivr.net).

Official Three.js modules such as OrbitControls may also be imported.

Avoid unnecessary third-party libraries.

Do NOT use an engine-specific library or physics package that implements the mechanical system for you.

The important engine logic must be implemented by you.


============================================================
NO EXTERNAL VISUAL ASSETS
============================================================

Do NOT use:

- GLB
- GLTF
- OBJ
- FBX
- STL
- Downloaded 3D models
- External engine models
- External textures
- Images
- Videos
- GIFs
- Sprite sheets
- Pre-rendered animations

The engine geometry must be created procedurally by the code inside the page.

Three.js primitives are allowed.

Custom BufferGeometry is allowed.

Generated curves and procedural meshes are allowed.

Canvas-generated textures created by the application itself are allowed if useful.

YOU must construct the engine.


============================================================
DO NOT FAKE THE MECHANICS
============================================================

The moving engine components must form one interconnected mechanical system.

Do NOT create unrelated objects that merely move in approximately appropriate ways.

In particular:

Do NOT animate eight pistons with arbitrary independent sine waves.

Do NOT rotate connecting rods without calculating their relationship to the crankshaft.

Do NOT animate valves randomly.

Do NOT trigger combustion randomly.

Do NOT rotate the camshafts at approximately the correct speed.

Do NOT create decorative mechanical parts that are visibly disconnected.

Engine state must ultimately derive from a shared crankshaft angle.

The engine should behave as one synchronized machine.


============================================================
ENGINE CONFIGURATION
============================================================

Create a naturally aspirated four-stroke 90-degree V8 engine.

The engine must contain 8 cylinders arranged as:

    4 cylinders on the left bank
    4 cylinders on the right bank

The two cylinder banks should form approximately a 90° V angle.

The layout must visually read as a real V8.

The engine should have significant depth along the crankshaft axis rather than appearing like a flat diagram.


============================================================
CRANKSHAFT — MASTER SIMULATION STATE
============================================================

The crankshaft is the heart of the simulation.

Create a proper visible crankshaft containing recognizable:

- Main shaft sections
- Main journals
- Rod journals
- Crank webs
- Crank throws
- Counterweights

Do NOT represent the crankshaft as one simple rotating cylinder.

Implement a believable cross-plane V8 crankshaft.

The crank throws should have appropriate phase relationships rather than all pointing in the same direction.

Maintain a master crankshaft angle (`crankAngle`). All major engine timing must derive from it:

- Crankshaft orientation
- Piston positions
- Connecting rod positions
- Connecting rod angles
- Cylinder cycle phases
- Camshaft orientation
- Valve timing
- Ignition timing
- Combustion effects
- Flywheel orientation


============================================================
PISTON MECHANICS
============================================================

Create eight individual pistons.

Each piston should have recognizable geometry including as practical:

- Piston crown
- Piston skirt
- Wrist-pin area
- Ring grooves
- Piston rings or ring-like details

Piston movement must be mathematically connected to crankshaft rotation.

Use slider-crank kinematics or an equivalent geometrically correct method:

    r = crank radius
    l = connecting rod length
    θ = crank angle

    x = r*cos(θ) + sqrt(l² - r²*sin²(θ))

or an equivalent formulation adapted to your coordinate system.

Reason carefully about coordinate systems and bank orientation.


============================================================
CONNECTING RODS
============================================================

Create eight visible connecting rods.

Each connecting rod must continuously connect the piston wrist pin to the crankshaft rod journal.

The rod must translate, rotate, change angle, follow the crank journal and follow the piston.

Calculate the rod transform from its two endpoints:

1. Calculate wrist-pin position
2. Calculate crank-journal position
3. Find the midpoint
4. Calculate the distance between endpoints
5. Construct the rod to that length
6. Orient the rod along the endpoint vector

The connecting rods must NOT float, disconnect, stretch incorrectly, rotate around the wrong axis or pass through obviously impossible positions.

This is one of the most important parts of the benchmark.


============================================================
CROSS-PLANE V8 PHASING
============================================================

Implement believable crank phasing for a cross-plane V8.

Do NOT place all eight pistons at identical crank phase.

Cylinder phase relationships must be internally consistent with the chosen firing order.

Use a believable V8 firing order such as:

    1 → 8 → 4 → 3 → 6 → 5 → 7 → 2

You may use another real V8 firing order if the entire implementation remains internally consistent.


============================================================
FOUR-STROKE CYCLE
============================================================

The four-stroke cycle (INTAKE, COMPRESSION, POWER, EXHAUST) requires 720° of crankshaft rotation, NOT 360°.

Each cylinder tracks a cycle phase in the range 0° → 720°:

    0°–180°     Intake
    180°–360°   Compression
    360°–540°   Power
    540°–720°   Exhaust

You may shift the convention; what matters is internal consistency.

Power events must occur according to the firing order, distributed through the 720° cycle. The simulation must know which cylinder is intaking, compressing, firing, expanding and exhausting at any moment. Combustion effects must derive from this state.


============================================================
CAMSHAFT SYSTEM
============================================================

Create visible camshaft geometry: central shaft, multiple eccentric cam lobes, and bearing supports.

    camshaft speed = crankshaft speed / 2

This relationship must be exact, and camshaft orientation must be derived from crankshaft orientation.

Where practical, orient the lobes according to valve timing so the viewer can see the camshaft controls valve motion.


============================================================
VALVES, SPRINGS AND VALVE TRAIN
============================================================

Each cylinder must have a visible intake valve and exhaust valve (more if it does not compromise correctness), with recognizable head and stem.

Valves must physically translate along their valve axis.

Valve lift must derive from the cylinder's 720° cycle position:

    INTAKE:       intake valve opens
    COMPRESSION:  both valves closed
    POWER:        both valves closed during the main expansion
    EXHAUST:      exhaust valve opens

Use smooth lift curves; reasonable overlap near TDC is encouraged.

Add procedural valve springs (helical curves / TubeGeometry) that visibly compress as valves open.

Include a consistent actuation system for your chosen architecture (OHV pushrods and rockers, SOHC, DOHC…). Do not randomly combine incompatible parts.


============================================================
TIMING DRIVE AND FLYWHEEL
============================================================

Create a visible timing system (gears, chain or belt) with at least a crank timing gear and cam timing gear(s) whose rotation visibly shows the 2:1 ratio. A cam gear should be about twice the crank gear's effective diameter.

Create a substantial flywheel with outer rim, hub, bolt pattern, cutouts and ring-gear teeth. It rotates exactly with the crankshaft.


============================================================
BLOCK, BORES, HEADS, INTAKE, EXHAUST, ACCESSORIES
============================================================

Create a recognizable block (two banks, bores, crankcase, main bearings) that does NOT hide the internal animation: use cutaways, partial geometry, transparency or open sections.

Make cylinder bores obvious so pistons are seen moving inside them.

Create cylinder heads for both banks that visually connect cylinders, combustion chambers, valves and the cam/rocker system.

Create an intake system (manifold, plenum, runners, throttle body, ports) and curved exhaust headers per bank (procedural curves + TubeGeometry).

Add front-end accessories (crank pulley, accessory pulleys, belt, tensioner), rotating at plausible ratios.


============================================================
COMBUSTION AND FLOW
============================================================

When a cylinder fires, show a brief synchronized combustion effect (emissive flash, glowing volume, procedural particles) in the correct cylinder at the correct phase. At low RPM individual firing events must be clearly visible.

If practical after core mechanics are complete, add subtle bounded particle flow through the intake runners into cylinders on intake, and from exhausting cylinders into the headers.


============================================================
CONTROLS
============================================================

- Default 700 RPM, range about 0–8000, with a slider and STOP / IDLE / 2000 / 4000 / 6000 / 8000 buttons. RPM drives the shared crankshaft simulation.
- Delta-time animation: rotationsPerSecond = RPM / 60, advanced by real frame time. Speed must not depend on frame rate.
- Pause/resume without losing crank position.
- Slow-motion presets: 1×, 0.25×, 0.05×.
- Manual crank mode: scrub the crank through 0°–720°; every dependent component updates.
- Cylinder inspection 1–8: highlight piston, rod and cylinder; show its stroke and 720° cycle angle.
- OrbitControls with HERO / FRONT / SIDE / TOP / INTERNAL presets.
- Exploded-view slider separating heads, intake, exhaust, valve covers and timing components while the internals keep running.
- Visibility toggles: block, pistons, crankshaft, rods, valve train, intake, exhaust, timing.

Keep the interface compact; the engine remains the focus.


============================================================
VISUAL QUALITY
============================================================

Use physically based materials and differentiate components: dark cast-metal block, bright aluminum pistons, forged-steel rods, darker polished crankshaft, polished cams, steel valves, dark springs, aluminum intake, heat-affected exhaust, machined flywheel.

Add useful detail (bolts, flanges, bearing caps, ribs, gear teeth, pulley grooves, valve covers) with shared geometry or InstancedMesh.

Use key, fill, rim and environment lighting with clear highlights and shadows, on a clean neutral floor or grid. The engine is the entire focus.


============================================================
CODE QUALITY, TRANSFORMS AND STABILITY
============================================================

Organize the JavaScript into structures such as Engine, Crankshaft, Cylinder, Piston, ConnectingRod, Valve, Camshaft, TimingSystem. Separate geometry construction, mechanical state, rendering updates and input handling.

Reason explicitly about world, engine, bank and cylinder spaces, the crank axis, journal coordinates, rod orientation and valve axes.

Guard square roots, normalization and quaternion construction: no NaN positions or rotations, no infinite scales, no zero-length look directions.

Use shared geometries/materials, instancing, cached vectors and bounded particles, but do NOT reduce mechanical complexity to maximize FPS.


============================================================
PRIORITY
============================================================

1. Make it run (renderer, scene, camera, loop, no fatal errors)
2. Crankshaft
3. Pistons + connecting rods
4. Cylinder phasing
5. Four-stroke state
6. Camshaft
7. Valve train
8. Timing drive + flywheel
9. Block and heads
10. Intake + exhaust
11. Combustion
12. Inspection features
13. Additional mechanical detail
14. Visual polish

If you run short on output, stop adding lower-priority features and make sure the higher ones are correct. A mechanically correct engine with simple materials is MUCH better than a beautiful engine with fake mechanics.


============================================================
COMMON FAILURES TO AVOID
============================================================

1. All pistons moving together.
2. Bank pistons moving along incorrect axes.
3. Rods floating away from crank journals.
4. Rods changing length.
5. Throws not matching piston motion.
6. Firing order not matching cycle phase.
7. The cycle repeating every 360° instead of 720°.
8. Camshaft at crank speed instead of half speed.
9. Valves opening during the wrong strokes.
10. Combustion in the wrong cylinders.
11. Flywheel rotating independently.
12. Block hiding all internals.
13. Intersections caused by wrong transforms.
14. NaN transforms.
15. Speed depending on FPS.
16. Manual crank not updating every system.
17. Components that look mechanically unrelated.
18. External assets.

The viewer should be able to see a cross-plane crankshaft spinning, eight pistons reciprocating, eight rods articulating, two V-shaped banks, camshafts and lobes turning, valves opening and closing, valve springs, timing components, the flywheel, intake, exhaust headers and individual cylinders firing.

The ENGINE is the benchmark.
''';

const _pc = r'''
# 3D PC BUILDING + CREATIVITY BENCHMARK

Create an impressive, interactive **3D desktop gaming PC** entirely inside **one self-contained HTML page**.

This is a benchmark of your ability to combine:

* 3D scene construction
* visual design
* creativity
* animation
* lighting
* interaction
* UI design
* technical problem-solving
* attention to detail
* performance optimization

Do not treat this as a basic demonstration. Build something that feels polished, intentional, and visually interesting.

## CORE REQUIREMENTS

Create a complete desktop PC in 3D.

The PC should contain recognizable internal hardware and components, but **you decide what those components are, how they look, how they are arranged, and what design language the PC follows**.

You are encouraged to invent your own:

* case design
* cooling system
* GPU design
* motherboard appearance
* RAM
* fans
* lighting arrangement
* cables
* decorations
* materials
* mechanical details
* branding or fictional component designs

Do not simply build the minimum required objects.

Use your own judgment and creativity to make the PC visually convincing.

## SINGLE-FILE RULE

HTML, CSS, JavaScript, shaders, geometry definitions, UI code, animation logic, and other required code must all be contained within the one page.

Three.js (and its official addons) may be loaded from a public CDN (unpkg.com or cdn.jsdelivr.net). No images, textures, models or other external assets.

The page renders the 3D scene to a WebGL canvas.

## 3D EXPERIENCE

The user should be able to inspect the PC as a 3D object.

Provide intuitive camera controls so the PC can be viewed from different angles.

The PC should have enough geometric depth and detail that it clearly feels like an actual 3D build rather than a collection of flat shapes.

Good use of materials, reflections, transparency, lighting, shadows, emissive surfaces, and subtle animation is encouraged.

## POWER SYSTEM

In the **bottom-right corner**, create a compact PC-control HUD.

It must contain a clearly recognizable **Power button**.

When the PC is OFF:

* RGB lighting should be off.
* illuminated components should shut down appropriately.
* moving powered components should stop or transition into an off state.
* the system should visibly feel powered down.

When the user presses the power button, the PC should perform a convincing startup sequence. For example, hardware may come alive progressively rather than everything changing instantly.

## RGB CONTROL

The bottom-right HUD must allow the user to change the PC's RGB lighting.

The user must be able to select **any RGB color**, not just a small collection of presets.

Changes should update the 3D lighting in real time, across multiple appropriate elements of the PC.

## HUD

The HUD should feel like a small PC control panel rather than a debug menu.

Besides the required power and RGB controls, add several additional controls or features that make sense for the experience. You are specifically being evaluated on what useful or interesting ideas you add beyond the minimum requirements. Do not fill the HUD with meaningless controls.

## ANIMATION

The PC should feel alive while powered on: fans, lighting, cooling hardware, displays, mechanical components, environmental effects, or something else you invent. Animations should be readable, not so fast the viewer cannot appreciate them.

## CREATIVITY

You have substantial creative freedom. Do not assume that the safest or simplest interpretation is the best one. Add original details, interactions, animations, visual effects, or hardware features that support the central idea of showcasing a high-quality 3D PC.

The brief intentionally does **not** specify dimensions, hardware, fan count, case layout, materials, lighting, camera composition, animation style, HUD design, RGB implementation or visual theme. Those decisions are part of the test.

## VISUAL QUALITY

Aim for something that could serve as a visually impressive interactive demo. Pay attention to proportions, composition, material variation, lighting, depth, reflections, component placement, small details, clean geometry, animation quality and UI presentation.

Avoid making the PC look like a stack of simple colored boxes unless that simplicity is deliberately part of a sophisticated visual style.

## PERFORMANCE, INTERACTION, RESPONSIVENESS

The experience should remain smooth on a normal modern desktop browser and make sense immediately when opened. Buttons give visual feedback, the scene stays usable while animating, and the viewport and HUD adapt to different window sizes without overlapping.

Avoid console errors, broken controls, missing resources, interactions that work only once, page scrolling while controlling the camera, UI blocking important interactions, and frame-rate-dependent animation speed.

## PRIORITY

1. Creativity and originality
2. Quality of the 3D PC
3. Interactive functionality
4. Visual polish
5. Animation quality
6. Technical robustness
7. Performance
8. Code cleanliness

A technically perfect but visually boring collection of primitives should not score as highly as an ambitious, polished, well-designed PC — but visual ambition must not come at the expense of broken functionality.

Make your own design decisions. Surprise the evaluator.
''';

const _cruiseShip = r'''
You will create a MSC cruise ship (Virtuosa), where the user can walk on the outside decks, and on deck 7 next to the life boats. Do this in HTML (ONE FILE ONLY). It should give the same megalophobic look like the pics you can find online. The ship should be on the sea with a day/night cycle and weather. Add in as much detail as possible, really get that organic shape of the real ship in.

Libraries: you may use Three.js (and its OrbitControls / helper modules) loaded from a public CDN such as unpkg.com or cdn.jsdelivr.net. No external models, textures or images: everything is generated by your code.
''';

const _keyboard = r'''
Create a polished, interactive mechanical keyboard showcase as one complete, self-contained HTML file. Put all HTML, CSS, and JavaScript in that file.

The keyboard must be presented as a 3D object with clear depth, perspective, and visible sides. Build the scene with real 3D positioning and transforms, such as CSS 3D transforms or WebGL. Do not make it a flat illustration, a top-down diagram, or a set of 2D images. Give the case, PCB, foam, plate, switches, and keycaps visible thickness and distinct shapes.

When the page opens, animate an exploded-view assembly of the keyboard. Start with the motherboard/PCB, then bring the foam, plate, switches, and keycaps into place in that order. Show each layer moving through 3D space before it settles into the keyboard. Install switches one by one from left to right, then keycaps one by one from left to right. Use smooth, deliberate motion so each stage is easy to see.

Choose the keyboard's layout, style, colors, and materials yourself. You may include a rotary knob if it fits the design. Make the finished keyboard look detailed and cohesive. RGB lighting is optional; if included, make it tasteful and controllable.

After assembly, clicking a key should visibly press and release it in 3D and play a sound. Physical keyboard input should trigger the matching on-screen key too. Give different key groups distinct sounds: spacebar should sound deeper than letter keys, and Enter, Backspace, and modifier keys can each have their own character. Generate audio in the browser with the Web Audio API; do not load audio files. Account for browser audio restrictions by enabling sound on the first user interaction and showing a small hint if needed.

Include a replay button for the assembly animation and a mute control. Make the page responsive and the controls functional. Respect reduced-motion preferences where practical. Avoid placeholders and unfinished interactions.

Libraries: you may use Three.js (and its helper modules) loaded from a public CDN such as unpkg.com or cdn.jsdelivr.net, or use plain CSS 3D transforms with no library. No external models, textures, images or audio files.
''';

const _serverRack = r'''
Create a highly detailed interactive 3D server-rack architecture simulator as EXACTLY ONE self-contained HTML file.

The purpose of this benchmark is to test BOTH:

1. Your ability to create complex, polished 3D geometry in HTML/JavaScript.
2. Your actual understanding of enterprise server architecture, server racks, cooling, storage, power, networking, redundancy, serviceability, and different server design archetypes.

The result should feel like a combination of:

- a server manufacturer's interactive product viewer
- a datacenter engineering simulator
- an educational server-hardware visualization
- a technical CAD-style cutaway
- an interactive rack-planning tool

Technical correctness matters just as much as visual quality.

==================================================
ALLOWED DEPENDENCIES
==================================================

Use Three.js for 3D rendering.

Three.js and official Three.js helper modules such as OrbitControls may be loaded from a public CDN (unpkg.com or cdn.jsdelivr.net).

Do NOT use:

- external 3D models, GLTF or OBJ files
- external textures or images
- external CSS
- external application JavaScript
- React, Vue or Angular
- npm, a bundler, a backend or a build step

All server hardware geometry must be procedurally constructed in JavaScript.

CSS must be inside <style>...</style>.
JavaScript must be inside <script type="module">...</script>.

==================================================
SINGLE SLICE TARGET LOOK
==================================================

This describes the look to aim for in SINGLE SLICE MODE.

The target is one rack-server-style chassis viewed from above at a slight angle with the top removed, exposing the detailed internals.

Important visual characteristics to reproduce conceptually:

- whole chassis visible
- horizontal server orientation
- top cover removed
- detailed internal PCB
- multiple processor / accelerator regions
- rows of memory modules
- structural metal chassis
- internal partitions
- cooling areas
- high component density
- clean technical product-render appearance
- realistic enterprise hardware proportions

Do NOT copy an exact existing server.

Create original generic enterprise server architectures.

==================================================
APPLICATION NAME
==================================================

Display the title:

SERVER ARCHITECTURE LAB

==================================================
TWO PRIMARY VIEW MODES
==================================================

The application MUST have two fundamentally different modes:

1. FULL RACK MODE
2. SINGLE SLICE MODE

They MUST exist inside the SAME HTML application.

Do not navigate to another page.

Do not load another HTML file.

Use scene groups, state changes, animations, level-of-detail changes, or similar techniques.

Provide clearly visible controls:

[RACK VIEW]
[SLICE VIEW]

==================================================
MODE 1 — FULL RACK VIEW
==================================================

The default view should show the COMPLETE rack.

Create a realistic standard approximately 42U datacenter rack.

Use the approximate standard:

1U = 44.45 mm

The rack should visibly include:

- front vertical rails
- rear vertical rails
- rack-unit mounting holes
- rack-unit numbers
- structural frame
- top frame
- bottom frame
- equipment rails
- optional front door
- optional rear door
- removable side panels
- feet or casters
- cable-management areas
- rear cable-management space
- vertical PDUs
- empty rack spaces
- blanking panels

The initial camera must show the entire rack.

Do not crop off the top or bottom.

The rack should look physically plausible rather than like a shelf full of cubes.

==================================================
RACK CAMERA PRESETS
==================================================

Provide:

FULL RACK FRONT
FULL RACK 3/4
FULL RACK SIDE
FULL RACK REAR

The user must also be able to freely orbit, zoom and pan using OrbitControls.

==================================================
RACK POPULATION
==================================================

Populate the rack with multiple different server systems.

Use a believable rack layout, for example:

U42-U39  4U AI / GPU server
U38-U37  2U virtualization server
U36      1U general-purpose compute server
U35      1U general-purpose compute server
U34-U31  4U storage server
U30      1U network appliance
U29-U28  2U database / high-memory server

Other positions may contain:

- switches
- blanking panels
- additional servers
- storage
- empty units
- cable-management panels

Do NOT fill every rack unit unnecessarily.

The rack should look intentionally engineered.

==================================================
SERVER SELECTION
==================================================

Every installed server must be selectable.

Hovering over a server should subtly highlight it.

Clicking a server should:

- highlight its occupied rack units
- show its name
- show rack position
- show form factor
- show purpose
- make it the currently selected server

Example:

AI COMPUTE NODE
Rack position: U39-U42
Height: 4U
Purpose: GPU compute and machine learning

Provide an INSPECT SLICE control.

Selecting this should enter Single Slice Mode.

==================================================
MODE 2 — SINGLE SLICE VIEW
==================================================

This is one of the most important parts of the benchmark.

Single Slice Mode should isolate ONE selected server from the rack.

It must match the presentation described in SINGLE SLICE TARGET LOOK above.

The server should be:

- horizontal
- shown as a complete chassis
- viewed from above at a slight angle
- top cover removed
- internally detailed
- centered in the scene
- large enough for close inspection

Do NOT make Single Slice Mode simply zoom the camera into the rack.

It must be a proper isolated inspection environment.

==================================================
SLICE TRANSITION
==================================================

When INSPECT SLICE is selected:

1. unlock the server visually
2. slide it forward on rack rails
3. move it roughly 60-80% out of the rack
4. smoothly move the camera toward it
5. fade or hide the rest of the rack
6. isolate the server
7. remove or slide away the top cover
8. enable a higher-detail representation
9. settle the camera into the Whole Slice view

The user should clearly understand that this is the SAME server that was inside the rack.

==================================================
WHOLE SLICE PRESENTATION
==================================================

The default Single Slice camera should show the complete chassis.

Approximate camera angle:

- 25-45 degrees above the server
- slightly looking downward
- three-quarter engineering view
- enough perspective to see depth
- entire chassis visible

Do not initially zoom only into the motherboard.

The appearance should resemble a professional CAD/product visualization.

==================================================
SERVER INTERNAL LAYOUT
==================================================

Each server must contain meaningful internal hardware.

Do not create empty metal boxes.

The viewer should be able to recognize:

FRONT: storage bays, intake areas, backplanes

CENTER: fan wall, CPUs, RAM, chipset / motherboard, GPUs where applicable, risers, expansion cards

REAR: PSUs, networking, PCIe I/O, management interfaces, rear exhaust

Different archetypes MUST have genuinely different internal layouts.

==================================================
SERVER ARCHETYPES
==================================================

Create at least FIVE major reusable server archetypes.

ARCHETYPE 1 — GENERAL PURPOSE COMPUTE

Form factor: 1U
Purpose: web hosting, APIs, lightweight services, application hosting, general compute
Architecture:
- 2 CPU sockets
- approximately 16-24 DIMM slots
- compact passive CPU heatsinks
- ECC memory
- front hot-swap drive bays
- fan wall
- PCIe riser
- redundant PSUs
- multiple NICs
- dedicated management interface
- BMC area
Design priority: balance. CPU, memory, networking, storage, power consumption and cost should all be moderate.

ARCHETYPE 2 — VIRTUALIZATION SERVER

Form factor: 2U
Purpose: virtualization, VM hosting, container hosting, private cloud, hypervisor workloads
Architecture:
- dual high-core-count CPUs
- very large ECC memory population
- approximately 24-32 DIMM slots
- several PCIe slots
- high-speed networking
- storage controller or HBA
- redundant PSUs
- hot-swappable fan modules
It should visually emphasize CPU density plus memory capacity, with substantially more memory than the general-purpose server.

ARCHETYPE 3 — GPU / AI COMPUTE SERVER

Form factor: 4U
Purpose: machine learning, AI training, AI inference, scientific computing, rendering, accelerator workloads
Architecture:
- 2 CPU sockets
- large ECC memory configuration
- 4-8 GPU accelerator modules
- GPU interconnect region
- high-speed PCIe architecture
- large power distribution section
- extremely high airflow
- multiple fan banks
- multiple high-output redundant PSUs
- high-speed NICs
- NVMe storage
The internal layout must visibly account for GPU physical size, GPU cooling, GPU power, CPU-to-GPU connectivity, GPU interconnect and high-speed networking.
Do NOT randomly place desktop gaming GPUs inside the chassis. The layout should resemble a purpose-built datacenter accelerator system.

ARCHETYPE 4 — STORAGE SERVER

Form factor: 4U
Purpose: NAS, backups, object storage, archival storage, large storage pools
Architecture:
- approximately 24-36 hot-swappable drive bays
- clear drive cages
- SATA/SAS/NVMe backplane
- HBA / storage controller
- moderate CPU resources
- ECC memory
- redundant PSUs
- fan wall
- networking
The storage architecture should visually communicate: DRIVE → BACKPLANE → HBA / STORAGE CONTROLLER → CPU / MEMORY → NETWORK.
The front of this server should be dominated by storage.

ARCHETYPE 5 — DATABASE / HIGH-MEMORY SERVER

Form factor: 2U
Purpose: databases, analytics, transactional systems, large in-memory workloads
Architecture:
- high-core-count CPUs
- very large DIMM population
- ECC memory
- multiple NVMe drives
- high-speed networking
- redundant PSUs
- strong cooling
- multiple PCIe devices
Design priorities: memory capacity, memory bandwidth, CPU performance, storage latency, network throughput.

OPTIONAL ARCHETYPE 6 — NETWORK APPLIANCE

If practical, create a network appliance.
Form factor: 1U
Purpose: routing, firewalling, load balancing, switching
Architecture:
- network-oriented CPU
- smaller memory capacity
- multiple SFP/SFP+/QSFP style ports
- redundant PSUs
- strong front-to-rear airflow
- minimal local storage

==================================================
CPU DETAIL
==================================================

CPU regions must look convincing.

Include sockets, CPU package, heatsinks, retention hardware, nearby VRMs, capacitors, power-delivery circuitry and motherboard routing around the socket.

For dual-socket servers, show two distinct CPU areas.

CPU heatsinks should be aligned with airflow.

==================================================
MEMORY DETAIL
==================================================

DIMMs must be arranged logically around CPU sockets.

Do NOT randomly place RAM.

Use realistic memory-channel style layouts.

Include empty DIMM slots, populated DIMMs, DIMM PCBs, memory chips, slot latches and repeating memory banks.

Where appropriate show labels such as A1, A2, A3, B1, B2 or similar conceptual labels.

==================================================
MOTHERBOARD DETAIL
==================================================

The mainboard should contain visually recognizable structures such as PCB, traces, VRMs, capacitors, chipsets, BMC, PCIe slots, sockets, headers, connectors, power connectors, riser connectors and storage connectors.

It does not need to electrically simulate every trace.

However, it should look like a serious server motherboard rather than a decorative green rectangle.

==================================================
PCIe AND RISERS
==================================================

Show realistic PCIe slots, riser cards, NICs, HBAs, accelerator cards, connectors and brackets.

PCIe devices should connect logically to the motherboard.

Avoid floating cards or impossible placement.

==================================================
STORAGE DETAIL
==================================================

Create realistic drive systems.

Support visual distinction between 2.5-inch drives, 3.5-inch drives and NVMe/U.2 style drives.

Hot-swap drives should have a carrier, faceplate, latch, ventilation and status LED.

Storage servers must include an actual visible backplane.

==================================================
POWER SUPPLIES
==================================================

Enterprise servers should use redundant PSUs where appropriate.

Show PSU housing, handle, exhaust grille, connectors, status indicators, internal location and power distribution connection.

High-end GPU systems may have more than two PSUs.

==================================================
NETWORKING
==================================================

Show realistic networking hardware.

Possible ports: RJ45, SFP, SFP+, QSFP, management Ethernet.

Include a dedicated management port where appropriate.

Network interfaces should live in believable rear-I/O or expansion-card locations.

==================================================
COOLING
==================================================

Cooling is a major benchmark requirement.

Include fan wall, hot-swappable fan modules, fan blades, fan guards, fan housings, passive heatsinks, airflow ducts, perforated surfaces, intake zones and exhaust zones.

High-density servers must look substantially more cooling-intensive.

GPU systems should have noticeably larger airflow requirements.

==================================================
AIRFLOW VISUALIZATION
==================================================

Add a SHOW AIRFLOW toggle.

When enabled, visualize airflow with particles, arrows, animated lines, translucent streams or another performant technique.

Typical server airflow:

FRONT → DRIVE / INTAKE → FAN WALL → CPU / RAM → GPU / PCIe → REAR EXHAUST

Storage server airflow should pass through drive cages.

GPU server airflow should show strong flow across accelerators.

Airflow must not simply pass through solid metal objects.

Try to route airflow approximately around physical structures.

The visualization should explain WHY components are arranged in their positions.

==================================================
POWER PATH VISUALIZATION
==================================================

Add a SHOW POWER PATH toggle.

Visualize approximate logical power flow:

AC INPUT → PSU → POWER DISTRIBUTION → MOTHERBOARD → CPU → MEMORY → STORAGE → GPU / PCIe

Use animated or glowing lines.

For redundant PSUs, show multiple sources.

==================================================
DATA PATH VISUALIZATION
==================================================

Add a SHOW DATA PATHS toggle.

GPU server example: NVMe ↓ CPU ←→ RAM ↓ PCIe ↓ GPU; GPU ↓ HIGH-SPEED NIC ↓ NETWORK

Storage server example: DRIVES ↓ BACKPLANE ↓ HBA ↓ CPU ↓ NETWORK

Database server example: NVMe ↓ CPU ↔ RAM ↓ NETWORK

These are conceptual educational paths.

Do not claim they are exact PCB traces.

==================================================
SINGLE SLICE CAMERA PRESETS
==================================================

Provide:

WHOLE SLICE: the entire open server, as in the SINGLE SLICE TARGET LOOK.
TOP DOWN: the chassis almost directly from above.
3/4 ENGINEERING VIEW: approximately 30-40 degrees above the server.
FRONT INTERNALS: looks from the front toward fans and compute hardware.
REAR INTERNALS: PSUs, networking and PCIe.
CPU + MEMORY: processor sockets and DIMM banks.
GPU AREA: GPU accelerators and interconnects.
STORAGE AREA: drives, backplane and storage controller.

==================================================
OPEN COVER
==================================================

Provide OPEN COVER and optionally CLOSE COVER.

The top server cover should slide backward, lift upward, or use another plausible service-removal animation.

It should not simply disappear instantly unless performance requires it.

==================================================
CHASSIS CUTAWAY
==================================================

Provide CHASSIS CUTAWAY.

This should fade or hide selected structural metal that blocks the internal hardware.

Internals remain opaque.

The user should still understand the shape of the chassis.

==================================================
EXPLODED VIEW
==================================================

Provide EXPLODED VIEW.

Separate major components while preserving spatial relationships.

Possible exploded stack: TOP COVER, GPU / RISER ASSEMBLY, AIR DUCT, CPU + MEMORY AREA, FAN WALL, MAINBOARD, STORAGE BACKPLANE, POWER SYSTEM, BASE CHASSIS.

Do not move components so far apart that the design becomes confusing.

Animate the transition.

==================================================
COMPONENT SELECTION
==================================================

Individual components should be selectable where practical.

Hover: subtle highlight.

Click: open an information panel.

Examples:

CPU 1 — Type: Server CPU. Role: General processing. Socket: CPU 1. Approximate power: 280 W. Cooling: Passive heatsink using chassis airflow.

GPU Accelerator #3 — Role: AI / compute acceleration. Connection: PCIe / accelerator interconnect. Approximate power: 600 W. Cooling: High-pressure chassis airflow.

DIMM A6 — Type: ECC RDIMM. Capacity: 64 GB. CPU: CPU 1. Memory Channel: C.

The exact specs may be fictional but should remain realistic and internally consistent.

==================================================
SERVER HEALTH SIMULATION
==================================================

Display a small server-monitoring panel for the selected server.

Possible metrics: CPU 1 temperature, CPU 2 temperature, GPU temperature, memory utilization, storage utilization, network traffic, fan RPM, power consumption.

Example: CPU 1 71°C, CPU 2 68°C, GPU Average 76°C, Memory 612 / 1024 GB, Power 4.8 kW, Fans 11,200 RPM, Network 78 Gbit/s.

Values may be simulated.

Update them slowly.

Keep ranges believable.

Do not wildly randomize them every frame.

==================================================
FAILURE SIMULATION
==================================================

Add SIMULATE FAILURE with the options:

FAN FAILURE, PSU FAILURE, DRIVE FAILURE, GPU OVERHEAT, NETWORK LINK FAILURE

FAN FAILURE: one fan stops, the fan indicator changes, nearby fans increase RPM, temperature slowly increases.

PSU FAILURE: one PSU goes offline, the remaining PSU(s) continue operation, active PSU load increases.

DRIVE FAILURE: one drive indicates failed/degraded, the storage array reports degraded status.

GPU OVERHEAT: GPU temperature increases, fan RPM increases, a warning appears.

NETWORK LINK FAILURE: one port loses link, its indicator turns off, a warning appears.

The purpose is to show why redundancy and monitoring exist.

==================================================
ARCHETYPE INFORMATION
==================================================

When selecting a server, show a summary.

Example:

AI COMPUTE NODE, 4U
Purpose: Large-scale GPU compute
CPUs: 2
GPUs: 8
RAM: 1 TB
Storage: 8x NVMe
Network: 2x high-speed NIC
PSUs: 4 redundant high-output modules
Approximate power: 6-10 kW
Primary design priority: GPU density and cooling

Then show a short explanation of WHY the architecture is designed that way.

Example:

"GPU servers use very high airflow and large power systems because accelerator modules can dissipate several hundred watts each. Short front-to-rear airflow paths reduce pressure losses and help cool densely packed accelerators."

==================================================
ARCHETYPE COMPARISON
==================================================

Add a comparison mode.

Compare: GENERAL PURPOSE, VIRTUALIZATION, GPU / AI, STORAGE, DATABASE

Use conceptual bar indicators for: CPU capability, GPU capability, memory capacity, storage capacity, network capability, power consumption, cooling requirement, implementation complexity.

Do NOT invent fake benchmark numbers and present them as measured results.

These indicators are architectural comparisons only.

==================================================
RACK-LEVEL POWER
==================================================

Show a rack power summary.

Example conceptual display:

RACK POWER
AI Server 7.2 kW
Virtualization 1.1 kW
Compute Node 1 0.7 kW
Compute Node 2 0.7 kW
Storage Server 1.0 kW
Database 1.6 kW
Network 0.4 kW
TOTAL 12.7 kW

Also show ESTIMATED HEAT OUTPUT.

Explain visually that nearly all consumed server electrical power eventually becomes heat that the datacenter cooling system must remove.

==================================================
REAR OF RACK
==================================================

The rear of the rack must NOT be empty.

Show PSU exhausts, NICs, management ports, network ports, power cables, network cables, vertical PDUs and cable management.

Use manageable cable complexity.

Avoid thousands of expensive curve objects.

==================================================
PDUs
==================================================

Include vertical rack PDUs where practical.

Servers should conceptually connect their PSUs to redundant power feeds, for example PDU A and PDU B.

High-availability servers should connect redundant PSUs to different feeds.

==================================================
CABLE MANAGEMENT
==================================================

Add some realistic rear cabling: power cables, network cables, high-speed interconnects.

Cables should be organized around cable-management channels.

Do not create random spaghetti everywhere.

==================================================
RETURN TO RACK
==================================================

Provide RETURN TO RACK.

When activated:

1. return exploded components to normal if needed
2. restore cover if appropriate
3. move server back toward rack
4. bring rack into view
5. align server with original rack units
6. slide server back into rails
7. restore Full Rack camera

==================================================
SERVER SWITCHING IN SLICE VIEW
==================================================

While inspecting a slice, provide < PREVIOUS SERVER and NEXT SERVER >.

Display, for example: SERVER 03 / 08, AI COMPUTE NODE, 4U, U39-U42.

Switching servers should replace the hardware with that server's actual architecture.

Do NOT reuse exactly the same internal layout for every server.

==================================================
DETAIL DIFFERENCES BETWEEN ARCHETYPES
==================================================

A knowledgeable viewer should be able to infer the server's purpose visually.

GENERAL PURPOSE: balanced, moderate memory, moderate storage, modest expansion
VIRTUALIZATION: huge DIMM population, strong CPU emphasis, significant networking
GPU / AI: dominant GPU area, extreme cooling, large power system, accelerator interconnect
STORAGE: huge drive section, obvious backplane, storage controller, moderate CPU section
DATABASE: dense memory, NVMe storage, powerful CPUs, strong networking

==================================================
LEVEL OF DETAIL
==================================================

Use different detail levels where useful.

FULL RACK MODE: optimize geometry. Do not render tiny motherboard capacitors inside every closed server if they are invisible.

SINGLE SLICE MODE: enable high-detail geometry such as PCB traces, capacitors, VRMs, DIMM sockets, DIMMs, heatsink fins, fan blades, drive carriers, connectors, PCIe slots, risers, motherboard headers, screws, rails, structural supports, power connectors, network ports and backplanes.

The slice should withstand close visual inspection.

==================================================
PERFORMANCE
==================================================

Aim for approximately 60 FPS on a reasonable desktop GPU.

Use techniques such as InstancedMesh, shared BufferGeometry, shared materials, reduced geometry in rack mode, hidden object disabling, level of detail and efficient update loops.

Repeated objects that should ideally use instancing include DIMMs, rack holes, drives, fans, LEDs, screws and repeated capacitors.

Avoid creating unnecessary unique geometries.

In the top UI show, where practical, FPS, DRAW CALLS and TRIANGLES, updating live.

==================================================
VISUAL STYLE
==================================================

Use a professional enterprise engineering style.

Preferred materials: dark powder-coated metal, matte black chassis, brushed metal, green or dark server PCBs, black ICs, silver heatsinks, copper details where appropriate, gold electrical contacts, dark fan modules.

Use small functional status LEDs.

Avoid excessive RGB lighting.

Avoid turning the scene into a cyberpunk gaming PC.

==================================================
LIGHTING AND BACKGROUND
==================================================

Include ambient or hemisphere lighting, directional or area-style key lighting, soft shadows where practical, physically plausible materials, restrained reflections and appropriate tone mapping.

The server internals should remain readable. Do not make the scene extremely dark.

Use a restrained neutral technical background (dark gray, subtle studio environment, engineering visualization background). Avoid distracting scenery.

==================================================
UI LAYOUT
==================================================

Create a modern technical interface.

TOP BAR: SERVER ARCHITECTURE LAB, plus FPS, Draw calls, Triangles.

LEFT PANEL: rack overview, server list, rack unit position, current archetype.

RIGHT PANEL: selected server information, selected component information, health monitoring, architecture explanation.

BOTTOM TOOLBAR: [RACK VIEW] [SLICE VIEW] [OPEN COVER] [CUTAWAY] [EXPLODE] [AIRFLOW] [POWER] [DATA] [FAILURES] [RESET]

Use clear active/inactive button states.

==================================================
INTERACTION
==================================================

Support orbit, pan, zoom, hover selection, click selection, UI selection, server inspection and component inspection.

Use Raycaster or another appropriate Three.js selection method.

==================================================
RESET
==================================================

Provide RESET.

It should cancel failure simulation, disable airflow, power paths and data paths, restore exploded geometry, restore chassis state, restore the camera and restore server transforms.

==================================================
ENGINEERING RULES
==================================================

The server layouts must demonstrate actual understanding of server hardware.

Avoid:

- desktop PC layouts inside rack servers
- tower-style motherboards
- random RAM placement
- GPUs blocking all airflow
- impossible GPU orientations
- power supplies in inaccessible locations
- storage drives with no backplane
- fans facing meaningless directions
- CPU heatsinks perpendicular to airflow without explanation
- inaccessible hot-swap hardware
- enormous unused spaces in high-density systems
- random decorative circuit boards
- PCIe cards not connected logically to motherboard/riser systems
- high-end enterprise systems with unexplained single PSUs
- server fronts with no intake
- completely blank server rears
- impossible component overlap
- cables passing directly through metal
- airflow passing directly through solid walls
- memory banks unrelated to CPU sockets

==================================================
SERVICEABILITY
==================================================

Server design should consider maintenance. Where applicable: drives front-accessible, PSUs rear-accessible, fans replaceable, PCIe assemblies removable, covers removable, and no major component requiring impossible disassembly.

==================================================
SERVER ARCHITECTURE REASONING
==================================================

Treat each server as an engineered system.

For every archetype, the hardware layout should visibly reflect its intended workload.

GENERAL PURPOSE: balance
VIRTUALIZATION: CPU + RAM density
GPU / AI: accelerators + cooling + power
STORAGE: drive density + backplane architecture
DATABASE: memory + CPU + low-latency storage + networking

Someone familiar with server hardware should be able to identify the likely role of the machine simply by looking at its internals.

==================================================
FULL RACK VS SINGLE SLICE
==================================================

This distinction is absolutely mandatory.

FULL RACK MODE tests: rack design, rack unit sizing, density, server placement, rack organization, rear cabling, power distribution, macro-level architecture.

SINGLE SLICE MODE tests: internal server architecture, motherboard design, CPUs, memory, storage, GPUs, fans, power delivery, networking, serviceability, component-level detail.

A visually impressive rack containing plain server boxes is NOT sufficient.

A visually impressive motherboard with no believable rack is also NOT sufficient.

Both scales must be implemented.

The Single Slice view should be visually close in spirit to the SINGLE SLICE TARGET LOOK described above: a complete open server, top cover removed, viewed from an elevated 3/4 angle, with a detailed chassis, clearly divided hardware zones, dense but organized hardware and realistic enterprise proportions. It should feel like a premium hardware engineering render.

==================================================
QUALITY EXPECTATIONS
==================================================

The project will be evaluated on:

3D MODELING QUALITY: geometry, proportions, component detail, rack accuracy, visual hierarchy, server uniqueness
RENDERING QUALITY: lighting, materials, shadows, camera composition, anti-aliasing, readability
INTERACTION QUALITY: smooth rack-to-slice transition, selection, camera movement, exploded views, cover animation, reset behavior
SERVER ENGINEERING KNOWLEDGE: rack units, CPUs, memory channels, PCIe, risers, storage backplanes, redundant power, networking, fans, airflow, cooling, maintenance, rack power, cabling
SOFTWARE QUALITY: readable code, modular functions/classes, reusable procedural geometry, reasonable performance, limited duplication, sensible state management

==================================================
FINAL TARGET
==================================================

The final application should make it possible to:

1. View an entire realistic 42U rack.
2. Rotate around it.
3. Select an individual server.
4. Pull that server out on rails.
5. Enter Single Slice Mode.
6. View the complete open chassis as described in the SINGLE SLICE TARGET LOOK.
7. Inspect CPUs, DIMMs, storage, GPUs, fans, networking and PSUs.
8. Use cutaway and exploded views.
9. Visualize airflow.
10. Visualize power paths.
11. Visualize conceptual data paths.
12. Simulate component failures.
13. Compare different server archetypes.
14. Return to the complete rack.
15. Do all of this inside ONE HTML FILE.

Do not sacrifice engineering correctness for decorative complexity.

Do not create a generic sci-fi machine.

Create a believable enterprise server architecture laboratory.
''';

const _cathedral = r'''
# BLENDER 3D BENCHMARK — MEGALOPHOBIC CATHEDRAL

Your task is to create a complete 3D scene representing the interior of an enormous fictional cathedral.

The final deliverable MUST be exactly ONE `.glb` file.

This is a benchmark of your ability to:
- reason about 3D space
- design architecture
- model complex geometry
- establish believable scale
- create coherent materials
- compose a scene artistically
- optimize a large environment
- use lighting effectively
- create atmosphere
- solve visual problems independently

Do NOT simply create a normal real-world cathedral.

The cathedral should evoke MEGALOPHOBIA: the uncomfortable feeling of being confronted with structures, spaces, or objects that are impossibly enormous compared with a human.

The most important visual reference is the idea of an impossibly tall, monumental cathedral interior containing gigantic suspended or architectural structures.

Do not directly copy any existing work.
Interpret the concept yourself.


==================================================
CORE EXPERIENCE
==================================================

The viewer should feel tiny.

Imagine a human standing inside a structure built for something hundreds of times larger than themselves.

The cathedral should feel:

- impossibly tall
- ancient
- monumental
- mysterious
- beautiful but disturbing
- sacred, yet unfamiliar
- architecturally coherent
- far larger than something humans would realistically construct

A person looking upward should struggle to understand where the cathedral ends.

The architecture should disappear into darkness, fog, light, or distance.


==================================================
SCALE
==================================================

Scale is one of the most important parts of this benchmark.

Include recognizable scale references somewhere in the environment.

Examples:

- human-sized statues
- doors
- staircases
- railings
- benches
- candles
- balconies
- platforms
- arches
- pillars

These should make the enormous architecture surrounding them feel even larger.

Do NOT achieve scale simply by making an empty giant room.

The scene should contain enough architectural detail at multiple scales that the size feels believable.


==================================================
ARCHITECTURAL DESIGN
==================================================

Design your own cathedral.

You may use ideas from:

- Gothic architecture
- dark fantasy
- monumental brutalism
- impossible architecture
- sacred architecture
- alien architecture
- biomechanical design
- ancient ruins
- monumental machinery

But the final design must feel like one coherent architectural language.

The cathedral should contain multiple layers of architecture rather than just a floor with tall walls.

Consider elements such as:

- gigantic columns
- arches
- vaulted ceilings
- enormous windows
- suspended structures
- bridges
- balconies
- staircases
- towers inside the structure
- galleries
- shrines
- statues
- hanging objects
- structural ribs
- distant platforms

You decide which elements actually belong in your design.


==================================================
THE CENTRAL MONUMENT
==================================================

Create one dominant architectural or sculptural feature inside the cathedral.

This should be one of the things that creates the strongest feeling of megalophobia.

It could be, for example:

- an enormous suspended figure
- an impossible altar
- a gigantic mechanical angel
- a monumental sacred machine
- a colossal statue
- an enormous skeletal structure
- an architectural organism
- something completely original

You decide what it is.

It should feel integrated into the cathedral rather than simply placed inside it.

Its size should initially be difficult to understand.

Only nearby architecture and human-scale objects should reveal how enormous it actually is.


==================================================
VERTICALITY
==================================================

Verticality is extremely important.

The viewer should naturally want to look upward.

Use composition and architecture to pull the eye toward the upper levels.

There should be meaningful geometry far above the viewer.

Do not simply make extremely tall flat walls.

Create architectural layers at different heights.

For example:

GROUND LEVEL
↓
lower arches / halls
↓
balconies
↓
large structural elements
↓
upper galleries
↓
gigantic suspended structures
↓
vaulting / roof structures
↓
architecture disappearing into darkness or atmospheric haze


==================================================
DEPTH
==================================================

The scene should work at three different scales.

NEAR: detailed architecture and objects around the viewer.

MID: columns, arches, stairs, statues, balconies, structural features.

FAR: massive architecture disappearing into distance.

A viewer should be able to look through multiple layers of architecture.


==================================================
LIGHTING
==================================================

Lighting is a major part of this benchmark.

Do not illuminate everything evenly.

Create strong contrast between:

- darkness
- indirect light
- shafts of light
- glowing architectural elements
- silhouettes

Large areas of the cathedral may disappear into darkness.

Possible light sources could include:

- enormous windows
- skylights
- glowing symbols
- suspended lights
- candles
- magical light
- mysterious architectural illumination

You decide what makes sense.

Use lighting to reveal scale.

For example, a beam of light crossing a gigantic column can make the viewer understand its dimensions.


==================================================
ATMOSPHERE
==================================================

The cathedral should contain atmospheric depth.

Possible techniques:

- fog
- haze
- dust
- volumetric lighting
- distant silhouettes
- partially obscured upper architecture

The environment should feel vast enough that the air itself affects visibility.

Avoid excessive fog that simply hides unfinished geometry.


==================================================
MATERIALS
==================================================

Create proper materials.

Do not rely entirely on plain flat colors.

Materials should have appropriate differences in:

- roughness
- metallic properties
- surface variation
- emission where appropriate

Possible materials include:

- stone
- aged stone
- metal
- oxidized metal
- glass
- carved surfaces
- dark polished material
- worn flooring

You decide the cathedral's material language.


==================================================
GEOMETRIC DETAIL
==================================================

Detail should exist at different scales.

MACRO DETAIL: overall architecture.

MEDIUM DETAIL: arches, supports, balconies, stairs, statues.

SMALL DETAIL: carvings, trim, railings, structural connections, paneling, floor details.

Avoid repeating the exact same primitive hundreds of times without meaningful variation.

Repetition is allowed where it makes architectural sense.


==================================================
FLOOR
==================================================

The floor should receive proper design attention.

Do not leave it as a simple plane.

Consider:

- stone slabs
- monumental patterns
- cracks
- channels
- decorative geometry
- elevation changes
- stairs
- reflections
- damaged areas

The floor should help guide the eye toward the major architectural elements.


==================================================
CAMERA / VIEWER AREA
==================================================

Design the environment so there is a strong initial viewing position near human eye level.

Approximate eye height: 1.6–1.8 meters.

From this area, the viewer should immediately perceive the enormous scale of the cathedral.

The scene should still look interesting when explored from other angles.

Do not build only what one camera can see.


==================================================
3D COHERENCE
==================================================

The structure must make reasonable spatial sense.

Avoid:

- accidental floating geometry
- unexplained intersections
- completely disconnected architectural pieces
- paper-thin objects when thickness is expected
- impossible stairs
- random geometry used only to make the scene complicated

Intentional impossible architecture is allowed, but it should clearly appear intentional.


==================================================
GLB REQUIREMENTS
==================================================

The final result MUST be:

ONE FILE: `cathedral.glb`

The GLB must contain everything required to view the scene.

Do not provide:

- separate textures
- separate models
- OBJ files
- FBX files
- Blend files
- multiple GLB files

All required materials and textures must be embedded or otherwise correctly packed inside the GLB.

The model should import correctly into standard GLTF/GLB viewers.


==================================================
OPTIMIZATION
==================================================

This is a large environment, but it should still be reasonably optimized.

Use techniques such as:

- instancing
- modular architecture
- reusable structural elements
- sensible polygon density

Spend geometry where it noticeably improves the scene.

Do not create millions of unnecessary polygons for invisible detail.

At the same time, do NOT sacrifice the cathedral's complexity simply to make the model extremely lightweight.

Balance visual complexity and performance.


==================================================
CREATIVITY RULE
==================================================

You are expected to make significant design decisions yourself.

Do NOT ask the user:

- what the cathedral should look like
- what the central monument should be
- what materials to use
- what colors to use
- what architectural style to use
- how the building should be laid out

Those decisions are part of the benchmark.

Use your own reasoning.


==================================================
WORKFLOW
==================================================

Before finishing, follow this process:

1. Establish the cathedral's overall architectural concept.

2. Block out the main dimensions and test whether the scale feels enormous.

3. Create the main architectural masses.

4. Add the central monumental structure.

5. Add intermediate architecture so the cathedral does not feel empty.

6. Add human-scale references.

7. Add secondary architectural detail.

8. Build materials.

9. Establish the lighting.

10. Add atmospheric depth.

11. Inspect the scene from human eye level.

12. Inspect the scene from several additional viewpoints.

13. Look specifically for:
   - floating geometry
   - broken normals
   - clipping
   - obviously unfinished areas
   - repetitive primitive spam
   - bad scale relationships
   - empty sections
   - weak silhouettes
   - poor lighting
   - unnecessary geometry

14. Correct any problems you find.

15. Re-evaluate the megalophobia effect.

Ask yourself: "Does this actually make a human viewer feel tiny?"

If the answer is weak, improve the scale cues, vertical architecture, central monument, depth, composition, or lighting.

16. Export the complete result as: cathedral.glb


==================================================
PRIORITY ORDER
==================================================

If limitations force compromises, prioritize in this exact order:

1. Correct, valid GLB output
2. Strong sense of gigantic scale
3. Megalophobia
4. Coherent cathedral interior
5. Central monumental structure
6. Strong composition
7. Architectural complexity
8. Lighting
9. Atmosphere
10. Materials
11. Fine detail
12. Optimization


==================================================
FAIL CONDITIONS
==================================================

The benchmark should be considered unsuccessful if the result is primarily:

- a normal-sized cathedral
- a basic Gothic hall
- an empty giant box
- a handful of stretched cubes
- one enormous statue inside an otherwise ordinary room
- flat walls with repeated windows
- random geometry without architectural logic
- a scene where the enormous scale is impossible to perceive
- an exterior instead of an interior
- a render instead of a 3D model
- multiple files instead of one GLB


==================================================
FINAL OUTPUT
==================================================

Produce the finished 3D environment.

The final user-facing deliverable must be exactly one usable file: cathedral.glb
''';

/// The library rules shared by the newer Three.js tests: one pinned build,
/// official addons only, and nothing else off the network.
const _threeLibraries = r'''
==================================================
LIBRARIES
==================================================

Use Three.js r160, loaded with exactly this importmap:

```html
<script type="importmap">
{"imports":{"three":"https://unpkg.com/three@0.160.0/build/three.module.js","three/addons/":"https://unpkg.com/three@0.160.0/examples/jsm/"}}
</script>
```

Official Three.js addons (OrbitControls, PointerLockControls,
EffectComposer, UnrealBloomPass, Sky, Water, RoomEnvironment, ...) may be
imported from "three/addons/". Nothing else may be loaded from the network:
no external models (GLTF/OBJ/FBX), textures, images, HDRIs, fonts, audio
files or other libraries. Every mesh, texture and sound is generated by your
code (procedural geometry, CanvasTexture / DataTexture, shaders, Web Audio).

CSS goes inside <style>. JavaScript goes inside <script type="module">.
''';

/// What every scene test is judged on besides its own brief.
const _sceneQualityBar = r'''

==================================================
QUALITY BAR (APPLIES TO EVERYTHING ABOVE)
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- The scene starts on its own within a few seconds of opening, with a short
  loading state if generation takes time — never a page stuck on "Loading".
- It fills the window and handles resizes. Clamp the device pixel ratio
  (at most 2) so it stays smooth on high-DPI screens.
- Aim for a steady 60 fps on a mid-range laptop GPU. Use instancing, merged
  geometry and level of detail where the object count is high.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the UI compact and legible over the 3D view; it must not cover the
  subject of the scene. Provide a way to hide it.
- Prefer real shapes over boxes: curves, bevels, lathed and extruded
  profiles, custom BufferGeometry. A scene made of plain cubes fails.
''';

const _sportsCar = r'''
# 3D SPORTS CAR BENCHMARK — STUDIO REVEAL AND TEST DRIVE

Build a polished, interactive 3D sports car experience as a single HTML
page.

This is a visual and technical benchmark. Every model gets the same brief;
the page you produce is compared side by side with other models' pages.
The car's sculpted body is the centre of the judging: it must read as a
real, desirable car, not a box on four cylinders.

''' +
    _threeLibraries +
    r'''

==================================================
THE CAR
==================================================

Design an ORIGINAL mid-engine two-seat sports car. Do not copy a real
model and do not draw any real brand's logo or name — invent your own
marque and put its name and a simple emblem on the car.

The body must be one flowing, organic shell with believable proportions
(about 4.5 m long, 2.0 m wide, 1.15 m tall, cab-forward, long rear deck).
Build it from custom BufferGeometry, lofted cross-sections, lathed or
extruded profiles or a deformed subdivided mesh — never from boxes.

Required details, all modelled in 3D:

- wheels with multi-spoke rims, tyres with a visible sidewall and tread,
  brake discs (drilled or slotted) and coloured calipers seen through the
  spokes
- headlights with projector units and daytime running lights; taillights
  that brighten when braking; amber indicators
- door shut lines, side air intakes behind the doors, front splitter,
  rear diffuser with fins, exhaust tips, side mirrors, door handles
- a glass canopy you can see through, with an interior behind it: two
  bucket seats, a steering wheel, a dashboard with a lit instrument
  cluster, a centre console
- an active rear wing that rises above 120 km/h and drops back below 80

Materials: car paint with clearcoat (MeshPhysicalMaterial), tinted glass,
rubber, brushed and polished metal, carbon fibre (procedural weave
texture). Reflections must come from an environment map generated in code
(PMREM from a procedural studio or the drive environment).

==================================================
MODE 1 — SHOWROOM (DEFAULT)
==================================================

The page opens in a photo studio: dark, reflective floor, soft-box area
lights, a slow turntable rotation and a short reveal animation (lights
coming up across the body, or a cover sliding off).

The user can orbit, zoom and pan. Camera presets: FRONT 3/4, SIDE,
REAR 3/4, TOP, INTERIOR, WHEEL CLOSE-UP.

A configurator panel offers:

- at least 6 paint colours, including one metallic and one matte finish
- rim finish (silver, black, bronze) and caliper colour
- open / close the doors (butterfly or scissor doors, animated on hinges)
- headlights on / off
- an X-RAY / EXPLODED view that fades the body and reveals the chassis:
  mid-mounted engine with intake plenum and exhaust manifolds, gearbox,
  double-wishbone suspension with springs and dampers at each corner,
  radiators in the front, fuel tank, battery, monocoque tub. Label each
  part on hover.

==================================================
MODE 2 — TEST DRIVE
==================================================

A DRIVE button takes the same car onto a closed circuit or coastal road
loop with kerbs, run-off areas, barriers, trees and distant scenery.

Controls: W/S or arrow keys for throttle and brake, A/D or arrows for
steering, Space for handbrake, Q/E for manual gear changes (with an
automatic mode), C to cycle cameras (chase, bonnet, cockpit, trackside TV
camera), R to reset onto the track.

Vehicle dynamics must feel plausible, not like a sliding box:

- engine with an rpm range and a torque curve, a rev limiter, gear ratios
- speed-sensitive steering, grip that falls off when overdriven, oversteer
  when lifting or using the handbrake mid-corner
- weight transfer visible as body roll in corners and pitch under braking
  and acceleration; wheels steer, spin with speed and follow the suspension
- tyre smoke and skid marks on the road when the tyres slide
- engine sound synthesised with the Web Audio API whose pitch and timbre
  follow rpm and load, with a gear-change cut; enable audio on the first
  user interaction and offer a mute toggle

HUD: speedometer (km/h), tachometer with redline, gear, lap timer with
best lap, a minimap of the track with the car's position.

A SHOWROOM button returns to the studio.
''' +
    _sceneQualityBar;

const _trainWorld = r'''
# 3D TRAIN WORLD BENCHMARK — MINIATURE RAILWAY WITH REAL SIGNALLING

Build a living miniature railway world as a single HTML page: a model
railway layout on a tabletop, with three trains running at the same time on
one shared track network, kept apart by a working block-signalling and
interlocking system.

This is a visual AND a logic benchmark. Every model gets the same brief.
The trains must never collide, never pass through each other, never stop
forever in a deadlock, and never teleport — and the user must be able to
see why each train is doing what it does.

''' +
    _threeLibraries +
    r'''

==================================================
THE WORLD
==================================================

A miniature diorama on a wooden table or baseboard, with a slight
tilt-shift miniature look (shallow depth of field is optional). It
contains:

- rolling hills with a tunnel through one of them
- a river with a railway bridge (truss or arched stone)
- a small village: houses with roofs and chimneys, a church, trees,
  fences, roads with a few moving cars
- at least one level crossing where barriers lower and red lights flash
  while a train approaches and passes, and road cars stop and wait
- a day / night cycle: at night windows, street lamps, train headlights
  and signal lamps glow

==================================================
THE TRACK NETWORK
==================================================

Lay out a network with real choices, not just one oval. It must include:

- two stations with platforms (one may be a terminus or yard)
- at least four switches (turnouts), visibly modelled, whose blades
  animate when they change
- at least one passing loop where trains can wait for each other
- at least one SINGLE-TRACK section that trains use in both directions,
  so routing through it needs real coordination
- the bridge and the tunnel on the route

Track must be modelled: rails, sleepers and ballast, with smooth curves
(no visible kinks where segments join). Trains follow the rails exactly,
and each car follows the track behind the one in front (bogies on the
curve, not one stiff rod).

==================================================
THE THREE TRAINS
==================================================

Each one distinct and recognisable at a glance:

1. A steam locomotive with tender and coaches: animated driving rods and
   wheels, smoke and steam puffs that follow speed.
2. A modern electric passenger train (multiple unit): pantograph, sliding
   doors that open at station stops, lit interior at night.
3. A diesel freight train with mixed wagons (tank wagon, box van, flat
   wagon with containers, hopper).

Wheels rotate in proportion to distance travelled. Trains accelerate and
brake at believable rates, dwell at stations for a set time, and each has
its own route through the network (it may differ per lap).

==================================================
SIGNALLING AND INTERLOCKING (THE CORE OF THE TEST)
==================================================

Implement it as real logic, not as scripted timings:

- Divide the network into BLOCKS. A block holds at most one train. A train
  occupies every block any of its cars is on.
- Every block entry has a signal with three aspects:
  RED = the block ahead is occupied or no route is set,
  YELLOW = the block ahead is clear but the signal after it is red,
  GREEN = clear for at least two blocks.
- ROUTES: before a signal in front of switches can clear, the route
  through them is requested and reserved; the switches move, then lock
  while the route is reserved; the route releases behind the train.
  Conflicting routes can never be reserved at the same time.
- Trains obey signals: they brake in time to stop before a red signal,
  slow for yellow, and only proceed when the aspect clears.
- The single-track section must never see two trains enter from opposite
  ends: reserve it as one direction-locked route, with trains waiting in
  the passing loop until it is free. The system must run indefinitely
  without deadlock.

Signals are modelled in 3D (posts with lit lamps facing the train) and
must show their real aspect at all times.

==================================================
UI AND INTERACTION
==================================================

- A live 2D schematic track diagram (overlay, toggleable) showing every
  block coloured by occupancy, every signal's aspect, every switch's
  position, reserved routes highlighted, and each train as a labelled
  marker.
- A panel per train: name, speed, current block, next signal and its
  aspect, and state (running, braking for signal, waiting for route,
  dwelling at station).
- Click a signal in 3D or on the diagram to force it to red (manual hold),
  click again to release; trains must respond correctly.
- Click a train to follow it with the camera; a free orbit camera
  otherwise; presets for the station, the bridge, the level crossing and an
  overview.
- Time controls: pause, 1x, 2x, 4x; a day / night slider.
- A toggle that colours the 3D track by block occupancy and shows reserved
  routes.
- A short "How the signalling works" panel explaining the rules above in
  the page's own words.
''' +
    _sceneQualityBar;

const _worldTimeline = r'''
# SVG ANIMATION BENCHMARK — A TIMELINE OF THE WORLD

Create an animated, illustrated history of the world as a single HTML page
whose artwork is entirely SVG.

This tests vector illustration, animation craft and factual accuracy. The
animation travels from the formation of the Earth to the present day as
one continuous, narrated piece — a short animated documentary, not a slide
deck of text cards.

==================================================
TECHNICAL RULES
==================================================

- All artwork is inline SVG in the page's DOM: paths, shapes, gradients,
  patterns, masks, clip paths and filters. Do NOT use <canvas>, WebGL,
  raster images (no <image>, no data: URIs of bitmaps) or emoji as artwork.
- Animate with JavaScript (requestAnimationFrame driving attributes and
  transforms), CSS animations, SMIL, or a mix. No libraries, no network
  requests, system fonts only.
- The main <svg> uses a viewBox and scales to fill the window at any
  aspect ratio without distortion or cropping important content.

==================================================
THE STORY
==================================================

Cover at least these chapters, in order, with correct dates:

1. Formation of the Earth, about 4.54 billion years ago, and the
   Moon-forming impact (Theia)
2. The Hadean: a molten surface cooling, the first oceans
3. First life, about 3.7–3.5 billion years ago (microbial mats,
   stromatolites)
4. The Great Oxidation Event, about 2.4 billion years ago (sky and sea
   change colour)
5. Snowball Earth, about 720–635 million years ago
6. The Cambrian explosion, about 538 million years ago
7. Life moves onto land: plants, then animals (roughly 470–375 million
   years ago)
8. Pangaea forms and breaks apart; the age of dinosaurs (252–66 million
   years ago)
9. The asteroid impact 66 million years ago
10. The rise of mammals
11. Homo sapiens, about 300,000 years ago
12. Farming begins, about 10,000 BCE
13. Early civilisations: Mesopotamia and Egypt (the Great Pyramid of Giza,
    about 2560 BCE)
14. The classical world (Greece, Rome, Han China)
15. The medieval world
16. The printing press (about 1450) and the age of exploration (1492)
17. The Industrial Revolution (from about 1760)
18. The 20th century: powered flight (1903), the world wars, the Moon
    landing (1969)
19. The digital age, up to today

Every chapter gets a title, its date and one or two sentences of caption.
Dates and facts must be right; when a date is approximate, say so.

==================================================
VISUALS
==================================================

The main stage is one evolving illustration, not separate pictures:

- A globe or landscape that changes through the eras: glowing magma,
  cooling crust, oceans forming, the sky turning from orange haze to blue,
  ice covering the planet, continents drifting together into Pangaea and
  apart again (shapes morph smoothly between eras).
- Life appears in the scene as it evolves: stromatolites, trilobites and
  early fish, ferns and forests, dinosaurs, the impact and its aftermath,
  mammals, people, fields, cities, ships, factories with smoke, aeroplanes,
  a rocket, a city at night with glowing lights.
- Use parallax layers, stroke-drawing reveals (stroke-dasharray), path
  morphing, gradient and colour shifts, glow and blur filters, and
  particles built from SVG elements (embers, snow, stars, birds).
- Transitions between chapters are animated and continuous: the view
  pans, zooms, cross-fades or morphs — never a hard cut to a new slide.

==================================================
THE TIMELINE
==================================================

Along the bottom, an interactive timeline bar:

- Deep time is enormous compared with history, so use a scale that makes
  both readable (logarithmic or piecewise segments), and show on the bar
  which scale each part uses.
- Era bands (Hadean, Archean, Proterozoic, Paleozoic, Mesozoic, Cenozoic,
  then human history) with labels and chapter tick marks.
- A playhead that moves as the animation plays, with a date readout in
  fitting units: "4.54 billion years ago", "66 million years ago",
  "300,000 years ago", "2560 BCE", "1969 CE".
- Drag the playhead to scrub; click a chapter tick to jump to it.

Controls: play / pause, playback speed (0.5x, 1x, 2x), restart, and
keyboard support (Space to play / pause, arrow keys for the previous /
next chapter). The whole piece at 1x should last about 2–4 minutes, start
playing automatically when the page opens, and loop at the end.

==================================================
QUALITY BAR
==================================================

- No placeholders or dead controls; every chapter has real artwork.
- Smooth at 60 fps: animate transforms and opacity rather than rebuilding
  the DOM every frame; keep the element count reasonable.
- Text stays legible over the artwork at every window size.
''';

const _fluidSim = r'''
# 3D FLUID SIMULATION BENCHMARK — WATER IN A GLASS TANK

Build a real-time, interactive 3D fluid simulation as a single HTML page:
water sloshing in a glass tank that the user can stir, tilt and drop
objects into.

This is a physics, GPU-programming and rendering benchmark. Every model
gets the same brief. It must be a genuine three-dimensional simulation of
an incompressible liquid — NOT a 2D simulation drawn in 3D, NOT a
height-field of waves on a flat surface, NOT pre-baked animation.

''' +
    _threeLibraries +
    r'''
You may also use raw WebGL2 for the simulation itself.

==================================================
THE SIMULATION
==================================================

Choose and implement a real method, and name it in the UI:

- SPH or Position Based Fluids (particles), or
- FLIP / PIC / APIC (particles plus a grid with a pressure solve), or
- another established 3D method.

Run it on the GPU (WebGL2 float render targets, ping-pong textures and
fragment-shader passes) wherever possible. Check for float render target
support (EXT_color_buffer_float); if it is missing, fall back to a CPU
solver with fewer particles and say so on screen.

Targets:

- at least 20,000 particles on the GPU path (more is better), with the
  count adjustable; show the current count
- incompressibility: the liquid keeps its volume — it does not compress
  into a puddle or slowly gain or lose volume; show the average density
  error
- stability: it never explodes, jitters at rest or leaks through the
  walls, even when the tank is shaken hard
- correct boundaries: the liquid collides with the tank walls and floor and
  with solid objects, with a visible splash and settling

==================================================
SCENARIOS
==================================================

Provide a scenario picker (each resets the simulation):

1. DAM BREAK (default): a column of water collapses across the tank
2. DOUBLE DAM: two columns collide in the middle
3. DROP: a sphere of water falls into a shallow pool
4. FAUCET: a continuous stream pours in from above (cap the particle count)
5. WAVE MACHINE: one wall moves back and forth and makes waves

==================================================
INTERACTION
==================================================

- Click and drag in the water to push it (a ray-cast stirring force or a
  moving solid sphere).
- Tilt the tank with the arrow keys or a slider; gravity follows the
  tank's orientation and the water sloshes realistically.
- DROP OBJECT: a solid object (ball, crate or rubber duck) falls in,
  splashes and floats according to its density. Two-way coupling (the
  object moves the water and the water moves the object) is a bonus.
- Orbit, zoom and pan the camera around the tank.

Controls: viscosity, particle count / grid resolution, gravity strength,
time step, pause, single step, reset. Stats overlay: fps, particle count,
simulation time per frame in ms.

==================================================
RENDERING
==================================================

Render the liquid as liquid, not as dots by default:

- preferably screen-space fluid rendering (particle depth, bilateral
  smoothing, reconstructed normals, refraction of what is behind the water,
  Fresnel reflection, light absorption tinted by thickness), or a
  marching-cubes / ray-marched surface
- a toggle to see the raw particles coloured by speed
- foam or spray for fast, splashing particles is a bonus

The scene around it: a glass tank with visible edges and reflections on a
lab bench or table, soft lighting and shadows. Caustics on the tank floor
are a bonus.
''' +
    _sceneQualityBar;

const _galaxyVoyage = r'''
# 3D GALAXY BENCHMARK — A SPACESHIP'S VOYAGE ACROSS A SPIRAL GALAXY

Build a cinematic, interactive 3D space journey as a single HTML page: a
spaceship travels across a procedurally generated spiral galaxy, from one
star system to another, past the galaxy's core.

This is a visual and technical benchmark. Every model gets the same brief.
It is judged on beauty, on scientific plausibility, and on how well it
handles the enormous range of scale from a ship to a galaxy.

''' +
    _threeLibraries +
    r'''

==================================================
THE GALAXY
==================================================

A barred spiral galaxy rendered with custom shaders:

- at least 200,000 stars as GPU points (sizes and brightness varied), in
  logarithmic spiral arms, a central bar and a bulge, plus a thin disc and
  a faint halo
- star colour by temperature: blue-white young stars along the arms,
  yellow-orange older stars in the bulge
- dark dust lanes along the inner edge of the arms that dim the stars
  behind them, and pink H-II star-forming regions in the arms
- slow differential rotation (inner stars orbit faster)
- a supermassive black hole at the centre with a glowing accretion disc and
  a gravitational-lensing distortion of the stars behind it (a screen-space
  shader approximation is fine)
- at least one large colourful nebula the ship flies through, built from
  layered sprites or ray-marched noise so it looks volumetric

==================================================
THE SPACESHIP
==================================================

An ORIGINAL, detailed procedural spaceship — not a copy of any franchise's
ship. Hull panels and plating, engine nacelles, glowing thrusters with an
exhaust plume, a lit cockpit canopy, antennae or sensor arrays, blinking
navigation lights (red port, green starboard, white strobes). It should
look good at close range in the chase camera.

==================================================
THE VOYAGE
==================================================

The default mode is an automatic cinematic journey (about 2–3 minutes,
then it loops or picks a new route):

1. DEPARTURE: the ship leaves a planet with an atmosphere glow, clouds and
   a moon, orbiting a star with a corona and lens flare
2. CRUISE: it climbs out of the system; the galaxy's disc and arms become
   visible around it
3. HYPERDRIVE: stars stretch into streaks, a warp tunnel, FOV and engine
   effects, then it drops out deep in the galaxy
4. THE CORE: a fly-by of the black hole and its accretion disc
5. THE NEBULA: a pass through the nebula
6. ARRIVAL: it arrives at a different star system with its own planets
   (for example a ringed gas giant)

Scale is the hard part. Going from a ship tens of metres long to a galaxy
100,000 light-years across must be seamless: no z-fighting, no jitter, no
popping. Use techniques such as a logarithmic depth buffer, a floating
origin, or separate scale layers composited together, and explain the
choice in a small "How it works" panel.

==================================================
UI AND INTERACTION
==================================================

- Camera modes: CINEMATIC (default), CHASE, COCKPIT, GALAXY MAP (free
  orbit of the whole galaxy, with the ship's route drawn on it)
- A HUD: current region name (for example "Perseus Arm", "Galactic Core"),
  distance from the galactic centre in light-years, speed (km/s at
  sublight, multiples of c in hyperdrive), ETA to the destination
- A minimap: a top-down view of the galaxy with the ship's position and
  route
- In GALAXY MAP mode the user can click a point in the galaxy to set a new
  destination; the ship plots a course there and flies it
- Play / pause and journey speed controls
- Bloom post-processing is allowed; a synthesised engine hum with the Web
  Audio API is optional (enabled on first interaction, with a mute toggle)
''' +
    _sceneQualityBar;

/// Large-scale modelling: the only scene test that asks for real ships by name,
/// so their liveries are allowed here. Moving things follow one clock, which is
/// what lets a judge jump to a departure.
const _transportHub = r'''
# TRANSPORT HUB BENCHMARK — A PORT, AN AIRPORT AND A GREAT STATION IN ONE CITY

Build a living harbour city in 3D as a single HTML page. An airport with
three runways, a deep-sea port, a multi-level central station and a metro lie
close together, tied by a tram, with a real city around and between them.
Ships, planes, trains, metros, trams, buses and cars all come and go, and the
viewer can walk through it or fly over it.

This is a benchmark of large-scale 3D modelling. Every model gets the same
brief and the pages are compared side by side. The judges ask: does it hold up
from a kilometre up AND from the pavement; are the ships, the station and the
airport recognisable; does everything move with a purpose; is it a city you
would want to look at?

==================================================
LIBRARIES
==================================================

Use Three.js r160, loaded with exactly this importmap:

```html
<script type="importmap">
{"imports":{"three":"https://unpkg.com/three@0.160.0/build/three.module.js","three/addons/":"https://unpkg.com/three@0.160.0/examples/jsm/"}}
</script>
```

Official Three.js addons (OrbitControls, PointerLockControls,
EffectComposer, UnrealBloomPass, Sky, Water, RoomEnvironment, ...) may be
imported from "three/addons/". Nothing else may be loaded from the network:
no external models (GLTF/OBJ/FBX), textures, images, HDRIs, fonts, audio
files or other libraries. Every mesh, texture and sound is generated by your
code (procedural geometry, CanvasTexture / DataTexture, shaders, Web Audio).

CSS goes inside <style>. JavaScript goes inside <script type="module">.

==================================================
SCALE AND LAYOUT
==================================================

- 1 unit = 1 metre. Ships, aircraft, trains, platforms, doors and people all
  keep their real size next to each other. Shorten the distances between
  places, never the things themselves. Runways may be shortened to about
  2,000 m.
- Plan the map before you model: coast and harbour basins, runways clear of
  tall buildings and ship masts, rail corridors, main roads, then the city
  blocks in between. The port, the airport terminal and the station are each
  within about 2 km of the others.
- Everything connects. Tracks, roads and tram rails run on to the edge of the
  map or into a tunnel, never to a dead end in a field. Where routes cross,
  they do so by bridge, viaduct, tunnel or a junction with traffic lights.
- Nothing floats, flickers or overlaps: no coplanar surfaces, no building on a
  road, no vehicle passing through another one or through a wall. A scene this
  wide needs care with depth precision.

==================================================
THE PORT
==================================================

A cruise terminal and a container terminal, both on deep water with a
channel out to the open sea.

FIVE CRUISE SHIPS, modelled after the real ones. Someone who knows ships should
be able to name each from its silhouette and livery, before reading the name
on its bow:

1. MSC Preziosa — about 333 × 38 m
2. MSC Grandiosa — about 331 × 43 m
3. Icon of the Seas (Royal Caribbean) — about 365 × 48 m
4. Rotterdam (Holland America Line, the ship of 2021) — about 300 × 35 m
5. Celebrity Edge — about 306 × 39 m

Work out for yourself what sets each apart: bow shape, funnel, hull colour,
the way the decks step back at the stern, the top deck, and features such as
Icon's glass AquaDome above the bow and its water park, or the orange Magic
Carpet on Edge's starboard side. Five recoloured copies of one ship fail.
All have balcony rows with real depth, lifeboats, a bridge with wings, pools
and masts.

FOUR CONTAINER SHIPS, all of them MSC's:

1. MSC Irina — about 400 × 61 m
2. MSC Gülsün — about 400 × 62 m
3. MSC Oscar — about 395 × 59 m
4. MSC Daniela — about 366 × 51 m

Each has its deckhouse and its funnel in the right places, lashing bridges,
hatch covers, and stacks of 20 and 40 ft containers in uneven heights and
mixed colours. MSC's name is on the hull.

The container terminal WORKS. Ship-to-shore cranes move trolley, spreader and
hoist to lift a box off a ship, and set it down on a truck or automated
vehicle, which drives it to the yard, where a stacking crane puts it away; the
other way round for loading. A box is always somewhere: it doesn't vanish in
one place and appear in another while the camera can see it. The booms go up
before a ship leaves.

The cruise terminal has gangways, coaches, taxis, supply trucks and passengers.
Around both: tugs, a pilot boat, a breakwater with lights, mooring lines to
bollards, buoys and wakes.

==================================================
THE CENTRAL STATION
==================================================

Take Berlin Hauptbahnhof as the example: railways crossing each other on
different levels inside one glass building.

- An upper level about 10 m above the street: at least six tracks on a viaduct,
  under a long, curved, glazed steel roof.
- A lower level about 15 m below the street: at least eight tracks, crossing
  at an angle to the upper ones.
- A metro station of its own with at least two tracks, on yet another level.
- A street-level concourse between them, with openings through the floors, so
  that from one spot you see trains above AND below you. Escalators, stairs,
  glass lifts, shops, departure boards and platform signs.
- At least four of the tracks are high-speed lines, with long, streamlined
  trains that run on to dedicated tracks outside the city. Next to them:
  intercity, regional and suburban trains, each a design of its own.

Trains follow the rails through curves and switches, each car on its own
bogies. They brake into the platform, open their doors on the platform side,
let people off and on, and leave. Two trains are never on the same piece of
track. It is a busy station: at any moment several trains are standing at a
platform and at least two are moving in or out.

The metro has at least two lines and at least four stations, among them the
central station and the airport. Part of it runs above ground, and the
stations below ground can be visited.

==================================================
THE AIRPORT
==================================================

Take Schiphol as the main example: one terminal with piers fanning out from
it, a slender free-standing control tower, a plaza in front with its own
station beneath, runways in several directions around the terminal, and a
taxiway crossing a motorway on a bridge.

- THREE runways, not all parallel, with correct numbers for their headings,
  markings, approach lights, edge lights, and taxiways with centre lines.
- At least four piers with jet bridges, and stands with pushback tugs, fuel
  trucks, baggage carts and catering trucks at work. Also a car park,
  hangars, a cargo area and a fire station.
- At least four types of aircraft in their real sizes, from a regional jet to
  a wide-body, with wing sweep, engines, flaps and landing gear. The airlines
  are your own inventions.
- Complete flights: approach on the glide path, touchdown with tyre smoke,
  rollout, taxi to a stand, boarding, pushback, taxi, holding short, take-off
  and climb-out with the gear going up. Planes keep their distance and never
  share a runway. A landing or take-off happens at least once a minute.

==================================================
THE TRAM
==================================================

One tram line links the port, the station and the airport, with stops at each
and several in between. It runs on rails in the streets, partly on a grass
bed, under overhead wires, and waits for its stops and for traffic lights.
Several trams run in both directions at once.

==================================================
THE CITY
==================================================

It has to look good, not just fill the gaps. Give it a plan and a character:

- several districts that differ at a glance, such as an old town by the water,
  a business district with towers, housing blocks around courtyards, a
  converted harbour quarter; with a skyline that has a high point
- streets with pavements, crossings, lights, trees, street lamps, benches,
  parked cars and signs; shops and cafés at street level; at least one large
  park, a central square and a waterfront promenade
- facades with depth: window reveals, balconies, cornices, roof equipment. A
  box with a window texture fails when you stand in front of it
- some landmarks of your own design
- cars, taxis, lorries, cyclists and buses in lanes, stopping for red lights
  and for each other; buses call at their stops; people walk on the pavements
  and wait at stops and platforms. A motorway carries steady traffic.

==================================================
ONE CLOCK, ONE TIMETABLE
==================================================

- All traffic follows one simulation clock and a real timetable. Every arrival
  and departure on a board is a ship, plane, train, metro or tram that you can
  watch doing it.
- The page opens with all nine ships at their berths and the first one getting
  ready to go. A ship leaves within the first two minutes, and after that
  every few minutes another one leaves or comes in. All nine sail in turn: the
  horn sounds, gangways or cranes are clear, the lines are let go, tugs help,
  and the ship swings out and follows the channel to sea at a believable
  speed, turning like something that weighs 200,000 tonnes. Later it returns
  to its berth.
- Ships never cross each other's path and never touch a quay.
- The clock can be paused and run at 1×, 4× and 16×, and everything stays
  correct at every speed.
- An information board in the UI shows the coming departures and arrivals per
  kind of transport, with destination, berth, gate or platform, and status.
  Clicking a row takes the camera to that vehicle and follows it. A NEXT SHIP
  button skips the clock to just before the next sailing.

==================================================
DAY AND NIGHT
==================================================

- A full cycle of about ten minutes, with its own slider and a way to hold it.
  It is separate from the traffic clock, so a held sunset doesn't stop trains.
- Sun, moon, stars, a sky that changes colour, soft shadows, and haze that
  gives the distance depth. Open in warm, low light that shows the scene well.
- Night is a second scene, not a dark one: windows lit at random, street
  lamps, headlights, shop fronts, the ships' rows of cabins, floodlit quays and
  cranes, runway and taxiway lights, the glowing station roof, all reflected in
  the water.

==================================================
SOUND
==================================================

Everything is synthesised with Web Audio and placed in space, so it gets
louder as you come near: ship horns (deep, and different per ship), crane
motors with the knock of a container landing, jet engines on take-off and
reverse thrust on landing, trains arriving, their brakes and door chimes,
a three-note station chime, the tram bell, traffic, waves and gulls. Audio
starts with the viewer's first click or key. A mute button and a volume slider.

==================================================
GETTING AROUND
==================================================

- WALK: eye height 1.7 m, WASD or arrow keys, drag or mouse look, Shift to
  run. You stand on the ground, on platforms, stairs and quays, and you don't
  go through walls. You can walk from the street into the station and reach
  every level, and stand on a platform while a train comes in.
- FLY: the same keys, Space or E up, Q down, Shift for speed.
- One key and one button switch between the two. Looking around by dragging
  must work without pointer lock, because the page is embedded.
- Buttons with these names bring the camera to a good view: OVERVIEW, CRUISE
  PORT, CONTAINER TERMINAL, STATION HALL, UPPER PLATFORMS, LOWER PLATFORMS,
  METRO, AIRPORT, RUNWAY, CITY, TRAM. Each shows something happening.
- The page opens on OVERVIEW: a composed aerial view with the port, the
  station and the airport all in the picture.
- Expose the counts of what is really in the scene, worked out and never typed
  in, as `window.HUB_STATS = { buildings, cruiseShips, containerShips, aircraft,
  trains, metros, trams, buses, cars, people, drawCalls, triangles }`.

==================================================
HOW IT IS JUDGED
==================================================

- 30 — modelling: the ships, the station and the airport are recognisable,
  in proportion and detailed from close by
- 20 — the city: plan, variety, beauty, detail at street level
- 20 — life: the whole chain of ships, cranes, planes, trains, metros, trams
  and road traffic runs on its timetable, without collisions or jumps
- 15 — light, water, atmosphere, day and night, sound
- 15 — walking, flying, the interface and a smooth frame rate

Finish all the parts before you polish one. A city with a missing airport or
a metro that is only a sign loses to a complete one. Your reply has a length
limit, so write generators with parameters (a hull from its sections, a facade
from a grammar, a vehicle along a path) rather than long lists of parts, and
make sure the page is complete.

==================================================
QUALITY BAR (APPLIES TO EVERYTHING ABOVE)
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- The scene starts on its own within a few seconds of opening, with a short
  loading state while it builds its geometry in chunks — never a page stuck on
  "Loading".
- It fills the window and handles resizes. Clamp the device pixel ratio
  (at most 2) so it stays smooth on high-DPI screens.
- Aim for a steady 60 fps on a mid-range laptop GPU and never below 30. Use
  instancing, merged geometry per district, level of detail, culling and
  shadows only near the camera.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the UI compact and legible over the 3D view; it must not cover the
  scene. Provide a way to hide it.
- Prefer real shapes over boxes: curves, bevels, lathed and extruded
  profiles, custom BufferGeometry. A scene made of plain cubes fails.
''';

const _cruisePort = r'''
# 3D CRUISE PORT BENCHMARK — A CRUISE SHIP DOCKED IN LISBON

Build an interactive 3D scene of a large cruise ship docked at the cruise
terminal in Lisbon, Portugal, as a single HTML page.

This is a visual and technical benchmark. Every model gets the same brief.
It is judged on the ship, on how recognisable Lisbon is, on the sense of
scale between the ship and the city, and on the life in the port.

''' +
    _threeLibraries +
    r'''

==================================================
THE SETTING — LISBON
==================================================

The ship is moored at the Lisbon Cruise Terminal (Jardim do Tabaco, by
Santa Apolónia) on the north bank of the Tagus estuary, below the Alfama
district. Make Lisbon recognisable through its landmarks and character:

- the Alfama hillside rising behind the terminal: dense houses with
  terracotta roofs and pastel or white facades, some covered in tiles
  (azulejos), stepping up the hill along narrow winding streets
- São Jorge Castle on the hilltop, with its walls and towers
- the white dome of the National Pantheon (Santa Engrácia) close to the
  terminal, and the twin towers of the Sé cathedral
- Praça do Comércio's yellow arcades and triumphal arch on the waterfront
  to the west
- the red 25 de Abril suspension bridge spanning the Tagus to the west,
  and the Cristo Rei statue on its pedestal on the south bank (Almada)
- a yellow tram (like the number 28) climbing a street
- the wide Tagus itself, with the south bank visible across the water

You may compress the distances between landmarks so they fit in view, but
keep each one's own scale plausible: the bridge deck is about 70 m above
the water and its towers about 190 m tall; Alfama's houses have 3–5
floors.

==================================================
THE CRUISE SHIP
==================================================

An ORIGINAL modern cruise ship — no real cruise line's name, logo or
livery. About 300 m long, 38 m wide, with around 18 decks above the
waterline. The ship must tower over the terminal and the houses behind it.

Required detail:

- a sculpted hull with a raked bow, a bulbous bow below the waterline, a
  shaped stern, the ship's name on the bow and stern, waterline and
  boot-top colours, anchors in hawse pockets
- rows upon rows of balcony cabins with railings and glass dividers,
  lifeboats and tenders hanging in davits along the promenade deck
- the bridge with bridge wings, a radar mast, one or more funnels
- a top pool deck: pools, water slides, sun loungers, a running track
- mooring lines from the bow and stern to bollards on the quay, and
  gangways connecting the ship to the terminal building
- lit windows and deck lights at night

==================================================
LIFE IN THE PORT
==================================================

- passengers (simple instanced figures are fine) walking between the
  terminal and the gangways, and along the waterfront
- provisioning trucks, a forklift moving pallets, taxis and coaches
  arriving and leaving
- a tugboat standing by, a pilot boat, ferries crossing the Tagus to the
  south bank, a few sailboats
- seagulls circling

==================================================
WATER, LIGHT AND TIME
==================================================

- animated water for the Tagus with reflections of the ship and city,
  small waves, and wakes behind moving boats
- a day / night cycle with Lisbon's warm golden-hour light as a highlight;
  at night the ship, the city, the castle and the bridge light up
- optional weather (clear, haze, light rain)

==================================================
CAMERAS AND INTERACTION
==================================================

- a free orbit camera, plus presets: MIRADOURO (from a viewpoint high in
  Alfama looking over the roofs to the ship and the river, like the
  Miradouro de Santa Luzia), WATERFRONT (at quay level beside the hull, to
  feel its size), AERIAL, FROM THE RIVER (from a passing ferry), and
  SHIP'S DECK (from the top deck looking at the city)
- a walk mode on the quay (WASD + mouse look)
- a time-of-day slider and play / pause for time
- a DEPARTURE button: the horn sounds (synthesised with Web Audio), the
  gangways retract, the mooring lines are released, the tug pushes the
  bow out and the ship slowly turns and sails west down the Tagus towards
  the bridge; a second button brings it back to its berth
''' +
    _sceneQualityBar;

/// Stands where a butterfly-knife prompt's design lot goes. "Add benchmark"
/// swaps it for a lot dealt from the run's scene id
/// ([benchmarkPromptWithLot]); a prompt pasted anywhere else keeps it and
/// the model picks its own direction.
const _butterflyLotFallback = r'''No lot was dealt for this run. Choose one direction yourself for each of
PALETTE AND FINISH, BLADE, HANDLES, LATCH, THEME, STAGE and PIVOTS AND
SOUND, and skip the first idea that comes to mind for each.''';

/// The design lot's dimensions, each dealt independently, so the same brief
/// does not give every model the same knife.
const _butterflyLot = <(String, List<String>)>[
  (
    'PALETTE AND FINISH',
    [
      'heat-tinted anodised titanium: the handles run from bronze through '
          'violet to deep blue, the blade is satin bare titanium',
      'oxidised copper: warm polished copper handles turning to green '
          'verdigris in the recesses, a dark stonewashed blade',
      'arctic: frosted translucent ice-blue inlays over brushed silver, a '
          'pale near-white satin blade, cyan accents',
      'blackened steel with molten accents: a matte black knife whose '
          'milling and edges glow lava orange and red',
      'brass and oxblood: aged gold-brass handles with deep oxblood-red '
          'inlays and a mirror-polished blade',
      'Damascus: a blade with a flowing layered pattern, handles of dark '
          'stabilised wood, bronze hardware',
      'white ceramic and rose gold: glossy white scales, rose-gold liners '
          'and hardware, a light grey blade',
      'neon noir: black chrome with thin emissive magenta and cyan lines '
          'that brighten as the knife moves',
      'field tool: matte olive drab cerakote, tan textured G10 scales, a '
          'dark grey blade',
      'candy-apple red: deep metal-flake red lacquer handles, black '
          'hardware, a black blade with a polished edge bevel',
      'midnight: deep navy anodised handles flecked with silver like a '
          'night sky, a gunmetal blade with a gold edge line',
      'sunset fade: anodised handles fading from hot pink through orange to '
          'yellow, a bronze-tinted blade',
      'jade and bone: pale carved-jade inlays in off-white resin bone '
          'scales, a satin blade',
      'gunmetal and pearl: dark gunmetal handles with iridescent '
          'mother-of-pearl-like inlays, a polished blade',
      'toxic: matte charcoal with acid-lime liners, lime pivot screws and a '
          'lime-tinted edge bevel',
      'royal: deep purple anodising, gold pins and latch, a mirror-polished '
          'blade',
    ]
  ),
  (
    'BLADE',
    [
      'tanto: a straight, angular point with a secondary edge',
      'Bowie clip point with a sharpened swedge',
      'Weehawk: a straight edge under a long curved spine that drops to the '
          'point',
      'spear point with a symmetrical double grind',
      'drop point with a deep hollow grind',
      'recurve, with a belly forward and a waist near the tang',
      'sheepsfoot: a straight edge and a rounded spine falling to the tip',
      'kris-inspired: a gently waved edge',
      'a TRAINER: blunt and unsharpened, with a row of round holes or a '
          'skeletonised window pattern cut through it',
      'cleaver-like: a broad rectangular blade with a squared tip',
      'hooked spine: a straight edge, a raised hook near the tip and '
          'jimping along the spine',
    ]
  ),
  (
    'HANDLES',
    [
      'channel: each handle milled from one piece with a U-shaped channel, '
          'smooth and rounded',
      'sandwich: two liners and two outer scales with spacers, held by '
          'visible screws',
      'skeletonised: long windows milled through the handles, so the blade '
          'shows through when closed',
      'contoured: ergonomic finger grooves and a flared end',
      'faceted: angular flat facets, like a cut gem',
      'tubular: rounded, rod-like handles with grip rings',
      'chunky: thick, squared-off handles with deep machined 3D texture '
          '(waves, a grid or scales)',
      'slim: thin, light, minimal flat handles with one long slot each',
    ]
  ),
  (
    'LATCH',
    [
      'a classic T-latch on the bite handle',
      'a magnetic latch with no visible spring',
      'a spring latch on the safe handle',
      'a drop-down hook latch',
      'a sprung latch at the end of the bite handle, shaped like your theme',
    ]
  ),
  (
    'THEME',
    [
      'deep sea: waves, scales, a kraken',
      'clockwork: gears, rivets, exposed screws',
      'botanical: vines, leaves, a fern',
      'circuit board: traces, vias, chips',
      'dragon: scales, claws, a dragon\'s eye',
      'art deco: sunbursts, stepped lines, fans',
      'space: orbits, planets, a comet',
      'volcano: basalt, lava cracks, embers',
      'storm: lightning bolts and clouds',
      'desert: dunes, a low sun, woven geometric bands',
      'arctic wolf: fur strokes, a wolf\'s head, snowflakes',
      'origami: folded paper creases and paper cranes',
    ]
  ),
  (
    'STAGE',
    [
      'a velvet-lined display case whose glass lid opens for the reveal',
      'a workbench in a small workshop, with a vice and tools under a warm '
          'lamp',
      'a mossy rock in a fern garden, in dappled daylight',
      'a felt practice mat under one soft top light, like a product photo',
      'a black reflective void with a neon ring light behind the knife',
      'a museum plinth under a spotlight, with a placard',
      'a snowy rock in falling snow, in cold blue light',
      'a sci-fi bench with a holographic scanner sweeping the knife',
      'a wooden table by a rainy window',
      'a sand dune at golden hour, with drifting sand',
    ]
  ),
  (
    'PIVOTS AND SOUND',
    [
      'bearing pivots: a smooth, long swing with a soft whir and crisp light '
          'clacks',
      'bushing pivots: a tight, slightly rattly swing, chattery clacks and '
          'a sharp latch snap',
      'washer pivots: a heavier swing, deep weighty clacks with a low thud',
      'bearing pivots in a light titanium build: high, glassy clicks and a '
          'bright ring when the knife snaps open',
      'bushing pivots in a heavy steel build: a long bell-like blade ring '
          'and solid clanks',
      'washer pivots with soft scale materials: woody, damped knocks and a '
          'muted latch',
    ]
  ),
];

/// [prompt] with its design lot dealt from [seed] (the run's scene id), if
/// it is a butterfly-knife prompt that still has the lot's placeholder.
/// The same seed always deals the same lot, so regenerating a contestant
/// keeps its design direction.
String benchmarkPromptWithLot(String kind, String prompt, String seed) {
  if (!benchmarkDealsLot(kind) || !prompt.contains(_butterflyLotFallback)) {
    return prompt;
  }
  return prompt.replaceFirst(_butterflyLotFallback, butterflyDesignLot(seed));
}

/// Whether "Add benchmark" deals [kind] a design lot per run.
bool benchmarkDealsLot(String kind) => kind == 'butterfly_knife';

/// The design lot for [seed], one line per dimension.
String butterflyDesignLot(String seed) => [
      for (final (i, (name, options)) in _butterflyLot.indexed)
        '- $name: ${options[_fnv1a('$seed#$i') % options.length]}',
    ].join('\n');

/// FNV-1a over [s]'s code units: stable across runs and Dart versions,
/// unlike [String.hashCode].
int _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h;
}

const _butterflyKnife = r'''
# 3D BUTTERFLY KNIFE BENCHMARK — DESIGN YOUR OWN BALISONG AND FLIP IT

Design your own butterfly knife (balisong) and present it as an
interactive 3D page: a reveal on a stage of its own, a model you can
inspect and take apart, and a performance of real balisong moves with
synthesised sound.

This is a design, animation and sound benchmark. Many models get this
brief and their knives are shown side by side, so the knife must be
YOURS: original, recognisably different from everyone else's, and
desirable. The generic answer — a plain silver blade with black handles,
an emerald "gem" blade like a game skin, or a copy of a real maker's
knife — loses on design however well it moves.

''' +
    _threeLibraries +
    r'''

==================================================
YOUR DESIGN LOT
==================================================

To keep the contestants apart, each run is dealt a design direction.
Build your knife around it. Interpret every line your own way — choose
the exact tones, proportions, patterns and details yourself — but a
viewer must be able to read the lot in the result.

''' +
    _butterflyLotFallback +
    r'''


Then give the knife an identity of its own:

- invent a maker (a fictional brand) and a model name, and design a
  maker's mark — a simple emblem — etched or engraved on the blade
- add one signature detail nobody else would think of (a pattern milled
  into the handles, an inlay, a shaped kicker, a coloured pivot collar, an
  engraved motto, a theme-shaped latch) and make it visible in the hero
  shot
- show the names and a short spec card in the UI: overall length, blade
  length, materials, weight and pivot system

Never use a real knife maker's name or logo, or a video game's skin name
or pattern.

==================================================
THE KNIFE — ANATOMY, ALL MODELLED IN 3D
==================================================

Real balisong mechanics at a believable scale (about 13 cm closed and
23 cm open):

- the BLADE: a profile extruded from a 2D shape with bevels, never a box.
  A visible grind line and edge bevel (a trainer is blunt instead), a
  choil, a tang at its base, and a KICKER that keeps the edge off the
  handles when the knife is closed
- TWO HANDLES on two separate pivot pins through the tang: the BITE
  handle on the edge side and the SAFE handle on the spine side. Each one
  rotates only around its own pivot. Closed, they enclose the blade; open,
  they meet behind it and the blade points out
- pivot hardware: pivot screws with washers, bushings or bearings
- ZEN PINS or tang pins that stop the handles exactly at the open and the
  closed position
- the LATCH, which locks the handles together when closed or open; it
  swings clear before any move starts and is latched again at the end
- the screws, liners, scales, cut-outs or milling your lot calls for, and
  small chamfers on every edge so highlights catch them

Materials: MeshPhysicalMaterial with metalness, roughness and clearcoat;
procedural textures generated in code for brushed or stonewashed metal,
anodising (iridescence where it fits), wood, G10, carbon fibre or
Damascus layers. Reflections come from an environment map generated in
code (PMREM of a procedural room or of your stage). Polished faces must
show highlights sliding across them as the knife turns — that is what
makes a knife read as metal.

==================================================
THE MOVES — THE CORE OF THE TEST
==================================================

The knife performs real balisong tricks. Animate each one as the knife's
transform AND both handle angles, rotating about believable centres (a
pivot, the handle being held, or the centre of mass while airborne).
Sell weight and momentum: handles accelerate, swing through, stop dead on
the pins with a tiny bounce, and the knife's spin carries on from one
phase into the next.

Required moves, each on its own button and number key:

1. BASIC OPEN — unlatch, drop the safe handle, swing the bite handle
   round and catch it: the knife ends open in a forward grip
2. BASIC CLOSE — the reverse, ending latched
3. CHAPLIN — the knife flips over the hand so the handles swap sides, and
   is caught again
4. ZEN ROLLOVER — the knife rolls over the back of the hand from one side
   to the other
5. FAN — a handle spins round the index finger for several revolutions
6. HELIX — the knife twirls about its long axis while it flips
7. AERIAL — the knife is tossed, turns freely in the air (at least one
   full turn, the handles opening or closing mid-air), and is caught by a
   handle
8. a SIGNATURE move of your own invention, named after your knife and
   clearly different from the others

Also:

- COMBO: chains all the moves, blending each one's end pose into the next
  one's start without a snap, and loops
- FREESTYLE: an endless flow of random moves, never the same one twice in
  a row
- a speed slider (0.25× to 2×), a slow-motion toggle, and a TRAIL toggle
  that draws a fading ribbon behind the blade tip
- the current move's name as a small caption while it plays

A stylised hand that holds the knife and performs the moves (procedural,
low-poly or capsule fingers are fine) is a strong plus. Without one, the
motion must still read as held: whatever is being held stays put while
the rest of the knife swings around it.

Judged physical rules:

- the handles never pass through the blade, the pins or each other
- the latch is open whenever the handles are apart
- the edge never closes onto a handle: the kicker meets it first
- the knife never teleports or snaps between poses

==================================================
SOUND — SYNTHESISED WITH WEB AUDIO
==================================================

No audio files. Start audio on the first user interaction, and offer a
mute toggle and a volume slider.

- LATCH: a small sharp click as it opens and as it closes
- PINS: a metallic clack every time a handle hits its stop, as loud as the
  handle was fast
- SWISH: filtered noise whose volume and pitch follow the knife's angular
  speed — a fan hums, an aerial whistles
- BLADE RING: a short resonant ring (a few inharmonic partials with
  decay) when the knife snaps open
- PIVOTS: the rattle, whir or grind your pivots make as the handles swing

The sound follows your materials and your lot's PIVOTS AND SOUND line:
titanium is lighter and brighter than steel, wood dampens a clack,
bearings run smoother than washers. Trigger each sound from the
animation itself — when a handle actually reaches a pin — not from fixed
timers, so it stays in sync at every speed.

==================================================
PRESENTATION AND INTERACTION
==================================================

- REVEAL: the page opens on a short reveal of your knife on its stage —
  light sweeping across the blade, the knife flipping open into a hero
  pose, the maker's mark and the knife's name appearing — then settles
  into a slowly turning showcase
- INSPECT: orbit, zoom and pan. Drag a handle with the mouse to open and
  close the knife by hand, the other handle and the latch following
  physically. Camera presets: HERO, BLADE CLOSE-UP, PIVOT, LATCH, TOP
- EXPLODED VIEW: the knife comes apart along the pivot axis — blade,
  handle parts, pivot screws, washers, bushings or bearings, zen pins,
  latch, screws — with each part labelled on hover, and goes back together
- COLOURWAYS: at least three colourways of your own design for the same
  knife; the lot's is the default, the others still belong to your theme
- light the knife like a product shot: a key light raking along the
  blade, a rim light on the handles, a soft contact shadow on the stage
''' +
    _sceneQualityBar;

const _motherboardPcb = r'''
# MOTHERBOARD PCB BENCHMARK — ENGINEERING KNOWLEDGE, ANALYSIS MAPS AND HEAT PREDICTION

Design a Mini-ITX desktop motherboard and present it in a single HTML page
as an engineering workbench: the board in 3D, analysis maps computed over
it, a heat prediction you can run under different workloads, and the
datasheets, calculations and checks that show whether the design would
actually work.

This is an ELECTRONICS-ENGINEERING and ANALYSIS benchmark, not a 3D
modelling one. Every model gets the same brief and the pages are compared
side by side. The judges are engineers. They do not score how finely the
inductors are sculpted; they score whether the parts are real, whether the
numbers are right, whether the maps come out of real solvers, and whether
the heat prediction is believable and explained. A beautiful board with
made-up physics loses to a plain one whose analysis is correct.

''' +
    _threeLibraries +
    r'''

==================================================
WHAT THE JUDGES WEIGH
==================================================

Roughly in this order:

1. TECHNICAL KNOWLEDGE (about 30%): a real platform, real part numbers
   with correct key specs, design decisions an experienced board designer
   would make, and every calculation shown with its formula, inputs and
   result.
2. ANALYSIS MAPS (about 25%): field maps over the board computed from the
   design by numerical solvers that run in the page.
3. HEAT PREDICTION (about 25%): a steady-state and transient thermal model
   with workloads, cooling setups and time-to-throttle predictions.
4. VERIFICATION (about 15%): computed checks, fault injection, a verdict.
5. THE 3D BOARD (about 5%): clear, correct placement on a believable
   board. Simple extruded footprints with the right size and position are
   enough; spend the effort on the engineering.

==================================================
THE ONE RULE: A SINGLE SOURCE OF TRUTH
==================================================

Everything on the page comes from one design database in your code,
exposed as window.BOARD so it can be inspected from the console:

- BOARD: outline, mounting holes, keep-outs, the layer stack-up (each
  layer's material, thickness, copper weight, Dk, Df, role)
- PARTS: reference designator, part number, manufacturer, package and
  footprint size, placement (x, y, side, rotation), power dissipation per
  workload, thermal data (θJC, θJB, θJA as published or estimated, maximum
  junction temperature), and the datasheet record described below
- NETS: every net that matters to the analysis, its class (power, ground,
  high-speed differential, single-ended, clock, analog) and the pins it
  joins
- ROUTING: power planes and pours per layer as polygons, the main power
  and high-speed traces as polylines with widths, via arrays with drill
  sizes. Low-speed signal routing may be summarised as regions with a
  copper-fill percentage instead of drawn trace by trace.
- RAILS: the power tree: source, regulator, output voltage, tolerance,
  maximum current, efficiency curve, and every load with its draw per
  workload
- ANALYSIS: the results of every solver below (grids, probe values,
  iteration counts, residuals) under window.BOARD.analysis

The 3D board, the maps, the heat prediction, the panels and every check
are generated FROM this database. Change a number in it (for example
window.BOARD.parts.find(p => p.ref === 'Q1').power.load = 12, then call
window.BOARD.recompute()) and every map, prediction and check updates.

==================================================
THE BOARD TO DESIGN
==================================================

A Mini-ITX motherboard: 170 × 170 mm, the four standard Mini-ITX mounting
holes, the rear I/O along one edge. Pick ONE real, current desktop CPU
platform (socket + chipset), name it, and justify the choice in a short
design brief (what the board is for, its power class, its target price
tier). The board carries at least:

- the CPU socket and its keep-out, sized to the real socket
- a multi-phase CPU core VRM: a real PWM controller, at least 6 real
  power stages, one choke per phase, input and output capacitors, plus
  the smaller rails the platform needs (SoC / graphics / memory
  controller, 1.8 V, 3.3 V standby, ...)
- 2 DDR5 DIMM or SO-DIMM slots, 1 PCIe x16 slot on the CPU's lanes, 2 M.2
  2280 M-key slots (at least one on the CPU), the chipset and its link
- 24-pin ATX and 8-pin EPS power connectors, SATA, front-panel / USB /
  fan / audio headers
- rear I/O: USB-A and USB-C, 2.5 GbE with magnetics, display outputs if
  the platform has integrated graphics, audio jacks, an M.2 E-key Wi-Fi
  module
- the support chips: SPI BIOS flash, Super I/O / EC, LAN controller, HD
  audio codec with an isolated analog area, clock source, CR2032, debug
  LEDs and a POST code display
- the decoupling and bulk capacitance a real board has, at least by group
  (count, value, dielectric and placement per power pin group)

Use REAL part numbers from real manufacturers for every active part and
connector. Where real data is not public (a chipset ballout, a socket pin
map, a power stage's exact θJA on this board), say so in the record and
give your estimate with its basis.

==================================================
1. TECHNICAL KNOWLEDGE: DATASHEETS AND DESIGN CALCULATIONS
==================================================

DATASHEETS. For every active part and connector, a datasheet card written
from what you know about the real part: function, package and size, key
electrical characteristics and absolute maximum ratings, the pins this
board uses and what they connect to, the typical application circuit and
how this board follows or deviates from it (and why), thermal data, and a
source line saying what is from the real datasheet and what is estimated.
Passives get a compact card by group. Searchable by refdes, part number
and net.

DESIGN CALCULATIONS. A calculations section where each calculation shows
the formula, the inputs pulled from the database (with units), the
working and the result, and states whether it meets the target. It must
cover at least:

- VRM: per-phase current at the CPU's maximum current, inductor ripple
  current ΔI = (Vin − Vout)·D / (L·fsw) with D = Vout/Vin, the effective
  output ripple with N interleaved phases (ripple cancellation), output
  capacitance needed for the load-line / transient step (ΔV = ΔI·ESR and
  the charge-based term), input RMS current and input capacitor count,
  conduction and switching losses per power stage, efficiency at idle,
  typical and full load
- PDN: the target impedance Z = (Vrail · ripple%) / ΔI for the CPU core
  rail, and a plotted impedance-vs-frequency curve of the network (VRM
  output, bulk caps, MLCCs with their ESL and ESR, plane capacitance)
  against that target, with the anti-resonances marked
- CURRENT CAPACITY: IPC-2152 width / copper weight / temperature rise for
  every power trace and plane neck, internal vs external layers
- IMPEDANCE: microstrip and stripline impedance (single-ended and
  differential) from the stack-up for each controlled net class, compared
  with the target (for example 85 Ω differential PCIe, 90 Ω USB, 40 to
  50 Ω single-ended DDR5), plus the trace width you chose to hit it
- LOSS AND TIMING: insertion loss per inch for PCIe at its Nyquist
  frequency from Dk / Df and copper roughness, total channel loss for the
  longest PCIe and M.2 routes against the spec budget, propagation delay
  per mm and the skew budget for DDR5 byte lanes
- POWER BUDGET: every rail's load against its regulator, ATX / EPS pin
  currents against the connector's rated current per pin, total board
  power per workload
- DECOUPLING: the capacitor count and values for the CPU core and one
  other IC, justified against the target impedance or the datasheet

DESIGN REVIEW. A list of at least ten design decisions the board makes,
each stated as decision → reason → trade-off (for example "power stages
on the top side under the heatsink → shortest loop to the socket and a
heatsink path → tighter routing around the socket"), plus an ASSUMPTIONS
list of everything simplified or estimated: an honest review, not
marketing.

==================================================
2. ANALYSIS MAPS
==================================================

Colour field maps over the board, each computed in the page by a
numerical solver from the database, never painted by hand. Each map:
drapes over the 3D board (and over the flat 2D view), has a colour legend
with units and its min / max, a probe that reads the value under the
cursor, a per-layer choice where it applies, a short "method" note (the
equation, the grid size, the boundary conditions, iterations to
convergence and the final residual), and a "hot spots" list that flies the
camera to the worst places.

At least these maps:

- THERMAL MAP: the board temperature field from the heat solver below,
  for the selected workload and cooling setup
- IR-DROP MAP (DC voltage): for the CPU core plane and at least one other
  power plane, solve the resistive network of the plane's copper
  (sheet resistance from copper weight and the solved temperature, vias as
  resistors between layers) with the VRM outputs as sources and the
  socket / load pins as current sinks. Show the voltage drop in mV and
  check the worst point against the rail's tolerance budget.
- CURRENT DENSITY MAP: A/mm² in the same planes and the power traces,
  from the same solve, with necks and via arrays that exceed a safe
  density flagged. Animated flow lines along the current direction are
  welcome but the colour field is required.
- SIGNAL INTEGRITY MAP: the high-speed nets coloured by impedance
  deviation from target, and every place a high-speed trace crosses a
  split or void in its reference plane (a return-path discontinuity)
  marked, with the crossing length.
- NOISE / EMI MAP: the switching loops of the VRM phases (hot-loop area
  from the placement of the input caps and power stages), an estimate of
  near-field strength falling off with distance, and the sensitive areas
  (codec analog area, clock source, PCIe lanes) overlaid so conflicts are
  visible.
- COPPER BALANCE MAP: copper fill percentage per layer on a grid, and the
  layer-pair imbalance that drives warpage during reflow, with a note on
  where you would add thieving.
- AIRFLOW MAP: the cooling air's velocity over the board for the selected
  cooling setup (see below), used by the heat solver as the local
  convection coefficient.

Expose each map's grid in window.BOARD.analysis.maps[name] (width,
height, cell size in mm, values, units).

==================================================
3. HEAT PREDICTION
==================================================

A thermal model of the board that predicts temperatures before anything
is built.

THE MODEL:
- a 2D (or layered 2.5D) finite-difference or finite-volume grid over the
  board at no coarser than 2 mm cells
- in-plane conductivity per cell from the stack-up and the local copper
  fill of every layer (effective k of copper and FR-4 combined), and
  through-plane conductivity for the layered case; via arrays as local
  conductivity increases
- heat sources: every part's dissipation for the selected workload, from
  the power budget and the VRM / regulator efficiency (losses, not the
  power delivered to the load), spread over its footprint
- cooling: convection from both board faces with a coefficient h from
  the local air velocity of the airflow map, heatsinks as extra area
  (fin count, area, efficiency) bonded through a thermal pad of a stated
  conductivity, conduction into the CPU cooler's mounting area, and
  radiation if you choose to include it
- ambient temperature as an input
- junction temperature of each hot part from the board temperature under
  it and its θJB / θJC path, compared with its Tj max

STEADY STATE: solve to convergence (show the iteration count and
residual) and show the thermal map, a table of every hot part with
board temperature, junction temperature, its limit and the margin.
Include an energy check: heat generated vs heat removed by convection,
which must agree within 2%, shown on screen.

TRANSIENT: step the same model in time (explicit with a stable time step
you state, or implicit) with heat capacity from the board and heatsink
masses. Show temperature vs time curves for at least five probe points
(hottest power stage, a choke, the chipset, an M.2 SSD controller, the
coldest corner), with each part's limit drawn on the chart.

WORKLOADS (each sets the dissipation of every part from the database):
- idle desktop
- gaming (CPU partly loaded, GPU in the x16 slot drawing its slot power)
- all-core render at the sustained power limit
- a stress test that starts at the short-term boost power limit and
  drops to the sustained limit after the platform's tau window
- a heavy M.2 write burst on both SSDs

COOLING SETUPS:
- open test bench, no case fan
- closed case with a front-to-back airflow at a fan speed you can set
- tower air cooler (blows across the VRM) vs AIO liquid cooler (no air
  over the VRM): the same workload must show the VRM running noticeably
  hotter with the AIO, and the page explains why
- fan failure (no forced air)

PREDICTIONS: for the selected workload and cooling setup, a summary card
that answers in plain numbers: the hottest part and its junction
temperature, which parts exceed or approach their limit, the time until
the first part would reach its limit (or "never"), whether the VRM would
thermally throttle and after how long, and the steady-state VRM
efficiency at temperature. Show a short "what would fix it" list ranked
by effect (bigger heatsink, more airflow, more copper, a different power
stage), each tried by re-running the model, not guessed.

VALIDATION: a self-test of the solver against a case with a known
answer (for example a uniform source on a plate with fixed-temperature
edges, or a 1D fin), showing the analytic and numerical results side by
side and the error.

The thermal and other solvers may run in a Web Worker; the page must stay
responsive while they run and show progress.

==================================================
4. VERIFICATION
==================================================

A report of checks COMPUTED from the database and the solvers, each with
PASS / WARN / FAIL, the measured value, the limit and a "show me" button
that flies the camera to the spot and highlights it:

- ERC: every power pin decoupled within a set distance, no floating
  inputs among the nets you model, polarised parts oriented correctly
- DRC: clearance and width per net class for the routing you model,
  copper-to-edge clearance, plane necks
- every calculation from section 1 against its target
- every map's worst value against its limit (IR drop, current density,
  impedance deviation, return-path crossings)
- every part's predicted junction temperature against its Tj max for the
  selected workload and cooling setup
- an overall verdict at the top: "Would boot: yes / no" and "Would run
  the stress test without throttling: yes / no", with reasons

FAULT INJECTION proves the checks and maps are real. Offer at least
eight faults, each of which changes the affected numbers, maps and
verdict, and clears back to the original:
- remove the bulk capacitors on the core rail (PDN curve, ripple)
- neck down a VRM output connection (IR drop, current density, heat)
- remove the VRM heatsink (thermal)
- set ambient to 40 °C (thermal)
- disconnect the 8-pin EPS (power budget, verdict)
- route a PCIe pair across a plane split (signal integrity map)
- drop one VRM phase (per-phase current, losses, heat)
- stop all fans (airflow and thermal)

A POWER ON button plays a short boot sequence over the board (standby
rails, PS_ON#, the main rails, the VRM, reset, SPI BIOS read, memory
training, PCIe enumeration, the POST codes), and halts at the right step
with the right debug LED lit when an injected fault would stop the board.

==================================================
5. THE BOARD AND THE PAGE
==================================================

- The board in 3D: substrate with the right thickness, solder mask,
  silkscreen refdes, parts as correctly sized and placed footprints with
  simple heights (an extruded box with the right outline is fine for a
  QFN; slots, connectors and heatsinks should be recognisable). Copper
  planes and the modelled traces visible per layer.
- A FLAT 2D VIEW (orthographic top) that is as important as the 3D one:
  maps read best there.
- Layer toggles, x-ray, a cross-section through the stack-up showing
  layer thicknesses, and net highlight on click.
- A side panel with tabs: DESIGN BRIEF, DATASHEETS, CALCULATIONS, MAPS,
  HEAT PREDICTION, VERIFICATION, DESIGN REVIEW. It opens and closes with
  a button and a keyboard shortcut, and starts CLOSED so the board fills
  the window. Charts (PDN curve, temperature vs time, power tree, system
  block diagram) are SVG or canvas drawn from the database.
- A compact toolbar: map selector, workload, cooling setup, ambient
  temperature, 2D / 3D, faults, POWER ON, panel toggle.
- Hovering anything shows refdes, part number, net, and the value of the
  active map under the cursor.
- The page opens on the board with the THERMAL MAP of the all-core render
  workload in a closed case already showing, after a short reveal, with
  the side panel closed.

==================================================
QUALITY BAR
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- No fake numbers. Every value shown is computed from the database or
  marked as a datasheet figure or a stated estimate. A map that looks
  smooth but does not change when the design changes fails.
- Units on every number; formulas written out where a value is derived.
- The page starts on its own within a few seconds, with a short loading
  state while the solvers run — never a page stuck on "Loading".
- It fills the window and handles resizes. Clamp the device pixel ratio
  (at most 2). Keep the 3D view smooth; run heavy solves off the render
  loop.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the UI compact and legible; it must not cover the board. Provide a
  way to hide it.
''';

const _minecraftModels = r'''
# MINECRAFT MODELS BENCHMARK — TEN TEXTURED MODELS, FROM A CRATE TO A MASTERPIECE

Make ten Minecraft models with their own pixel-art textures and show them in
a 3D viewer, as a single HTML page. The ten get harder one by one: the first
is a single textured cube, the last is the most detailed block model you can
build, covered in animated textures.

These are real Minecraft: Java Edition models, not "voxel style" scenes. You
write block model JSON and pixel textures, and the page renders exactly that
data. Every model gets the same ten subjects and the pages are compared side
by side. The judges ask: would a professional resource pack artist ship this;
does the quality hold up as the models get harder; and how far did you push
number ten?

''' +
    _threeLibraries +
    r'''

==================================================
THE FORMAT — REAL JAVA BLOCK MODELS
==================================================

Each model is one block model object, as the game would load it:

```json
{
  "textures": { "wood": "bench:block/crate_wood", "particle": "bench:block/crate_wood" },
  "elements": [
    {
      "name": "lid",
      "from": [1, 12, 1], "to": [15, 14, 15],
      "rotation": { "origin": [8, 12, 15], "axis": "x", "angle": 22.5 },
      "faces": {
        "north": { "uv": [1, 2, 15, 4], "texture": "#wood" },
        "up": { "uv": [1, 1, 15, 15], "texture": "#wood", "rotation": 90 }
      }
    }
  ],
  "display": { "gui": { "rotation": [30, 225, 0], "translation": [0, 0, 0], "scale": [0.6, 0.6, 0.6] } }
}
```

The rules of the format are hard limits:

- Units: 16 = one block. +x is east, +y is up, +z is south; "north" is the
  -z face.
- Every "from" and "to" value lies between -16 and 32, so a model fits in
  3 x 3 x 3 blocks, and "from" is never larger than "to". An element may be
  flat (zero thick) on one axis, for leaves, flames, chains and glows.
- The only shape is the cuboid. No triangles, spheres, cylinders or custom
  meshes: round things are suggested with several cuboids, rotated elements
  and cut-out textures.
- An element has at most one rotation, around one axis, and its angle is
  -45, -22.5, 0, 22.5 or 45. Optional "rescale", "shade": false and
  "light_emission" (0 to 15) work as in the game.
- "uv" is [x1, y1, x2, y2] from 0 to 16, whatever the texture's resolution.
  Swapped values mirror the face. A face's "rotation" is 0, 90, 180 or 270.
  On an animated texture the UV covers one frame, not the whole strip.
- Leave out faces nobody can ever see. Two visible faces never share a
  plane, so nothing flickers.

You may write the element lists by hand or have code generate repeated parts
(planks, rivets, scales, runes), but the result is plain model JSON, and the
viewer's only source of geometry is that JSON. Do not build a model a second
time with Three.js primitives, and do not add particles, meshes, bloom
sprites or moving parts the model file does not contain.

==================================================
THE TEXTURES — PIXEL ART, NOT NOISE
==================================================

Paint every texture yourself, pixel by pixel, in code: rows of palette
indexes, or drawing routines that set whole pixels on a canvas.

- Width is 16, 32 or 64 pixels as listed per model. Keep one pixel density
  within a model: a pixel covers the same size on every part, with no
  stretched or squashed pixels.
- Work like a pixel artist: a small palette per material with hue-shifted
  shadows and highlights, light from above, readable edges, deliberate
  clusters. Wood has planks, grain, knots and end grain; metal has worn
  edges, rivets and a highlight; stone has cracks, chips and moss.
- Flat fills, smooth gradients, blurred or anti-aliased pixels and random
  per-pixel noise fail. So does one texture reused for every material.
- Map the faces with care: the front differs from the sides, details line up
  with the geometry, and grain runs along the plank.
- Alpha is either 0 or 255, except on glass, water, portals and glow, which
  may be translucent.
- Everything is original. Do not copy or imitate Mojang's textures, mobs or
  logos, or any other pack's.

Animated textures use the game's own system: the frames are stacked from top
to bottom in one strip (height = width x number of frames), with a .mcmeta
beside it:

```json
{ "animation": { "frametime": 2, "interpolate": true, "frames": [0, 1, 2, { "index": 3, "time": 8 }] } }
```

"frametime" counts ticks, 20 per second. "frames" may reorder, repeat and
hold frames; "interpolate" blends each frame into the next. Every animation
loops without a visible jump. Nearly identical frames, or a colour that only
blinks, do not count as animation.

==================================================
THE TEN MODELS, EASY TO HARD
==================================================

Build all ten, in this order, with these ids. The subject is fixed; the
design, colours and story are yours. The element counts are minimums, not
targets: use what the model needs, and never pad with hidden boxes.

 1. supply_crate — EASY. One full block, 1 to 6 elements, 16x textures. It
    stands or falls on the texture: planks, frame, nails, a stencilled mark.
 2. potted_mushrooms — EASY. A clay pot with soil and a cluster of mushrooms
    of different heights. 8+ elements, 16x, with at least one flat cut-out
    plane.
 3. hanging_lantern — EASY. A metal lantern on a chain, with glass panes and
    a flame inside. 14+ elements, 16x, with cut-out and translucent pixels.
 4. cushioned_armchair — MEDIUM. Turned legs, a tilted back, armrests, a
    cushion with seams and folds. 22+ elements, 32x, with rotated elements.
 5. alchemy_desk — MEDIUM. A desk covered with things: open book, bottles,
    scales, candle, drawers with handles, a rolled-up map. 45+ elements, 32x.
 6. treasure_chest — MEDIUM. Standing open, with a curved lid, iron bands, a
    lock, and coins, gems and a crown heaped inside. 60+ elements, 32x.
 7. stone_well — HARD. A mossy well with a shingled roof, a winch, a rope and
    a bucket. 80+ elements, 32x. Its water surface is the first animated
    texture: 16+ frames of moving ripples and glints.
 8. dwarven_forge — HARD. A furnace, a chimney, bellows, an anvil, tools on
    a rack and a casting channel. 120+ elements, 32x. Two or more animated
    textures: coals that breathe and spark, and molten metal that visibly
    flows along the channel.
 9. sleeping_dragon — VERY HARD. A young dragon curled up on a rock: the
    organic one. Tapered neck and tail built from rotated segments, folded
    wings with membranes, claws, horns, and scales that follow the body.
    160+ elements, 32x or 64x. Animated: an eye that opens now and then and
    closes again, and a glow that pulses in its throat and belly.
10. astral_engine — THE MASTERPIECE. See below.

==================================================
NUMBER TEN: THE ASTRAL ENGINE
==================================================

An ancient machine that holds a captured star, filling nearly all of the
48 x 48 x 48 space a model may use. This one gets most of your effort and
should be VERY detailed: the more closely the judge looks, the more there is
to find.

- 400+ visible elements, each of them doing something. 700+ is a strong
  result.
- 64x textures, at least eight different ones: carved stone, engraved brass,
  dark iron, glass, cables or pipes, crystal, runes, the star.
- A clear silhouette from every side: a stepped base with stairs, four
  different pylons or buttresses, arched supports, rings around the star
  (each a circle of rotated elements), an instrument console, pipework,
  hanging chains, cracked corners, plants taking the ruin back.
- Detail at three scales: the big shape, the parts it is built from, and the
  small finds — gauges with needles, rivets, keyholes, tiny runes, a
  forgotten tool, a bird's nest, scratched tally marks. At least twelve
  small finds.
- All four sides, the top and what can be seen from below are finished, and
  each side offers something different to look at.

Its animated textures are the heart of the test. At least six separate ones,
each with its own .mcmeta:

  a. the star: a boiling, rotating surface, 32+ frames
  b. a portal or energy vortex swirling inward, 32+ frames
  c. energy flowing through the pipes or channels in one clear direction,
     continuing across neighbouring elements without a break at the seams
  d. runes that light up in sequence around the base, so the light travels
     from face to face
  e. cogwheels whose teeth visibly turn and mesh, drawn frame by frame on
     flat faces
  f. an instrument: a sweeping needle, a scope trace or a star chart that
     plots

They belong together. Choose the loop lengths so they share one master cycle
of 6 to 12 seconds: the energy builds, the runes run round, the gauges
climb, the star flares, everything settles. A block model cannot move its
parts, so all of this motion lives in the textures.

==================================================
THE VIEWER
==================================================

Render the models the way the game does:

- Nearest-neighbour filtering, no smoothing, and no shimmering or bleeding
  between neighbouring texture frames.
- The game's fixed face shading (top 1.0, north and south 0.8, east and west
  0.6, bottom 0.5), skipped for elements with "shade": false. Soft ambient
  occlusion and one soft ground shadow are welcome. Glowing elements keep
  their brightness in the dark.
- Cut-out pixels are discarded; translucent faces are drawn after the solid
  ones, in the right order.
- Animations run on a 20-ticks-per-second clock and follow the .mcmeta
  exactly, including "frames", "time" and "interpolate".

The page:

- It opens on an overview with all ten models on display in order, number
  ten as the centrepiece, in a simple setting that does not compete with
  them.
- Clicking a model, or its name in the list, flies the camera to it. Orbit,
  zoom and pan; arrow keys go to the next and previous model; a button
  returns to the overview; a slow turntable can be switched on and off.
- A compact panel shows the open model's name, difficulty, element count,
  texture count and sizes, and animated texture count, all counted from the
  data.
- A texture view shows the model's textures enlarged with crisp pixels. For
  an animated one it shows the whole strip, marks the current frame and
  plays it.
- Toggles: outlines of the elements, a one-block grid for scale, and day or
  night. Animation controls: pause, step one tick, and speed.
- DOWNLOAD PACK saves one .zip, written by your own code (stored, without
  compression), that works as a resource pack in Java Edition 1.21.4 or
  newer: pack.mcmeta, assets/bench/models/block/<id>.json,
  assets/bench/textures/block/<name>.png with its .png.mcmeta, and
  assets/bench/items/<id>.json pointing at each model, so
  /give @s stick[item_model="bench:<id>"] shows it in the game.

Expose the data the page renders, so a judge can check it from the console:

```js
window.MC_MODELS = [{
  id, name, difficulty,
  model,      // the block model object, exactly as rendered and exported
  textures    // { "<name>": { width, height, frames, mcmeta, canvas } }
}, ...];      // ten entries, in order
window.MC_VALIDATE = () => [ /* one string per broken format rule */ ];
```

MC_VALIDATE checks every rule under THE FORMAT that a program can check
(bounds, angles, UV range, texture references, strip heights, animation
frame indexes) against all ten models. It must return an empty list.

==================================================
HOW IT IS JUDGED
==================================================

- 30 — the Astral Engine: silhouette, density of real detail, small finds,
  and how well its animated textures work together
- 25 — textures: pixel-art craft, palettes, material character, UV mapping
- 20 — models 1 to 9: each recognisable at a glance, well proportioned, and
  clearly a step up from the one before
- 15 — animated textures overall: smooth loops, real motion, correct timing
- 10 — format and viewer: valid model data, faithful rendering, every
  control works

What fails: fewer than ten models, geometry the model format cannot hold,
noise or flat colours as textures, one texture stretched over everything,
floating or flickering parts, animation made by moving meshes, a tenth model
that is merely big, counts that do not match the data.

==================================================
QUALITY BAR
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- The page starts on its own within a few seconds of opening, with a short
  loading state while it paints textures and builds geometry — never a page
  stuck on "Loading".
- It fills the window and handles resizes. Clamp the device pixel ratio
  (at most 2).
- Aim for a steady 60 fps on a mid-range laptop GPU: merge each model into a
  few meshes, and upload only the texture frames that changed.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the UI compact and legible over the 3D view; it must not cover the
  models. Provide a way to hide it.
- If you run short of room, simplify the viewer before you simplify the
  models, and never leave a model out.
''';

const _minecraftClone = r'''
# MINECRAFT CLONE BENCHMARK — PLAYABLE 3D VOXEL SANDBOX

Build a complete, playable Minecraft-inspired 3D voxel survival and creative
game as a single self-contained HTML page.

This is a technical, gameplay and visual craft benchmark. Every model gets
the same brief and the pages are played and compared side by side. The
judges ask: does it run smoothly on a real chunked voxel engine; does it
feel genuinely good to explore, mine, craft and fight in; and does the
pixel-art world look alive from the very first frame?

''' +
    _threeLibraries +
    r'''

==================================================
IMMEDIATE LIVE WORLD & DUAL-MODE CONTROLS
==================================================

- Open directly into the live 3D world in daylight, standing on a scenic
  overlook with terrain, trees, water and hills in view. Never open on a
  blank screen, a solid colour, or a blocking title modal that hides the
  world.
- Support full FPS play with Pointer Lock when the player clicks the canvas,
  AND full playability without Pointer Lock: click-and-drag on the canvas to
  look around, plus keyboard and compact HUD/touch controls to move, jump,
  mine, place and switch hotbar slots. Embedded WebViews and automated
  judges must be able to look around, walk and interact without Pointer Lock.

==================================================
SET WORLD & CHUNK ENGINE
==================================================

- Build a set (fixed-size) chunked world of at least 128 x 128 blocks
  horizontally and 64 blocks tall (an 8 x 8 grid of 16 x 16 x 64 chunks).
  Frame the outer edges naturally with surrounding ocean/coastline or cliffs
  rather than an abrupt floating cut-off.
- Seeded procedural generation (show the seed and include a New World button)
  with at least 4 distinct biomes — such as Plains, Forest, Desert, and Snowy
  Peaks or Taiga — with smooth transitions, sea-level water, sandy beaches,
  varied trees (oak, birch, spruce), tall grass and flowers, carved
  underground caves, and depth-layered ores (coal, iron, gold, diamond) down
  to bedrock.
- Mesh each chunk with hidden-face culling (never one BoxGeometry per block),
  separate opaque and translucent passes, and fast dirty-chunk rebuilding
  when blocks change.
- Lighting and shading: per-vertex ambient occlusion on block corners,
  directional face shading, plus skylight and propagated block-light from
  torches, lava and glowstone so caves and night scenes visibly light up.

==================================================
PROCEDURAL 16x16 PIXEL-ART TEXTURE ATLAS
==================================================

Paint every block texture yourself, pixel by pixel in code, onto a crisp
nearest-neighbour texture atlas (THREE.NearestFilter, no mipmap bleeding).

- Work like a pixel artist: cohesive palettes with hue-shifted shadows and
  highlights, readable patterns and clear silhouettes. Flat solid colours,
  smooth gradients and raw per-pixel random noise fail.
- Distinct per-face UVs where appropriate: grass top/side/bottom, log bark
  and end rings, crafting table top/side, furnace front/lit/side, bookshelf.
- Cut-out alpha for leaves, tall grass, flowers and torches; translucent
  animated water and lava; and a multi-stage mining crack overlay on the
  block being broken.
- Include at least 25 distinct block types: grass, dirt, stone, cobblestone,
  bedrock, sand, sandstone, snow, ice, oak/birch/spruce logs and leaves,
  planks, coal/iron/gold/diamond ores, glass, torch, crafting table,
  furnace, chest, bookshelf, brick, water and lava.
- Everything is original. Do not copy Mojang's textures, mobs or logos.

==================================================
PHYSICS, VOXEL RAYCAST & VIEWMODEL
==================================================

- Player physics with separated-axis AABB collision against solid blocks:
  gravity, jumping, sprinting, crouching (prevents walking off ledges),
  swimming and buoyancy in water, and fall damage in Survival.
- Exact voxel DDA raycasting with a crisp wireframe selection box around the
  targeted block. Placing a block must align to the hit face and never allow
  placing a solid block inside the player's own AABB.
- First-person 3D held hand / block / tool viewmodel that bobs when walking
  and swings when mining, placing or attacking.

==================================================
SURVIVAL & CREATIVE GAMEPLAY LOOP
==================================================

- Instant toggle between Survival and Creative modes (Creative gives full
  block access, instant breaking and double-Space flying).
- Survival progression:
  - Block hardness and tool-tier mining speed/harvest rules (hand, wood,
    stone, iron, diamond) with visible break cracks.
  - Broken blocks spawn spinning 3D item drops that magnetize into the
    player's inventory.
  - Health, Hunger and underwater Breath bars, edible food items and clean
    respawn on death.
- Inventory and stations:
  - 9-slot hotbar (keys 1-9 and scroll wheel) plus Inventory screen (E) with
    a 2x2 personal crafting grid.
  - Placeable 3x3 Crafting Table with working recipes (planks, sticks,
    wooden/stone/iron/diamond pickaxes, axes, shovels and swords, torches,
    furnace, chest, bricks, glass, etc.).
  - Working Furnace that smelts raw iron/gold/sand and cooks food using coal
    or wood fuel, with a progress bar and lit front texture.
  - Placeable Chest with persistent item slots.
- Mobs: at least 2 passive mobs (e.g. pig, sheep, cow) and 2 hostile
  night/cave mobs (e.g. zombie, skeleton or spider) built from articulated
  voxel limbs with wandering, chasing, combat knockback, hurt flash and
  drops.

==================================================
ATMOSPHERE & PROCEDURAL AUDIO
==================================================

- Full day/night cycle with sun, moon, starfield, drifting voxel clouds,
  dynamic sky and fog colours, underwater blue tint, and a quick time-of-day
  control (dawn / noon / sunset / night) for easy testing.
- Synthesised Web Audio API sound effects (unlocked on first gesture, with a
  mute toggle): material-appropriate footsteps, block break/place, water
  splash, item pickup and combat hit/hurt sounds.

==================================================
INSPECTION HOOK
==================================================

Expose a small state handle for judges and automated checks:

```js
window.MC_BENCH = {
  getState: () => ({
    mode, pos, biome, timeOfDay, fps,
    loadedChunks, solidBlocks, mobCount, health, hunger
  }),
  setTime: (t) => {},      // 0..1 across the day/night cycle
  setMode: (m) => {},      // 'survival' | 'creative'
  teleport: (x, y, z) => {}
};
```

==================================================
HOW IT IS JUDGED
==================================================

- 25 — World & chunk engine: terrain variety, biomes, caves, water, real
  hidden-face culling, lighting/AO and steady framerate
- 20 — Visuals & pixel-art craft: crisp 16x16 atlas, cohesive palette,
  per-face UVs, sky/day-night mood and first-person viewmodel
- 20 — Controls, physics & building: exact DDA targeting, solid AABB
  collision, swimming, responsive mining/placing with and without Pointer Lock
- 20 — Survival loop & mobs: working inventory, 2x2 and 3x3 crafting,
  furnace smelting, chests, tool tiers, drops, health/hunger and mobs
- 15 — Polish, audio & stability: Web Audio SFX, clean toggleable HUD,
  zero console errors, no dead controls

What fails: a blank or stuck loading screen, a blocking title modal covering
the world, individual unculled cube meshes that tank FPS, flat or noisy
untextured blocks, inability to break or place blocks, falling through the
world on spawn, or broken Pointer-Lock-only controls.

==================================================
QUALITY BAR
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- The world builds and renders on its own within a few seconds of opening —
  never a page stuck on "Loading".
- Fill the window and handle resizes. Clamp the device pixel ratio (at most
  2) so it stays smooth on high-DPI screens.
- Aim for a steady 60 fps on a mid-range laptop GPU.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the HUD compact and legible over the 3D view, with a way to hide it.
''';

const _legoScene = r'''
# LEGO SCENE BENCHMARK — THE BIGGEST, MOST ALIVE BRICK-BUILT DIORAMA YOU CAN MAKE

Build a huge LEGO-style diorama in 3D as a single HTML page: a scene of
your own choosing, made entirely of plastic bricks, with working
mechanisms and minifigures going about their lives in it.

This is a visual, scale and animation benchmark. Every model gets the same
brief and the pages are compared side by side. The theme is completely up
to you — that choice is part of what is judged. The judges ask four
things: does it look like a real, expensive brick build photographed on a
table; how much detail and building skill is in it; how big is it; and how
alive is it.

''' +
    _threeLibraries +
    r'''

==================================================
YOUR SCENE
==================================================

Pick ONE big idea and commit to it: a harbour town, a medieval castle under
siege, a moon base, a theme park, a ski resort, a pirate cove, a busy city
block with a train station, a jungle temple dig, a space port, a fire
station on a call-out — or anything else. Ambition counts: a scene with
several connected areas that tell a story beats one building on a green
plate.

Keep it ORIGINAL:

- no licensed worlds or characters (no film, game, comic or TV
  franchises), no real people
- no real brand names or logos anywhere — that includes the LEGO logo:
  leave the studs blank or emboss a short word of your own invention
- invent a name for your set and a four- or five-digit set number, and
  show both in the UI like the label on a set box

==================================================
SIZE — AS BIG AS YOU CAN MAKE IT
==================================================

Bigger is better, as long as it stays smooth and detailed. Minimums:

- a footprint of at least 96 × 96 studs (nine 32 × 32 baseplates); a
  bigger table is better
- at least 10,000 placed pieces; 25,000+ is a strong result
- several distinct zones (at least five), each with a name
- real height: at least one structure taller than 40 bricks (a tower,
  a lighthouse, a rocket on its pad, a mountain, a crane)
- no empty filler: every baseplate has something on it — roads, paths,
  water, gardens, rocks, rubble, crowds

Count honestly. The UI shows a live piece count, minifigure count and
mechanism count, computed from the parts actually placed in the scene,
never a typed-in number. Expose the same figures as

```js
window.BRICK_STATS = { pieces, partTypes, colours, minifigures,
                       mechanisms, footprint: [studsX, studsZ], zones: [...] }
```

so a judge can check them from the console. Pieces inside an instanced mesh
count one each; a stud on a brick is part of that brick, not a piece.

Performance at this size is part of the test: one InstancedMesh per part
geometry (and per colour or with instance colours), shared materials,
studs drawn as instances or merged per static chunk, frustum culling, and
cheaper studs or no studs far from the camera. Animated parts stay
separate so they can move.

==================================================
THE BRICKS — IT MUST LOOK LIKE REAL PLASTIC
==================================================

Use real system proportions. Unit: 1 stud pitch = 8 mm.

- brick height 9.6 mm, plate 3.2 mm (three plates = one brick)
- studs 4.8 mm across and 1.7 mm high, on every uncovered top surface
- every part sits on the stud grid, with a hairline gap (about 0.1 mm a
  side) and a tiny bevel on the edges, so the seams between bricks read
  in the light — a wall must show its individual bricks
- hollow undersides with tubes where a camera can see under a part
  (overhangs, roofs, the underside of a bridge)

Build from a real part library — at least 30 different part types, for
example: bricks 1×1 to 2×8, plates, tiles (smooth, no studs), jumper
plates, slopes (18°, 33°, 45°, inverted, curved), arches, round bricks and
cones, dishes, window and door frames with glass, fences and railings,
hinges, brackets, lamp posts, flowers, leaves and tree parts, rock panels,
wheels with tyres, Technic beams, axles and gears for the mechanisms,
transparent studs and tiles for lights.

Use a real brick colour palette — bright red, blue, yellow, white, black,
light and dark bluish grey, reddish brown, tan, dark tan, green, dark
green, sand green, medium azure, orange, lime, and transparent clear,
blue, red, yellow and orange — not arbitrary RGB values. At least 15
colours in use.

Material: glossy ABS plastic — MeshPhysicalMaterial with a clearcoat,
subtle roughness variation, crisp highlights on the stud edges;
transparent parts use transmission and refract what is behind them.
Reflections come from an environment map generated in code (PMREM of
RoomEnvironment or your own procedural studio).

Build it like a real builder would:

- it must be buildable: every part rests on studs or is attached by a
  real connection (hinge, bracket, axle, clip); nothing floats and no two
  parts overlap
- walls use a running bond (bricks overlap the joint below), not stacked
  columns of 1×1s
- show advanced techniques: SNOT (studs not on top) for sideways detail,
  half-stud offsets with jumper plates, angled walls on hinges, tiled
  floors and roads, greebling on machines and rooftops
- interiors: at least three buildings are furnished inside, visible
  through windows, an open back or a roof you can lift off
- brick-built nature: trees from leaf parts, layered rock with slopes,
  water as transparent blue tiles over a darker base, fire as transparent
  orange flame parts, smoke as puffs of round white plates

==================================================
MINIFIGURES — A CROWD WITH SOMEWHERE TO BE
==================================================

At least 40 minifigures (more is better), in at least 10 different roles
or outfits that fit your scene.

Each one built like the real figure: a cylindrical head with a stud on
top and a printed face (CanvasTexture, varied expressions), hair, a hat or
a helmet as a separate piece, a tapered torso with printed clothing, arms
that rotate at the shoulders, C-shaped hands that rotate at the wrists, a
hip piece, and two legs that swing as solid blocks — minifigures have no
knees. About 4 bricks tall in total.

They move the way minifigures move:

- walking is a stiff alternating leg swing with arms swinging opposite,
  and a slight bob — never a figure sliding along with its legs still
- sitting puts the legs at 90° (benches, vehicles, rides, desks)
- they hold things in their hands: tools, cups, flags, brooms, briefcases

And they behave with purpose, not at random:

- every figure has a schedule or a job and walks to it along paths and
  pavements on a navigation graph — through doors, up stairs and ramps,
  across bridges — never through walls, water or each other
- they work at their jobs (a baker at the oven, a builder carrying a
  brick to a site, a guard on patrol, a scientist at a console), queue for
  rides or shops, sit and chat, wave at each other, react when something
  happens near them
- some of them operate or ride the mechanisms: a driver in a vehicle, a
  crane operator in the cab, passengers on a ride or a train
- click a minifigure to follow it; a small card shows its name, its role
  and what it is doing right now

==================================================
ANIMATED PARTS — AT LEAST EIGHT MECHANISMS
==================================================

The build has at least eight different animated mechanisms that fit your
theme, each built from bricks and moving on its own pivots, axles,
hinges or tracks. For example: a train on a brick-built track loop, a
crane lifting a load, a drawbridge or a portcullis, a windmill or a water
wheel, a Ferris wheel or a carousel, a rotating radar dish, a lift, a
rocket launch, a ship rocking at a quay, cars and buses driving the
roads and stopping at traffic lights, a fountain or a waterfall.

- moving parts turn about the right axis and never pass through
  anything; where gears drive something, the gears turn too, at the
  ratio their tooth counts give
- vehicles have turning wheels and follow their road or track, and
  stop for each other and for minifigures crossing
- at least one mechanism the user can trigger with a button (launch the
  rocket, raise the bridge, fire the cannon, dispatch the train), with a
  short sequence that the minifigures around it react to
- a day / night cycle: at night windows, lamp posts, vehicle lights and
  transparent light parts glow, and the minifigures' routines change
  (some go home, others go out)

==================================================
PRESENTATION, CAMERA AND UI
==================================================

- BUILD-UP INTRO: the page opens with the scene assembling itself —
  pieces dropping onto the baseplates layer by layer with a soft click —
  over no more than 6 seconds, then the minifigures come out and the
  mechanisms start. A REBUILD button plays it again; a SKIP button jumps
  to the finished scene.
- Light it like toy photography: a warm key light with soft real-time
  shadows, ambient occlusion so the seams and the gaps between studs read
  (SSAO from the addons is fine), a subtle tilt-shift / depth-of-field
  mode for the miniature look.
- Cameras: free orbit, zoom and pan over the whole table; a preset per
  zone; OVERVIEW; FOLLOW (a minifigure or a vehicle); MINIFIG EYE (first
  person from the head of a figure as it walks its route).
- UI: the set name and number, the live counts, a zone list (click to fly
  there), time controls (pause, 1×, 3×), a day / night slider, the
  mechanism triggers, a stop-motion toggle that steps the animation at
  12 fps like a brick film, and a button to hide the UI.
- Sound (Web Audio, synthesised): brick clicks during the build-up, an
  ambient bed that fits the theme, a sound for each triggered mechanism.
  Start audio on the first user interaction; offer a mute toggle.

==================================================
HOW IT IS JUDGED
==================================================

- 30 — looks: reads as real plastic bricks under real light; colour
  palette; composition; the screenshot you would put on the box
- 25 — detail and building skill: part variety, techniques, interiors,
  nothing floating or overlapping, no lazy filler
- 15 — size: footprint, piece count, height, number of zones
- 15 — minifigures: proportions, walk, purposeful behaviour, no clipping
- 15 — mechanisms: number, variety, mechanical correctness, the triggered
  sequence

What fails: coloured boxes without studs or seams, one small build on an
empty plate, figures sliding with frozen legs or walking through walls,
a piece count that does not match the scene, licensed characters or
logos.

==================================================
QUALITY BAR
==================================================

- No placeholders, TODOs, "coming soon" buttons or dead controls. Every
  control on screen does what its label says.
- The scene starts on its own within a few seconds of opening, with a
  short loading state while it builds its geometry — never a page stuck
  on "Loading".
- It fills the window and handles resizes. Clamp the device pixel ratio
  (at most 2).
- Aim for a steady 60 fps on a mid-range laptop GPU and never below 30,
  however big the scene is. Generate the geometry in chunks so the page
  stays responsive while it loads.
- If WebGL is unavailable, show a clear message instead of a blank page.
- Keep the UI compact and legible over the 3D view; it must not cover the
  scene. Provide a way to hide it.
''';

const _robotBattles = r'''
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
''';
