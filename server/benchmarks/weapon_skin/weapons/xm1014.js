// Valve's CS2 Workshop XM1014 (weapon_shot_xm1014.obj). Units are the OBJ's
// own: +z toward the muzzle, +y up, +x toward the gun's right side.
const workshopWeapon = {
  id: 'xm1014',
  name: 'XM1014',
  storageKey: 'cs2-xm1014',
  file: 'weapon_shot_xm1014.obj',
  size: 3727902,
  hash: '01652b4c37b0d80868d74911fbea65adbd096abbcd3197383489c48d85f2c457',
  displayLength: 6.2,
  zones: {
    stock: { length: [-10.44, -0.3], height: [-1.56, 3.3] },
    grip: { length: [-1.7, 1.7], height: [-1.8, 1.85] },
    receiver: { length: [-0.3, 8.7], height: [0.85, 4.85] },
    fore_end: { length: [8.7, 15.6], height: [1.75, 3.6] },
    barrel: { length: [8.7, 24.9], axisHeight: 3.567, axisX: 0 },
    magazine: { length: [15.6, 24.9], axisHeight: 2.56, axisX: 0 },
    trim: {},
  },
  defaults: {
    stock: { color: '#222325', metalness: 0.05, roughness: 0.72 },
    grip: { color: '#202123', metalness: 0.05, roughness: 0.76 },
    receiver: { color: '#2c2e31', metalness: 0.75, roughness: 0.42 },
    fore_end: { color: '#252628', metalness: 0.05, roughness: 0.7 },
    barrel: { color: '#1e1f21', metalness: 0.85, roughness: 0.35 },
    magazine: { color: '#2a2b2e', metalness: 0.8, roughness: 0.4 },
    trim: { color: '#1b1c1e', metalness: 0.7, roughness: 0.45 },
  },
  paintZone(shell, y, z) {
    if (shell.rear < -10 && shell.front > 24) {
      if (y < 1.85 && z > -1.7 && z < 1.7) return 'grip';
      if (z < -0.3) return 'stock';
      if (z < 8.7) return 'receiver';
      if (z < 15.6) return y > 3.45 ? 'barrel' : 'fore_end';
      return y > 3.2 ? 'barrel' : 'magazine';
    }
    if (shell.rear < -8 && shell.front < -2) return 'stock';
    if (shell.rear > 23.5 && shell.low < 2.1) return 'magazine';
    return 'trim';
  },
};
