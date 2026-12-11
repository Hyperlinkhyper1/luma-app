// Valve's CS2 Workshop Desert Eagle (weapon_pist_deagle.obj). Units are the
// OBJ's own: +z toward the muzzle, +y up, +x toward the gun's right side.
const workshopWeapon = {
  id: 'deagle',
  name: 'Desert Eagle',
  storageKey: 'cs2-deagle',
  file: 'weapon_pist_deagle.obj',
  size: 3180548,
  hash: '56d3038484655236fa8b2dc095a165e2fc7f52d0f5c05ebd935d0eed58b4471a',
  displayLength: 4.3,
  zones: {
    slide: { length: [-0.41, 8.85], height: [2.96, 4.86] },
    barrel: { length: [3.27, 10.05], height: [2.79, 4.61] },
    frame: { length: [-1.5, 9.38], height: [1.2, 3.65] },
    grip: { length: [-1.5, 2.9], height: [-1.59, 2.45] },
    magazine: { length: [0, 2.84], height: [-1.8, 3.76] },
    trim: {},
  },
  defaults: {
    slide: { color: '#2b2d31', metalness: 0.85, roughness: 0.36 },
    barrel: { color: '#303237', metalness: 0.88, roughness: 0.32 },
    frame: { color: '#34373c', metalness: 0.8, roughness: 0.42 },
    grip: { color: '#1d1e20', metalness: 0.05, roughness: 0.82 },
    magazine: { color: '#2a2b2e', metalness: 0.7, roughness: 0.45 },
    trim: { color: '#1a1b1d', metalness: 0.75, roughness: 0.4 },
  },
  paintZone(shell, y, z) {
    if (shell.low > 2.7 && shell.rear > 3 && shell.front > 9.9) return 'barrel';
    if (shell.low > 2.9 && shell.rear < -0.3 && shell.front > 8.5) return 'slide';
    if (shell.low < -1.7 && shell.front < 3) return 'magazine';
    if (shell.rear < -1.4 && shell.front > 9) {
      return y < 2.45 && z < 2.75 - 0.1 * Math.max(y, 0) ? 'grip' : 'frame';
    }
    return 'trim';
  },
};
