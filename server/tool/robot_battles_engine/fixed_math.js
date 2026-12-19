// Deterministic Q16.16 fixed-point math, vector/quaternion algebra, and PRNG.
// No floating-point math is used in simulation state updates, ensuring bit-exact
// results across CPU architectures, browsers, and Node.js runtimes.

export const Q_BITS = 16;
export const Q_ONE = 65536; // 1 << 16
export const Q_HALF = 32768;
export const Q_PI = 205887; // round(pi * 65536)
export const Q_TWO_PI = 411775; // round(2 * pi * 65536)
export const Q_HALF_PI = 102944; // round(pi/2 * 65536)
export const Q_EPS = 4; // ~0.000061

const SAFE_MUL_LIMIT = 0x3ffffff; // |a|,|b| <= 2^26-1 => |a*b| < 2^52 < MAX_SAFE_INTEGER
const BIG_ONE = 65536n;

export function toQ(value) {
  if (typeof value !== 'number' || !Number.isFinite(value)) return 0;
  const scaled = Math.round(value * Q_ONE);
  if (scaled > 0x7fffffff) return 0x7fffffff;
  if (scaled < -0x7fffffff) return -0x7fffffff;
  return scaled | 0;
}

export function fromQ(q) {
  return q / Q_ONE;
}

export function qAdd(a, b) {
  return (a + b) | 0;
}

export function qSub(a, b) {
  return (a - b) | 0;
}

export function qAbs(a) {
  return a < 0 ? -a : a;
}

export function qClamp(x, min, max) {
  if (x < min) return min;
  if (x > max) return max;
  return x;
}

export function qMin(a, b) {
  return a < b ? a : b;
}

export function qMax(a, b) {
  return a > b ? a : b;
}

export function qMul(a, b) {
  if (
    a >= -SAFE_MUL_LIMIT &&
    a <= SAFE_MUL_LIMIT &&
    b >= -SAFE_MUL_LIMIT &&
    b <= SAFE_MUL_LIMIT
  ) {
    // Exact integer product < 2^52; / 65536 shifts binary exponent with zero rounding.
    return Math.trunc((a * b) / Q_ONE);
  }
  return Number((BigInt(Math.trunc(a)) * BigInt(Math.trunc(b))) / BIG_ONE);
}

export function qDiv(a, b) {
  if (b === 0) return 0;
  if (a >= -0x7ffffff && a <= 0x7ffffff && b >= -0x7ffffff && b <= 0x7ffffff) {
    // Exact integer product |a * 65536| < 2^43 << 2^53; IEEE-754 division + trunc is bit-exact.
    return Math.trunc((a * Q_ONE) / b);
  }
  return Number((BigInt(Math.trunc(a)) * BIG_ONE) / BigInt(Math.trunc(b)));
}

export function qDivInt(a, n) {
  if (n === 0) return 0;
  return Math.trunc(a / n);
}

export function qSqrt(a) {
  if (a <= 0) return 0;
  const n = BigInt(Math.trunc(a)) << 16n;
  // Integer Newton's method for floor(sqrt(n)).
  let x = n;
  let y = (x + 1n) >> 1n;
  while (y < x) {
    x = y;
    y = (x + n / x) >> 1n;
  }
  return Number(x);
}

// Deterministic quarter-wave sine table (257 entries for [0, pi/2]) generated
// via Bhaskara's / integer Chebyshev-free series in BigInt so zero float trig
// is ever called.
// sin(x) ~= x - x^3/6 + x^5/120 - x^7/5040 + x^9/362880 (in Q32, rounded to Q16.16)
const SIN_LUT_STEPS = 256;
const SIN_LUT = new Int32Array(SIN_LUT_STEPS + 1);
{
  const S = 1n << 32n;
  const PI_32 = 13493037705n; // round(pi * 2^32)
  const HALF_PI_32 = PI_32 >> 1n;
  for (let i = 0; i <= SIN_LUT_STEPS; i++) {
    const x = (HALF_PI_32 * BigInt(i)) / BigInt(SIN_LUT_STEPS);
    const x2 = (x * x) >> 32n;
    const x3 = (x2 * x) >> 32n;
    const x5 = (x3 * x2) >> 32n;
    const x7 = (x5 * x2) >> 32n;
    const x9 = (x7 * x2) >> 32n;
    const s32 = x - x3 / 6n + x5 / 120n - x7 / 5040n + x9 / 362880n;
    let q = Number((s32 + (1n << 15n)) >> 16n);
    if (q > Q_ONE) q = Q_ONE;
    if (i === 0) q = 0;
    if (i === SIN_LUT_STEPS) q = Q_ONE;
    SIN_LUT[i] = q;
  }
  void S;
}

export function qWrapAngle(a) {
  let r = a % Q_TWO_PI;
  if (r > Q_PI) r -= Q_TWO_PI;
  if (r < -Q_PI) r += Q_TWO_PI;
  return r;
}

export function qSin(angleQ) {
  let a = angleQ % Q_TWO_PI;
  if (a < 0) a += Q_TWO_PI;
  let sign = 1;
  if (a > Q_PI) {
    a -= Q_PI;
    sign = -1;
  }
  if (a > Q_HALF_PI) {
    a = Q_PI - a;
  }
  // Map [0, Q_HALF_PI] to [0, SIN_LUT_STEPS * Q_ONE]
  const scaled = Number((BigInt(a) * BigInt(SIN_LUT_STEPS) * BIG_ONE) / BigInt(Q_HALF_PI));
  const idx = scaled >> 16;
  const frac = scaled & 0xffff;
  if (idx >= SIN_LUT_STEPS) return sign * Q_ONE;
  const v0 = SIN_LUT[idx];
  const v1 = SIN_LUT[idx + 1];
  const interp = v0 + Math.trunc(((v1 - v0) * frac) / Q_ONE);
  return sign * interp;
}

export function qCos(angleQ) {
  return qSin(angleQ + Q_HALF_PI);
}

// Deterministic integer atan2 in Q16.16 using CORDIC-style angle approximation.
export function qAtan2(y, x) {
  if (x === 0 && y === 0) return 0;
  const ax = qAbs(x);
  const ay = qAbs(y);
  // Compute atan(min/max) in [0, pi/4] using rational minimax:
  // atan(t) ~= t * (0.999866 + t^2 * (-0.330299 + 0.180141 * t^2 - 0.085133 * t^4))
  // Wait: pure 7-term Taylor at t <= 0.4142 (via half-angle identity!) is < 1 LSB in Q16.16.
  const minV = ax < ay ? ax : ay;
  const maxV = ax < ay ? ay : ax;
  let t = qDiv(minV, maxV); // [0, Q_ONE]
  // Half-angle reduction if t > tan(pi/8) (~27146): atan(t) = pi/4 - atan((1-t)/(1+t))
  let reflect = false;
  if (t > 27146) {
    t = qDiv(Q_ONE - t, Q_ONE + t);
    reflect = true;
  }
  const t2 = qMul(t, t);
  const t3 = qMul(t2, t);
  const t5 = qMul(t3, t2);
  const t7 = qMul(t5, t2);
  let angle = t - Math.trunc(t3 / 3) + Math.trunc(t5 / 5) - Math.trunc(t7 / 7);
  if (reflect) {
    angle = (Q_HALF_PI >> 1) - angle; // pi/4 - angle
  }
  if (ay > ax) {
    angle = Q_HALF_PI - angle;
  }
  if (x < 0) {
    angle = Q_PI - angle;
  }
  if (y < 0) {
    angle = -angle;
  }
  return angle;
}

// 3D Vector helpers in Q16.16
export function v3(x = 0, y = 0, z = 0) {
  return [x, y, z];
}

export function v3FromFloat(x, y, z) {
  return [toQ(x), toQ(y), toQ(z)];
}

export function v3ToFloat(v) {
  return [fromQ(v[0]), fromQ(v[1]), fromQ(v[2])];
}

export function v3Clone(v) {
  return [v[0], v[1], v[2]];
}

export function v3Add(a, b) {
  return [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
}

export function v3Sub(a, b) {
  return [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
}

export function v3Scale(a, s) {
  return [qMul(a[0], s), qMul(a[1], s), qMul(a[2], s)];
}

const SAFE_DOT_LIMIT = 0x1ffffff; // 3 * (2^25)^2 < 2^52 < MAX_SAFE_INTEGER

export function v3Dot(a, b) {
  if (
    a[0] >= -SAFE_DOT_LIMIT && a[0] <= SAFE_DOT_LIMIT &&
    a[1] >= -SAFE_DOT_LIMIT && a[1] <= SAFE_DOT_LIMIT &&
    a[2] >= -SAFE_DOT_LIMIT && a[2] <= SAFE_DOT_LIMIT &&
    b[0] >= -SAFE_DOT_LIMIT && b[0] <= SAFE_DOT_LIMIT &&
    b[1] >= -SAFE_DOT_LIMIT && b[1] <= SAFE_DOT_LIMIT &&
    b[2] >= -SAFE_DOT_LIMIT && b[2] <= SAFE_DOT_LIMIT
  ) {
    return Math.trunc((a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / Q_ONE);
  }
  const sum =
    BigInt(a[0]) * BigInt(b[0]) +
    BigInt(a[1]) * BigInt(b[1]) +
    BigInt(a[2]) * BigInt(b[2]);
  return Number(sum / BIG_ONE);
}

export function v3Cross(a, b) {
  return [
    qMul(a[1], b[2]) - qMul(a[2], b[1]),
    qMul(a[2], b[0]) - qMul(a[0], b[2]),
    qMul(a[0], b[1]) - qMul(a[1], b[0]),
  ];
}

export function v3LenSq(a) {
  if (
    a[0] >= -SAFE_DOT_LIMIT && a[0] <= SAFE_DOT_LIMIT &&
    a[1] >= -SAFE_DOT_LIMIT && a[1] <= SAFE_DOT_LIMIT &&
    a[2] >= -SAFE_DOT_LIMIT && a[2] <= SAFE_DOT_LIMIT
  ) {
    return Math.trunc((a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) / Q_ONE);
  }
  const sum =
    BigInt(a[0]) * BigInt(a[0]) +
    BigInt(a[1]) * BigInt(a[1]) +
    BigInt(a[2]) * BigInt(a[2]);
  return Number(sum / BIG_ONE);
}

export function v3Len(a) {
  return qSqrt(v3LenSq(a));
}

export function v3Norm(a) {
  const l = v3Len(a);
  if (l <= Q_EPS) return [0, 0, 0];
  return [qDiv(a[0], l), qDiv(a[1], l), qDiv(a[2], l)];
}

// Quaternions [x, y, z, w] in Q16.16
export function qId() {
  return [0, 0, 0, Q_ONE];
}

export function quatFromAxisAngle(axis, angleQ) {
  const n = v3Norm(axis);
  const half = Math.trunc(angleQ / 2);
  const s = qSin(half);
  const c = qCos(half);
  return [qMul(n[0], s), qMul(n[1], s), qMul(n[2], s), c];
}

export function quatFromEulerXYZ(rx, ry, rz) {
  const qx = quatFromAxisAngle([Q_ONE, 0, 0], rx);
  const qy = quatFromAxisAngle([0, Q_ONE, 0], ry);
  const qz = quatFromAxisAngle([0, 0, Q_ONE], rz);
  return quatMul(qz, quatMul(qy, qx));
}

export function quatMul(a, b) {
  const ax = a[0], ay = a[1], az = a[2], aw = a[3];
  const bx = b[0], by = b[1], bz = b[2], bw = b[3];
  return [
    qMul(aw, bx) + qMul(ax, bw) + qMul(ay, bz) - qMul(az, by),
    qMul(aw, by) - qMul(ax, bz) + qMul(ay, bw) + qMul(az, bx),
    qMul(aw, bz) + qMul(ax, by) - qMul(ay, bx) + qMul(az, bw),
    qMul(aw, bw) - qMul(ax, bx) - qMul(ay, by) - qMul(az, bz),
  ];
}

export function quatConj(q) {
  return [-q[0], -q[1], -q[2], q[3]];
}

export function quatNorm(q) {
  const sum =
    BigInt(q[0]) * BigInt(q[0]) +
    BigInt(q[1]) * BigInt(q[1]) +
    BigInt(q[2]) * BigInt(q[2]) +
    BigInt(q[3]) * BigInt(q[3]);
  const len = qSqrt(Number(sum / BIG_ONE));
  if (len <= Q_EPS) return qId();
  return [qDiv(q[0], len), qDiv(q[1], len), qDiv(q[2], len), qDiv(q[3], len)];
}

export function quatRotateVec(q, v) {
  // v' = v + 2 * q_xyz x (q_xyz x v + q_w * v)
  const qv = [q[0], q[1], q[2]];
  const t = v3Scale(v3Cross(qv, v), 2 * Q_ONE);
  const res = v3Add(v, v3Add(v3Scale(t, q[3]), v3Cross(qv, t)));
  return res;
}

export function quatToMat3(q) {
  const x = q[0], y = q[1], z = q[2], w = q[3];
  const xx = qMul(x, x), yy = qMul(y, y), zz = qMul(z, z);
  const xy = qMul(x, y), xz = qMul(x, z), yz = qMul(y, z);
  const wx = qMul(w, x), wy = qMul(w, y), wz = qMul(w, z);
  return [
    Q_ONE - 2 * (yy + zz), 2 * (xy - wz), 2 * (xz + wy),
    2 * (xy + wz), Q_ONE - 2 * (xx + zz), 2 * (yz - wx),
    2 * (xz - wy), 2 * (yz + wx), Q_ONE - 2 * (xx + yy),
  ];
}

export function mat3MulVec(m, v) {
  return [
    qMul(m[0], v[0]) + qMul(m[1], v[1]) + qMul(m[2], v[2]),
    qMul(m[3], v[0]) + qMul(m[4], v[1]) + qMul(m[5], v[2]),
    qMul(m[6], v[0]) + qMul(m[7], v[1]) + qMul(m[8], v[2]),
  ];
}

// Compute R * diag(d) * R^T for world inverse inertia tensor
export function mat3ScaleRotTranspose(r, d) {
  const r00 = r[0], r01 = r[1], r02 = r[2];
  const r10 = r[3], r11 = r[4], r12 = r[5];
  const r20 = r[6], r21 = r[7], r22 = r[8];
  const d0 = d[0], d1 = d[1], d2 = d[2];
  const a00 = qMul(r00, d0), a01 = qMul(r01, d1), a02 = qMul(r02, d2);
  const a10 = qMul(r10, d0), a11 = qMul(r11, d1), a12 = qMul(r12, d2);
  const a20 = qMul(r20, d0), a21 = qMul(r21, d1), a22 = qMul(r22, d2);
  return [
    qMul(a00, r00) + qMul(a01, r01) + qMul(a02, r02),
    qMul(a00, r10) + qMul(a01, r11) + qMul(a02, r12),
    qMul(a00, r20) + qMul(a01, r21) + qMul(a02, r22),
    qMul(a10, r00) + qMul(a11, r01) + qMul(a12, r02),
    qMul(a10, r10) + qMul(a11, r11) + qMul(a12, r12),
    qMul(a10, r20) + qMul(a11, r21) + qMul(a12, r22),
    qMul(a20, r00) + qMul(a21, r01) + qMul(a22, r02),
    qMul(a20, r10) + qMul(a21, r11) + qMul(a22, r12),
    qMul(a20, r20) + qMul(a21, r21) + qMul(a22, r22),
  ];
}

// Seeded Mulberry32 PRNG (deterministic 32-bit integer arithmetic).
export function createRng(seed) {
  let state = (seed | 0) >>> 0;
  if (state === 0) state = 0x6d2b79f5;
  return {
    get state() {
      return state;
    },
    nextU32() {
      state = (state + 0x6d2b79f5) >>> 0;
      let t = state;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return (t ^ (t >>> 14)) >>> 0;
    },
    // Deterministic Q16.16 in [0, Q_ONE)
    nextQ() {
      return (this.nextU32() >>> 16) & 0xffff;
    },
    // Deterministic integer in [0, maxExclusive)
    nextInt(maxExclusive) {
      if (maxExclusive <= 0) return 0;
      return this.nextU32() % maxExclusive;
    },
  };
}
