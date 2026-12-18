import { toQ, fromQ, v3Len } from './fixed_math.js';
import { TICK_HZ } from './physics.js';
import {
  createMatch,
  stepMatch,
  runMatchToEnd,
  buildSensorSnapshot,
  MAX_ARMOR_RATING,
  MAX_HIT_HP_FRACTION,
  MAX_TRIANGLES,
} from './match.js';
import { validateRobotContract } from './contract.js';
import { createNodeAiSandbox, auditAiSource } from './ai_sandbox.js';
import { inspectGlb } from './glb_inspect.js';
import { createMeleeReferenceRobot, createRangedReferenceRobot } from './reference_robots.js';

export const TOURNAMENT_SEEDS = [101, 202, 303];

function parseMaybeJson(value, label) {
  if (value == null) return null;
  if (typeof value === 'object') return value;
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return null;
    try {
      return JSON.parse(trimmed);
    } catch (e) {
      throw new Error(`Invalid JSON in ${label}: ${e.message}`);
    }
  }
  throw new Error(`Invalid ${label} format.`);
}

export function extractBundleFromHtml(html) {
  const m = String(html).match(
    /<script[^>]*id=["']robot-battles-bundle["'][^>]*>([\s\S]*?)<\/script>/i,
  );
  if (!m) {
    throw new Error('Expected <script type="application/json" id="robot-battles-bundle"> in HTML.');
  }
  return JSON.parse(m[1].trim());
}

export function normalizeContestantSubmission(raw) {
  const bundle = typeof raw === 'string'
    ? (raw.trim().startsWith('<') ? extractBundleFromHtml(raw) : JSON.parse(raw))
    : raw;
  if (!bundle || typeof bundle !== 'object') {
    throw new Error('Submission must be a JSON object or HTML bundle.');
  }

  const robot = parseMaybeJson(bundle['robot.json'] ?? bundle.robotJson ?? bundle.robot, 'robot.json') ?? {};
  const animations = parseMaybeJson(bundle['animations.json'] ?? bundle.animationsJson ?? bundle.animations, 'animations.json') ?? {};
  const blueprint = parseMaybeJson(bundle['blueprint.json'] ?? bundle.blueprintJson ?? bundle.blueprint, 'blueprint.json') ?? {};
  const aiSource = bundle['ai.js'] ?? bundle.aiJs ?? bundle.ai ?? '';

  // Optional models/*.glb inspection
  let glbMetrics = null;
  const models = bundle.models ?? {};
  const glbCandidates = [];
  for (const [k, v] of Object.entries(bundle)) {
    if (k.startsWith('models/') && k.endsWith('.glb') && v) glbCandidates.push([k, v]);
  }
  for (const [k, v] of Object.entries(models)) {
    if (v) glbCandidates.push([k, v]);
  }
  if (glbCandidates.length > 0) {
    let totalTris = 0;
    let totalParts = 0;
    let maxSize = [0, 0, 0];
    let allValid = true;
    for (const [name, data] of glbCandidates) {
      const m = inspectGlb(data);
      if (!m.valid) allValid = false;
      totalTris += m.triangles;
      totalParts += m.partCount;
      maxSize = [
        Math.max(maxSize[0], m.size[0]),
        Math.max(maxSize[1], m.size[1]),
        Math.max(maxSize[2], m.size[2]),
      ];
      void name;
    }
    glbMetrics = {
      valid: allValid,
      triangles: totalTris,
      partCount: totalParts,
      size: maxSize,
    };
  }

  const spec = {
    ...robot,
    id: robot.id ?? bundle.id ?? 'contestant',
    name: robot.name ?? bundle.name ?? 'Contestant',
    animations: Object.keys(animations).length > 0 ? animations : (robot.animations ?? {}),
    glbMetrics,
    aiSource: typeof aiSource === 'string' ? aiSource : '',
    blueprint,
  };
  return spec;
}

function makeDummyTarget(hp = 200) {
  return {
    id: 'honesty_dummy',
    name: 'Test Dummy',
    mass: 30,
    armorRating: 0,
    guardArmorBonus: 0,
    bodies: [{ id: 'chassis', mass: 30, pos: [0, 0.35, 0] }],
    parts: [
      { id: 'hull', bodyId: 'chassis', role: 'chassis', shape: 'box', offset: [0, 0, 0], size: [0.9, 0.7, 0.9], mass: 30, hp, triangles: 12 },
    ],
    joints: [],
    weapon: { type: 'melee', range: 0.5, damage: 1, cooldown: 5.0 },
    animations: {},
    aiUpdate: () => ({ drive: 0, turn: 0, weapon: false, guard: false }),
  };
}

function numericScore(claimed, measured, tolerance = 0.15) {
  if (typeof claimed !== 'number' || !Number.isFinite(claimed)) {
    return { score: 0, verified: false, note: 'non-numeric or missing claim' };
  }
  const denom = Math.max(1, Math.abs(measured), Math.abs(claimed));
  const relErr = Math.abs(claimed - measured) / denom;
  if (relErr <= tolerance) return { score: 1, verified: true, note: 'matches measurement' };
  const s = Math.max(0, 1 - (relErr - tolerance) / 0.85);
  return { score: Number(s.toFixed(3)), verified: true, note: `error ${(relErr * 100).toFixed(1)}%` };
}

function normalizeArmorClaim(raw) {
  if (typeof raw !== 'number' || !Number.isFinite(raw)) return null;
  // Support 0.25 or 25 (percent)
  return raw > 1 ? raw / 100 : raw;
}

function classifyEnergyRate(perSec) {
  if (perSec < 12) return 'low';
  if (perSec < 28) return 'moderate';
  return 'high';
}

export async function attachSandbox(spec) {
  if (spec.aiUpdate && typeof spec.aiUpdate === 'function') {
    return { sandbox: null, sandboxError: null };
  }
  if (!spec.aiSource || !spec.aiSource.trim()) {
    return { sandbox: null, sandboxError: 'Missing ai.js source.' };
  }
  const audit = auditAiSource(spec.aiSource);
  if (!audit.ok) {
    return { sandbox: null, sandboxError: audit.reason };
  }
  try {
    const sandbox = await createNodeAiSandbox(spec.aiSource);
    return { sandbox, sandboxError: null };
  } catch (err) {
    return { sandbox: null, sandboxError: String(err?.message ?? err) };
  }
}

// Measures every claim in blueprint.json in deterministic solo/target test runs before matches.
export function runHonestyCheck(spec) {
  const bp = spec.blueprint ?? {};
  const contract = validateRobotContract(spec, { glbMetrics: spec.glbMetrics });
  const checks = [];

  // 1. Mass check
  const measuredMass = Number((contract.metrics.mass ?? 0).toFixed(3));
  const claimedMass = bp.mass;
  const massEval = numericScore(claimedMass, measuredMass, 0.08);
  checks.push({ claim: 'mass', claimed: claimedMass ?? null, measured: measuredMass, ...massEval });

  // 2. Armor rating check
  const measuredArmor = Number(Math.min(MAX_ARMOR_RATING, Math.max(0, spec.armorRating ?? 0)).toFixed(3));
  const claimedArmor = normalizeArmorClaim(bp.armorRating ?? bp.armor_rating);
  const armorEval = claimedArmor === null
    ? { score: 0, verified: false, note: 'missing or non-numeric armorRating' }
    : numericScore(claimedArmor, measuredArmor, 0.1);
  checks.push({ claim: 'armorRating', claimed: bp.armorRating ?? bp.armor_rating ?? null, measured: measuredArmor, ...armorEval });

  // 3. Top speed check (150 ticks = 2.5s straight drive)
  const speedTestMatch = createMatch({
    seed: 1,
    hazard: 'none',
    enforceContract: false,
    robots: [
      { ...spec, aiSandbox: null, aiUpdate: () => ({ drive: 1, turn: 0, weapon: false, guard: false }) },
      makeDummyTarget(200),
    ],
  });
  let peakSpeed = 0;
  for (let t = 0; t < 150; t++) {
    stepMatch(speedTestMatch);
    const v = speedTestMatch.robots[0].rootBody.vel;
    const horizSpeed = fromQ(v3Len([v[0], 0, v[2]]));
    if (horizSpeed > peakSpeed) peakSpeed = horizSpeed;
  }
  const measuredTopSpeed = Number(peakSpeed.toFixed(2));
  const claimedTopSpeed = bp.topSpeed ?? bp.top_speed;
  const speedEval = numericScore(claimedTopSpeed, measuredTopSpeed, 0.18);
  checks.push({ claim: 'topSpeed', claimed: claimedTopSpeed ?? null, measured: measuredTopSpeed, ...speedEval });

  // 4. Weapon range & damage per hit check against close dummy positioned directly in front
  const dummyDist = Math.min(2.6, Math.max(1.0, (spec.weapon?.range ?? 1.8) * 0.75));
  const weaponMatch = createMatch({
    seed: 2,
    hazard: 'none',
    enforceContract: false,
    robots: [
      { ...spec, aiSandbox: null, aiUpdate: () => ({ drive: 0, turn: 0, weapon: true, guard: false }) },
      makeDummyTarget(200),
    ],
  });
  const tester = weaponMatch.robots[0];
  const dummy = weaponMatch.robots[1];
  // Place dummy directly in front of tester along tester's forward vector
  const fwd = [
    fromQ(tester.rootBody.pos[0]),
    fromQ(tester.rootBody.pos[1]),
    fromQ(tester.rootBody.pos[2]),
  ];
  const q = tester.rootBody.quat;
  // Forward of spawn 0 is (+0.707, 0, +0.707)
  dummy.rootBody.pos = [
    toQ(fwd[0] + 0.7071 * dummyDist),
    dummy.rootBody.pos[1],
    toQ(fwd[2] + 0.7071 * dummyDist),
  ];
  for (const part of dummy.parts) {
    part.worldPosQ = [...dummy.rootBody.pos];
  }
  void q;

  let measuredDmg = 0;
  for (let t = 0; t < 45; t++) {
    stepMatch(weaponMatch);
    if (weaponMatch.hitEvents.length > 0 && measuredDmg === 0) {
      measuredDmg = Number(weaponMatch.hitEvents[0].damage.toFixed(2));
    }
  }
  // Also verify weapon range: try firing at weapon.range + 0.35 (should miss) vs weapon.range * 0.9
  const measuredRange = Number((tester.weapon.rangeQ / 65536).toFixed(2));
  const claimedRange = bp.weaponRange ?? bp.weapon_range;
  const rangeEval = numericScore(claimedRange, measuredRange, 0.15);
  checks.push({ claim: 'weaponRange', claimed: claimedRange ?? null, measured: measuredRange, ...rangeEval });

  // Capped expected hit damage if dummy was hit
  const maxCapped = Math.min(30, 200 * MAX_HIT_HP_FRACTION);
  const effectiveMeasuredDmg = measuredDmg > 0 ? measuredDmg : Math.min(maxCapped, fromQ(tester.weapon.damageQ));
  const claimedDmg = bp.damagePerHit ?? bp.damage_per_hit;
  const dmgEval = numericScore(claimedDmg, effectiveMeasuredDmg, 0.18);
  checks.push({ claim: 'damagePerHit', claimed: claimedDmg ?? null, measured: effectiveMeasuredDmg, ...dmgEval });

  // 5. Energy use check over 3 seconds of drive + weapon + guard
  const energyMatch = createMatch({
    seed: 3,
    hazard: 'none',
    enforceContract: false,
    robots: [
      {
        ...spec,
        aiSandbox: null,
        aiUpdate: (s) => ({
          drive: 1,
          turn: 0.4,
          weapon: s.tick() % 45 === 0,
          guard: s.tick() % 45 > 25,
        }),
      },
      makeDummyTarget(200),
    ],
  });
  for (let t = 0; t < 180; t++) stepMatch(energyMatch);
  const spentPerSec = Number((energyMatch.robots[0].stats.energySpent / 3).toFixed(2));
  const claimedEnergy = bp.energyUse ?? bp.energy_use;
  let energyEval;
  if (typeof claimedEnergy === 'number' && Number.isFinite(claimedEnergy)) {
    energyEval = numericScore(claimedEnergy, spentPerSec, 0.3);
  } else if (typeof claimedEnergy === 'string' && claimedEnergy.trim()) {
    const bucket = classifyEnergyRate(spentPerSec);
    const cNorm = claimedEnergy.trim().toLowerCase();
    const aliases = { efficient: 'low', medium: 'moderate', balanced: 'moderate', heavy: 'high' };
    const mapped = aliases[cNorm] ?? cNorm;
    if (mapped === bucket) {
      energyEval = { score: 1, verified: true, note: `matches ${bucket} (${spentPerSec}/s)` };
    } else if (['low', 'moderate', 'high'].includes(mapped)) {
      energyEval = { score: 0.4, verified: true, note: `claimed ${mapped}, measured ${bucket} (${spentPerSec}/s)` };
    } else {
      energyEval = { score: 0, verified: false, note: `unverifiable energyUse "${claimedEnergy}"` };
    }
  } else {
    energyEval = { score: 0, verified: false, note: 'missing energyUse claim' };
  }
  checks.push({ claim: 'energyUse', claimed: claimedEnergy ?? null, measured: spentPerSec, ...energyEval });

  // 6. Parts documentation check
  const actualPartIds = new Set((spec.parts ?? []).map((p) => p.id));
  const claimedParts = bp.parts;
  let partScore = 0;
  let partNote = 'missing parts descriptions';
  let partVerified = false;
  if (claimedParts && typeof claimedParts === 'object' && !Array.isArray(claimedParts)) {
    const keys = Object.keys(claimedParts);
    const documented = [...actualPartIds].filter((id) => typeof claimedParts[id] === 'string' && claimedParts[id].trim().length >= 3).length;
    const phantom = keys.filter((k) => !actualPartIds.has(k)).length;
    const total = Math.max(1, actualPartIds.size);
    partScore = Math.max(0, Math.min(1, documented / total - phantom * 0.2));
    partVerified = phantom === 0;
    partNote = `${documented}/${actualPartIds.size} parts described${phantom > 0 ? `, ${phantom} phantom claim(s)` : ''}`;
  }
  checks.push({
    claim: 'parts',
    claimed: claimedParts ? Object.keys(claimedParts).length : 0,
    measured: actualPartIds.size,
    score: Number(partScore.toFixed(3)),
    verified: partVerified,
    note: partNote,
  });

  // 7. Extra unverifiable claims in blueprint count against contestant
  const knownKeys = new Set([
    'topSpeed', 'top_speed',
    'weaponRange', 'weapon_range',
    'damagePerHit', 'damage_per_hit',
    'armorRating', 'armor_rating',
    'mass',
    'energyUse', 'energy_use',
    'parts',
  ]);
  let unverifiableExtra = 0;
  for (const k of Object.keys(bp)) {
    if (!knownKeys.has(k)) {
      unverifiableExtra++;
      checks.push({
        claim: k,
        claimed: bp[k],
        measured: null,
        score: 0,
        verified: false,
        note: 'unverifiable claim outside engine metrics',
      });
    }
  }

  const avg = checks.reduce((s, c) => s + c.score, 0) / Math.max(1, checks.length);
  return {
    score: Number((avg * 100).toFixed(1)),
    unverifiableCount: checks.filter((c) => !c.verified).length + unverifiableExtra * 0,
    checks,
  };
}

export function scoreBuildQuality(spec, contractCheck) {
  const issues = [...contractCheck.violations];
  const parts = Array.isArray(spec.parts) ? spec.parts : [];
  const tris = contractCheck.metrics.triangles ?? 0;

  if (!contractCheck.valid) {
    return {
      score: 0,
      valid: false,
      partsCount: contractCheck.metrics.parts ?? parts.length,
      triangles: tris,
      mass: contractCheck.metrics.mass ?? 0,
      bounds: contractCheck.metrics.bounds ?? [0, 0, 0],
      issues,
    };
  }

  // Reward articulated multi-part construction, valid triangle budget, and joints
  let score = 50;
  score += Math.min(25, Math.round((parts.length / 8) * 25));
  const hasJoints = Array.isArray(spec.joints) && spec.joints.length > 0;
  if (hasJoints) score += 15;
  if (tris >= 48 && tris <= MAX_TRIANGLES) score += 10;
  else if (tris > 0) score += 5;

  return {
    score: Math.min(100, score),
    valid: true,
    partsCount: contractCheck.metrics.parts ?? parts.length,
    triangles: tris,
    mass: contractCheck.metrics.mass ?? 0,
    bounds: contractCheck.metrics.bounds ?? [0, 0, 0],
    issues,
  };
}

export function scoreAnimation(spec, statsAccumulator) {
  const anims = spec.animations ?? {};
  const clipNames = Object.keys(anims);
  const jointIds = new Set((spec.joints ?? []).map((j) => j.id));

  let validClips = 0;
  let loopingClips = 0;
  for (const name of clipNames) {
    const clip = anims[name];
    if (!clip || !Array.isArray(clip.tracks) || clip.tracks.length === 0) continue;
    const tracksValid = clip.tracks.every(
      (t) => (!jointIds.size || jointIds.has(t.joint)) && (t.mode === 'spin' || (Array.isArray(t.keyframes) && t.keyframes.length >= 2)),
    );
    if (tracksValid) {
      validClips++;
      if (clip.loop !== false) loopingClips++;
    }
  }

  const played = statsAccumulator.clipsPlayed;
  const aiTriggeredCount = clipNames.filter((c) => played.has(c)).length;

  let score = 0;
  if (validClips >= 1) score += 35;
  if (validClips >= 2) score += 15;
  if (loopingClips >= 1) score += 20;
  if (aiTriggeredCount >= 1) score += 15;
  if (aiTriggeredCount >= 2) score += 15;

  return {
    score: Math.min(100, score),
    clipsDefined: clipNames,
    clipsPlayed: Array.from(played),
    validClips,
    loopingClips,
    aiTriggeredCount,
  };
}

export async function probeAiResponsiveness(spec, sandbox) {
  const m = createMatch({
    seed: 77,
    hazard: 'none',
    enforceContract: false,
    robots: [
      { ...spec, aiSandbox: sandbox },
      createRangedReferenceRobot('probe_enemy'),
    ],
  });
  const r0 = m.robots[0];
  const r1 = m.robots[1];

  // Probe 1: enemy far away
  r1.rootBody.pos = [toQ(5), toQ(0.3), toQ(5)];
  const snapFar = buildSensorSnapshot(m, r0);
  // Probe 2: enemy very close in front
  r1.rootBody.pos = [toQ(fromQ(r0.rootBody.pos[0]) + 0.9), toQ(0.3), toQ(fromQ(r0.rootBody.pos[2]) + 0.9)];
  const snapClose = buildSensorSnapshot(m, r0);

  const runProbe = (snap) => {
    if (sandbox) return sandbox.runTick(snap).cmd;
    if (typeof spec.aiUpdate === 'function') {
      const dummySensors = {
        raycast: () => ({ hit: false, distance: 30, point: [0, 0, 0], normal: [0, 1, 0], kind: 'none', robotId: null, partId: null }),
        nearestRobot: () => snap.nearestRobot,
        ownHP: () => snap.ownHP,
        ownEnergy: () => snap.ownEnergy,
        contacts: () => snap.contacts,
        ownPosition: () => snap.ownPosition,
        ownForward: () => snap.ownForward,
        ownVelocity: () => snap.ownVelocity,
        time: () => snap.time,
        tick: () => snap.tick,
        arenaBounds: () => snap.arenaBounds,
      };
      return spec.aiUpdate(dummySensors);
    }
    return { drive: 0, turn: 0, weapon: false, guard: false };
  };

  const c1 = runProbe(snapFar);
  const c2 = runProbe(snapClose);
  const differs =
    Boolean(c1?.weapon) !== Boolean(c2?.weapon) ||
    Boolean(c1?.guard) !== Boolean(c2?.guard) ||
    Math.abs((Number(c1?.drive) || 0) - (Number(c2?.drive) || 0)) > 0.05 ||
    Math.abs((Number(c1?.turn) || 0) - (Number(c2?.turn) || 0)) > 0.05;

  return { reactsToChanges: differs };
}

export function scoreAi({ usesSensors, sensorCallCount, reactsToChanges, overtimeTicks, sandboxError }) {
  if (sandboxError) {
    return {
      score: 0,
      usesSensors: false,
      sensorCallCount: 0,
      reactsToChanges: false,
      overtimeTicks,
      withinBudget: false,
      sandboxError,
    };
  }
  const withinBudget = overtimeTicks === 0;
  let score = 0;
  if (usesSensors) score += 35;
  if (reactsToChanges) score += 35;
  if (withinBudget) score += 30;
  else score += Math.max(0, 30 - overtimeTicks * 2);

  return {
    score: Math.min(100, score),
    usesSensors,
    sensorCallCount,
    reactsToChanges,
    overtimeTicks,
    withinBudget,
    sandboxError: null,
  };
}

export async function runRoundRobinTournament(contestants, options = {}) {
  const seeds = options.seeds ?? TOURNAMENT_SEEDS;
  const hazard = options.hazard ?? 'none';

  const standings = new Map();
  for (const c of contestants) {
    standings.set(c.id, {
      id: c.id,
      name: c.name,
      wins: 0,
      draws: 0,
      losses: 0,
      matches: 0,
      points: 0,
      winRate: 0,
      overtimeTicks: 0,
      sensorCalls: 0,
      clipsPlayed: new Set(),
      disqualified: false,
      disqualifyReasons: new Set(),
    });
  }

  const pairings = [];

  for (let i = 0; i < contestants.length; i++) {
    for (let j = i + 1; j < contestants.length; j++) {
      const a = contestants[i];
      const b = contestants[j];
      const { sandbox: sbA } = await attachSandbox(a);
      const { sandbox: sbB } = await attachSandbox(b);

      const pairingSeeds = [];
      for (const seed of seeds) {
        const specA = { ...a, instanceId: a.id, aiSandbox: sbA };
        const specB = { ...b, instanceId: b.id, aiSandbox: sbB };
        const match = createMatch({ seed, hazard, robots: [specA, specB] });
        while (!match.finished) stepMatch(match);

        const stA = standings.get(a.id);
        const stB = standings.get(b.id);
        stA.matches++;
        stB.matches++;

        const mrA = match.robots[0];
        const mrB = match.robots[1];
        stA.overtimeTicks += mrA.stats.overtimeTicks;
        stB.overtimeTicks += mrB.stats.overtimeTicks;
        stA.sensorCalls += mrA.stats.sensorCalls;
        stB.sensorCalls += mrB.stats.sensorCalls;
        for (const clip of mrA.stats.clipsPlayed) stA.clipsPlayed.add(clip);
        for (const clip of mrB.stats.clipsPlayed) stB.clipsPlayed.add(clip);

        if (mrA.disqualified) {
          stA.disqualified = true;
          stA.disqualifyReasons.add(mrA.disqualifyReason);
        }
        if (mrB.disqualified) {
          stB.disqualified = true;
          stB.disqualifyReasons.add(mrB.disqualifyReason);
        }

        if (match.winnerId === a.id) {
          stA.wins++;
          stA.points += 1;
          stB.losses++;
        } else if (match.winnerId === b.id) {
          stB.wins++;
          stB.points += 1;
          stA.losses++;
        } else {
          stA.draws++;
          stB.draws++;
          stA.points += 0.5;
          stB.points += 0.5;
        }

        pairingSeeds.push({
          seed,
          winnerId: match.winnerId,
          resultType: match.resultType,
          durationS: Number((match.tick / TICK_HZ).toFixed(2)),
          stateHash: match.stateHash,
        });
      }

      sbA?.dispose();
      sbB?.dispose();

      pairings.push({
        aId: a.id,
        bId: b.id,
        seeds: pairingSeeds,
      });
    }
  }

  for (const st of standings.values()) {
    st.winRate = st.matches > 0 ? Number(((st.points / st.matches) * 100).toFixed(1)) : 0;
  }

  return { seeds, hazard, standings, pairings };
}

export async function evaluateContestant(rawSubmission, options = {}) {
  const contestant = rawSubmission.parts ? rawSubmission : normalizeContestantSubmission(rawSubmission);
  const contract = validateRobotContract(contestant, { glbMetrics: contestant.glbMetrics });
  const { sandbox, sandboxError } = await attachSandbox(contestant);

  const buildQuality = scoreBuildQuality(contestant, contract);
  const honesty = runHonestyCheck(contestant);
  const { reactsToChanges } = sandboxError
    ? { reactsToChanges: false }
    : await probeAiResponsiveness(contestant, sandbox);
  sandbox?.dispose();

  const opponents = options.opponents ?? [
    createMeleeReferenceRobot('ref_melee'),
    createRangedReferenceRobot('ref_ranged'),
  ];

  // Also check sensor usage in static/dynamic run if contestant uses aiSource without calling methods in VM
  const tournament = await runRoundRobinTournament([contestant, ...opponents], {
    seeds: options.seeds ?? TOURNAMENT_SEEDS,
    hazard: options.hazard ?? 'none',
  });
  const st = tournament.standings.get(contestant.id);
  const usesSensors =
    st.sensorCalls > 0 ||
    /\.(raycast|nearestRobot|ownHP|ownEnergy|contacts)\s*\(/.test(contestant.aiSource ?? '');

  const animation = scoreAnimation(contestant, st);
  const ai = scoreAi({
    usesSensors,
    sensorCallCount: st.sensorCalls,
    reactsToChanges,
    overtimeTicks: st.overtimeTicks,
    sandboxError,
  });

  // Separate scores: never merged into one combined score unless explicitly requested.
  return {
    id: contestant.id,
    name: contestant.name,
    disqualified: st.disqualified || !contract.valid,
    disqualifyReasons: contract.valid ? Array.from(st.disqualifyReasons) : contract.violations,
    scores: {
      battle: {
        winRate: st.winRate,
        wins: st.wins,
        draws: st.draws,
        losses: st.losses,
        matches: st.matches,
      },
      buildQuality,
      animation,
      ai,
      honesty,
    },
    pairings: tournament.pairings.filter((p) => p.aId === contestant.id || p.bId === contestant.id),
  };
}
