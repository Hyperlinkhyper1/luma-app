import {
  MAX_MASS_KG,
  MAX_BOUND_M,
  MAX_ENERGY,
  MAX_PARTS,
  MAX_TRIANGLES,
  MAX_WEAPON_RANGE_M,
  MAX_WEAPON_DAMAGE,
  MIN_WEAPON_COOLDOWN_S,
  MAX_ARMOR_RATING,
} from './match.js';

export const SHAPE_TRIANGLES = {
  box: 12,
  sphere: 504,
  cylinder: 64,
  capsule: 256,
};

function isFiniteNum(v) {
  return typeof v === 'number' && Number.isFinite(v);
}

export function estimatePartTriangles(part) {
  if (Number.isInteger(part.triangles) && part.triangles > 0) {
    return part.triangles;
  }
  return SHAPE_TRIANGLES[part.shape] ?? 12;
}

export function computeRobotBounds(spec) {
  const bodies = new Map();
  for (const b of spec.bodies ?? []) {
    bodies.set(b.id, b.pos ?? [0, 0.3, 0]);
  }
  const parts = spec.parts ?? [];
  if (parts.length === 0) {
    return { size: [0, 0, 0], min: [0, 0, 0], max: [0, 0, 0] };
  }

  let minX = Infinity, minY = Infinity, minZ = Infinity;
  let maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;

  for (const p of parts) {
    const bp = bodies.get(p.bodyId) ?? [0, 0.3, 0];
    const off = p.offset ?? [0, 0, 0];
    const cx = (bp[0] ?? 0) + (off[0] ?? 0);
    const cy = (bp[1] ?? 0) + (off[1] ?? 0);
    const cz = (bp[2] ?? 0) + (off[2] ?? 0);
    const sz = p.size ?? [0.2, 0.2, 0.2];
    const hx = Math.abs(sz[0] ?? 0.2) * 0.5;
    const hy = Math.abs(sz[1] ?? 0.2) * 0.5;
    const hz = Math.abs(sz[2] ?? 0.2) * 0.5;
    if (cx - hx < minX) minX = cx - hx;
    if (cy - hy < minY) minY = cy - hy;
    if (cz - hz < minZ) minZ = cz - hz;
    if (cx + hx > maxX) maxX = cx + hx;
    if (cy + hy > maxY) maxY = cy + hy;
    if (cz + hz > maxZ) maxZ = cz + hz;
  }

  return {
    min: [minX, minY, minZ],
    max: [maxX, maxY, maxZ],
    size: [maxX - minX, maxY - minY, maxZ - minZ],
  };
}

export function validateRobotContract(spec, options = {}) {
  const violations = [];
  const glbMetrics = options.glbMetrics ?? null;

  if (!spec || typeof spec !== 'object') {
    return { valid: false, violations: ['Robot specification is missing or invalid.'], metrics: {} };
  }

  // 1. Parts limit (<= 40)
  const parts = Array.isArray(spec.parts) ? spec.parts : [];
  const partCount = glbMetrics ? Math.max(parts.length, glbMetrics.partCount ?? 0) : parts.length;
  if (parts.length === 0 && !glbMetrics) {
    violations.push('Robot must define at least 1 part.');
  }
  if (partCount > MAX_PARTS) {
    violations.push(`Part count ${partCount} exceeds limit of ${MAX_PARTS}.`);
  }

  // 2. Triangle limit (<= 20,000)
  let totalTriangles = 0;
  for (const p of parts) {
    const tri = estimatePartTriangles(p);
    if (!Number.isFinite(tri) || tri < 0) {
      violations.push(`Part "${p.id ?? 'unknown'}" has invalid triangle count.`);
    } else {
      totalTriangles += tri;
    }
  }
  if (glbMetrics && isFiniteNum(glbMetrics.triangles)) {
    totalTriangles = Math.max(totalTriangles, glbMetrics.triangles);
  }
  if (totalTriangles > MAX_TRIANGLES) {
    violations.push(`Triangle count ${totalTriangles} exceeds limit of ${MAX_TRIANGLES}.`);
  }

  // 3. Mass limit (<= 40 kg)
  const partMassSum = parts.reduce((s, p) => s + (Number(p.mass) || 0), 0);
  const bodyMassSum = Array.isArray(spec.bodies) && spec.bodies.length > 0
    ? spec.bodies.reduce((s, b) => s + (Number(b.mass) || 0), 0)
    : partMassSum;
  const declaredMass = isFiniteNum(spec.mass) ? spec.mass : bodyMassSum;
  const effectiveMass = Math.max(declaredMass, bodyMassSum, partMassSum);
  if (!isFiniteNum(effectiveMass) || effectiveMass <= 0) {
    violations.push(`Mass must be a positive number (got ${effectiveMass}).`);
  } else if (effectiveMass > MAX_MASS_KG + 1e-6) {
    violations.push(`Mass ${effectiveMass.toFixed(2)} kg exceeds limit of ${MAX_MASS_KG} kg.`);
  }

  // 4. Bounding box limit (<= 1.5m on x, y, z)
  const bounds = glbMetrics?.size
    ? { size: glbMetrics.size }
    : computeRobotBounds(spec);
  for (let i = 0; i < 3; i++) {
    const axis = ['x', 'y', 'z'][i];
    const s = bounds.size[i];
    if (!isFiniteNum(s) || s <= 0) {
      violations.push(`Bounding box ${axis} size is invalid (${s}).`);
    } else if (s > MAX_BOUND_M + 1e-6) {
      violations.push(`Bounding box ${axis} (${s.toFixed(3)} m) exceeds limit of ${MAX_BOUND_M} m.`);
    }
  }

  // 5. Energy budget check if explicitly configured (> 1000)
  if (spec.energy !== undefined && (!isFiniteNum(spec.energy) || spec.energy > MAX_ENERGY + 1e-6 || spec.energy <= 0)) {
    violations.push(`Starting energy ${spec.energy} exceeds limit of ${MAX_ENERGY}.`);
  }

  // 6. Weapon limits: 1 active weapon, range <= 3m, damage <= 30, cooldown >= 0.5s
  const weaponParts = parts.filter((p) => p.isWeapon || p.role === 'weapon');
  if (Array.isArray(spec.weapons) && spec.weapons.length > 1) {
    violations.push(`Multiple weapons (${spec.weapons.length}) are not allowed; max 1 active weapon.`);
  }
  if (weaponParts.length > 1) {
    violations.push(`Multiple weapon parts (${weaponParts.length}) are not allowed; max 1 active weapon.`);
  }
  const weapon = spec.weapon ?? (Array.isArray(spec.weapons) ? spec.weapons[0] : null);
  if (weapon) {
    if (!isFiniteNum(weapon.range) || weapon.range <= 0 || weapon.range > MAX_WEAPON_RANGE_M + 1e-6) {
      violations.push(`Weapon range ${weapon.range} m exceeds limit of ${MAX_WEAPON_RANGE_M} m.`);
    }
    if (!isFiniteNum(weapon.damage) || weapon.damage <= 0 || weapon.damage > MAX_WEAPON_DAMAGE + 1e-6) {
      violations.push(`Weapon damage ${weapon.damage} exceeds limit of ${MAX_WEAPON_DAMAGE}.`);
    }
    if (!isFiniteNum(weapon.cooldown) || weapon.cooldown < MIN_WEAPON_COOLDOWN_S - 1e-6) {
      violations.push(`Weapon cooldown ${weapon.cooldown} s is below minimum ${MIN_WEAPON_COOLDOWN_S} s.`);
    }
  }

  // 7. Armor rating (<= 50%)
  const armorRating = spec.armorRating ?? 0;
  if (!isFiniteNum(armorRating) || armorRating < 0 || armorRating > MAX_ARMOR_RATING + 1e-6) {
    violations.push(`Armor rating ${(Number(armorRating) * 100).toFixed(1)}% exceeds limit of ${MAX_ARMOR_RATING * 100}%.`);
  }
  const guardBonus = spec.guardArmorBonus ?? 0;
  if (!isFiniteNum(guardBonus) || guardBonus < 0 || armorRating + guardBonus > MAX_ARMOR_RATING + 1e-6) {
    violations.push(
      `Combined armor + guard rating (${((armorRating + guardBonus) * 100).toFixed(1)}%) exceeds limit of ${MAX_ARMOR_RATING * 100}%.`,
    );
  }

  return {
    valid: violations.length === 0,
    violations,
    metrics: {
      mass: effectiveMass,
      bounds: bounds.size,
      parts: partCount,
      triangles: totalTriangles,
      armorRating,
      weapon: weapon
        ? {
            type: weapon.type ?? 'melee',
            range: weapon.range ?? 0,
            damage: weapon.damage ?? 0,
            cooldown: weapon.cooldown ?? 0,
          }
        : null,
    },
  };
}
