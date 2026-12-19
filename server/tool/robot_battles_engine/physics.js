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
  qSqrt,
  qAtan2,
  v3,
  v3Add,
  v3Sub,
  v3Scale,
  v3Dot,
  v3Cross,
  v3LenSq,
  v3Len,
  v3Norm,
  qId,
  quatMul,
  quatConj,
  quatNorm,
  quatRotateVec,
  quatToMat3,
  mat3MulVec,
  mat3ScaleRotTranspose,
} from './fixed_math.js';

export const TICK_HZ = 60;
export const ARENA_HALF_M = 8;
export const ARENA_WALL_HEIGHT_M = 1.6;
export const ARENA_HALF_Q = toQ(ARENA_HALF_M);
export const ARENA_WALL_HEIGHT_Q = toQ(ARENA_WALL_HEIGHT_M);

export const RAMP_DECK_HALF_X_Q = toQ(1.8);
export const RAMP_DECK_HALF_Z_Q = toQ(1.8);
export const RAMP_END_X_Q = toQ(4.0);
export const RAMP_SLOPE_HALF_Z_Q = toQ(1.6);
export const RAMP_HEIGHT_Q = toQ(0.45);

export const PIT_HALF_Q = toQ(1.4);
export const PIT_KILL_Y_Q = toQ(-1.2);

const GRAVITY_Q = toQ(-9.81);
const SOLVER_ITERS = 10;
const SLOP_Q = toQ(0.005);
const BAUMGARTE_Q = toQ(0.24);
const JOINT_BAUMGARTE_Q = toQ(0.35);

// 4 primary spawn points + 2 extra positions for 5-6 robot matches.
export const ARENA_SPAWN_POINTS = [
  { x: -5, y: 0, z: -5, yaw: Math.atan2(5, 5) },
  { x: 5, y: 0, z: 5, yaw: Math.atan2(-5, -5) },
  { x: -5, y: 0, z: 5, yaw: Math.atan2(5, -5) },
  { x: 5, y: 0, z: -5, yaw: Math.atan2(-5, 5) },
  { x: 0, y: 0, z: -5.8, yaw: 0 },
  { x: 0, y: 0, z: 5.8, yaw: Math.PI },
];

export function createBody(opts) {
  const massQ = qMax(toQ(0.1), opts.massQ ?? toQ(10));
  const isStatic = Boolean(opts.isStatic);
  const invMassQ = isStatic ? 0 : qDiv(Q_ONE, massQ);
  const inertiaDiagQ = opts.inertiaDiagQ ?? computeDefaultInertia(massQ, opts.parts ?? []);
  const invInertiaLocalQ = isStatic
    ? [0, 0, 0]
    : [
        qDiv(Q_ONE, qMax(toQ(0.05), inertiaDiagQ[0])),
        qDiv(Q_ONE, qMax(toQ(0.05), inertiaDiagQ[1])),
        qDiv(Q_ONE, qMax(toQ(0.05), inertiaDiagQ[2])),
      ];
  return {
    id: opts.id,
    robotId: opts.robotId ?? null,
    isStatic,
    massQ,
    invMassQ,
    inertiaDiagQ,
    invInertiaLocalQ,
    invInertiaWorldQ: [0, 0, 0, 0, 0, 0, 0, 0, 0],
    pos: opts.pos ? [...opts.pos] : v3(0, 0, 0),
    quat: opts.quat ? quatNorm(opts.quat) : qId(),
    vel: opts.vel ? [...opts.vel] : v3(0, 0, 0),
    angVel: opts.angVel ? [...opts.angVel] : v3(0, 0, 0),
    force: v3(0, 0, 0),
    torque: v3(0, 0, 0),
    frictionQ: opts.frictionQ ?? toQ(0.65),
    restitutionQ: opts.restitutionQ ?? toQ(0.1),
    linearDampingQ: opts.linearDampingQ ?? toQ(0.985),
    angularDampingQ: opts.angularDampingQ ?? toQ(0.95),
    grounded: false,
    parts: opts.parts ?? [],
  };
}

function computeDefaultInertia(massQ, parts) {
  if (!parts || parts.length === 0) {
    const i = qMul(massQ, toQ(0.25));
    return [i, i, i];
  }
  let ix = 0, iy = 0, iz = 0;
  let totalPartMass = 0;
  for (const p of parts) {
    totalPartMass += qMax(toQ(0.05), p.massQ ?? toQ(1));
  }
  for (const p of parts) {
    const pm = qDiv(qMul(massQ, qMax(toQ(0.05), p.massQ ?? toQ(1))), totalPartMass);
    const hx = p.halfExtentsQ[0], hy = p.halfExtentsQ[1], hz = p.halfExtentsQ[2];
    const w2 = 4 * qMul(hx, hx);
    const h2 = 4 * qMul(hy, hy);
    const d2 = 4 * qMul(hz, hz);
    const rx = p.localPosQ[0], ry = p.localPosQ[1], rz = p.localPosQ[2];
    const rx2 = qMul(rx, rx), ry2 = qMul(ry, ry), rz2 = qMul(rz, rz);
    ix += qMul(pm, qDivInt(h2 + d2, 12) + ry2 + rz2);
    iy += qMul(pm, qDivInt(w2 + d2, 12) + rx2 + rz2);
    iz += qMul(pm, qDivInt(w2 + h2, 12) + rx2 + ry2);
  }
  return [qMax(toQ(0.08), ix), qMax(toQ(0.08), iy), qMax(toQ(0.08), iz)];
}

export function createPart(opts) {
  const halfExtentsQ = opts.halfExtentsQ ?? [toQ(0.2), toQ(0.2), toQ(0.2)];
  const rSq =
    qMul(halfExtentsQ[0], halfExtentsQ[0]) +
    qMul(halfExtentsQ[1], halfExtentsQ[1]) +
    qMul(halfExtentsQ[2], halfExtentsQ[2]);
  return {
    id: opts.id,
    robotId: opts.robotId,
    bodyId: opts.bodyId,
    shape: opts.shape ?? 'box', // box | sphere | cylinder | capsule
    role: opts.role ?? 'chassis',
    halfExtentsQ,
    radiusQ: opts.radiusQ ?? qMax(halfExtentsQ[0], qMax(halfExtentsQ[1], halfExtentsQ[2])),
    boundRadiusQ: qSqrt(rSq),
    localPosQ: opts.localPosQ ?? v3(0, 0, 0),
    localQuatQ: opts.localQuatQ ? quatNorm(opts.localQuatQ) : qId(),
    massQ: opts.massQ ?? toQ(1),
    hpQ: opts.hpQ ?? toQ(25),
    maxHpQ: opts.maxHpQ ?? (opts.hpQ ?? toQ(25)),
    destroyed: false,
    isWeapon: Boolean(opts.isWeapon),
    color: opts.color ?? '#58a6ff',
    triangles: opts.triangles ?? 12,
    worldPosQ: v3(0, 0, 0),
    worldQuatQ: qId(),
    worldAxesQ: [
      [Q_ONE, 0, 0],
      [0, Q_ONE, 0],
      [0, 0, Q_ONE],
    ],
  };
}

export function createJoint(opts) {
  return {
    id: opts.id,
    robotId: opts.robotId,
    type: opts.type, // 'ball' | 'hinge' | 'slider'
    bodyAId: opts.bodyAId,
    bodyBId: opts.bodyBId,
    anchorAQ: opts.anchorAQ ?? v3(0, 0, 0),
    anchorBQ: opts.anchorBQ ?? v3(0, 0, 0),
    axisAQ: v3Norm(opts.axisAQ ?? [0, Q_ONE, 0]),
    axisBQ: v3Norm(opts.axisBQ ?? [0, Q_ONE, 0]),
    minLimitQ: opts.minLimitQ ?? null,
    maxLimitQ: opts.maxLimitQ ?? null,
    maxTorqueQ: qMax(0, opts.maxTorqueQ ?? toQ(40)),
    targetVelQ: opts.targetVelQ ?? 0,
    targetPosQ: opts.targetPosQ ?? null,
    currentAngleQ: 0,
    currentOffsetQ: 0,
    lastAppliedTorqueQ: 0,
    refRelQuatQ: null,
  };
}

export function createPhysicsWorld(opts = {}) {
  const hazard = opts.hazard === 'ramp' || opts.hazard === 'pit' ? opts.hazard : 'none';
  return {
    hazard,
    bodies: [],
    bodyById: new Map(),
    joints: [],
    contacts: [],
    pairDisabled: new Set(),
  };
}

export function addBody(world, body) {
  world.bodies.push(body);
  world.bodyById.set(body.id, body);
  updateBodyTransforms(body);
}

export function addJoint(world, joint) {
  const a = world.bodyById.get(joint.bodyAId);
  const b = world.bodyById.get(joint.bodyBId);
  if (!a || !b) return;
  joint.refRelQuatQ = quatMul(quatConj(a.quat), b.quat);
  world.joints.push(joint);
  const key = a.id < b.id ? `${a.id}|${b.id}` : `${b.id}|${a.id}`;
  world.pairDisabled.add(key);
}

export function updateBodyTransforms(body) {
  const m = quatToMat3(body.quat);
  body.invInertiaWorldQ = body.isStatic ? [0, 0, 0, 0, 0, 0, 0, 0, 0] : mat3ScaleRotTranspose(m, body.invInertiaLocalQ);
  for (const part of body.parts) {
    part.worldPosQ = v3Add(body.pos, quatRotateVec(body.quat, part.localPosQ));
    part.worldQuatQ = quatNorm(quatMul(body.quat, part.localQuatQ));
    const pm = quatToMat3(part.worldQuatQ);
    part.worldAxesQ = [
      [pm[0], pm[3], pm[6]],
      [pm[1], pm[4], pm[7]],
      [pm[2], pm[5], pm[8]],
    ];
  }
}

function applyImpulse(body, impulse, relPos) {
  if (body.isStatic) return;
  body.vel[0] += qMul(impulse[0], body.invMassQ);
  body.vel[1] += qMul(impulse[1], body.invMassQ);
  body.vel[2] += qMul(impulse[2], body.invMassQ);
  const angImp = v3Cross(relPos, impulse);
  const dOmega = mat3MulVec(body.invInertiaWorldQ, angImp);
  body.angVel[0] += dOmega[0];
  body.angVel[1] += dOmega[1];
  body.angVel[2] += dOmega[2];
}

function applyAngularImpulse(body, angImpulse) {
  if (body.isStatic) return;
  const dOmega = mat3MulVec(body.invInertiaWorldQ, angImpulse);
  body.angVel[0] += dOmega[0];
  body.angVel[1] += dOmega[1];
  body.angVel[2] += dOmega[2];
}

function pointVelocity(body, relPos) {
  return v3Add(body.vel, v3Cross(body.angVel, relPos));
}

function effectiveMassAlong(bodyA, relA, bodyB, relB, dir) {
  let k = 0;
  if (!bodyA.isStatic) {
    k += bodyA.invMassQ;
    const rXn = v3Cross(relA, dir);
    const iRxn = mat3MulVec(bodyA.invInertiaWorldQ, rXn);
    k += v3Dot(rXn, iRxn);
  }
  if (bodyB && !bodyB.isStatic) {
    k += bodyB.invMassQ;
    const rXn = v3Cross(relB, dir);
    const iRxn = mat3MulVec(bodyB.invInertiaWorldQ, rXn);
    k += v3Dot(rXn, iRxn);
  }
  return k > Q_EPS ? qDiv(Q_ONE, k) : 0;
}

function effectiveAngMassAlong(bodyA, bodyB, axis) {
  let k = 0;
  if (!bodyA.isStatic) {
    k += v3Dot(axis, mat3MulVec(bodyA.invInertiaWorldQ, axis));
  }
  if (bodyB && !bodyB.isStatic) {
    k += v3Dot(axis, mat3MulVec(bodyB.invInertiaWorldQ, axis));
  }
  return k > Q_EPS ? qDiv(Q_ONE, k) : 0;
}

// Compute arena floor height (and surface normal) at (x, z), or null if inside open pit.
export function arenaSurfaceAt(hazard, xQ, zQ) {
  if (hazard === 'pit') {
    if (qAbs(xQ) < PIT_HALF_Q && qAbs(zQ) < PIT_HALF_Q) {
      return null;
    }
    return { yQ: 0, normalQ: [0, Q_ONE, 0], kind: 'floor' };
  }
  if (hazard === 'ramp') {
    if (qAbs(xQ) <= RAMP_DECK_HALF_X_Q && qAbs(zQ) <= RAMP_DECK_HALF_Z_Q) {
      return { yQ: RAMP_HEIGHT_Q, normalQ: [0, Q_ONE, 0], kind: 'ramp_deck' };
    }
    const ax = qAbs(xQ);
    if (ax > RAMP_DECK_HALF_X_Q && ax <= RAMP_END_X_Q && qAbs(zQ) <= RAMP_SLOPE_HALF_Z_Q) {
      // Linear slope from RAMP_HEIGHT_Q at deck edge to 0 at RAMP_END_X_Q
      const span = RAMP_END_X_Q - RAMP_DECK_HALF_X_Q;
      const t = qDiv(RAMP_END_X_Q - ax, span);
      const yQ = qMul(RAMP_HEIGHT_Q, t);
      const nx = xQ >= 0 ? RAMP_HEIGHT_Q : -RAMP_HEIGHT_Q;
      const normalQ = v3Norm([nx, span, 0]);
      return { yQ, normalQ, kind: 'ramp_slope' };
    }
  }
  return { yQ: 0, normalQ: [0, Q_ONE, 0], kind: 'floor' };
}

function partSupportPoints(part) {
  const p = part.worldPosQ;
  if (part.shape === 'sphere') {
    return { points: [p], radiusQ: part.radiusQ };
  }
  const [ax, ay, az] = part.worldAxesQ;
  const [hx, hy, hz] = part.halfExtentsQ;
  const dx = v3Scale(ax, hx);
  const dy = v3Scale(ay, hy);
  const dz = v3Scale(az, hz);
  const pts = [];
  for (const sx of [-1, 1]) {
    for (const sy of [-1, 1]) {
      for (const sz of [-1, 1]) {
        pts.push([
          p[0] + sx * dx[0] + sy * dy[0] + sz * dz[0],
          p[1] + sx * dx[1] + sy * dy[1] + sz * dz[1],
          p[2] + sx * dx[2] + sy * dy[2] + sz * dz[2],
        ]);
      }
    }
  }
  return { points: pts, radiusQ: 0 };
}

function detectStaticContacts(world, contacts) {
  const maxFloorCheckY = (world.hazard === 'ramp' ? RAMP_HEIGHT_Q : 0) + toQ(0.05);
  const innerWallBound = ARENA_HALF_Q - toQ(0.05);

  for (const body of world.bodies) {
    body.grounded = false;
    if (body.isStatic) continue;
    for (const part of body.parts) {
      if (part.destroyed) continue;
      // Quick AABB vertical/horizontal cull before enumerating 8 box corners
      const maybeFloor = part.worldPosQ[1] - part.boundRadiusQ <= maxFloorCheckY;
      const maybeWall =
        qAbs(part.worldPosQ[0]) + part.boundRadiusQ >= innerWallBound ||
        qAbs(part.worldPosQ[2]) + part.boundRadiusQ >= innerWallBound;
      if (!maybeFloor && !maybeWall) continue;

      const { points, radiusQ } = partSupportPoints(part);
      for (const pt of points) {
        // 1. Floor / Ramp / Pit floor
        const surf = arenaSurfaceAt(world.hazard, pt[0], pt[2]);
        if (surf) {
          const depth = surf.yQ - (pt[1] - radiusQ);
          if (depth > 0 && depth < toQ(1.2)) {
            contacts.push({
              bodyA: body,
              bodyB: null,
              partA: part,
              partB: null,
              otherKind: surf.kind,
              pointQ: [pt[0], surf.yQ, pt[2]],
              normalQ: surf.normalQ,
              depthQ: depth,
              frictionQ: part.role === 'wheel' ? toQ(0.05) : body.frictionQ,
              restitutionQ: body.restitutionQ,
              jnSum: 0,
              jt1Sum: 0,
              jt2Sum: 0,
            });
            body.grounded = true;
          }
        } else if (world.hazard === 'pit' && pt[1] < 0) {
          // Pit shaft interior walls keep a falling robot inside the pit opening
          const maxC = PIT_HALF_Q;
          if (pt[0] + radiusQ > maxC && pt[0] - radiusQ < maxC + toQ(0.5)) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'pit_wall',
              pointQ: [maxC, pt[1], pt[2]], normalQ: [-Q_ONE, 0, 0],
              depthQ: pt[0] + radiusQ - maxC, frictionQ: toQ(0.2), restitutionQ: 0,
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          } else if (pt[0] - radiusQ < -maxC && pt[0] + radiusQ > -maxC - toQ(0.5)) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'pit_wall',
              pointQ: [-maxC, pt[1], pt[2]], normalQ: [Q_ONE, 0, 0],
              depthQ: -maxC - (pt[0] - radiusQ), frictionQ: toQ(0.2), restitutionQ: 0,
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          }
          if (pt[2] + radiusQ > maxC && pt[2] - radiusQ < maxC + toQ(0.5)) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'pit_wall',
              pointQ: [pt[0], pt[1], maxC], normalQ: [0, 0, -Q_ONE],
              depthQ: pt[2] + radiusQ - maxC, frictionQ: toQ(0.2), restitutionQ: 0,
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          } else if (pt[2] - radiusQ < -maxC && pt[2] + radiusQ > -maxC - toQ(0.5)) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'pit_wall',
              pointQ: [pt[0], pt[1], -maxC], normalQ: [0, 0, Q_ONE],
              depthQ: -maxC - (pt[2] - radiusQ), frictionQ: toQ(0.2), restitutionQ: 0,
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          }
        }

        // Ramp side walls (prevent walking through the vertical side of the raised deck)
        if (world.hazard === 'ramp' && pt[1] - radiusQ < RAMP_HEIGHT_Q - toQ(0.05)) {
          if (qAbs(pt[0]) < RAMP_DECK_HALF_X_Q && qAbs(pt[2]) < RAMP_DECK_HALF_Z_Q + toQ(0.35)) {
            const dzPos = RAMP_DECK_HALF_Z_Q - (pt[2] - radiusQ);
            const dzNeg = (pt[2] + radiusQ) + RAMP_DECK_HALF_Z_Q;
            if (pt[2] > 0 && dzPos > 0 && dzPos < toQ(0.4)) {
              contacts.push({
                bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'ramp_wall',
                pointQ: [pt[0], pt[1], RAMP_DECK_HALF_Z_Q], normalQ: [0, 0, Q_ONE],
                depthQ: dzPos, frictionQ: toQ(0.4), restitutionQ: toQ(0.1),
                jnSum: 0, jt1Sum: 0, jt2Sum: 0,
              });
            } else if (pt[2] < 0 && dzNeg > 0 && dzNeg < toQ(0.4)) {
              contacts.push({
                bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'ramp_wall',
                pointQ: [pt[0], pt[1], -RAMP_DECK_HALF_Z_Q], normalQ: [0, 0, -Q_ONE],
                depthQ: dzNeg, frictionQ: toQ(0.4), restitutionQ: toQ(0.1),
                jnSum: 0, jt1Sum: 0, jt2Sum: 0,
              });
            }
          }
        }

        // 2. Arena perimeter walls (+/- ARENA_HALF_Q)
        if (pt[1] < ARENA_WALL_HEIGHT_Q + toQ(0.5)) {
          if (pt[0] + radiusQ > ARENA_HALF_Q) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'wall',
              pointQ: [ARENA_HALF_Q, pt[1], pt[2]], normalQ: [-Q_ONE, 0, 0],
              depthQ: pt[0] + radiusQ - ARENA_HALF_Q, frictionQ: toQ(0.35), restitutionQ: toQ(0.25),
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          } else if (pt[0] - radiusQ < -ARENA_HALF_Q) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'wall',
              pointQ: [-ARENA_HALF_Q, pt[1], pt[2]], normalQ: [Q_ONE, 0, 0],
              depthQ: -ARENA_HALF_Q - (pt[0] - radiusQ), frictionQ: toQ(0.35), restitutionQ: toQ(0.25),
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          }
          if (pt[2] + radiusQ > ARENA_HALF_Q) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'wall',
              pointQ: [pt[0], pt[1], ARENA_HALF_Q], normalQ: [0, 0, -Q_ONE],
              depthQ: pt[2] + radiusQ - ARENA_HALF_Q, frictionQ: toQ(0.35), restitutionQ: toQ(0.25),
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          } else if (pt[2] - radiusQ < -ARENA_HALF_Q) {
            contacts.push({
              bodyA: body, bodyB: null, partA: part, partB: null, otherKind: 'wall',
              pointQ: [pt[0], pt[1], -ARENA_HALF_Q], normalQ: [0, 0, Q_ONE],
              depthQ: -ARENA_HALF_Q - (pt[2] - radiusQ), frictionQ: toQ(0.35), restitutionQ: toQ(0.25),
              jnSum: 0, jt1Sum: 0, jt2Sum: 0,
            });
          }
        }
      }
    }
  }
}

function projectObbOnAxis(part, axis) {
  const [ax, ay, az] = part.worldAxesQ;
  const [hx, hy, hz] = part.halfExtentsQ;
  return (
    qMul(hx, qAbs(v3Dot(ax, axis))) +
    qMul(hy, qAbs(v3Dot(ay, axis))) +
    qMul(hz, qAbs(v3Dot(az, axis)))
  );
}

// Narrowphase OBB/Sphere collision returning { normalQ (A <- B, i.e. pushes A along normal), depthQ, pointQ }
// Convention: normalQ points from B toward A (so applying +jn * normalQ to A pushes A away from B).
function collideParts(partA, partB) {
  const diff = v3Sub(partA.worldPosQ, partB.worldPosQ);
  const maxR = partA.boundRadiusQ + partB.boundRadiusQ;
  if (v3LenSq(diff) > qMul(maxR, maxR)) return null;

  if (partA.shape === 'sphere' && partB.shape === 'sphere') {
    const dist = v3Len(diff);
    const rSum = partA.radiusQ + partB.radiusQ;
    if (dist >= rSum) return null;
    const normalQ = dist > Q_EPS ? v3Div(diff, dist) : [0, Q_ONE, 0];
    const pointQ = v3Add(partB.worldPosQ, v3Scale(normalQ, partB.radiusQ));
    return { normalQ, depthQ: rSum - dist, pointQ };
  }

  // General SAT on 6 face axes (and edge cross products if needed)
  let minOverlap = 0x7fffffff;
  let bestAxis = [0, Q_ONE, 0];
  const axes = [
    ...partA.worldAxesQ,
    ...partB.worldAxesQ,
  ];
  for (const rawAxis of axes) {
    const len = v3Len(rawAxis);
    if (len <= Q_EPS) continue;
    const axis = v3Div(rawAxis, len);
    const rA = partA.shape === 'sphere' ? partA.radiusQ : projectObbOnAxis(partA, axis);
    const rB = partB.shape === 'sphere' ? partB.radiusQ : projectObbOnAxis(partB, axis);
    const centerDist = qAbs(v3Dot(diff, axis));
    const overlap = rA + rB - centerDist;
    if (overlap <= 0) return null;
    if (overlap < minOverlap) {
      minOverlap = overlap;
      bestAxis = v3Dot(diff, axis) >= 0 ? axis : v3Scale(axis, -Q_ONE);
    }
  }
  const pointQ = v3Scale(v3Add(partA.worldPosQ, partB.worldPosQ), toQ(0.5));
  return { normalQ: bestAxis, depthQ: minOverlap, pointQ };
}

function v3Div(a, s) {
  if (s === 0) return [0, 0, 0];
  return [qDiv(a[0], s), qDiv(a[1], s), qDiv(a[2], s)];
}

function detectDynamicContacts(world, contacts) {
  const bodies = world.bodies;
  for (let i = 0; i < bodies.length; i++) {
    const a = bodies[i];
    for (let j = i + 1; j < bodies.length; j++) {
      const b = bodies[j];
      if (a.isStatic && b.isStatic) continue;
      if (a.robotId && a.robotId === b.robotId) continue;
      const key = a.id < b.id ? `${a.id}|${b.id}` : `${b.id}|${a.id}`;
      if (world.pairDisabled.has(key)) continue;

      for (const partA of a.parts) {
        if (partA.destroyed) continue;
        for (const partB of b.parts) {
          if (partB.destroyed) continue;
          const hit = collideParts(partA, partB);
          if (!hit) continue;
          contacts.push({
            bodyA: a,
            bodyB: b,
            partA,
            partB,
            otherKind: 'robot',
            pointQ: hit.pointQ,
            normalQ: hit.normalQ,
            depthQ: hit.depthQ,
            frictionQ: qMin(a.frictionQ, b.frictionQ),
            restitutionQ: qMax(a.restitutionQ, b.restitutionQ),
            jnSum: 0,
            jt1Sum: 0,
            jt2Sum: 0,
          });
        }
      }
    }
  }
}

function tangentBasis(n) {
  const ref = qAbs(n[1]) < toQ(0.9) ? [0, Q_ONE, 0] : [Q_ONE, 0, 0];
  const t1 = v3Norm(v3Cross(n, ref));
  const t2 = v3Cross(n, t1);
  return [t1, t2];
}

function solveContact(c) {
  const a = c.bodyA;
  const b = c.bodyB;
  const n = c.normalQ;
  const relA = v3Sub(c.pointQ, a.pos);
  const relB = b ? v3Sub(c.pointQ, b.pos) : v3(0, 0, 0);

  const velA = pointVelocity(a, relA);
  const velB = b ? pointVelocity(b, relB) : v3(0, 0, 0);
  const relVel = v3Sub(velA, velB);

  const vn = v3Dot(relVel, n);
  const effN = effectiveMassAlong(a, relA, b, relB, n);
  if (effN <= 0) return;

  const pen = qMax(0, c.depthQ - SLOP_Q);
  const bias = qMul(BAUMGARTE_Q, pen * TICK_HZ);
  const bounce = vn < -toQ(1.2) ? -qMul(c.restitutionQ, vn) : 0;
  let djn = qMul(effN, -vn + qMax(bias, bounce));
  const oldJn = c.jnSum;
  c.jnSum = qMax(0, oldJn + djn);
  djn = c.jnSum - oldJn;

  if (djn !== 0) {
    const impN = v3Scale(n, djn);
    applyImpulse(a, impN, relA);
    if (b) applyImpulse(b, v3Scale(impN, -Q_ONE), relB);
  }

  // Friction
  const [t1, t2] = tangentBasis(n);
  const maxJt = qMul(c.frictionQ, c.jnSum);
  if (maxJt <= 0) return;

  const velA2 = pointVelocity(a, relA);
  const velB2 = b ? pointVelocity(b, relB) : v3(0, 0, 0);
  const relVel2 = v3Sub(velA2, velB2);

  for (const [idx, t] of [[1, t1], [2, t2]]) {
    const vt = v3Dot(relVel2, t);
    const effT = effectiveMassAlong(a, relA, b, relB, t);
    if (effT <= 0) continue;
    let djt = qMul(effT, -vt);
    const oldJt = idx === 1 ? c.jt1Sum : c.jt2Sum;
    const nextJt = qClamp(oldJt + djt, -maxJt, maxJt);
    djt = nextJt - oldJt;
    if (idx === 1) c.jt1Sum = nextJt;
    else c.jt2Sum = nextJt;
    if (djt !== 0) {
      const impT = v3Scale(t, djt);
      applyImpulse(a, impT, relA);
      if (b) applyImpulse(b, v3Scale(impT, -Q_ONE), relB);
    }
  }
}

function solveJointPointConstraint(a, relA, b, relB, err) {
  const axes = [
    [Q_ONE, 0, 0],
    [0, Q_ONE, 0],
    [0, 0, Q_ONE],
  ];
  for (let i = 0; i < 3; i++) {
    const axis = axes[i];
    const eff = effectiveMassAlong(a, relA, b, relB, axis);
    if (eff <= 0) continue;
    const rv = v3Sub(pointVelocity(a, relA), pointVelocity(b, relB));
    const vProj = v3Dot(rv, axis);
    const bias = qMul(JOINT_BAUMGARTE_Q, err[i] * TICK_HZ);
    const j = qMul(eff, -vProj - bias);
    const imp = v3Scale(axis, j);
    applyImpulse(a, imp, relA);
    applyImpulse(b, v3Scale(imp, -Q_ONE), relB);
  }
}

function solveJoint(joint) {
  const a = joint.bodyA;
  const b = joint.bodyB;
  if (!a || !b) return;
  const relA = quatRotateVec(a.quat, joint.anchorAQ);
  const relB = quatRotateVec(b.quat, joint.anchorBQ);
  const worldAnchorA = v3Add(a.pos, relA);
  const worldAnchorB = v3Add(b.pos, relB);

  if (joint.type === 'ball') {
    const err = v3Sub(worldAnchorA, worldAnchorB);
    solveJointPointConstraint(a, relA, b, relB, err);
    return;
  }

  const worldAxisA = v3Norm(quatRotateVec(a.quat, joint.axisAQ));
  const worldAxisB = v3Norm(quatRotateVec(b.quat, joint.axisBQ));

  if (joint.type === 'hinge') {
    const err = v3Sub(worldAnchorA, worldAnchorB);
    solveJointPointConstraint(a, relA, b, relB, err);

    // Align worldAxisA with worldAxisB (remove 2 perpendicular angular DOFs)
    const perpErr = v3Cross(worldAxisA, worldAxisB);
    const [t1, t2] = tangentBasis(worldAxisA);
    for (const t of [t1, t2]) {
      const effAng = effectiveAngMassAlong(a, b, t);
      if (effAng <= 0) continue;
      const relW = v3Dot(v3Sub(a.angVel, b.angVel), t);
      const posErr = v3Dot(perpErr, t);
      const bias = qMul(JOINT_BAUMGARTE_Q, posErr * TICK_HZ);
      const j = qMul(effAng, -relW + bias);
      const imp = v3Scale(t, j);
      applyAngularImpulse(a, imp);
      applyAngularImpulse(b, v3Scale(imp, -Q_ONE));
    }

    // Measure current hinge angle using reference orientation
    const curRel = quatMul(quatConj(a.quat), b.quat);
    const deltaQ = quatMul(curRel, quatConj(joint.refRelQuatQ));
    const twistProj = v3Dot([deltaQ[0], deltaQ[1], deltaQ[2]], joint.axisAQ);
    let angle = 2 * qAtan2(twistProj, deltaQ[3]);
    if (angle > Q_PI) angle -= Q_TWO_PI;
    if (angle < -Q_PI) angle += Q_TWO_PI;
    joint.currentAngleQ = angle;

    // Angular limits
    if (joint.minLimitQ !== null && angle < joint.minLimitQ) {
      const effAng = effectiveAngMassAlong(a, b, worldAxisA);
      const relW = v3Dot(v3Sub(b.angVel, a.angVel), worldAxisA);
      const bias = qMul(JOINT_BAUMGARTE_Q, (joint.minLimitQ - angle) * TICK_HZ);
      const j = qMax(0, qMul(effAng, -relW + bias));
      const imp = v3Scale(worldAxisA, j);
      applyAngularImpulse(a, v3Scale(imp, -Q_ONE));
      applyAngularImpulse(b, imp);
    } else if (joint.maxLimitQ !== null && angle > joint.maxLimitQ) {
      const effAng = effectiveAngMassAlong(a, b, worldAxisA);
      const relW = v3Dot(v3Sub(b.angVel, a.angVel), worldAxisA);
      const bias = qMul(JOINT_BAUMGARTE_Q, (joint.maxLimitQ - angle) * TICK_HZ);
      const j = qMin(0, qMul(effAng, -relW + bias));
      const imp = v3Scale(worldAxisA, j);
      applyAngularImpulse(a, v3Scale(imp, -Q_ONE));
      applyAngularImpulse(b, imp);
    }
    return;
  }

  if (joint.type === 'slider') {
    // Allow linear translation along worldAxisA only; lock 2 perpendicular linear DOFs
    const diff = v3Sub(worldAnchorB, worldAnchorA);
    const along = v3Dot(diff, worldAxisA);
    joint.currentOffsetQ = along;
    const [t1, t2] = tangentBasis(worldAxisA);
    for (const t of [t1, t2]) {
      const eff = effectiveMassAlong(a, relA, b, relB, t);
      if (eff <= 0) continue;
      const rv = v3Sub(pointVelocity(a, relA), pointVelocity(b, relB));
      const vProj = v3Dot(rv, t);
      const pErr = v3Dot(v3Sub(worldAnchorA, worldAnchorB), t);
      const bias = qMul(JOINT_BAUMGARTE_Q, pErr * TICK_HZ);
      const j = qMul(eff, -vProj - bias);
      const imp = v3Scale(t, j);
      applyImpulse(a, imp, relA);
      applyImpulse(b, v3Scale(imp, -Q_ONE), relB);
    }
    // Lock all 3 rotational DOFs relative to refRelQuatQ
    const targetBQuat = quatNorm(quatMul(a.quat, joint.refRelQuatQ));
    const qErr = quatMul(targetBQuat, quatConj(b.quat));
    const sign = qErr[3] >= 0 ? Q_ONE : -Q_ONE;
    const rotErr = [qMul(2 * sign, qErr[0]), qMul(2 * sign, qErr[1]), qMul(2 * sign, qErr[2])];
    const axes = [[Q_ONE, 0, 0], [0, Q_ONE, 0], [0, 0, Q_ONE]];
    for (let i = 0; i < 3; i++) {
      const ax = axes[i];
      const effAng = effectiveAngMassAlong(a, b, ax);
      if (effAng <= 0) continue;
      const relW = v3Dot(v3Sub(b.angVel, a.angVel), ax);
      const bias = qMul(JOINT_BAUMGARTE_Q, rotErr[i] * TICK_HZ);
      const j = qMul(effAng, -relW + bias);
      const imp = v3Scale(ax, j);
      applyAngularImpulse(a, v3Scale(imp, -Q_ONE));
      applyAngularImpulse(b, imp);
    }
    // Slider travel limits
    if (joint.minLimitQ !== null && along < joint.minLimitQ) {
      const eff = effectiveMassAlong(a, relA, b, relB, worldAxisA);
      const rv = v3Sub(pointVelocity(b, relB), pointVelocity(a, relA));
      const vProj = v3Dot(rv, worldAxisA);
      const bias = qMul(JOINT_BAUMGARTE_Q, (joint.minLimitQ - along) * TICK_HZ);
      const j = qMax(0, qMul(eff, -vProj + bias));
      const imp = v3Scale(worldAxisA, j);
      applyImpulse(a, v3Scale(imp, -Q_ONE), relA);
      applyImpulse(b, imp, relB);
    } else if (joint.maxLimitQ !== null && along > joint.maxLimitQ) {
      const eff = effectiveMassAlong(a, relA, b, relB, worldAxisA);
      const rv = v3Sub(pointVelocity(b, relB), pointVelocity(a, relA));
      const vProj = v3Dot(rv, worldAxisA);
      const bias = qMul(JOINT_BAUMGARTE_Q, (joint.maxLimitQ - along) * TICK_HZ);
      const j = qMin(0, qMul(eff, -vProj + bias));
      const imp = v3Scale(worldAxisA, j);
      applyImpulse(a, v3Scale(imp, -Q_ONE), relA);
      applyImpulse(b, imp, relB);
    }
  }
}

export function stepPhysics(world) {
  // 1. Apply gravity and external forces/torques -> velocities
  for (const body of world.bodies) {
    if (body.isStatic) continue;
    body.vel[0] += qDivInt(qMul(body.force[0], body.invMassQ), TICK_HZ);
    body.vel[1] += qDivInt(GRAVITY_Q + qMul(body.force[1], body.invMassQ), TICK_HZ);
    body.vel[2] += qDivInt(qMul(body.force[2], body.invMassQ), TICK_HZ);

    const angAccel = mat3MulVec(body.invInertiaWorldQ, body.torque);
    body.angVel[0] += qDivInt(angAccel[0], TICK_HZ);
    body.angVel[1] += qDivInt(angAccel[1], TICK_HZ);
    body.angVel[2] += qDivInt(angAccel[2], TICK_HZ);

    body.force = v3(0, 0, 0);
    body.torque = v3(0, 0, 0);
  }

  // 2. Apply joint motors (torque-limited)
  for (const joint of world.joints) {
    const a = world.bodyById.get(joint.bodyAId);
    const b = world.bodyById.get(joint.bodyBId);
    joint.bodyA = a;
    joint.bodyB = b;
    joint.lastAppliedTorqueQ = 0;
    if (!a || !b || joint.maxTorqueQ <= 0) continue;

    const worldAxisA = v3Norm(quatRotateVec(a.quat, joint.axisAQ));
    if (joint.type === 'hinge') {
      let desiredVel = joint.targetVelQ;
      if (joint.targetPosQ !== null) {
        const err = joint.targetPosQ - joint.currentAngleQ;
        desiredVel = qClamp(qMul(err, toQ(8)), -toQ(12), toQ(12));
      }
      const curVel = v3Dot(v3Sub(b.angVel, a.angVel), worldAxisA);
      const effAng = effectiveAngMassAlong(a, b, worldAxisA);
      if (effAng > 0) {
        const maxImpulse = qDivInt(joint.maxTorqueQ, TICK_HZ);
        const j = qClamp(qMul(effAng, desiredVel - curVel), -maxImpulse, maxImpulse);
        joint.lastAppliedTorqueQ = qAbs(j * TICK_HZ);
        const imp = v3Scale(worldAxisA, j);
        applyAngularImpulse(a, v3Scale(imp, -Q_ONE));
        applyAngularImpulse(b, imp);
      }
    } else if (joint.type === 'slider') {
      let desiredVel = joint.targetVelQ;
      if (joint.targetPosQ !== null) {
        const err = joint.targetPosQ - joint.currentOffsetQ;
        desiredVel = qClamp(qMul(err, toQ(10)), -toQ(6), toQ(6));
      }
      const curVel = v3Dot(v3Sub(b.vel, a.vel), worldAxisA);
      const relA = quatRotateVec(a.quat, joint.anchorAQ);
      const relB = quatRotateVec(b.quat, joint.anchorBQ);
      const eff = effectiveMassAlong(a, relA, b, relB, worldAxisA);
      if (eff > 0) {
        const maxImpulse = qDivInt(joint.maxTorqueQ, TICK_HZ);
        const j = qClamp(qMul(eff, desiredVel - curVel), -maxImpulse, maxImpulse);
        joint.lastAppliedTorqueQ = qAbs(j * TICK_HZ);
        const imp = v3Scale(worldAxisA, j);
        applyImpulse(a, v3Scale(imp, -Q_ONE), relA);
        applyImpulse(b, imp, relB);
      }
    }
  }

  // 3. Detect contacts
  const contacts = [];
  detectStaticContacts(world, contacts);
  detectDynamicContacts(world, contacts);

  // 4. Solve joints and contacts iteratively
  for (let iter = 0; iter < SOLVER_ITERS; iter++) {
    for (const joint of world.joints) {
      solveJoint(joint);
    }
    for (const c of contacts) {
      solveContact(c);
    }
  }

  // 5. Integrate positions and orientations + damping
  for (const body of world.bodies) {
    if (body.isStatic) continue;
    body.vel = v3Scale(body.vel, body.linearDampingQ);
    body.angVel = v3Scale(body.angVel, body.angularDampingQ);

    body.pos[0] += qDivInt(body.vel[0], TICK_HZ);
    body.pos[1] += qDivInt(body.vel[1], TICK_HZ);
    body.pos[2] += qDivInt(body.vel[2], TICK_HZ);

    const wQuat = [
      qDivInt(body.angVel[0], 2 * TICK_HZ),
      qDivInt(body.angVel[1], 2 * TICK_HZ),
      qDivInt(body.angVel[2], 2 * TICK_HZ),
      0,
    ];
    const dq = quatMul(wQuat, body.quat);
    body.quat = quatNorm([
      body.quat[0] + dq[0],
      body.quat[1] + dq[1],
      body.quat[2] + dq[2],
      body.quat[3] + dq[3],
    ]);
    updateBodyTransforms(body);
  }

  world.contacts = contacts;
  return contacts;
}

// Deterministic 3D raycast in Q16.16
export function raycastWorld(world, originQ, dirQ, ignoreRobotId = null, maxDistQ = toQ(30)) {
  const dir = v3Norm(dirQ);
  if (v3LenSq(dir) <= Q_EPS) {
    return { hit: false, distanceQ: maxDistQ, pointQ: originQ, normalQ: [0, Q_ONE, 0], kind: 'none', robotId: null, partId: null };
  }

  let bestT = maxDistQ;
  let bestHit = null;

  function consider(tQ, normalQ, kind, robotId = null, partId = null) {
    if (tQ >= toQ(0.02) && tQ < bestT) {
      bestT = tQ;
      bestHit = {
        hit: true,
        distanceQ: tQ,
        pointQ: v3Add(originQ, v3Scale(dir, tQ)),
        normalQ,
        kind,
        robotId,
        partId,
      };
    }
  }

  // Floor plane y = 0 (skip if hits inside open pit)
  if (dir[1] < -Q_EPS) {
    const t = qDiv(-originQ[1], dir[1]);
    if (t > 0 && t < bestT) {
      const hitPt = v3Add(originQ, v3Scale(dir, t));
      const inPit = world.hazard === 'pit' && qAbs(hitPt[0]) < PIT_HALF_Q && qAbs(hitPt[2]) < PIT_HALF_Q;
      if (!inPit && qAbs(hitPt[0]) <= ARENA_HALF_Q && qAbs(hitPt[2]) <= ARENA_HALF_Q) {
        consider(t, [0, Q_ONE, 0], 'floor');
      }
    }
  }

  // Perimeter walls x = +/- ARENA_HALF_Q, z = +/- ARENA_HALF_Q
  if (qAbs(dir[0]) > Q_EPS) {
    for (const [sign, nx] of [[1, -Q_ONE], [-1, Q_ONE]]) {
      const planeX = sign * ARENA_HALF_Q;
      const t = qDiv(planeX - originQ[0], dir[0]);
      if (t > 0 && t < bestT) {
        const y = originQ[1] + qMul(dir[1], t);
        const z = originQ[2] + qMul(dir[2], t);
        if (y >= 0 && y <= ARENA_WALL_HEIGHT_Q && qAbs(z) <= ARENA_HALF_Q) {
          consider(t, [nx, 0, 0], 'wall');
        }
      }
    }
  }
  if (qAbs(dir[2]) > Q_EPS) {
    for (const [sign, nz] of [[1, -Q_ONE], [-1, Q_ONE]]) {
      const planeZ = sign * ARENA_HALF_Q;
      const t = qDiv(planeZ - originQ[2], dir[2]);
      if (t > 0 && t < bestT) {
        const y = originQ[1] + qMul(dir[1], t);
        const x = originQ[0] + qMul(dir[0], t);
        if (y >= 0 && y <= ARENA_WALL_HEIGHT_Q && qAbs(x) <= ARENA_HALF_Q) {
          consider(t, [0, 0, nz], 'wall');
        }
      }
    }
  }

  // Ramp central deck top & sloped wedges if hazard === 'ramp'
  if (world.hazard === 'ramp') {
    if (dir[1] < -Q_EPS) {
      const t = qDiv(RAMP_HEIGHT_Q - originQ[1], dir[1]);
      if (t > 0 && t < bestT) {
        const hx = originQ[0] + qMul(dir[0], t);
        const hz = originQ[2] + qMul(dir[2], t);
        if (qAbs(hx) <= RAMP_DECK_HALF_X_Q && qAbs(hz) <= RAMP_DECK_HALF_Z_Q) {
          consider(t, [0, Q_ONE, 0], 'ramp_deck');
        }
      }
    }
    // Two slope planes: n_x * x + n_y * y = d
    const span = RAMP_END_X_Q - RAMP_DECK_HALF_X_Q;
    for (const sx of [-1, 1]) {
      const n = v3Norm([sx * RAMP_HEIGHT_Q, span, 0]);
      const denom = v3Dot(n, dir);
      if (denom < -Q_EPS) {
        // Point on plane: (sx * RAMP_END_X_Q, 0, 0)
        const p0 = [sx * RAMP_END_X_Q, 0, 0];
        const t = qDiv(v3Dot(n, v3Sub(p0, originQ)), denom);
        if (t > 0 && t < bestT) {
          const hx = originQ[0] + qMul(dir[0], t);
          const hz = originQ[2] + qMul(dir[2], t);
          if (sx * hx >= RAMP_DECK_HALF_X_Q && sx * hx <= RAMP_END_X_Q && qAbs(hz) <= RAMP_SLOPE_HALF_Z_Q) {
            consider(t, n, 'ramp_slope');
          }
        }
      }
    }
  }

  // Robot parts (OBB / Sphere ray intersection)
  for (const body of world.bodies) {
    if (body.isStatic || (ignoreRobotId && body.robotId === ignoreRobotId)) continue;
    for (const part of body.parts) {
      if (part.destroyed) continue;
      const hit = raycastPart(originQ, dir, part, bestT);
      if (hit) {
        consider(hit.tQ, hit.normalQ, 'robot', body.robotId, part.id);
      }
    }
  }

  return (
    bestHit ?? {
      hit: false,
      distanceQ: maxDistQ,
      pointQ: v3Add(originQ, v3Scale(dir, maxDistQ)),
      normalQ: [0, Q_ONE, 0],
      kind: 'none',
      robotId: null,
      partId: null,
    }
  );
}

function raycastPart(originQ, dirQ, part, maxDistQ) {
  const rel = v3Sub(originQ, part.worldPosQ);
  if (part.shape === 'sphere') {
    const b = v3Dot(rel, dirQ);
    const c = v3LenSq(rel) - qMul(part.radiusQ, part.radiusQ);
    const disc = qMul(b, b) - c;
    if (disc < 0) return null;
    const t = -b - qSqrt(disc);
    if (t < toQ(0.02) || t >= maxDistQ) return null;
    const hitPt = v3Add(originQ, v3Scale(dirQ, t));
    return { tQ: t, normalQ: v3Norm(v3Sub(hitPt, part.worldPosQ)) };
  }

  // Slab method in part local axes
  let tMin = 0;
  let tMax = maxDistQ;
  let hitNormal = [0, Q_ONE, 0];
  for (let i = 0; i < 3; i++) {
    const axis = part.worldAxesQ[i];
    const he = part.halfExtentsQ[i];
    const e = -v3Dot(axis, rel);
    const f = v3Dot(axis, dirQ);
    if (qAbs(f) > Q_EPS) {
      let t1 = qDiv(e - he, f);
      let t2 = qDiv(e + he, f);
      let n1 = v3Scale(axis, -Q_ONE);
      if (t1 > t2) {
        const tmp = t1; t1 = t2; t2 = tmp;
        n1 = axis;
      }
      if (t1 > tMin) {
        tMin = t1;
        hitNormal = n1;
      }
      if (t2 < tMax) tMax = t2;
      if (tMin > tMax) return null;
    } else if (e - he > 0 || e + he < 0) {
      return null;
    }
  }
  if (tMin < toQ(0.02) || tMin >= maxDistQ) return null;
  return { tQ: tMin, normalQ: hitNormal };
}
