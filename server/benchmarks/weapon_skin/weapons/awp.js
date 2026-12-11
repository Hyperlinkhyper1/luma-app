// Valve's CS2 Workshop AWP (weapon_snip_awp.obj). Units are the OBJ's own:
// +z toward the muzzle, +y up, +x toward the gun's right side.
const workshopWeapon = {
  id: 'awp',
  name: 'AWP',
  storageKey: 'cs2-awp',
  file: 'weapon_snip_awp.obj',
  size: 5038096,
  hash: '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814',
  displayLength: 5.92,
  // Projection bounds. The stock and fore-end meet along the main housing,
  // which Valve exports as one shell.
  zones: {
    stock: { length: [-12.89, 1.5], height: [-1.55, 4.6] },
    fore_end: { length: [1.5, 21.10], height: [1.5, 4.4] },
    receiver: { length: [1.5, 12], height: [3.8, 5.52] },
    scope: { length: [-0.21, 13.75], axisHeight: 7 },
    barrel: { length: [11.04, 40.77], axisHeight: 4.53 },
    magazine: { length: [4.88, 8.2], height: [0, 3.8] },
    trim: {},
    lens: {},
  },
  paintZone(shell, y, z) {
    if (shell.low > 5.54) {
      const atEnd = shell.front < 0.3 || shell.rear > 12.5;
      return atEnd && shell.front - shell.rear < 0.55 ? 'lens' : 'scope';
    }
    if (shell.front > 39) return 'barrel';
    if (shell.rear < -12 && shell.front > 20) {
      if (z < 1.5) return 'stock';
      return y > 4.12 && z < 12 ? 'receiver' : 'fore_end';
    }
    if (shell.low < 0.25 && shell.rear >= 4.5 && shell.front < 8.5) return 'magazine';
    if (shell.low > 2.7 && shell.high > 4.85 && shell.rear > 1 && shell.front < 11) {
      return 'receiver';
    }
    return 'trim';
  },
};
