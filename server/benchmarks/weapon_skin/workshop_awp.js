const workshopAwpSize = 5038096;
const workshopAwpHash = '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814';
const workshopFileHint = 'Choose weapon_snip_awp.obj from Valve’s CS2 Workshop archive.';

// Projection bounds in the Workshop OBJ coordinate system. The stock and
// fore-end meet along the main housing, which Valve exports as one shell.
const workshopZones = {
  stock: { length: [-12.89, 1.5], height: [-1.55, 4.6] },
  fore_end: { length: [1.5, 21.10], height: [1.5, 4.4] },
  receiver: { length: [1.5, 12], height: [3.8, 5.52] },
  scope: { length: [-0.21, 13.75], axisHeight: 7 },
  barrel: { length: [11.04, 40.77], axisHeight: 4.53 },
  magazine: { length: [4.88, 8.2], height: [0, 3.8] },
  trim: {},
  lens: {},
};

const workshopZoneNames = Object.keys(workshopZones);

async function embeddedWorkshopFile() {
  const encoded = document.getElementById('workshop-awp-gzip').textContent.trim();
  if (!encoded) return null;
  const compressed = Uint8Array.from(atob(encoded), (character) => character.charCodeAt(0));
  const { gunzipSync } = await import('https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/libs/fflate.module.js');
  return new Blob([gunzipSync(compressed)]);
}

async function verifyWorkshopAwp(file) {
  if (file.size !== workshopAwpSize) throw new Error(workshopFileHint);
  const bytes = await file.arrayBuffer();
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  const hash = Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, '0')).join('');
  if (hash !== workshopAwpHash) throw new Error(workshopFileHint);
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

function workshopPaintZone(shell, y, z) {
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
}

function projectWorkshopAwp(geometry) {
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
    const zone = workshopPaintZone(shellAt(i), centerY, centerZ);
    const projection = workshopZones[zone];
    const mirrored = average((n) => normal.getX(n), i) > 0;
    const vertical = [i, i + 1, i + 2].map((vertex) => {
      if (projection.axisHeight !== undefined) {
        const angle = Math.atan2(
          position.getY(vertex) - projection.axisHeight,
          -position.getX(vertex),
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

  // Keep the Workshop UVs available on the geometry. The shared benchmark
  // recipe uses its own projected UVs on both the local and hosted model.
  geometry.setAttribute('uv1', geometry.getAttribute('uv'));
  geometry.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));
  geometry.clearGroups();
  const indices = [];
  workshopZoneNames.forEach((zone, index) => {
    const faces = byZone[zone];
    if (!faces.length) return;
    geometry.addGroup(indices.length, faces.length, index);
    for (const vertex of faces) indices.push(vertex);
  });
  geometry.setIndex(indices);
  return geometry;
}

async function workshopAwp(file, materials) {
  const bytes = await verifyWorkshopAwp(file);
  const { OBJLoader } = await import('https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/loaders/OBJLoader.js');
  const parsed = new OBJLoader().parse(new TextDecoder().decode(bytes));
  const workshopMesh = parsed.children[0];
  const geometry = projectWorkshopAwp(workshopMesh.geometry);
  workshopMesh.material.dispose();
  const model = new THREE.Mesh(geometry, workshopZoneNames.map((zone) => materials.get(zone)));
  model.rotation.y = Math.PI / 2;
  geometry.computeBoundingBox();
  model.scale.setScalar(5.92 / (geometry.boundingBox.max.z - geometry.boundingBox.min.z));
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
      const key = 'cs2-awp';
      const request = file ? store.put(file, key) : store.get(key);
      transaction.oncomplete = () => resolve(request.result);
      transaction.onabort = () => reject(transaction.error);
    });
  } finally {
    db.close();
  }
}
