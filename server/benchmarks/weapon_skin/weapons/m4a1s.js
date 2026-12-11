// Valve's CS2 Workshop M4A1-S (weapon_rif_m4a1_silencer.obj). Units are the
// OBJ's own: +z toward the muzzle, +y up, +x toward the gun's right side.
const workshopWeapon = {
  id: 'm4a1s',
  name: 'M4A1-S',
  storageKey: 'cs2-m4a1s',
  file: 'weapon_rif_m4a1_silencer.obj',
  size: 5633623,
  hash: 'a8a00b05baf810d813b18aa3f39f529c799b32463915124646f569d669998fa2',
  displayLength: 6.2,
  zones: {
    stock: { length: [-13.49, -2.2], height: [0.9, 5.7] },
    grip: { length: [-3.1, 1.6], height: [-2.23, 2.6] },
    receiver: { length: [-2.2, 8.2], height: [0.9, 7.85] },
    handguard: { length: [7.9, 17.4], height: [3.2, 5.9] },
    barrel: { length: [17.3, 27.5], axisHeight: 4.58, axisX: -0.31 },
    silencer: { length: [24.9, 32.85], axisHeight: 4.58, axisX: -0.31 },
    magazine: { length: [4.1, 8.3], height: [-3.92, 3.4] },
    trim: {},
  },
  defaults: {
    stock: { color: '#26272a', metalness: 0.05, roughness: 0.7 },
    grip: { color: '#232427', metalness: 0.05, roughness: 0.74 },
    receiver: { color: '#2e3033', metalness: 0.6, roughness: 0.48 },
    handguard: { color: '#2a2b2e', metalness: 0.05, roughness: 0.68 },
    barrel: { color: '#1f2022', metalness: 0.85, roughness: 0.35 },
    silencer: { color: '#232427', metalness: 0.7, roughness: 0.45 },
    magazine: { color: '#3b3d40', metalness: 0.65, roughness: 0.5 },
    trim: { color: '#1c1d1f', metalness: 0.7, roughness: 0.45 },
  },
  paintZone(shell, y, z) {
    if (shell.rear > 24) return 'silencer';
    if (shell.low < -2.4 && shell.rear > 4 && shell.front < 8.5) return 'magazine';
    if (shell.rear < -13) {
      if (z < -2.2) return 'stock';
      if (y < 1.6 && z < 1.5) return 'grip';
      return z > 8.2 ? 'barrel' : 'receiver';
    }
    if (shell.rear > 7.5 && shell.front > 27) return z < 17.3 ? 'handguard' : 'barrel';
    if (shell.rear > 7.5 && shell.front < 17.8 && shell.high > 5) return 'handguard';
    return 'trim';
  },
};
