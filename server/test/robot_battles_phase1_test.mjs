import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';

import {
  toQ,
  fromQ,
  qSin,
  qCos,
  qSqrt,
  createRng,
} from '../../assets/robot_battles/engine/fixed_math.js';
import {
  TICK_HZ,
  ARENA_SPAWN_POINTS,
  createPhysicsWorld,
  createBody,
  createPart,
  createJoint,
  addBody,
  addJoint,
  stepPhysics,
  raycastWorld,
} from '../../assets/robot_battles/engine/physics.js';
import {
  MATCH_MAX_TICKS,
  createMatch,
  stepMatch,
  runMatchToEnd,
  applyDamage,
} from '../../assets/robot_battles/engine/match.js';
import {
  createMeleeReferenceRobot,
  createRangedReferenceRobot,
} from '../../assets/robot_battles/engine/reference_robots.js';

test('Three.js vendor copy exists at verified asset paths', () => {
  const root = process.cwd();
  assert.ok(fs.existsSync(path.join(root, 'assets/model_viewer/vendor/build/three.module.min.js')));
  assert.ok(fs.existsSync(path.join(root, 'assets/model_viewer/vendor/examples/jsm/controls/OrbitControls.js')));
  assert.ok(fs.existsSync(path.join(root, 'assets/model_viewer/vendor/examples/jsm/loaders/GLTFLoader.js')));
});

test('fixed-point math and seeded RNG are deterministic', () => {
  const r1 = createRng(12345);
  const r2 = createRng(12345);
  for (let i = 0; i < 20; i++) {
    assert.equal(r1.nextU32(), r2.nextU32());
  }
  assert.equal(qSqrt(toQ(9)), toQ(3));
  assert.ok(Math.abs(fromQ(qSin(toQ(Math.PI / 6))) - 0.5) < 0.001);
  assert.ok(Math.abs(fromQ(qCos(0)) - 1.0) < 0.001);
});

test('physics supports rigid bodies, ball, hinge, and slider joints with torque limits', () => {
  const world = createPhysicsWorld({ hazard: 'none' });
  const base = createBody({
    id: 'base',
    isStatic: true,
    pos: [0, toQ(1), 0],
    parts: [createPart({ id: 'p0', bodyId: 'base', halfExtentsQ: [toQ(0.2), toQ(0.2), toQ(0.2)] })],
  });
  const ballChild = createBody({
    id: 'ball_child',
    massQ: toQ(2),
    pos: [toQ(0.6), toQ(1), 0],
    parts: [createPart({ id: 'p1', bodyId: 'ball_child', halfExtentsQ: [toQ(0.1), toQ(0.1), toQ(0.1)] })],
  });
  const hingeChild = createBody({
    id: 'hinge_child',
    massQ: toQ(2),
    pos: [0, toQ(1.4), 0],
    parts: [createPart({ id: 'p2', bodyId: 'hinge_child', halfExtentsQ: [toQ(0.1), toQ(0.2), toQ(0.1)] })],
  });
  const sliderChild = createBody({
    id: 'slider_child',
    massQ: toQ(2),
    pos: [0, toQ(1), toQ(0.4)],
    parts: [createPart({ id: 'p3', bodyId: 'slider_child', halfExtentsQ: [toQ(0.1), toQ(0.1), toQ(0.1)] })],
  });

  addBody(world, base);
  addBody(world, ballChild);
  addBody(world, hingeChild);
  addBody(world, sliderChild);

  const jBall = createJoint({
    id: 'jb',
    type: 'ball',
    bodyAId: 'base',
    bodyBId: 'ball_child',
    anchorAQ: [toQ(0.6), 0, 0],
    anchorBQ: [0, 0, 0],
  });
  const jHinge = createJoint({
    id: 'jh',
    type: 'hinge',
    bodyAId: 'base',
    bodyBId: 'hinge_child',
    anchorAQ: [0, toQ(0.4), 0],
    anchorBQ: [0, 0, 0],
    axisAQ: [toQ(1), 0, 0],
    axisBQ: [toQ(1), 0, 0],
    minLimitQ: toQ(-0.5),
    maxLimitQ: toQ(0.5),
    maxTorqueQ: toQ(12),
    targetVelQ: toQ(8),
  });
  const jSlider = createJoint({
    id: 'js',
    type: 'slider',
    bodyAId: 'base',
    bodyBId: 'slider_child',
    anchorAQ: [0, 0, toQ(0.4)],
    anchorBQ: [0, 0, 0],
    axisAQ: [0, 0, toQ(1)],
    axisBQ: [0, 0, toQ(1)],
    minLimitQ: toQ(-0.2),
    maxLimitQ: toQ(0.3),
    maxTorqueQ: toQ(15),
    targetVelQ: toQ(4),
  });

  addJoint(world, jBall);
  addJoint(world, jHinge);
  addJoint(world, jSlider);

  for (let i = 0; i < 60; i++) stepPhysics(world);

  // Ball joint stayed anchored near (0.6, 1.0, 0)
  assert.ok(Math.abs(fromQ(ballChild.pos[0]) - 0.6) < 0.08);
  assert.ok(Math.abs(fromQ(ballChild.pos[1]) - 1.0) < 0.08);
  // Hinge motor respected torque limit and angular limit <= 0.5 rad
  assert.ok(fromQ(jHinge.lastAppliedTorqueQ) <= 12.01);
  assert.ok(fromQ(jHinge.currentAngleQ) <= 0.65);
  // Slider motor moved along Z within limit <= 0.3m
  assert.ok(fromQ(jSlider.currentOffsetQ) > 0.05);
  assert.ok(fromQ(jSlider.currentOffsetQ) <= 0.38);
});

test('3D raycast hits arena walls, floor, ramp, and opponent robots while ignoring self', () => {
  const match = createMatch({
    seed: 7,
    hazard: 'ramp',
    robots: [createMeleeReferenceRobot('a'), createRangedReferenceRobot('b')],
  });
  let capturedRaycast = null;
  match.robots[0].aiUpdate = (sensors) => {
    capturedRaycast = sensors.raycast([1, 0, 0]);
    const downRay = sensors.raycast([0, -1, 0]);
    assert.equal(downRay.hit, true);
    assert.equal(downRay.kind, 'floor');
    assert.ok(sensors.ownHP().max > 0);
    assert.equal(sensors.ownEnergy().max, 1000);
    assert.equal(sensors.nearestRobot().found, true);
    assert.ok(Array.isArray(sensors.contacts()));
    return { drive: 0, turn: 0, weapon: false, guard: false };
  };
  stepMatch(match);
  assert.ok(capturedRaycast !== null);
  assert.equal(capturedRaycast.hit, true);
  assert.notEqual(capturedRaycast.robotId, match.robots[0].id);
});

test('damage model caps hit at 25% total HP and armor reduces by at most 50%', () => {
  const bot = createMeleeReferenceRobot('tank');
  bot.armorRating = 0.9; // attempt >50% armor; raw engine damage formula still caps at 50%
  bot.guardArmorBonus = 0.5;
  const dummy = createRangedReferenceRobot('dummy');
  const match = createMatch({ seed: 1, hazard: 'none', enforceContract: false, robots: [bot, dummy] });
  const target = match.robots[0];
  const maxHp = fromQ(target.maxTotalHpQ);

  // Deal huge raw damage (999); must cap at 25% of total HP, then 50% armor -> 12.5%
  const dealt = applyDamage(match, target, toQ(999), match.robots[1], 'hull', 'test');
  const expected = maxHp * 0.25 * 0.5;
  assert.ok(Math.abs(dealt - expected) < 0.05, `expected ~${expected}, got ${dealt}`);
});

test('same robots and seed produce bit-exact replay across flat, ramp, and pit arenas', () => {
  for (const hazard of ['none', 'ramp', 'pit']) {
    const a = runMatchToEnd({
      seed: 9001,
      hazard,
      robots: [createMeleeReferenceRobot('m1'), createRangedReferenceRobot('r1')],
    });
    const b = runMatchToEnd({
      seed: 9001,
      hazard,
      robots: [createMeleeReferenceRobot('m1'), createRangedReferenceRobot('r1')],
    });
    assert.equal(a.stateHash, b.stateHash, `hash mismatch for ${hazard}`);
    assert.equal(a.ticks, b.ticks);
    assert.equal(a.winnerId, b.winnerId);
    assert.equal(a.resultType, b.resultType);
    assert.deepEqual(a.robots.map((r) => r.position), b.robots.map((r) => r.position));
    assert.deepEqual(a.robots.map((r) => r.hp), b.robots.map((r) => r.hp));
  }
});

test('arena supports 2 to 6 robots with 4 primary spawn points and timeout/draw rules', () => {
  assert.ok(ARENA_SPAWN_POINTS.length >= 6);

  // 6-robot battle finishes deterministically
  const sixRobots = [];
  for (let i = 0; i < 6; i++) {
    sixRobots.push(i % 2 === 0 ? createMeleeReferenceRobot(`m_${i}`) : createRangedReferenceRobot(`r_${i}`));
  }
  const sixA = runMatchToEnd({ seed: 55, hazard: 'ramp', robots: sixRobots });
  const sixRobots2 = [];
  for (let i = 0; i < 6; i++) {
    sixRobots2.push(i % 2 === 0 ? createMeleeReferenceRobot(`m_${i}`) : createRangedReferenceRobot(`r_${i}`));
  }
  const sixB = runMatchToEnd({ seed: 55, hazard: 'ramp', robots: sixRobots2 });
  assert.equal(sixA.stateHash, sixB.stateHash);
  assert.equal(sixA.robots.length, 6);

  // Equal HP passive robots time out at 90s as a draw
  const p1 = createMeleeReferenceRobot('idle_1');
  const p2 = createMeleeReferenceRobot('idle_2');
  p1.aiUpdate = () => ({ drive: 0, turn: 0, weapon: false, guard: false });
  p2.aiUpdate = () => ({ drive: 0, turn: 0, weapon: false, guard: false });
  const drawRes = runMatchToEnd({ seed: 1, hazard: 'none', robots: [p1, p2] });
  assert.equal(drawRes.ticks, MATCH_MAX_TICKS);
  assert.equal(drawRes.durationS, 90);
  assert.equal(drawRes.resultType, 'draw');
  assert.equal(drawRes.winnerId, null);

  // Pit hazard KOs a robot that drives straight into the center
  const pitWalker = createMeleeReferenceRobot('pit_walker');
  pitWalker.aiUpdate = () => ({ drive: 1, turn: 0, weapon: false, guard: false });
  const watcher = createRangedReferenceRobot('watcher');
  watcher.aiUpdate = () => ({ drive: 0, turn: 0, weapon: false, guard: false });
  const pitRes = runMatchToEnd({ seed: 1, hazard: 'pit', robots: [pitWalker, watcher] });
  assert.equal(pitRes.resultType, 'ko');
  assert.equal(pitRes.robots[0].koReason, 'pit_fall');
  assert.equal(pitRes.winnerId, 'watcher_1');
});
