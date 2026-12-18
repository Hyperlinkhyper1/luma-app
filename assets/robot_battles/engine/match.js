import {
  Q_ONE,
  Q_EPS,
  Q_PI,
  Q_TWO_PI,
  toQ,
  fromQ,
  qMul,
  qDiv,
  qDivInt,
  qAbs,
  qMin,
  qMax,
  qClamp,
  qSin,
  qCos,
  qAtan2,
  v3,
  v3Add,
  v3Sub,
  v3Scale,
  v3Dot,
  v3Cross,
  v3Len,
  v3Norm,
  v3ToFloat,
  v3FromFloat,
  quatFromAxisAngle,
  quatFromEulerXYZ,
  quatMul,
  quatRotateVec,
  createRng,
} from './fixed_math.js';
import {
  TICK_HZ,
  ARENA_HALF_M,
  ARENA_SPAWN_POINTS,
  PIT_KILL_Y_Q,
  createPhysicsWorld,
  createBody,
  createPart,
  createJoint,
  addBody,
  addJoint,
  stepPhysics,
  raycastWorld,
} from './physics.js';
import { validateRobotContract } from './contract.js';
import { AI_THINK_BUDGET_MS } from './ai_sandbox.js';

export const MATCH_TIME_LIMIT_S = 90;
export const MATCH_MAX_TICKS = MATCH_TIME_LIMIT_S * TICK_HZ; // 5400

export const MAX_ENERGY = 1000;
export const MAX_MASS_KG = 40;
export const MAX_BOUND_M = 1.5;
export const MAX_PARTS = 40;
export const MAX_TRIANGLES = 20000;
export const MAX_WEAPON_RANGE_M = 3.0;
export const MAX_WEAPON_DAMAGE = 30;
export const MIN_WEAPON_COOLDOWN_S = 0.5;
export const MAX_ARMOR_RATING = 0.5;
export const MAX_HIT_HP_FRACTION = 0.25;

// Energy costs (per tick or per action) in fixed units out of 1000
const ENERGY_MOTOR_SCALE = 0.018; // scaled by drive/turn + joint load per tick
const ENERGY_GUARD_PER_TICK = 0.08;
const ENERGY_WEAPON_BASE = 14;

function clampFinite(v, min, max, fallback = 0) {
  if (typeof v !== 'number' || !Number.isFinite(v)) return fallback;
  if (v < min) return min;
  if (v > max) return max;
  return v;
}

export function createMatch(config) {
  const seed = (config.seed ?? 1337) | 0;
  const rng = createRng(seed);
  const hazard = config.hazard === 'ramp' || config.hazard === 'pit' ? config.hazard : 'none';
  const world = createPhysicsWorld({ hazard });

  const specs = config.robots ?? [];
  if (specs.length < 2 || specs.length > 6) {
    throw new Error(`Match requires 2 to 6 robots (got ${specs.length}).`);
  }

  const robots = [];
  const projectiles = [];
  const hitEvents = [];
  const logs = [];

  for (let i = 0; i < specs.length; i++) {
    const spec = specs[i];
    const spawn = ARENA_SPAWN_POINTS[i];
    const check = config.enforceContract === false
      ? { valid: true, violations: [], metrics: {} }
      : validateRobotContract(spec, { glbMetrics: spec.glbMetrics });
    const robot = spawnRobot(world, spec, i, spawn, check);
    robots.push(robot);
    if (!check.valid) {
      logs.push({
        tick: 0,
        type: 'disqualified',
        robotId: robot.id,
        reasons: check.violations,
      });
    }
  }

  return {
    seed,
    rng,
    hazard,
    world,
    robots,
    projectiles,
    hitEvents,
    logs,
    tick: 0,
    finished: false,
    winnerId: null, // robot id or null if draw
    resultType: 'running', // 'running' | 'ko' | 'timeout' | 'draw' | 'disqualification'
    stateHash: 0x811c9dc5,
  };
}

function spawnRobot(world, spec, index, spawn, contractCheck = { valid: true, violations: [] }) {
  const robotId = spec.instanceId ?? `${spec.id ?? 'robot'}_${index}`;
  const disqualified = !contractCheck.valid;
  const disqualifyReason = disqualified ? contractCheck.violations.join('; ') : null;
  const spawnYawQ = toQ(spawn.yaw);
  const spawnQuat = quatFromAxisAngle([0, Q_ONE, 0], spawnYawQ);
  const spawnOrigin = v3FromFloat(spawn.x, spawn.y, spawn.z);

  const rawBodies = spec.bodies && spec.bodies.length > 0
    ? spec.bodies
    : [{ id: 'chassis', mass: spec.mass ?? 24, pos: [0, 0.3, 0] }];

  const partsByBody = new Map();
  for (const b of rawBodies) partsByBody.set(b.id, []);

  const allParts = [];
  const rawParts = spec.parts ?? [];
  for (let pIdx = 0; pIdx < rawParts.length; pIdx++) {
    const rp = rawParts[pIdx];
    const bodyKey = partsByBody.has(rp.bodyId) ? rp.bodyId : rawBodies[0].id;
    const size = rp.size ?? [0.4, 0.2, 0.4];
    const hx = Math.max(0.03, size[0] * 0.5);
    const hy = Math.max(0.03, size[1] * 0.5);
    const hz = Math.max(0.03, size[2] * 0.5);
    const hp = Math.max(5, rp.hp ?? 25);
    const part = createPart({
      id: rp.id ?? `part_${pIdx}`,
      robotId,
      bodyId: `${robotId}:${bodyKey}`,
      shape: rp.shape ?? 'box',
      role: rp.role ?? 'chassis',
      halfExtentsQ: [toQ(hx), toQ(hy), toQ(hz)],
      radiusQ: rp.radius ? toQ(rp.radius) : toQ(Math.max(hx, hy, hz)),
      localPosQ: v3FromFloat(...(rp.offset ?? [0, 0, 0])),
      localQuatQ: rp.rot
        ? quatFromEulerXYZ(toQ(rp.rot[0]), toQ(rp.rot[1]), toQ(rp.rot[2]))
        : undefined,
      massQ: toQ(rp.mass ?? 1),
      hpQ: toQ(hp),
      maxHpQ: toQ(hp),
      isWeapon: Boolean(rp.isWeapon || rp.role === 'weapon'),
      color: rp.color ?? spec.color ?? '#4f8ef7',
      triangles: rp.triangles ?? 12,
    });
    partsByBody.get(bodyKey).push(part);
    allParts.push(part);
  }

  // Compute lowest Y across root parts so the robot rests cleanly at y = 0
  let minY = 0;
  if (rawParts.length > 0) {
    minY = Infinity;
    for (const rp of rawParts) {
      if ((rp.bodyId ?? rawBodies[0].id) !== rawBodies[0].id) continue;
      const offY = (rp.offset?.[1] ?? 0) - (rp.size?.[1] ?? 0.2) * 0.5;
      if (offY < minY) minY = offY;
    }
    if (!Number.isFinite(minY)) minY = -0.2;
  }
  const baseLiftY = Math.max(0.05, (rawBodies[0].pos?.[1] ?? 0.3) - Math.min(0, minY + (rawBodies[0].pos?.[1] ?? 0.3)));
  void baseLiftY;

  const bodies = [];
  const bodyMap = new Map();
  for (let bIdx = 0; bIdx < rawBodies.length; bIdx++) {
    const rb = rawBodies[bIdx];
    const localPos = v3FromFloat(...(rb.pos ?? [0, 0.3, 0]));
    const worldPos = v3Add(spawnOrigin, quatRotateVec(spawnQuat, localPos));
    const localQuat = rb.rot
      ? quatFromEulerXYZ(toQ(rb.rot[0]), toQ(rb.rot[1]), toQ(rb.rot[2]))
      : [0, 0, 0, Q_ONE];
    const bParts = partsByBody.get(rb.id) ?? [];
    const massKg = rb.mass ?? bParts.reduce((s, p) => s + fromQ(p.massQ), 0);
    const body = createBody({
      id: `${robotId}:${rb.id}`,
      robotId,
      massQ: toQ(Math.max(0.5, massKg)),
      pos: worldPos,
      quat: quatMul(spawnQuat, localQuat),
      frictionQ: toQ(rb.friction ?? 0.12),
      restitutionQ: toQ(rb.restitution ?? 0.08),
      parts: bParts,
    });
    if (!disqualified) addBody(world, body);
    bodies.push(body);
    bodyMap.set(rb.id, body);
  }

  const joints = [];
  for (let jIdx = 0; jIdx < (spec.joints ?? []).length; jIdx++) {
    const rj = spec.joints[jIdx];
    const bodyA = bodyMap.get(rj.bodyA ?? rawBodies[0].id);
    const bodyB = bodyMap.get(rj.bodyB);
    if (!bodyA || !bodyB) continue;
    const joint = createJoint({
      id: `${robotId}:${rj.id ?? `joint_${jIdx}`}`,
      robotId,
      type: rj.type ?? 'hinge',
      bodyAId: bodyA.id,
      bodyBId: bodyB.id,
      anchorAQ: v3FromFloat(...(rj.anchorA ?? [0, 0, 0])),
      anchorBQ: v3FromFloat(...(rj.anchorB ?? [0, 0, 0])),
      axisAQ: v3FromFloat(...(rj.axis ?? rj.axisA ?? [0, 1, 0])),
      axisBQ: v3FromFloat(...(rj.axisB ?? rj.axis ?? [0, 1, 0])),
      minLimitQ: rj.limits ? toQ(rj.limits[0]) : null,
      maxLimitQ: rj.limits ? toQ(rj.limits[1]) : null,
      maxTorqueQ: toQ(Math.max(0, rj.maxTorque ?? 35)),
    });
    if (!disqualified) addJoint(world, joint);
    joints.push(joint);
  }

  const maxTotalHpQ = allParts.reduce((s, p) => s + p.maxHpQ, 0);
  const wSpec = spec.weapon ?? { type: 'melee', range: 1.8, damage: 20, cooldown: 0.8 };
  const weapon = {
    type: wSpec.type === 'ranged' ? 'ranged' : 'melee',
    rangeQ: toQ(clampFinite(wSpec.range, 0.3, MAX_WEAPON_RANGE_M, 1.8)),
    damageQ: toQ(clampFinite(wSpec.damage, 1, MAX_WEAPON_DAMAGE, 18)),
    cooldownTicks: Math.max(
      Math.round(MIN_WEAPON_COOLDOWN_S * TICK_HZ),
      Math.round(clampFinite(wSpec.cooldown, MIN_WEAPON_COOLDOWN_S, 10, 0.8) * TICK_HZ),
    ),
    energyCostQ: toQ(clampFinite(wSpec.energyCost, 4, 80, ENERGY_WEAPON_BASE)),
    partId: wSpec.partId ?? allParts.find((p) => p.isWeapon)?.id ?? allParts[0]?.id ?? null,
    arcCosQ: toQ(wSpec.arcCos ?? 0.35),
    cooldownRemaining: 0,
  };

  // Armor rating fixed for the whole match, capped at 50%.
  const baseArmor = clampFinite(spec.armorRating ?? 0, 0, MAX_ARMOR_RATING, 0);
  const guardBonus = clampFinite(spec.guardArmorBonus ?? 0.2, 0, MAX_ARMOR_RATING, 0.2);

  return {
    id: robotId,
    name: spec.name ?? robotId,
    color: spec.color ?? '#4f8ef7',
    spawnIndex: index,
    rootBody: bodies[0],
    bodies,
    bodyMap,
    joints,
    parts: allParts,
    weapon,
    armorRatingQ: toQ(baseArmor),
    guardBonusQ: toQ(guardBonus),
    maxTotalHpQ,
    energyQ: toQ(MAX_ENERGY),
    maxEnergyQ: toQ(MAX_ENERGY),
    alive: !disqualified,
    koTick: disqualified ? 0 : null,
    koReason: disqualified ? 'disqualified' : null,
    disqualified,
    disqualifyReason,
    guarding: false,
    activeClip: 'idle',
    clipTimeTicks: 0,
    swingTimerTicks: 0,
    animations: spec.animations ?? {},
    aiUpdate: spec.aiUpdate ?? (() => ({ drive: 0, turn: 0, weapon: false, guard: false })),
    aiSandbox: spec.aiSandbox ?? null,
    aiBudgetMs: spec.aiBudgetMs ?? AI_THINK_BUDGET_MS,
    maxSpeedQ: toQ(clampFinite(spec.driveSpeed, 0.5, 6.5, 3.8)),
    driveForceQ: toQ(clampFinite(spec.driveTorque, 5, 180, 95)),
    turnRateQ: toQ(clampFinite(spec.turnRate, 0.5, 5.0, 2.8)),
    lastCmd: { drive: 0, turn: 0, weapon: false, guard: false },
    stats: {
      damageDealt: 0,
      damageTaken: 0,
      hitsLanded: 0,
      weaponsFired: 0,
      energySpent: 0,
      overtimeTicks: 0,
      clipsPlayed: new Set(),
      sensorCalls: 0,
    },
  };
}

function robotTotalHpQ(robot) {
  let sum = 0;
  for (const p of robot.parts) {
    if (!p.destroyed && p.hpQ > 0) sum += p.hpQ;
  }
  return sum;
}

function robotForwardQ(robot) {
  return v3Norm(quatRotateVec(robot.rootBody.quat, [0, 0, Q_ONE]));
}

function buildSensors(match, robot) {
  const world = match.world;
  const originQ = v3Add(robot.rootBody.pos, [0, toQ(0.25), 0]);
  const forwardQ = robotForwardQ(robot);

  return {
    raycast(dir) {
      robot.stats.sensorCalls++;
      let dx = 0, dy = 0, dz = 1;
      if (Array.isArray(dir) && dir.length >= 3) {
        dx = Number(dir[0]) || 0;
        dy = Number(dir[1]) || 0;
        dz = Number(dir[2]) || 0;
      } else if (dir && typeof dir === 'object') {
        dx = Number(dir.x) || 0;
        dy = Number(dir.y) || 0;
        dz = Number(dir.z) || 0;
      }
      const dirQ = v3FromFloat(dx, dy, dz);
      const res = raycastWorld(world, originQ, dirQ, robot.id, toQ(30));
      return {
        hit: res.hit,
        distance: fromQ(res.distanceQ),
        point: v3ToFloat(res.pointQ),
        normal: v3ToFloat(res.normalQ),
        kind: res.kind,
        robotId: res.robotId,
        partId: res.partId,
      };
    },
    nearestRobot() {
      robot.stats.sensorCalls++;
      let best = null;
      let bestDistQ = 0x7fffffff;
      for (const other of match.robots) {
        if (!other.alive || other.id === robot.id) continue;
        const diff = v3Sub(other.rootBody.pos, robot.rootBody.pos);
        const distQ = v3Len(diff);
        if (distQ < bestDistQ) {
          bestDistQ = distQ;
          const dirQ = distQ > Q_EPS ? v3Norm(diff) : [0, 0, Q_ONE];
          best = {
            found: true,
            id: other.id,
            position: v3ToFloat(other.rootBody.pos),
            direction: v3ToFloat(dirQ),
            distance: fromQ(distQ),
            hp: fromQ(robotTotalHpQ(other)),
            maxHp: fromQ(other.maxTotalHpQ),
          };
        }
      }
      return (
        best ?? {
          found: false,
          id: null,
          position: [0, 0, 0],
          direction: [0, 0, 0],
          distance: Infinity,
          hp: 0,
          maxHp: 0,
        }
      );
    },
    ownHP() {
      robot.stats.sensorCalls++;
      const parts = {};
      for (const p of robot.parts) {
        parts[p.id] = {
          hp: fromQ(p.hpQ),
          maxHp: fromQ(p.maxHpQ),
          destroyed: p.destroyed,
        };
      }
      const totalQ = robotTotalHpQ(robot);
      return {
        current: fromQ(totalQ),
        max: fromQ(robot.maxTotalHpQ),
        ratio: robot.maxTotalHpQ > 0 ? fromQ(qDiv(totalQ, robot.maxTotalHpQ)) : 0,
        parts,
      };
    },
    ownEnergy() {
      robot.stats.sensorCalls++;
      return {
        current: fromQ(robot.energyQ),
        max: fromQ(robot.maxEnergyQ),
        ratio: robot.maxEnergyQ > 0 ? fromQ(qDiv(robot.energyQ, robot.maxEnergyQ)) : 0,
      };
    },
    contacts() {
      robot.stats.sensorCalls++;
      const out = [];
      for (const c of world.contacts) {
        if (c.bodyA.robotId === robot.id) {
          out.push({
            partId: c.partA?.id ?? null,
            otherKind: c.otherKind,
            otherRobotId: c.bodyB?.robotId ?? null,
            otherPartId: c.partB?.id ?? null,
            point: v3ToFloat(c.pointQ),
            normal: v3ToFloat(c.normalQ),
            impulse: fromQ(c.jnSum),
          });
        } else if (c.bodyB && c.bodyB.robotId === robot.id) {
          out.push({
            partId: c.partB?.id ?? null,
            otherKind: c.otherKind,
            otherRobotId: c.bodyA?.robotId ?? null,
            otherPartId: c.partA?.id ?? null,
            point: v3ToFloat(c.pointQ),
            normal: v3ToFloat(v3Scale(c.normalQ, -Q_ONE)),
            impulse: fromQ(c.jnSum),
          });
        }
      }
      return out;
    },
    ownPosition() {
      return v3ToFloat(robot.rootBody.pos);
    },
    ownForward() {
      return v3ToFloat(forwardQ);
    },
    ownVelocity() {
      return v3ToFloat(robot.rootBody.vel);
    },
    time() {
      return match.tick / TICK_HZ;
    },
    tick() {
      return match.tick;
    },
    arenaBounds() {
      return { halfSize: ARENA_HALF_M, hazard: match.hazard };
    },
  };
}

// Plain-JSON observable sensor snapshot for sandboxed iframe / VM execution.
// Contains zero private state of other robots (no other robot's energy, AI, or cooldowns).
export function buildSensorSnapshot(match, robot) {
  const sensors = buildSensors(match, robot);
  const origin = v3ToFloat(v3Add(robot.rootBody.pos, [0, toQ(0.25), 0]));
  const colliders = [];
  for (const other of match.robots) {
    if (!other.alive || other.id === robot.id) continue;
    for (const p of other.parts) {
      if (p.destroyed) continue;
      colliders.push({
        robotId: other.id,
        partId: p.id,
        pos: v3ToFloat(p.worldPosQ),
        r: fromQ(p.boundRadiusQ),
      });
    }
  }
  const prevCalls = robot.stats.sensorCalls;
  const snap = {
    origin,
    halfSize: ARENA_HALF_M,
    hazard: match.hazard,
    colliders,
    nearestRobot: sensors.nearestRobot(),
    ownHP: sensors.ownHP(),
    ownEnergy: sensors.ownEnergy(),
    contacts: sensors.contacts(),
    ownPosition: sensors.ownPosition(),
    ownForward: sensors.ownForward(),
    ownVelocity: sensors.ownVelocity(),
    time: sensors.time(),
    tick: sensors.tick(),
    arenaBounds: sensors.arenaBounds(),
  };
  robot.stats.sensorCalls = prevCalls;
  return snap;
}

function applyRobotDrive(robot, driveQ, turnQ) {
  const body = robot.rootBody;
  if (!body.grounded && body.pos[1] > toQ(0.6)) return;
  if (robot.energyQ <= 0) return;

  const fwd = robotForwardQ(robot);
  const horizFwd = v3Norm([fwd[0], 0, fwd[2]]);
  const targetSpeed = qMul(robot.maxSpeedQ, driveQ);
  const desiredVelX = qMul(horizFwd[0], targetSpeed);
  const desiredVelZ = qMul(horizFwd[2], targetSpeed);

  const errX = desiredVelX - body.vel[0];
  const errZ = desiredVelZ - body.vel[2];
  const maxForce = qMul(robot.driveForceQ, toQ(2.4));
  body.force[0] += qClamp(qMul(errX, toQ(140)), -maxForce, maxForce);
  body.force[2] += qClamp(qMul(errZ, toQ(140)), -maxForce, maxForce);

  // Yaw torque limit
  const targetYawVel = qMul(robot.turnRateQ, turnQ);
  const errYaw = targetYawVel - body.angVel[1];
  const maxYawTorque = qMul(robot.driveForceQ, toQ(0.85));
  body.torque[1] += qClamp(qMul(errYaw, toQ(36)), -maxYawTorque, maxYawTorque);

  // Upright stabilizer torque so top-heavy articulated robots don't flip over easily
  const upWorld = quatRotateVec(body.quat, [0, Q_ONE, 0]);
  const tiltAxis = v3Cross(upWorld, [0, Q_ONE, 0]);
  body.torque[0] += qMul(tiltAxis[0], toQ(38)) - qMul(body.angVel[0], toQ(4));
  body.torque[2] += qMul(tiltAxis[2], toQ(38)) - qMul(body.angVel[2], toQ(4));

  const effort = qAbs(driveQ) + qAbs(turnQ);
  if (effort > Q_EPS) {
    spendEnergyQ(robot, qMul(effort, toQ(ENERGY_MOTOR_SCALE)));
  }
}

function spendEnergyQ(robot, amountQ) {
  const spent = qMin(robot.energyQ, qMax(0, amountQ));
  robot.energyQ -= spent;
  robot.stats.energySpent += fromQ(spent);
  return spent;
}

function updateAnimation(robot) {
  let desiredClip = 'idle';
  if (robot.swingTimerTicks > 0) {
    desiredClip = robot.animations.swing ? 'swing' : (robot.animations.fire ? 'fire' : 'idle');
    robot.swingTimerTicks--;
  } else if (robot.guarding && robot.animations.guard) {
    desiredClip = 'guard';
  } else if ((qAbs(robot.lastCmd.drive) > Q_EPS || qAbs(robot.lastCmd.turn) > Q_EPS) && robot.animations.walk) {
    desiredClip = 'walk';
  }

  if (desiredClip !== robot.activeClip) {
    robot.activeClip = desiredClip;
    robot.clipTimeTicks = 0;
  } else {
    robot.clipTimeTicks++;
  }
  robot.stats.clipsPlayed.add(robot.activeClip);

  const clip = robot.animations[robot.activeClip];
  // Reset joint targets when no clip track overrides them
  for (const j of robot.joints) {
    j.targetPosQ = null;
    j.targetVelQ = 0;
  }
  if (!clip || !Array.isArray(clip.tracks)) return;

  const durationTicks = Math.max(1, Math.round((clip.duration ?? 0.6) * TICK_HZ));
  const loop = clip.loop !== false;
  const localTick = loop ? (robot.clipTimeTicks % durationTicks) : Math.min(robot.clipTimeTicks, durationTicks);
  const tNormQ = qDiv(toQ(localTick), toQ(durationTicks));

  for (const track of clip.tracks) {
    const joint = robot.joints.find((j) => j.id.endsWith(`:${track.joint}`) || j.id === track.joint);
    if (!joint) continue;
    if (track.mode === 'spin') {
      const speedQ = toQ((track.speed ?? 6) * (fromQ(robot.lastCmd.drive) || 1));
      joint.targetVelQ = speedQ;
      continue;
    }
    const keys = track.keyframes;
    if (!Array.isArray(keys) || keys.length === 0) continue;
    // Sample piecewise-linear keyframe in Q16.16
    let k0 = keys[0];
    let k1 = keys[keys.length - 1];
    for (let i = 0; i < keys.length - 1; i++) {
      const t0 = toQ(keys[i].t);
      const t1 = toQ(keys[i + 1].t);
      if (tNormQ >= t0 && tNormQ <= t1) {
        k0 = keys[i];
        k1 = keys[i + 1];
        break;
      }
    }
    const t0Q = toQ(k0.t);
    const t1Q = toQ(k1.t);
    const v0Q = toQ(k0.value);
    const v1Q = toQ(k1.value);
    const span = t1Q - t0Q;
    const alpha = span > Q_EPS ? qClamp(qDiv(tNormQ - t0Q, span), 0, Q_ONE) : 0;
    joint.targetPosQ = v0Q + qMul(v1Q - v0Q, alpha);
  }
}

export function applyDamage(match, target, rawDamageQ, attacker, hitPartId = null, source = 'weapon') {
  if (!target.alive || rawDamageQ <= 0) return 0;

  // Damage per hit capped at 25% of target total max HP.
  const hitCapQ = qMul(target.maxTotalHpQ, toQ(MAX_HIT_HP_FRACTION));
  const cappedQ = qMin(rawDamageQ, hitCapQ);

  // Armor reduces damage by up to 50% and never more; draws energy when absorbing hits.
  let effectiveArmorQ = 0;
  if (target.energyQ > 0) {
    effectiveArmorQ = target.armorRatingQ;
    if (target.guarding) {
      effectiveArmorQ = qMin(toQ(MAX_ARMOR_RATING), effectiveArmorQ + target.guardBonusQ);
    }
    effectiveArmorQ = qClamp(effectiveArmorQ, 0, toQ(MAX_ARMOR_RATING));
  }
  const multQ = Q_ONE - effectiveArmorQ;
  const finalDamageQ = qMax(toQ(0.5), qMul(cappedQ, multQ));
  const blockedQ = qMax(0, cappedQ - finalDamageQ);
  if (blockedQ > 0 && target.energyQ > 0) {
    spendEnergyQ(target, qMul(blockedQ, toQ(0.4)));
  }

  let part = hitPartId ? target.parts.find((p) => p.id === hitPartId && !p.destroyed) : null;
  if (!part) {
    part = target.parts.find((p) => p.role !== 'chassis' && !p.destroyed)
      ?? target.parts.find((p) => !p.destroyed)
      ?? target.parts[0];
  }
  if (!part) return 0;

  let remainingDmgQ = finalDamageQ;
  let guardIter = 0;
  while (remainingDmgQ > 0 && guardIter++ < target.parts.length + 2) {
    if (!part || part.destroyed) {
      part = target.parts.find((p) => !p.destroyed);
      if (!part) break;
    }
    const prevHp = part.hpQ;
    const takeQ = qMin(prevHp, remainingDmgQ);
    part.hpQ = prevHp - takeQ;
    remainingDmgQ -= takeQ;
    if (part.hpQ <= 0) {
      part.destroyed = true;
    }
  }

  target.stats.damageTaken += fromQ(finalDamageQ);
  if (attacker) {
    attacker.stats.damageDealt += fromQ(finalDamageQ);
    attacker.stats.hitsLanded++;
  }
  match.hitEvents.push({
    tick: match.tick,
    attackerId: attacker?.id ?? null,
    targetId: target.id,
    partId: part?.id ?? null,
    damage: fromQ(finalDamageQ),
    pos: v3ToFloat(part ? part.worldPosQ : target.rootBody.pos),
    source,
  });

  // Check knockout: total HP reaches 0
  const remainingHpQ = robotTotalHpQ(target);
  if (remainingHpQ <= 0) {
    knockOutRobot(match, target, 'hp_zero');
  }
  return fromQ(finalDamageQ);
}

function knockOutRobot(match, robot, reason) {
  if (!robot.alive) return;
  robot.alive = false;
  robot.koTick = match.tick;
  robot.koReason = reason;
  match.logs.push({ tick: match.tick, type: 'ko', robotId: robot.id, reason });
}

function fireWeapon(match, robot) {
  const w = robot.weapon;
  if (w.cooldownRemaining > 0) return false;
  if (robot.energyQ < w.energyCostQ) return false;

  spendEnergyQ(robot, w.energyCostQ);
  w.cooldownRemaining = w.cooldownTicks;
  robot.swingTimerTicks = Math.min(24, w.cooldownTicks);
  robot.stats.weaponsFired++;

  const wPart = robot.parts.find((p) => p.id === w.partId && !p.destroyed) ?? robot.parts[0];
  const originQ = wPart ? [...wPart.worldPosQ] : v3Add(robot.rootBody.pos, [0, toQ(0.35), 0]);
  const aimDir = w.type === 'melee'
    ? robotForwardQ(robot)
    : (wPart
        ? v3Norm(quatRotateVec(wPart.worldQuatQ, [0, 0, Q_ONE]))
        : robotForwardQ(robot));

  if (w.type === 'melee') {
    // Check nearest opponent part within melee range and front arc
    for (const target of match.robots) {
      if (!target.alive || target.id === robot.id) continue;
      let closestPart = null;
      let closestDistQ = w.rangeQ + Q_EPS;
      for (const tp of target.parts) {
        if (tp.destroyed) continue;
        const delta = v3Sub(tp.worldPosQ, originQ);
        const distQ = v3Len(delta);
        if (distQ <= w.rangeQ) {
          const dir = distQ > Q_EPS ? v3Norm(delta) : aimDir;
          if (v3Dot(dir, aimDir) >= w.arcCosQ && distQ < closestDistQ) {
            closestDistQ = distQ;
            closestPart = tp;
          }
        }
      }
      if (closestPart) {
        applyDamage(match, target, w.damageQ, robot, closestPart.id, 'melee');
        const pushDir = v3Norm(v3Sub(target.rootBody.pos, robot.rootBody.pos));
        target.rootBody.vel[0] += qMul(pushDir[0], toQ(2.4));
        target.rootBody.vel[1] += toQ(0.8);
        target.rootBody.vel[2] += qMul(pushDir[2], toQ(2.4));
      }
    }
  } else {
    // Ranged projectile bolt traveling up to weapon.rangeQ (max 3 m)
    match.projectiles.push({
      id: `proj_${match.tick}_${robot.id}`,
      ownerId: robot.id,
      posQ: v3Add(originQ, v3Scale(aimDir, toQ(0.25))),
      dirQ: aimDir,
      speedQ: toQ(14),
      distanceTraveledQ: 0,
      maxRangeQ: w.rangeQ,
      damageQ: w.damageQ,
      color: robot.color,
    });
  }
  return true;
}

function stepProjectiles(match) {
  const next = [];
  for (const proj of match.projectiles) {
    const stepDistQ = qDivInt(proj.speedQ, TICK_HZ);
    const remainingQ = proj.maxRangeQ - proj.distanceTraveledQ;
    const travelQ = qMin(stepDistQ, remainingQ);
    if (travelQ <= 0) continue;

    const hit = raycastWorld(match.world, proj.posQ, proj.dirQ, proj.ownerId, travelQ);
    if (hit.hit) {
      if (hit.kind === 'robot' && hit.robotId) {
        const attacker = match.robots.find((r) => r.id === proj.ownerId) ?? null;
        const target = match.robots.find((r) => r.id === hit.robotId);
        if (target && target.alive) {
          applyDamage(match, target, proj.damageQ, attacker, hit.partId, 'ranged');
        }
      }
      continue;
    }

    proj.posQ = v3Add(proj.posQ, v3Scale(proj.dirQ, travelQ));
    proj.distanceTraveledQ += travelQ;
    if (proj.distanceTraveledQ < proj.maxRangeQ - Q_EPS) {
      next.push(proj);
    }
  }
  match.projectiles = next;
}

function updateStateHash(match) {
  let h = match.stateHash >>> 0;
  function mix(v) {
    h ^= v >>> 0;
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  mix(match.tick);
  for (const r of match.robots) {
    mix(r.alive ? 1 : 0);
    mix(r.energyQ);
    mix(r.rootBody.pos[0]);
    mix(r.rootBody.pos[1]);
    mix(r.rootBody.pos[2]);
    mix(r.rootBody.quat[0]);
    mix(r.rootBody.quat[1]);
    mix(r.rootBody.quat[2]);
    mix(r.rootBody.quat[3]);
    for (const p of r.parts) mix(p.hpQ);
  }
  match.stateHash = h >>> 0;
}

export function stepMatch(match, commandOverrides = null) {
  if (match.finished) return match;

  match.hitEvents = [];

  for (const robot of match.robots) {
    if (!robot.alive) continue;
    if (robot.weapon.cooldownRemaining > 0) robot.weapon.cooldownRemaining--;

    let cmd;
    if (commandOverrides && commandOverrides.has(robot.id)) {
      cmd = commandOverrides.get(robot.id);
    } else if (robot.aiSandbox) {
      const snap = buildSensorSnapshot(match, robot);
      const res = robot.aiSandbox.runTick(snap);
      robot.stats.sensorCalls += res.sensorCalls ?? 0;
      if (res.timedOut) {
        robot.stats.overtimeTicks++;
        match.logs.push({
          tick: match.tick,
          type: 'ai_timeout',
          robotId: robot.id,
          elapsedMs: res.elapsedMs,
        });
        cmd = { drive: 0, turn: 0, weapon: false, guard: false };
      } else {
        cmd = res.cmd;
      }
    } else {
      const sensors = buildSensors(match, robot);
      const t0 = performance.now();
      try {
        cmd = robot.aiUpdate(sensors);
      } catch (_) {
        cmd = { drive: 0, turn: 0, weapon: false, guard: false };
      }
      const elapsedMs = performance.now() - t0;
      if (elapsedMs > robot.aiBudgetMs) {
        robot.stats.overtimeTicks++;
        match.logs.push({
          tick: match.tick,
          type: 'ai_timeout',
          robotId: robot.id,
          elapsedMs,
        });
        cmd = { drive: 0, turn: 0, weapon: false, guard: false };
      }
    }

    const drive = clampFinite(cmd?.drive, -1, 1, 0);
    const turn = clampFinite(cmd?.turn, -1, 1, 0);
    const weapon = Boolean(cmd?.weapon);
    const guard = Boolean(cmd?.guard);

    robot.lastCmd = {
      drive: toQ(drive),
      turn: toQ(turn),
      weapon,
      guard,
    };

    robot.guarding = guard && robot.energyQ > toQ(1);
    if (robot.guarding) {
      spendEnergyQ(robot, toQ(ENERGY_GUARD_PER_TICK));
    }

    applyRobotDrive(robot, robot.lastCmd.drive, robot.lastCmd.turn);
    updateAnimation(robot);

    if (weapon && !robot.guarding) {
      fireWeapon(match, robot);
    }
  }

  stepPhysics(match.world);
  stepProjectiles(match);

  // Check pit falls & out-of-bounds
  for (const robot of match.robots) {
    if (!robot.alive) continue;
    if (robot.rootBody.pos[1] < PIT_KILL_Y_Q) {
      for (const p of robot.parts) {
        p.hpQ = 0;
        p.destroyed = true;
      }
      knockOutRobot(match, robot, 'pit_fall');
    }
  }

  match.tick++;
  updateStateHash(match);

  const aliveRobots = match.robots.filter((r) => r.alive);
  if (aliveRobots.length <= 1) {
    match.finished = true;
    const anyDisqualified = match.robots.some((r) => r.disqualified);
    if (aliveRobots.length === 1) {
      match.winnerId = aliveRobots[0].id;
      match.resultType = anyDisqualified && match.tick === 1 ? 'disqualification' : 'ko';
    } else {
      match.winnerId = null;
      match.resultType = anyDisqualified ? 'disqualification' : 'draw';
    }
  } else if (match.tick >= MATCH_MAX_TICKS) {
    match.finished = true;
    let bestHp = -1;
    let leaders = [];
    for (const r of aliveRobots) {
      const hp = robotTotalHpQ(r);
      if (hp > bestHp) {
        bestHp = hp;
        leaders = [r];
      } else if (hp === bestHp) {
        leaders.push(r);
      }
    }
    if (leaders.length === 1) {
      match.winnerId = leaders[0].id;
      match.resultType = 'timeout';
    } else {
      match.winnerId = null;
      match.resultType = 'draw';
    }
  }

  return match;
}

export function runMatchToEnd(config) {
  const match = createMatch(config);
  while (!match.finished) {
    stepMatch(match);
  }
  return summarizeMatch(match);
}

export function summarizeMatch(match) {
  return {
    seed: match.seed,
    hazard: match.hazard,
    ticks: match.tick,
    durationS: match.tick / TICK_HZ,
    finished: match.finished,
    resultType: match.resultType,
    winnerId: match.winnerId,
    stateHash: match.stateHash,
    robots: match.robots.map((r) => ({
      id: r.id,
      name: r.name,
      alive: r.alive,
      hp: fromQ(robotTotalHpQ(r)),
      maxHp: fromQ(r.maxTotalHpQ),
      energy: fromQ(r.energyQ),
      disqualified: r.disqualified,
      disqualifyReason: r.disqualifyReason,
      koTick: r.koTick,
      koReason: r.koReason,
      position: v3ToFloat(r.rootBody.pos),
      damageDealt: r.stats.damageDealt,
      damageTaken: r.stats.damageTaken,
      hitsLanded: r.stats.hitsLanded,
      weaponsFired: r.stats.weaponsFired,
      clipsPlayed: Array.from(r.stats.clipsPlayed),
    })),
  };
}
