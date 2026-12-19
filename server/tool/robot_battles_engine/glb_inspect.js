// Lightweight deterministic binary glTF 2.0 (.glb) inspector.
// Parses header, JSON chunk, and accessor bounds/triangle counts in pure JS
// (works identically in Node.js and browser without WebGL).

const GLB_MAGIC = 0x46546c67; // 'glTF'
const CHUNK_JSON = 0x4e4f534a; // 'JSON'

function componentCount(type) {
  switch (type) {
    case 'SCALAR': return 1;
    case 'VEC2': return 2;
    case 'VEC3': return 3;
    case 'VEC4': return 4;
    case 'MAT2': return 4;
    case 'MAT3': return 9;
    case 'MAT4': return 16;
    default: return 1;
  }
}

export function inspectGlb(input) {
  let bytes;
  if (input instanceof Uint8Array) {
    bytes = input;
  } else if (input instanceof ArrayBuffer) {
    bytes = new Uint8Array(input);
  } else if (typeof input === 'string') {
    const clean = input.replace(/^data:[^;]+;base64,/, '').replace(/\s+/g, '');
    if (typeof Buffer !== 'undefined') {
      bytes = new Uint8Array(Buffer.from(clean, 'base64'));
    } else {
      const bin = atob(clean);
      bytes = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    }
  } else {
    throw new Error('GLB input must be Uint8Array, ArrayBuffer, or base64 string.');
  }

  if (bytes.byteLength < 20) {
    throw new Error('GLB file is too short.');
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = view.getUint32(0, true);
  const version = view.getUint32(4, true);
  const totalLen = view.getUint32(8, true);
  if (magic !== GLB_MAGIC || version !== 2) {
    throw new Error('Invalid GLB header (expected glTF v2).');
  }
  if (totalLen > bytes.byteLength) {
    throw new Error('Truncated GLB payload.');
  }

  const chunkLen = view.getUint32(12, true);
  const chunkType = view.getUint32(16, true);
  if (chunkType !== CHUNK_JSON || 20 + chunkLen > bytes.byteLength) {
    throw new Error('Missing JSON chunk in GLB.');
  }

  const jsonBytes = bytes.subarray(20, 20 + chunkLen);
  const gltf = JSON.parse(new TextDecoder().decode(jsonBytes));
  const accessors = Array.isArray(gltf.accessors) ? gltf.accessors : [];
  const meshes = Array.isArray(gltf.meshes) ? gltf.meshes : [];
  const nodes = Array.isArray(gltf.nodes) ? gltf.nodes : [];

  let triangles = 0;
  let minX = Infinity, minY = Infinity, minZ = Infinity;
  let maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;

  for (const mesh of meshes) {
    for (const prim of mesh.primitives ?? []) {
      const mode = prim.mode ?? 4; // 4 = TRIANGLES
      if (prim.indices !== undefined && accessors[prim.indices]) {
        const count = accessors[prim.indices].count ?? 0;
        if (mode === 4) triangles += Math.floor(count / 3);
        else if (mode === 5 || mode === 6) triangles += Math.max(0, count - 2);
      } else if (prim.attributes?.POSITION !== undefined && accessors[prim.attributes.POSITION]) {
        const count = accessors[prim.attributes.POSITION].count ?? 0;
        if (mode === 4) triangles += Math.floor(count / 3);
        else if (mode === 5 || mode === 6) triangles += Math.max(0, count - 2);
      }
      const posAcc = prim.attributes?.POSITION !== undefined ? accessors[prim.attributes.POSITION] : null;
      if (posAcc && Array.isArray(posAcc.min) && Array.isArray(posAcc.max) && posAcc.min.length >= 3) {
        if (posAcc.min[0] < minX) minX = posAcc.min[0];
        if (posAcc.min[1] < minY) minY = posAcc.min[1];
        if (posAcc.min[2] < minZ) minZ = posAcc.min[2];
        if (posAcc.max[0] > maxX) maxX = posAcc.max[0];
        if (posAcc.max[1] > maxY) maxY = posAcc.max[1];
        if (posAcc.max[2] > maxZ) maxZ = posAcc.max[2];
      }
    }
  }

  const hasBounds = Number.isFinite(minX) && Number.isFinite(maxX);
  const size = hasBounds ? [maxX - minX, maxY - minY, maxZ - minZ] : [0, 0, 0];
  void componentCount;

  return {
    valid: meshes.length > 0,
    partCount: Math.max(nodes.length, meshes.length),
    meshCount: meshes.length,
    triangles,
    min: hasBounds ? [minX, minY, minZ] : [0, 0, 0],
    max: hasBounds ? [maxX, maxY, maxZ] : [0, 0, 0],
    size,
    animations: Array.isArray(gltf.animations) ? gltf.animations.map((a) => a.name || '') : [],
  };
}
