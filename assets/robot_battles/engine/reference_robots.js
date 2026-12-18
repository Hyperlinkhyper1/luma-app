// Two hand-built reference robots for Phase 1 engine verification and baseline matches.

export function createMeleeReferenceRobot(id = 'ref_melee') {
  return {
    id,
    name: 'Ironclad Hammer',
    color: '#ef6b48',
    mass: 32,
    armorRating: 0.25,
    guardArmorBonus: 0.2,
    driveSpeed: 3.7,
    driveTorque: 105,
    turnRate: 2.9,
    bodies: [
      { id: 'chassis', mass: 24, pos: [0, 0.28, 0] },
      { id: 'hammer_arm', mass: 6, pos: [0, 0.62, 0.12] },
      { id: 'shield_plate', mass: 2, pos: [0, 0.34, 0.48] },
    ],
    parts: [
      { id: 'hull', bodyId: 'chassis', role: 'chassis', shape: 'box', offset: [0, 0, 0], size: [0.72, 0.28, 0.92], mass: 12, hp: 45, color: '#c84b31', triangles: 12 },
      { id: 'front_wedge', bodyId: 'chassis', role: 'armor', shape: 'box', offset: [0, -0.02, 0.48], size: [0.68, 0.2, 0.16], mass: 3, hp: 18, color: '#e07a5f', triangles: 12 },
      { id: 'armor_left', bodyId: 'chassis', role: 'armor', shape: 'box', offset: [-0.4, 0.02, 0], size: [0.08, 0.24, 0.78], mass: 2.5, hp: 15, color: '#8d3b2b', triangles: 12 },
      { id: 'armor_right', bodyId: 'chassis', role: 'armor', shape: 'box', offset: [0.4, 0.02, 0], size: [0.08, 0.24, 0.78], mass: 2.5, hp: 15, color: '#8d3b2b', triangles: 12 },
      { id: 'wheel_fl', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [-0.44, -0.14, 0.28], size: [0.14, 0.28, 0.28], rot: [0, 0, 1.5708], mass: 1, hp: 8, color: '#2b2d38', triangles: 24 },
      { id: 'wheel_fr', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [0.44, -0.14, 0.28], size: [0.14, 0.28, 0.28], rot: [0, 0, 1.5708], mass: 1, hp: 8, color: '#2b2d38', triangles: 24 },
      { id: 'wheel_rl', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [-0.44, -0.14, -0.28], size: [0.14, 0.28, 0.28], rot: [0, 0, 1.5708], mass: 1, hp: 8, color: '#2b2d38', triangles: 24 },
      { id: 'wheel_rr', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [0.44, -0.14, -0.28], size: [0.14, 0.28, 0.28], rot: [0, 0, 1.5708], mass: 1, hp: 8, color: '#2b2d38', triangles: 24 },
      { id: 'hammer_boom', bodyId: 'hammer_arm', role: 'arm', shape: 'box', offset: [0, 0.12, 0.2], size: [0.12, 0.12, 0.56], mass: 2.5, hp: 14, color: '#6b7280', triangles: 12 },
      { id: 'hammer_head', bodyId: 'hammer_arm', role: 'weapon', isWeapon: true, shape: 'box', offset: [0, 0.14, 0.5], size: [0.36, 0.24, 0.24], mass: 3.5, hp: 18, color: '#f4a261', triangles: 12 },
      { id: 'guard_shield', bodyId: 'shield_plate', role: 'armor', shape: 'box', offset: [0, 0, 0], size: [0.58, 0.28, 0.08], mass: 2, hp: 18, color: '#f2cc8f', triangles: 12 },
    ],
    joints: [
      {
        id: 'hammer_hinge',
        type: 'hinge',
        bodyA: 'chassis',
        bodyB: 'hammer_arm',
        anchorA: [0, 0.34, 0.12],
        anchorB: [0, 0, 0],
        axis: [1, 0, 0],
        limits: [-1.1, 1.2],
        maxTorque: 48,
      },
      {
        id: 'shield_slider',
        type: 'slider',
        bodyA: 'chassis',
        bodyB: 'shield_plate',
        anchorA: [0, 0.06, 0.48],
        anchorB: [0, 0, 0],
        axis: [0, 1, 0],
        limits: [-0.04, 0.26],
        maxTorque: 36,
      },
    ],
    weapon: {
      type: 'melee',
      partId: 'hammer_head',
      range: 2.0,
      damage: 24,
      cooldown: 0.75,
      energyCost: 14,
      arcCos: 0.3,
    },
    animations: {
      idle: {
        duration: 1.0,
        loop: true,
        tracks: [
          { joint: 'hammer_hinge', keyframes: [{ t: 0, value: -0.35 }, { t: 0.5, value: -0.22 }, { t: 1, value: -0.35 }] },
          { joint: 'shield_slider', keyframes: [{ t: 0, value: 0 }, { t: 1, value: 0 }] },
        ],
      },
      walk: {
        duration: 0.5,
        loop: true,
        tracks: [
          { joint: 'hammer_hinge', keyframes: [{ t: 0, value: -0.45 }, { t: 0.25, value: -0.25 }, { t: 0.5, value: -0.45 }] },
          { joint: 'shield_slider', keyframes: [{ t: 0, value: 0.02 }, { t: 0.5, value: 0.02 }] },
        ],
      },
      swing: {
        duration: 0.4,
        loop: false,
        tracks: [
          { joint: 'hammer_hinge', keyframes: [{ t: 0, value: -0.95 }, { t: 0.2, value: 1.05 }, { t: 0.4, value: -0.3 }] },
        ],
      },
      guard: {
        duration: 0.4,
        loop: true,
        tracks: [
          { joint: 'hammer_hinge', keyframes: [{ t: 0, value: -0.6 }, { t: 0.4, value: -0.6 }] },
          { joint: 'shield_slider', keyframes: [{ t: 0, value: 0.22 }, { t: 0.4, value: 0.22 }] },
        ],
      },
    },
    blueprint: {
      topSpeed: 3.7,
      weaponRange: 2.0,
      damagePerHit: 24,
      armorRating: 0.25,
      mass: 32,
      energyUse: 'moderate',
      parts: {
        hull: 'Main armored chassis core',
        front_wedge: 'Angled front bumper armor',
        armor_left: 'Left flank armor skirt',
        armor_right: 'Right flank armor skirt',
        wheel_fl: 'Front-left drive wheel',
        wheel_fr: 'Front-right drive wheel',
        wheel_rl: 'Rear-left drive wheel',
        wheel_rr: 'Rear-right drive wheel',
        hammer_boom: 'Hinged overhead strike arm',
        hammer_head: 'Heavy kinetic melee hammer head',
        guard_shield: 'Slider-mounted front defensive shield',
      },
    },
    aiUpdate(sensors) {
      const target = sensors.nearestRobot();
      const energy = sensors.ownEnergy();
      const pos = sensors.ownPosition();
      const fwd = sensors.ownForward();
      const bounds = sensors.arenaBounds();
      const hp = sensors.ownHP();
      const contacts = sensors.contacts();

      if (!target.found) {
        return { drive: 0, turn: 0, weapon: false, guard: false };
      }

      // Steer toward nearest opponent while avoiding walls and central pit
      let desiredX = target.direction[0];
      let desiredZ = target.direction[2];

      // Avoid arena walls
      if (Math.abs(pos[0]) > bounds.halfSize - 1.3) desiredX -= Math.sign(pos[0]) * 1.4;
      if (Math.abs(pos[2]) > bounds.halfSize - 1.3) desiredZ -= Math.sign(pos[2]) * 1.4;

      // Avoid central pit hazard if active
      if (bounds.hazard === 'pit') {
        const distCenter = Math.hypot(pos[0], pos[2]);
        if (distCenter < 2.3) {
          const inv = 1 / Math.max(0.2, distCenter);
          desiredX += pos[0] * inv * 1.8;
          desiredZ += pos[2] * inv * 1.8;
        }
      }

      // Probe forward with raycast to dodge obstacles/walls
      const frontRay = sensors.raycast([fwd[0], 0, fwd[2]]);
      if (frontRay.hit && frontRay.kind === 'wall' && frontRay.distance < 1.6) {
        desiredX += -fwd[2] * 0.9;
        desiredZ += fwd[0] * 0.9;
      }

      const len = Math.hypot(desiredX, desiredZ) || 1;
      desiredX /= len;
      desiredZ /= len;

      const crossY = fwd[2] * desiredX - fwd[0] * desiredZ;
      const dot = fwd[0] * desiredX + fwd[2] * desiredZ;
      const turn = Math.max(-1, Math.min(1, crossY * 2.4));

      // Back off slightly if stuck on wall contact
      const wallContact = contacts.some((c) => c.otherKind === 'wall');
      let drive = dot > -0.2 ? 1 : 0.35;
      if (wallContact && dot < 0.3) drive = -0.6;
      if (target.distance < 1.15) drive = 0.25;

      const aligned = dot > 0.45;
      const weapon = target.distance <= 1.9 && aligned && energy.current >= 16;
      const guard = !weapon && target.distance < 2.4 && hp.ratio < 0.65 && energy.current > 140;

      return { drive, turn, weapon, guard };
    },
  };
}

export function createRangedReferenceRobot(id = 'ref_ranged') {
  return {
    id,
    name: 'Volt Strider',
    color: '#38bdf8',
    mass: 22,
    armorRating: 0.15,
    guardArmorBonus: 0.2,
    driveSpeed: 4.4,
    driveTorque: 90,
    turnRate: 3.4,
    bodies: [
      { id: 'chassis', mass: 16, pos: [0, 0.26, 0] },
      { id: 'turret', mass: 4, pos: [0, 0.46, 0] },
      { id: 'barrel', mass: 2, pos: [0, 0.48, 0.36] },
    ],
    parts: [
      { id: 'hull', bodyId: 'chassis', role: 'chassis', shape: 'box', offset: [0, 0, 0], size: [0.64, 0.22, 0.84], mass: 9, hp: 38, color: '#0284c7', triangles: 12 },
      { id: 'sensor_mast', bodyId: 'chassis', role: 'sensor', shape: 'cylinder', offset: [0, 0.18, -0.28], size: [0.1, 0.18, 0.1], mass: 1, hp: 10, color: '#7dd3fc', triangles: 20 },
      { id: 'armor_front', bodyId: 'chassis', role: 'armor', shape: 'box', offset: [0, 0, 0.44], size: [0.56, 0.18, 0.08], mass: 2, hp: 14, color: '#0369a1', triangles: 12 },
      { id: 'wheel_fl', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [-0.38, -0.12, 0.26], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 1, hp: 7, color: '#1e293b', triangles: 24 },
      { id: 'wheel_fr', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [0.38, -0.12, 0.26], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 1, hp: 7, color: '#1e293b', triangles: 24 },
      { id: 'wheel_rl', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [-0.38, -0.12, -0.26], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 1, hp: 7, color: '#1e293b', triangles: 24 },
      { id: 'wheel_rr', bodyId: 'chassis', role: 'wheel', shape: 'cylinder', offset: [0.38, -0.12, -0.26], size: [0.12, 0.24, 0.24], rot: [0, 0, 1.5708], mass: 1, hp: 7, color: '#1e293b', triangles: 24 },
      { id: 'turret_dome', bodyId: 'turret', role: 'turret', shape: 'box', offset: [0, 0, 0], size: [0.42, 0.18, 0.42], mass: 4, hp: 16, color: '#38bdf8', triangles: 12 },
      { id: 'rail_barrel', bodyId: 'barrel', role: 'weapon', isWeapon: true, shape: 'box', offset: [0, 0, 0.12], size: [0.1, 0.1, 0.48], mass: 2, hp: 14, color: '#e0f2fe', triangles: 12 },
    ],
    joints: [
      {
        id: 'turret_yaw',
        type: 'hinge',
        bodyA: 'chassis',
        bodyB: 'turret',
        anchorA: [0, 0.2, 0],
        anchorB: [0, 0, 0],
        axis: [0, 1, 0],
        limits: [-0.7, 0.7],
        maxTorque: 32,
      },
      {
        id: 'barrel_recoil',
        type: 'slider',
        bodyA: 'turret',
        bodyB: 'barrel',
        anchorA: [0, 0.02, 0.36],
        anchorB: [0, 0, 0],
        axis: [0, 0, 1],
        limits: [-0.22, 0.04],
        maxTorque: 40,
      },
    ],
    weapon: {
      type: 'ranged',
      partId: 'rail_barrel',
      range: 2.9,
      damage: 16,
      cooldown: 0.6,
      energyCost: 14,
    },
    animations: {
      idle: {
        duration: 1.2,
        loop: true,
        tracks: [
          { joint: 'turret_yaw', keyframes: [{ t: 0, value: -0.15 }, { t: 0.6, value: 0.15 }, { t: 1.2, value: -0.15 }] },
          { joint: 'barrel_recoil', keyframes: [{ t: 0, value: 0 }, { t: 1.2, value: 0 }] },
        ],
      },
      walk: {
        duration: 0.6,
        loop: true,
        tracks: [
          { joint: 'turret_yaw', keyframes: [{ t: 0, value: 0 }, { t: 0.6, value: 0 }] },
          { joint: 'barrel_recoil', keyframes: [{ t: 0, value: 0 }, { t: 0.6, value: 0 }] },
        ],
      },
      fire: {
        duration: 0.35,
        loop: false,
        tracks: [
          { joint: 'barrel_recoil', keyframes: [{ t: 0, value: 0 }, { t: 0.1, value: -0.18 }, { t: 0.35, value: 0 }] },
        ],
      },
      guard: {
        duration: 0.4,
        loop: true,
        tracks: [
          { joint: 'turret_yaw', keyframes: [{ t: 0, value: 0.45 }, { t: 0.4, value: 0.45 }] },
        ],
      },
    },
    blueprint: {
      topSpeed: 4.4,
      weaponRange: 2.9,
      damagePerHit: 16,
      armorRating: 0.15,
      mass: 22,
      energyUse: 'efficient',
      parts: {
        hull: 'Lightweight rover chassis',
        sensor_mast: 'Optical and rangefinder mast',
        armor_front: 'Front deflector bumper',
        wheel_fl: 'Front-left drive wheel',
        wheel_fr: 'Front-right drive wheel',
        wheel_rl: 'Rear-left drive wheel',
        wheel_rr: 'Rear-right drive wheel',
        turret_dome: 'Rotating weapon turret',
        rail_barrel: 'Slider-recoil energy launcher barrel',
      },
    },
    aiUpdate(sensors) {
      const target = sensors.nearestRobot();
      const energy = sensors.ownEnergy();
      const pos = sensors.ownPosition();
      const fwd = sensors.ownForward();
      const bounds = sensors.arenaBounds();
      const contacts = sensors.contacts();

      if (!target.found) {
        return { drive: 0, turn: 0, weapon: false, guard: false };
      }

      // Face enemy to fire, while maintaining optimal 2.2-2.7m standoff range
      // and circling away from corners
      let aimX = target.direction[0];
      let aimZ = target.direction[2];

      const nearWallX = Math.abs(pos[0]) > bounds.halfSize - 2.2;
      const nearWallZ = Math.abs(pos[2]) > bounds.halfSize - 2.2;
      const nearPit = bounds.hazard === 'pit' && Math.hypot(pos[0], pos[2]) < 2.4;

      const crossY = fwd[2] * aimX - fwd[0] * aimZ;
      const dot = fwd[0] * aimX + fwd[2] * aimZ;
      let turn = Math.max(-1, Math.min(1, crossY * 2.8));

      let drive = 0.6;
      if (target.distance > 2.7) {
        drive = dot > 0 ? 1.0 : 0.3;
      } else if (target.distance < 2.0) {
        // Kite backward unless near a wall/pit, in which case circle around enemy
        if (nearWallX || nearWallZ || nearPit) {
          const escapeX = -pos[0];
          const escapeZ = -pos[2];
          const eCross = fwd[2] * escapeX - fwd[0] * escapeZ;
          turn = Math.max(-1, Math.min(1, eCross * 2.5));
          drive = 0.9;
        } else {
          drive = -0.85;
        }
      } else {
        drive = 0.2;
      }

      const hittingWall = contacts.some((c) => c.otherKind === 'wall');
      if (hittingWall) {
        const escapeX = -pos[0];
        const escapeZ = -pos[2];
        const eCross = fwd[2] * escapeX - fwd[0] * escapeZ;
        turn = eCross >= 0 ? 1 : -1;
        drive = 0.9;
      }

      // Check raycast line of sight
      const los = sensors.raycast([fwd[0], 0, fwd[2]]);
      const clearShot = !los.hit || los.kind === 'robot' || los.distance >= target.distance - 0.3;
      const weapon = target.distance <= 2.85 && dot > 0.82 && clearShot && energy.current >= 16;
      const guard = !weapon && target.distance < 1.6 && energy.current > 200;

      return { drive, turn, weapon, guard };
    },
  };
}
