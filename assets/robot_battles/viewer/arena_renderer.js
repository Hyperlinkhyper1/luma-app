import * as THREE from '../../model_viewer/vendor/build/three.module.min.js';
import { OrbitControls } from '../../model_viewer/vendor/examples/jsm/controls/OrbitControls.js';
import { fromQ } from '../engine/fixed_math.js';
import {
  ARENA_HALF_M,
  ARENA_WALL_HEIGHT_M,
  ARENA_SPAWN_POINTS,
  arenaSurfaceAt,
} from '../engine/physics.js';

export function createArenaRenderer(container) {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0c101a);
  scene.fog = new THREE.Fog(0x0c101a, 24, 52);

  const width = container.clientWidth || 960;
  const height = container.clientHeight || 600;

  const camera = new THREE.PerspectiveCamera(44, width / height, 0.1, 100);
  camera.position.set(0, 9, 13);

  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(width, height);
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.08;
  container.replaceChildren();
  container.appendChild(renderer.domElement);

  const controls = new OrbitControls(camera, renderer.domElement);
  controls.enableDamping = true;
  controls.dampingFactor = 0.08;
  controls.target.set(0, 0.4, 0);
  controls.maxPolarAngle = Math.PI * 0.48;
  controls.minDistance = 4;
  controls.maxDistance = 30;
  controls.update();

  // The camera keeps the robots in view until the viewer moves it.
  let following = true;
  let onFollowChange = () => {};
  const focus = new THREE.Vector3(0, 0.4, 0);
  let spread = 7;
  let orbitAngle = Math.PI * 0.25;
  controls.addEventListener('start', () => setFollowing(false));

  function setFollowing(on) {
    if (following === on) return;
    following = on;
    if (on) orbitAngle = Math.atan2(camera.position.x - controls.target.x, camera.position.z - controls.target.z);
    onFollowChange(on);
  }

  function followFight(dtS) {
    orbitAngle += dtS * 0.05;
    const narrow = Math.max(1, 1.5 / camera.aspect);
    const distance = Math.min(24, (5.4 + spread * 1.45) * narrow);
    const wanted = new THREE.Vector3(
      focus.x + Math.sin(orbitAngle) * distance * 0.82,
      focus.y + distance * 0.57,
      focus.z + Math.cos(orbitAngle) * distance * 0.82,
    );
    const ease = 1 - Math.exp(-dtS * 2.2);
    camera.position.lerp(wanted, ease);
    controls.target.lerp(focus, ease);
  }

  // Lighting
  const hemi = new THREE.HemisphereLight(0xdcebff, 0x4a5470, 2.4);
  scene.add(hemi);

  const dirLight = new THREE.DirectionalLight(0xfff4e0, 3);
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

  const rimLight = new THREE.DirectionalLight(0x9cc4ff, 1.5);
  rimLight.position.set(-10, 8, -10);
  scene.add(rimLight);

  const arenaGroup = new THREE.Group();
  const actorsGroup = new THREE.Group();
  const fxGroup = new THREE.Group();
  scene.add(arenaGroup, actorsGroup, fxGroup);

  let robotVisuals = new Map();
  let projectileMeshes = new Map();
  const sparks = [];

  function buildArena(hazard = 'none', spawnCount = 4) {
    while (arenaGroup.children.length > 0) {
      arenaGroup.remove(arenaGroup.children[0]);
    }

    const size = ARENA_HALF_M * 2;
    const floorMat = new THREE.MeshStandardMaterial({
      color: 0x2a3248,
      roughness: 0.85,
      metalness: 0,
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
    const grid = new THREE.GridHelper(size, 16, 0x6b7ba0, 0x4a5876);
    grid.position.y = 0.005;
    arenaGroup.add(grid);

    // Optional central ramp hazard
    if (hazard === 'ramp') {
      const rampMat = new THREE.MeshStandardMaterial({
        color: 0x64748b,
        roughness: 0.7,
        metalness: 0,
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
      color: 0x36415a,
      roughness: 0.7,
      metalness: 0,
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
    if (part.shape === 'cone') {
      return new THREE.ConeGeometry(Math.max(hx, hz), hy * 2, 18);
    }
    if (part.shape === 'cylinder') {
      const r = Math.max(hx, hz);
      return new THREE.CylinderGeometry(r, r, hy * 2, 16);
    }
    return new THREE.BoxGeometry(hx * 2, hy * 2, hz * 2);
  }

  function syncMatchRobots(match) {
    for (const group of [actorsGroup, fxGroup]) {
      group.traverse((o) => { o.geometry?.dispose(); o.material?.dispose(); });
      group.clear();
    }
    sparks.length = 0;
    projectileMeshes = new Map();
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
            metalness: part.role === 'wheel' ? 0 : 0.12,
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

      // A ring in the fighter's own colour, to tell two grey robots apart
      const teamRing = new THREE.Mesh(
        new THREE.RingGeometry(0.72, 0.84, 40),
        new THREE.MeshBasicMaterial({ color: robot.color, transparent: true, opacity: 0.85, side: THREE.DoubleSide, depthWrite: false }),
      );
      teamRing.rotation.x = -Math.PI / 2;
      actorsGroup.add(teamRing);

      robotVisuals.set(robot.id, { bodyGroups, partMeshes, guardRing, teamRing, fired: 0, down: false });
    }
  }

  function addFx(mesh, life, grow, velocity = null) {
    fxGroup.add(mesh);
    sparks.push({ mesh, life, total: life, grow, velocity, opacity: mesh.material.opacity });
  }

  function glow(color, opacity) {
    return new THREE.MeshBasicMaterial({ color, transparent: true, opacity, depthWrite: false, side: THREE.DoubleSide });
  }

  function flyingBits(pos, count, color, size, speed, life) {
    for (let i = 0; i < count; i++) {
      const bit = new THREE.Mesh(new THREE.BoxGeometry(size, size, size), glow(color, 1));
      bit.position.set(pos[0], Math.max(0.1, pos[1]), pos[2]);
      const a = Math.random() * Math.PI * 2;
      const v = speed * (0.4 + Math.random() * 0.6);
      addFx(bit, life, 0, new THREE.Vector3(Math.cos(a) * v, v * (0.5 + Math.random()), Math.sin(a) * v));
    }
  }

  function spawnHitSpark(pos) {
    const mesh = new THREE.Mesh(new THREE.SphereGeometry(0.14, 8, 8), glow(0xfbbf24, 0.95));
    mesh.position.set(pos[0], pos[1], pos[2]);
    addFx(mesh, 12, 0.14);
    flyingBits(pos, 7, 0xffd27a, 0.035, 3.2, 26);
  }

  // How far a melee swing reaches, drawn for a moment in front of the robot
  function spawnSwing(robot) {
    const reach = Math.max(0.5, fromQ(robot.weapon.rangeQ));
    const mesh = new THREE.Mesh(
      new THREE.RingGeometry(reach * 0.55, reach, 24, 1, -Math.PI * 0.8, Math.PI * 0.6),
      glow(robot.color, 0.45),
    );
    const q = robot.rootBody.quat;
    const fwd = new THREE.Vector3(0, 0, 1).applyQuaternion(
      new THREE.Quaternion(fromQ(q[0]), fromQ(q[1]), fromQ(q[2]), fromQ(q[3])),
    );
    mesh.rotation.set(-Math.PI / 2, 0, Math.atan2(fwd.x, fwd.z));
    const p = robot.rootBody.pos;
    mesh.position.set(fromQ(p[0]), Math.max(0.15, fromQ(p[1])), fromQ(p[2]));
    addFx(mesh, 14, 0.005);
  }

  function spawnKnockout(robot) {
    const p = robot.rootBody.pos.map(fromQ);
    const blast = new THREE.Mesh(new THREE.SphereGeometry(0.4, 18, 12), glow(0xff8a3d, 0.8));
    blast.position.set(p[0], Math.max(0.3, p[1]), p[2]);
    addFx(blast, 26, 0.16);
    flyingBits(p, 26, robot.color, 0.08, 5.5, 60);
  }

  // One 60th of a second of sparks and debris; also runs after the last tick
  function stepEffects() {
    for (let i = sparks.length - 1; i >= 0; i--) {
      const s = sparks[i];
      s.life--;
      s.mesh.scale.setScalar(1 + (s.total - s.life) * s.grow);
      if (s.velocity) {
        s.velocity.y -= 9.81 / 60;
        s.mesh.position.addScaledVector(s.velocity, 1 / 60);
        if (s.mesh.position.y < 0.04) {
          s.mesh.position.y = 0.04;
          s.velocity.multiplyScalar(0.4);
          s.velocity.y = Math.abs(s.velocity.y);
        }
      }
      s.mesh.material.opacity = Math.max(0, s.opacity * (s.life / s.total));
      if (s.life <= 0) {
        fxGroup.remove(s.mesh);
        s.mesh.geometry.dispose();
        s.mesh.material.dispose();
        sparks.splice(i, 1);
      }
    }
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
      vis.teamRing.visible = robot.alive;
      const at = robot.rootBody.pos;
      const surface = arenaSurfaceAt(match.hazard, at[0], at[2]);
      vis.teamRing.position.set(fromQ(at[0]), (surface ? fromQ(surface.yQ) : 0) + 0.02, fromQ(at[2]));
      if (robot.stats.weaponsFired > vis.fired && robot.weapon.type === 'melee') spawnSwing(robot);
      vis.fired = robot.stats.weaponsFired;
      if (!robot.alive && !vis.down) {
        vis.down = true;
        if (!robot.disqualified) spawnKnockout(robot);
      }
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
    stepEffects();

    // Where the camera looks: the middle of whoever is still standing
    const standing = match.robots.filter((r) => r.alive);
    const seen = standing.length > 0 ? standing : match.robots;
    const mid = [0, 0];
    for (const r of seen) {
      mid[0] += fromQ(r.rootBody.pos[0]) / seen.length;
      mid[1] += fromQ(r.rootBody.pos[2]) / seen.length;
    }
    focus.set(mid[0], 0.4, mid[1]);
    spread = Math.max(1, ...seen.map((r) => Math.hypot(fromQ(r.rootBody.pos[0]) - mid[0], fromQ(r.rootBody.pos[2]) - mid[1])));
  }

  function renderFrame(dtS = 1 / 60) {
    if (following) followFight(dtS);
    controls.update();
    renderer.render(scene, camera);
  }

  // Where a robot's name tag goes, in pixels, or null when it is out of view
  function tagPosition(robot) {
    const p = robot.rootBody.pos;
    const v = new THREE.Vector3(fromQ(p[0]), Math.max(0, fromQ(p[1])) + 1.15, fromQ(p[2])).project(camera);
    if (v.z > 1) return null;
    return {
      x: (v.x * 0.5 + 0.5) * renderer.domElement.clientWidth,
      y: (-v.y * 0.5 + 0.5) * renderer.domElement.clientHeight,
    };
  }

  function resize() {
    const w = container.clientWidth || 960;
    const h = container.clientHeight || 600;
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h);
  }

  return {
    THREE,
    buildArena,
    syncMatchRobots,
    update,
    stepEffects,
    renderFrame,
    tagPosition,
    setFollowing,
    onFollowChange(listener) { onFollowChange = listener; },
    resize,
    dispose() {
      controls.dispose();
      renderer.dispose();
    },
  };
}
