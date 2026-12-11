// Shared by every Weapon Skin test. `workshopWeapon` (one of weapons/*.js,
// inlined before this file) names Valve's Workshop OBJ for the gun, its
// paint zones and how each triangle is assigned to one.
const workshopZoneNames = Object.keys(workshopWeapon.zones);
const workshopFileHint = 'Choose ' + workshopWeapon.file + ' from Valve’s CS2 Workshop archive.';

async function embeddedWorkshopFile() {
  const encoded = document.getElementById('workshop-awp-gzip').textContent.trim();
  if (!encoded) return null;
  const compressed = Uint8Array.from(atob(encoded), (character) => character.charCodeAt(0));
  const { gunzipSync } = await import('https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/libs/fflate.module.js');
  return new Blob([gunzipSync(compressed)]);
}

async function verifyWorkshopFile(file) {
  if (file.size !== workshopWeapon.size) throw new Error(workshopFileHint);
  const bytes = await file.arrayBuffer();
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  const hash = Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, '0')).join('');
  if (hash !== workshopWeapon.hash) throw new Error(workshopFileHint);
  return bytes;
}

// The OBJ has one render mesh. Group faces by connections in position space
// so UV seams and hard normals keep their original vertices and surfaces.
function workshopShells(position) {
  const parent = Int32Array.from({ length: position.count }, (_, i) => i);
  function find(i) {
    while (parent[i] !== i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  const byPosition = new Map();
  const points = position.array;
  for (let i = 0; i < position.count; i++) {
    const p = i * 3;
    const key = [points[p], points[p + 1], points[p + 2]]
      .map((value) => Math.round(value * 10000)).join(',');
    if (byPosition.has(key)) parent[find(i)] = find(byPosition.get(key));
    else byPosition.set(key, i);
    if (i % 3 !== 0) parent[find(i)] = find(i - i % 3);
  }

  const shells = new Map();
  for (let i = 0; i < position.count; i++) {
    const id = find(i);
    const y = position.getY(i);
    const z = position.getZ(i);
    let shell = shells.get(id);
    if (!shell) {
      shell = { low: y, high: y, rear: z, front: z };
      shells.set(id, shell);
    }
    shell.low = Math.min(shell.low, y);
    shell.high = Math.max(shell.high, y);
    shell.rear = Math.min(shell.rear, z);
    shell.front = Math.max(shell.front, z);
  }
  return (index) => shells.get(find(index));
}

// Side zones are projected onto the gun's side, mirrored so both sides read
// left to right; round zones are wrapped around their own axis.
function projectWorkshopMesh(geometry) {
  const position = geometry.getAttribute('position');
  const normal = geometry.getAttribute('normal');
  const shellAt = workshopShells(position);
  const uvs = new Float32Array(position.count * 2);
  const byZone = Object.fromEntries(workshopZoneNames.map((zone) => [zone, []]));
  const average = (read, i) => (read(i) + read(i + 1) + read(i + 2)) / 3;
  const unit = (value, [min, max]) => THREE.MathUtils.clamp((value - min) / (max - min), 0, 1);

  for (let i = 0; i < position.count; i += 3) {
    const centerY = average((n) => position.getY(n), i);
    const centerZ = average((n) => position.getZ(n), i);
    const zone = workshopWeapon.paintZone(shellAt(i), centerY, centerZ);
    const projection = workshopWeapon.zones[zone];
    const mirrored = average((n) => normal.getX(n), i) > 0;
    const vertical = [i, i + 1, i + 2].map((vertex) => {
      if (projection.axisHeight !== undefined) {
        const angle = Math.atan2(
          position.getY(vertex) - projection.axisHeight,
          (projection.axisX ?? 0) - position.getX(vertex),
        );
        return (1.5 - angle / (2 * Math.PI)) % 1;
      }
      return projection.height ? 1 - unit(position.getY(vertex), projection.height) : 0.5;
    });
    const crossedSeam = projection.axisHeight !== undefined &&
      Math.max(...vertical) - Math.min(...vertical) > 0.5;
    for (let corner = 0; corner < 3; corner++) {
      const vertex = i + corner;
      const u = projection.length ? unit(position.getZ(vertex), projection.length) : 0.5;
      uvs[vertex * 2] = projection.height && mirrored ? 1 - u : u;
      uvs[vertex * 2 + 1] = crossedSeam && vertical[corner] < 0.5 ?
        vertical[corner] + 1 : vertical[corner];
      byZone[zone].push(vertex);
    }
  }

  // Keep the Workshop UVs available on the geometry. The benchmark recipe
  // uses its own projected UVs.
  geometry.setAttribute('uv1', geometry.getAttribute('uv'));
  geometry.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));
  return byZone;
}

// One mesh per zone, sharing the projected attributes, so a recipe's mesh
// edits can move, scale or hide a whole zone about its own center.
function workshopZoneMeshes(geometry, byZone, materials, edits) {
  const position = geometry.getAttribute('position');
  const meshes = [];
  for (const zone of workshopZoneNames) {
    const faces = byZone[zone];
    const edit = edits?.[zone] ?? {};
    if (!faces.length || edit.hidden) continue;
    const part = new THREE.BufferGeometry();
    for (const [name, attribute] of Object.entries(geometry.attributes)) {
      part.setAttribute(name, attribute);
    }
    part.setIndex(faces);
    const mesh = new THREE.Mesh(part, materials.get(zone));
    mesh.name = zone;
    if (edit.scale || edit.offset) {
      const box = new THREE.Box3();
      const point = new THREE.Vector3();
      for (const vertex of faces) box.expandByPoint(point.fromBufferAttribute(position, vertex));
      const center = box.getCenter(new THREE.Vector3());
      const holder = new THREE.Group();
      holder.position.copy(center);
      if (edit.offset) holder.position.add(new THREE.Vector3(...edit.offset));
      if (edit.scale) holder.scale.set(...edit.scale);
      mesh.position.copy(center).negate();
      holder.add(mesh);
      meshes.push(holder);
    } else {
      meshes.push(mesh);
    }
  }
  return meshes;
}

const workshopDegrees = Math.PI / 180;

// Shapes a recipe may add. Each is built in the OBJ's units, centered on its
// own origin, with round shapes along the gun (+z) until rotated.
async function workshopPartGeometry(part) {
  switch (part.shape) {
    case 'box':
      return new THREE.BoxGeometry(...part.size);
    case 'cylinder': {
      const top = part.radiusTop ?? part.radius;
      const bottom = part.radiusBottom ?? part.radius;
      return new THREE.CylinderGeometry(top, bottom, part.length, 40).rotateX(Math.PI / 2);
    }
    case 'sphere':
      return new THREE.SphereGeometry(part.radius, 32, 18);
    case 'torus':
      return new THREE.TorusGeometry(part.radius, part.tube, 16, 48);
    case 'capsule':
      return new THREE.CapsuleGeometry(part.radius, part.length, 8, 24).rotateX(Math.PI / 2);
    case 'lathe': {
      const points = part.profile.map(([radius, along]) => new THREE.Vector2(radius, along));
      return new THREE.LatheGeometry(points, 48).rotateX(Math.PI / 2);
    }
    case 'extrude': {
      const { SVGLoader } = await import('https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/loaders/SVGLoader.js');
      const svg = '<svg xmlns="http://www.w3.org/2000/svg"><path d="' + part.path + '"/></svg>';
      const shapes = new SVGLoader().parse(svg).paths.flatMap((path) => SVGLoader.createShapes(path));
      if (!shapes.length) throw new Error('A mesh part has an empty extrude path.');
      const bevel = Math.min(part.bevel ?? 0, part.depth / 2);
      return new THREE.ExtrudeGeometry(shapes, {
        depth: part.depth - 2 * bevel,
        bevelEnabled: bevel > 0,
        bevelThickness: bevel,
        bevelSize: bevel,
        bevelSegments: 2,
        curveSegments: 16,
      })
        // Path x runs along the gun and y up; the depth is the thickness
        // across it, centered on the part's origin.
        .translate(0, 0, -part.depth / 2 + bevel)
        .rotateY(-Math.PI / 2);
    }
    default:
      throw new Error('Unknown mesh part shape "' + part.shape + '".');
  }
}

async function workshopParts(parts, materials, finishMaterial) {
  const made = [];
  for (const part of parts ?? []) {
    const geometry = await workshopPartGeometry(part);
    const material = typeof part.material === 'string' ?
      materials.get(part.material) : await finishMaterial(part.material ?? {});
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.set(...part.position);
    if (part.rotation) {
      mesh.rotation.set(...part.rotation.map((degrees) => degrees * workshopDegrees));
    }
    mesh.name = 'part';
    made.push(mesh);
  }
  return made;
}

// The verified Workshop gun, dressed in [materials] and changed by the
// recipe's optional mesh edits, scaled to the viewer's stage.
async function workshopModel(file, materials, mesh, finishMaterial) {
  const bytes = await verifyWorkshopFile(file);
  const { OBJLoader } = await import('https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/loaders/OBJLoader.js');
  const parsed = new OBJLoader().parse(new TextDecoder().decode(bytes));
  const workshopMesh = parsed.children[0];
  workshopMesh.material.dispose();
  const geometry = workshopMesh.geometry;
  const byZone = projectWorkshopMesh(geometry);
  geometry.computeBoundingBox();
  const length = geometry.boundingBox.max.z - geometry.boundingBox.min.z;
  const model = new THREE.Group();
  for (const zone of workshopZoneMeshes(geometry, byZone, materials, mesh?.zones)) model.add(zone);
  for (const part of await workshopParts(mesh?.parts, materials, finishMaterial)) model.add(part);
  model.rotation.y = Math.PI / 2;
  model.scale.setScalar(workshopWeapon.displayLength / length);
  return model;
}

// IndexedDB keeps the verified public Workshop file in this browser profile
// so the same local model is available across benchmark results.
async function localWorkshopFile(file) {
  const db = await new Promise((resolve, reject) => {
    const request = indexedDB.open('luma-weapon-skin', 1);
    request.onupgradeneeded = () => request.result.createObjectStore('mesh');
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  try {
    return await new Promise((resolve, reject) => {
      const transaction = db.transaction('mesh', file ? 'readwrite' : 'readonly');
      const store = transaction.objectStore('mesh');
      const key = workshopWeapon.storageKey;
      const request = file ? store.put(file, key) : store.get(key);
      transaction.oncomplete = () => resolve(request.result);
      transaction.onabort = () => reject(transaction.error);
    });
  } finally {
    db.close();
  }
}
