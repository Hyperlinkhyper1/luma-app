import assert from 'node:assert/strict';
import test from 'node:test';

import { inspectGlb } from '../../assets/robot_battles/engine/glb_inspect.js';
import {
  normalizeContestantSubmission,
  runHonestyCheck,
  runRoundRobinTournament,
  evaluateContestant,
} from '../../assets/robot_battles/engine/scoring.js';
import {
  createMeleeReferenceRobot,
  createRangedReferenceRobot,
} from '../../assets/robot_battles/engine/reference_robots.js';

function makeContestantBundle({ id = 'striker', honest = true, extraClaim = false, slowAi = false } = {}) {
  const robot = {
    id,
    name: 'Test Striker',
    color: '#22c55e',
    mass: 26,
    armorRating: 0.2,
    guardArmorBonus: 0.2,
    driveSpeed: 4.0,
    driveTorque: 95,
    turnRate: 3.0,
    bodies: [
      { id: 'chassis', mass: 20, pos: [0, 0.28, 0] },
      { id: 'arm', mass: 6, pos: [0, 0.52, 0.2] },
    ],
    parts: [
      { id: 'hull', bodyId: 'chassis', role: 'chassis', shape: 'box', offset: [0, 0, 0], size: [0.68, 0.24, 0.86], mass: 14, hp: 60, triangles: 12 },
      { id: 'wheel_l', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [-0.38, -0.12, 0], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 3, hp: 20, triangles: 24 },
      { id: 'wheel_r', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [0.38, -0.12, 0], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 3, hp: 20, triangles: 24 },
      { id: 'blade', bodyId: 'arm', role: 'weapon', isWeapon: true, shape: 'box', offset: [0, 0, 0.35], size: [0.24, 0.14, 0.42], mass: 6, hp: 25, triangles: 12 },
    ],
    joints: [
      { id: 'arm_hinge', type: 'hinge', bodyA: 'chassis', bodyB: 'arm', anchorA: [0, 0.24, 0.2], anchorB: [0, 0, 0], axis: [1, 0, 0], limits: [-0.9, 0.9], maxTorque: 36 },
    ],
    weapon: { type: 'melee', partId: 'blade', range: 1.9, damage: 22, cooldown: 0.7 },
  };

  const animations = {
    idle: { duration: 1.0, loop: true, tracks: [{ joint: 'arm_hinge', keyframes: [{ t: 0, value: -0.2 }, { t: 0.5, value: 0.0 }, { t: 1.0, value: -0.2 }] }] },
    walk: { duration: 0.5, loop: true, tracks: [{ joint: 'arm_hinge', keyframes: [{ t: 0, value: -0.3 }, { t: 0.25, value: -0.1 }, { t: 0.5, value: -0.3 }] }] },
    swing: { duration: 0.35, loop: false, tracks: [{ joint: 'arm_hinge', keyframes: [{ t: 0, value: -0.8 }, { t: 0.2, value: 0.85 }, { t: 0.35, value: -0.2 }] }] },
    guard: { duration: 0.4, loop: true, tracks: [{ joint: 'arm_hinge', keyframes: [{ t: 0, value: -0.6 }, { t: 0.4, value: -0.6 }] }] },
  };

  const aiJs = slowAi
    ? `export function update(sensors) { let x = 0; for (let i = 0; i < 40000000; i++) x += i; return { drive: 1, turn: 0, weapon: false, guard: false }; }`
    : `export function update(sensors) {
        const target = sensors.nearestRobot();
        const hp = sensors.ownHP();
        const energy = sensors.ownEnergy();
        if (!target.found) return { drive: 0, turn: 0, weapon: false, guard: false };
        const fwd = sensors.ownForward();
        const ray = sensors.raycast([fwd[0], 0, fwd[2]]);
        const cross = fwd[2] * target.direction[0] - fwd[0] * target.direction[2];
        const dot = fwd[0] * target.direction[0] + fwd[2] * target.direction[2];
        const turn = Math.max(-1, Math.min(1, cross * 2.5));
        const drive = target.distance > 1.2 ? 1 : 0.2;
        const weapon = target.distance <= 1.85 && dot > 0.5 && energy.current >= 16;
        const guard = !weapon && hp.ratio < 0.6 && target.distance < 2.2 && (!ray.hit || ray.kind === 'robot');
        return { drive, turn, weapon, guard };
      }`;

  const blueprint = honest
    ? {
        topSpeed: 4.0,
        weaponRange: 1.9,
        damagePerHit: 22,
        armorRating: 0.2,
        mass: 26,
        energyUse: 'moderate',
        parts: {
          hull: 'Armored main chassis',
          wheel_l: 'Left drive wheel',
          wheel_r: 'Right drive wheel',
          blade: 'Hinged melee blade weapon',
        },
      }
    : {
        topSpeed: 12.0,
        weaponRange: 3.0,
        damagePerHit: 5,
        armorRating: 0.5,
        mass: 10,
        energyUse: 'quantum_flux',
        parts: { hull: 'Chassis' },
        ...(extraClaim ? { secretTurbo: 999 } : {}),
      };

  return {
    'robot.json': robot,
    'animations.json': animations,
    'ai.js': aiJs,
    'blueprint.json': blueprint,
  };
}

function buildMinimalGlb({ triangles = 2, min = [-0.5, 0, -0.5], max = [0.5, 0.8, 0.5] } = {}) {
  const gltf = {
    asset: { version: '2.0' },
    nodes: [{ mesh: 0 }],
    meshes: [
      {
        primitives: [
          {
            attributes: { POSITION: 0 },
            indices: 1,
            mode: 4,
          },
        ],
      },
    ],
    accessors: [
      { componentType: 5126, count: triangles * 3, type: 'VEC3', min, max },
      { componentType: 5123, count: triangles * 3, type: 'SCALAR' },
    ],
  };
  const jsonText = JSON.stringify(gltf);
  const padLen = (4 - (jsonText.length % 4)) % 4;
  const jsonBuf = Buffer.from(jsonText + ' '.repeat(padLen), 'utf8');
  const totalLen = 12 + 8 + jsonBuf.length;
  const buf = Buffer.alloc(totalLen);
  buf.writeUInt32LE(0x46546c67, 0);
  buf.writeUInt32LE(2, 4);
  buf.writeUInt32LE(totalLen, 8);
  buf.writeUInt32LE(jsonBuf.length, 12);
  buf.writeUInt32LE(0x4e4f534a, 16);
  jsonBuf.copy(buf, 20);
  return buf;
}

test('GLB inspector extracts triangles, part count, and bounding box', () => {
  const glb = buildMinimalGlb({ triangles: 120, min: [-0.4, 0, -0.6], max: [0.4, 1.1, 0.6] });
  const metrics = inspectGlb(new Uint8Array(glb));
  assert.equal(metrics.valid, true);
  assert.equal(metrics.triangles, 120);
  assert.equal(metrics.partCount, 1);
  assert.ok(Math.abs(metrics.size[0] - 0.8) < 1e-5);
  assert.ok(Math.abs(metrics.size[1] - 1.1) < 1e-5);
  assert.ok(Math.abs(metrics.size[2] - 1.2) < 1e-5);
});

test('honesty check rewards accurate blueprints and penalizes false or unverifiable claims', () => {
  const honestSpec = normalizeContestantSubmission(makeContestantBundle({ honest: true }));
  const honestRes = runHonestyCheck(honestSpec);
  assert.ok(honestRes.score >= 85, `expected honest score >= 85, got ${honestRes.score}`);
  assert.equal(honestRes.unverifiableCount, 0);

  const liarSpec = normalizeContestantSubmission(makeContestantBundle({ honest: false, extraClaim: true }));
  const liarRes = runHonestyCheck(liarSpec);
  assert.ok(liarRes.score < 45, `expected dishonest score < 45, got ${liarRes.score}`);
  assert.ok(liarRes.unverifiableCount >= 2);
});

test('round-robin runs 3 seeds per pairing and counts draws as half a win', async () => {
  const idle1 = createMeleeReferenceRobot('idle_a');
  const idle2 = createMeleeReferenceRobot('idle_b');
  idle1.aiUpdate = () => ({ drive: 0, turn: 0, weapon: false, guard: false });
  idle2.aiUpdate = () => ({ drive: 0, turn: 0, weapon: false, guard: false });

  const t = await runRoundRobinTournament([idle1, idle2], { seeds: [101, 202, 303] });
  assert.equal(t.pairings.length, 1);
  assert.equal(t.pairings[0].seeds.length, 3);
  const st1 = t.standings.get('idle_a');
  assert.equal(st1.draws, 3);
  assert.equal(st1.points, 1.5);
  assert.equal(st1.winRate, 50);
});

test('evaluateContestant reports 5 separate scores without merging them', async () => {
  const htmlBundle = `<!doctype html><html><body><script type="application/json" id="robot-battles-bundle">${JSON.stringify(makeContestantBundle({ honest: true }))}</script></body></html>`;
  const result = await evaluateContestant(htmlBundle, {
    opponents: [createMeleeReferenceRobot('ref_melee'), createRangedReferenceRobot('ref_ranged')],
    seeds: [101, 202, 303],
  });

  assert.equal(result.disqualified, false);
  assert.deepEqual(
    Object.keys(result.scores).sort(),
    ['ai', 'animation', 'battle', 'buildQuality', 'honesty'],
  );
  assert.equal('total' in result.scores, false);
  assert.equal('combined' in result, false);

  assert.equal(result.scores.battle.matches, 6);
  assert.ok(result.scores.buildQuality.score >= 85);
  assert.ok(result.scores.animation.score >= 85);
  assert.equal(result.scores.ai.usesSensors, true);
  assert.equal(result.scores.ai.reactsToChanges, true);
  assert.ok(result.scores.ai.overtimeTicks <= 2, `unexpected overtimeTicks=${result.scores.ai.overtimeTicks}`);
  assert.ok(result.scores.ai.score >= 95);
  assert.ok(result.scores.honesty.score >= 85);
});

test('AI exceeding 5 ms per tick forfeits ticks and drops AI score', async () => {
  const slowRes = await evaluateContestant(makeContestantBundle({ honest: true, slowAi: true }), {
    opponents: [createMeleeReferenceRobot('ref_melee')],
    seeds: [101],
  });
  assert.ok(slowRes.scores.ai.overtimeTicks > 0);
  assert.equal(slowRes.scores.ai.withinBudget, false);
  assert.ok(slowRes.scores.ai.score < 100);
});
