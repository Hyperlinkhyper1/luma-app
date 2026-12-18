import * as THREE from '../../model_viewer/vendor/build/three.module.min.js';
import { OrbitControls } from '../../model_viewer/vendor/examples/jsm/controls/OrbitControls.js';
import { GLTFLoader } from '../../model_viewer/vendor/examples/jsm/loaders/GLTFLoader.js';
import { fromQ } from '../engine/fixed_math.js';
import {
  ARENA_HALF_M,
  ARENA_WALL_HEIGHT_M,
  ARENA_SPAWN_POINTS,
} from '../engine/physics.js';

export function createArenaRenderer(container) {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0c101a);
  scene.fog = new THREE.Fog(0x0c101a, 24, 52);

  const width = container.clientWidth || 960;
  const height = container.clientHeight || 600;

  const fixedCamera = new THREE.PerspectiveCamera(44, width / height, 0.1, 100);
  fixedCamera.position.set(0, 12.5, 14.5);
  fixedCamera.lookAt(0, 0.4, 0);

  const orbitCamera = new THREE.PerspectiveCamera(48, width / height, 0.1, 100);
  orbitCamera.position.set(10.5, 9.0, 11.5);

  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(width, height);
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.08;
  container.innerHTML = '';
  container.appendChild(renderer.domElement);

  const controls = new OrbitControls(orbitCamera, renderer.domElement);
  controls.enableDamping = true;
  controls.dampingFactor = 0.08;
  controls.target.set(0, 0.4, 0);
  controls.maxPolarAngle = Math.PI * 0.48;
  controls.minDistance = 4;
  controls.maxDistance = 30;
  controls.update();

  // Lighting
  const hemi = new THREE.HemisphereLight(0xcbe2ff, 0x1d2230, 0.85);
  scene.add(hemi);

  const dirLight = new THREE.DirectionalLight(0xfff4e0, 1.8);
  dirLight.position.set(9, 16, 10);
  dirLight.castShadow = true;
  dirLight.shadow.mapSize.set(2048, 2048);
  dirLight.shadow.camera.near = 2;
  dirLight.shadow.camera.far = 42;
  dirLight.shadow.camera.left = -11;
  dirLight.shadow.camera.right = 11;
  dirLight.shadow.camera.top = 11;
  dirLight.shadow.camera.bottom = -11;
  scene.add(dirLight);

  const rimLight = new THREE.DirectionalLight(0x60a5fa, 0.55);
  rimLight.position.set(-10, 8, -10);
  scene.add(rimLight);

  const arenaGroup = new THREE.Group();
  const actorsGroup = new THREE.Group();
  const fxGroup = new THREE.Group();
  scene.add(arenaGroup, actorsGroup, fxGroup);

  const gltfLoader = new GLTFLoader();
  let cameraMode = 'fixed';
  let robotVisuals = new Map();
  let projectileMeshes = new Map();
  const sparks = [];

  function buildArena(hazard = 'none', spawnCount = 4) {
    while (arenaGroup.children.length > 0) {
      arenaGroup.remove(arenaGroup.children[0]);
    }

    const size = ARENA_HALF_M * 2;
    const floorMat = new THREE.MeshStandardMaterial({
      color: 0x1b2232,
      roughness: 0.78,
      metalness: 0.18,
    });

    if (hazard === 'pit') {
      // Build 4 floor slabs around the central 2.8m x 2.8m pit opening
      const pitHalf = 1.4;
      const sideW = ARENA_HALF_M - pitHalf;
      const addSlab = (w, d, x, z) => {
        const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, 0.4, d), floorMat);
        mesh.position.set(x, -0.2, z);
        mesh.receiveShadow = true;
        arenaGroup.add(mesh);
      };
      addSlab(size, sideW, 0, -(pitHalf + sideW * 0.5));
      addSlab(size, sideW, 0, pitHalf + sideW * 0.5);
      addSlab(sideW, pitHalf * 2, -(pitHalf + sideW * 0.5), 0);
      addSlab(sideW, pitHalf * 2, pitHalf + sideW * 0.5, 0);

      // Pit shaft and glowing hazard core
      const shaftMat = new THREE.MeshStandardMaterial({ color: 0x111520, roughness: 0.9 });
      const wallT = 0.14;
      const shaftH = 2.6;
      for (const [w, d, x, z] of [
        [pitHalf * 2, wallT, 0, -pitHalf - wallT * 0.5],
        [pitHalf * 2, wallT, 0, pitHalf + wallT * 0.5],
        [wallT, pitHalf * 2, -pitHalf - wallT * 0.5, 0],
        [wallT, pitHalf * 2, pitHalf + wallT * 0.5, 0],
      ]) {
        const wMesh = new THREE.Mesh(new THREE.BoxGeometry(w, shaftH, d), shaftMat);
        wMesh.position.set(x, -shaftH * 0.5, z);
        arenaGroup.add(wMesh);
      }

      const pitGlow = new THREE.Mesh(
        new THREE.PlaneGeometry(pitHalf * 2, pitHalf * 2),
        new THREE.MeshBasicMaterial({ color: 0xdc2626, transparent: true, opacity: 0.42 }),
      );
      pitGlow.rotation.x = -Math.PI / 2;
      pitGlow.position.y = -2.2;
      arenaGroup.add(pitGlow);

      const rimMat = new THREE.MeshStandardMaterial({
        color: 0xf59e0b,
        emissive: 0x7c2d12,
        emissiveIntensity: 0.45,
        roughness: 0.5,
      });
      const rim = new THREE.Mesh(new THREE.BoxGeometry(pitHalf * 2 + 0.2, 0.03, 0.1), rimMat);
      for (const z of [-pitHalf - 0.05, pitHalf + 0.05]) {
        const r = rim.clone();
        r.position.set(0, 0.015, z);
        arenaGroup.add(r);
      }
      const rimSide = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.03, pitHalf * 2), rimMat);
      for (const x of [-pitHalf - 0.05, pitHalf + 0.05]) {
        const r = rimSide.clone();
        r.position.set(x, 0.015, 0);
        arenaGroup.add(r);
      }
    } else {
      const floor = new THREE.Mesh(new THREE.BoxGeometry(size, 0.4, size), floorMat);
      floor.position.set(0, -0.2, 0);
      floor.receiveShadow = true;
      arenaGroup.add(floor);
    }

    // Subtle floor grid
    const grid = new THREE.GridHelper(size, 16, 0x384664, 0x263047);
    grid.position.y = 0.005;
    arenaGroup.add(grid);

    // Optional central ramp hazard
    if (hazard === 'ramp') {
      const rampMat = new THREE.MeshStandardMaterial({
        color: 0x334155,
        roughness: 0.6,
        metalness: 0.35,
      });
      const deck = new THREE.Mesh(new THREE.BoxGeometry(3.6, 0.45, 3.6), rampMat);
      deck.position.set(0, 0.225, 0);
      deck.castShadow = true;
      deck.receiveShadow = true;
      arenaGroup.add(deck);

      // Sloped wedges from |x|=4.0 to |x|=1.8
      const slopeLen = 2.2;
      const slopeH = 0.45;
      const hyp = Math.hypot(slopeLen, slopeH);
      const angle = Math.atan2(slopeH, slopeLen);
      for (const sx of [-1, 1]) {
        const wedge = new THREE.Mesh(new THREE.BoxGeometry(hyp, 0.08, 3.2), rampMat);
        wedge.position.set(sx * 2.9, slopeH * 0.5 - 0.03, 0);
        wedge.rotation.z = sx > 0 ? -angle : angle;
        wedge.castShadow = true;
        wedge.receiveShadow = true;
        arenaGroup.add(wedge);
      }
    }

    // Arena perimeter walls
    const wallMat = new THREE.MeshStandardMaterial({
      color: 0x2b364d,
      roughness: 0.55,
      metalness: 0.4,
    });
    const trimMat = new THREE.MeshStandardMaterial({
      color: 0x60a5fa,
      emissive: 0x1d4ed8,
      emissiveIntensity: 0.4,
    });
    const wt = 0.5;
    const wh = ARENA_WALL_HEIGHT_M;
    const wallDefs = [
      [size + wt * 2, wh, wt, 0, wh * 0.5, -(ARENA_HALF_M + wt * 0.5)],
      [size + wt * 2, wh, wt, 0, wh * 0.5, ARENA_HALF_M + wt * 0.5],
      [wt, wh, size, -(ARENA_HALF_M + wt * 0.5), wh * 0.5, 0],
      [wt, wh, size, ARENA_HALF_M + wt * 0.5, wh * 0.5, 0],
    ];
    for (const [w, h, d, x, y, z] of wallDefs) {
      const wall = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMat);
      wall.position.set(x, y, z);
      wall.castShadow = true;
      wall.receiveShadow = true;
      arenaGroup.add(wall);

      const trim = new THREE.Mesh(new THREE.BoxGeometry(w > d ? w : 0.06, 0.06, d > w ? d : 0.06), trimMat);
      trim.position.set(x, wh + 0.03, z);
      arenaGroup.add(trim);
    }

    // Spawn point markers
    const padCount = Math.max(4, spawnCount);
    for (let i = 0; i < padCount && i < ARENA_SPAWN_POINTS.length; i++) {
      const sp = ARENA_SPAWN_POINTS[i];
      const pad = new THREE.Mesh(
        new THREE.RingGeometry(0.45, 0.62, 24),
        new THREE.MeshBasicMaterial({
          color: i < 4 ? 0x38bdf8 : 0xa78bfa,
          side: THREE.DoubleSide,
          transparent: true,
          opacity: 0.55,
        }),
      );
      pad.rotation.x = -Math.PI / 2;
      pad.position.set(sp.x, 0.012, sp.z);
      arenaGroup.add(pad);
    }
  }

  function partGeometry(part) {
    const hx = fromQ(part.halfExtentsQ[0]);
    const hy = fromQ(part.halfExtentsQ[1]);
    const hz = fromQ(part.halfExtentsQ[2]);
    if (part.shape === 'sphere') {
      return new THREE.SphereGeometry(fromQ(part.radiusQ), 18, 14);
    }
    if (part.shape === 'cylinder') {
      const r = Math.max(hx, hz);
      return new THREE.CylinderGeometry(r, r, hy * 2, 16);
    }
    return new THREE.BoxGeometry(hx * 2, hy * 2, hz * 2);
  }

  function syncMatchRobots(match) {
    while (actorsGroup.children.length > 0) {
      actorsGroup.remove(actorsGroup.children[0]);
    }
    robotVisuals = new Map();

    for (const robot of match.robots) {
      const bodyGroups = new Map();
      const partMeshes = new Map();

      for (const body of robot.bodies) {
        const bg = new THREE.Group();
        for (const part of body.parts) {
          const geom = partGeometry(part);
          const mat = new THREE.MeshStandardMaterial({
            color: new THREE.Color(part.color || robot.color),
            roughness: part.role === 'wheel' ? 0.85 : 0.42,
            metalness: part.role === 'wheel' ? 0.15 : 0.48,
          });
          const mesh = new THREE.Mesh(geom, mat);
          mesh.position.set(
            fromQ(part.localPosQ[0]),
            fromQ(part.localPosQ[1]),
            fromQ(part.localPosQ[2]),
          );
          mesh.quaternion.set(
            fromQ(part.localQuatQ[0]),
            fromQ(part.localQuatQ[1]),
            fromQ(part.localQuatQ[2]),
            fromQ(part.localQuatQ[3]),
          );
          mesh.castShadow = true;
          mesh.receiveShadow = true;
          bg.add(mesh);
          partMeshes.set(part.id, { mesh, baseColor: new THREE.Color(part.color || robot.color) });
        }
        actorsGroup.add(bg);
        bodyGroups.set(body.id, bg);
      }

      // Guard aura ring attached to root body
      const rootGroup = bodyGroups.get(robot.rootBody.id);
      const guardRing = new THREE.Mesh(
        new THREE.TorusGeometry(0.68, 0.035, 10, 28),
        new THREE.MeshBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.7 }),
      );
      guardRing.rotation.x = Math.PI / 2;
      guardRing.position.y = 0.08;
      guardRing.visible = false;
      if (rootGroup) rootGroup.add(guardRing);

      robotVisuals.set(robot.id, { bodyGroups, partMeshes, guardRing });
    }
  }

  function spawnHitSpark(pos) {
    const geom = new THREE.SphereGeometry(0.14, 8, 8);
    const mat = new THREE.MeshBasicMaterial({ color: 0xfbbf24, transparent: true, opacity: 0.95 });
    const mesh = new THREE.Mesh(geom, mat);
    mesh.position.set(pos[0], pos[1], pos[2]);
    fxGroup.add(mesh);
    sparks.push({ mesh, life: 12 });
  }

  function update(match) {
    for (const robot of match.robots) {
      const vis = robotVisuals.get(robot.id);
      if (!vis) continue;
      for (const body of robot.bodies) {
        const bg = vis.bodyGroups.get(body.id);
        if (!bg) continue;
        bg.position.set(fromQ(body.pos[0]), fromQ(body.pos[1]), fromQ(body.pos[2]));
        bg.quaternion.set(
          fromQ(body.quat[0]),
          fromQ(body.quat[1]),
          fromQ(body.quat[2]),
          fromQ(body.quat[3]),
        );
      }
      vis.guardRing.visible = robot.alive && robot.guarding;
      for (const part of robot.parts) {
        const pm = vis.partMeshes.get(part.id);
        if (!pm) continue;
        if (!robot.alive || part.destroyed) {
          pm.mesh.material.color.setHex(0x27272a);
          pm.mesh.material.opacity = part.destroyed ? 0.35 : 0.6;
          pm.mesh.material.transparent = true;
        } else {
          pm.mesh.material.color.copy(pm.baseColor);
          pm.mesh.material.transparent = false;
        }
      }
    }

    // Update projectiles
    const activeIds = new Set();
    for (const proj of match.projectiles) {
      activeIds.add(proj.id);
      let mesh = projectileMeshes.get(proj.id);
      if (!mesh) {
        mesh = new THREE.Mesh(
          new THREE.SphereGeometry(0.1, 10, 10),
          new THREE.MeshBasicMaterial({ color: new THREE.Color(proj.color || '#38bdf8') }),
        );
        fxGroup.add(mesh);
        projectileMeshes.set(proj.id, mesh);
      }
      mesh.position.set(fromQ(proj.posQ[0]), fromQ(proj.posQ[1]), fromQ(proj.posQ[2]));
    }
    for (const [id, mesh] of projectileMeshes.entries()) {
      if (!activeIds.has(id)) {
        fxGroup.remove(mesh);
        projectileMeshes.delete(id);
      }
    }

    // Hit sparks
    for (const hit of match.hitEvents) {
      spawnHitSpark(hit.pos);
    }
    for (let i = sparks.length - 1; i >= 0; i--) {
      const s = sparks[i];
      s.life--;
      const scale = 1 + (12 - s.life) * 0.14;
      s.mesh.scale.setScalar(scale);
      s.mesh.material.opacity = Math.max(0, s.life / 12);
      if (s.life <= 0) {
        fxGroup.remove(s.mesh);
        sparks.splice(i, 1);
      }
    }
  }

  function renderFrame() {
    if (cameraMode === 'orbit') {
      controls.update();
      renderer.render(scene, orbitCamera);
    } else {
      renderer.render(scene, fixedCamera);
    }
  }

  function setCameraMode(mode) {
    cameraMode = mode === 'orbit' ? 'orbit' : 'fixed';
    controls.enabled = cameraMode === 'orbit';
  }

  function resize() {
    const w = container.clientWidth || 960;
    const h = container.clientHeight || 600;
    fixedCamera.aspect = w / h;
    fixedCamera.updateProjectionMatrix();
    orbitCamera.aspect = w / h;
    orbitCamera.updateProjectionMatrix();
    renderer.setSize(w, h);
  }

  return {
    THREE,
    gltfLoader,
    buildArena,
    syncMatchRobots,
    update,
    renderFrame,
    setCameraMode,
    resize,
    dispose() {
      controls.dispose();
      renderer.dispose();
    },
  };
}
