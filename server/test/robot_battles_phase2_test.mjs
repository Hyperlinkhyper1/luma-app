import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';

import { validateRobotContract } from '../../assets/robot_battles/engine/contract.js';
import {
  auditAiSource,
  createNodeAiSandbox,
} from '../../assets/robot_battles/engine/ai_sandbox.js';
import {
  createMatch,
  stepMatch,
  runMatchToEnd,
  buildSensorSnapshot,
  applyDamage,
} from '../../assets/robot_battles/engine/match.js';
import { toQ } from '../../assets/robot_battles/engine/fixed_math.js';
import {
  createMeleeReferenceRobot,
  createRangedReferenceRobot,
} from '../../assets/robot_battles/engine/reference_robots.js';

test('reference robots pass all Phase 2 contract limits', () => {
  const m = validateRobotContract(createMeleeReferenceRobot());
  const r = validateRobotContract(createRangedReferenceRobot());
  assert.equal(m.valid, true, m.violations.join('; '));
  assert.equal(r.valid, true, r.violations.join('; '));
});

test('mass > 40 kg is rejected and disqualifies contestant with logged reason', () => {
  const heavy = createMeleeReferenceRobot('heavy');
  heavy.mass = 40.5;
  const check = validateRobotContract(heavy);
  assert.equal(check.valid, false);
  assert.ok(check.violations.some((v) => /40 kg/i.test(v)));

  const res = runMatchToEnd({
    seed: 11,
    robots: [heavy, createRangedReferenceRobot('legal')],
  });
  assert.equal(res.resultType, 'disqualification');
  assert.equal(res.winnerId, 'legal_1');
  assert.equal(res.robots[0].disqualified, true);
  assert.match(res.robots[0].disqualifyReason, /40 kg/i);
});

test('bounding box > 1.5 m on x, y, or z is disqualified', () => {
  for (const [axisIdx, label] of [[0, 'x'], [1, 'y'], [2, 'z']]) {
    const wide = createMeleeReferenceRobot(`wide_${label}`);
    wide.parts[0].size = [
      axisIdx === 0 ? 1.55 : 0.6,
      axisIdx === 1 ? 1.55 : 0.3,
      axisIdx === 2 ? 1.55 : 0.8,
    ];
    const check = validateRobotContract(wide);
    assert.equal(check.valid, false, `axis ${label} should fail`);
    assert.ok(check.violations.some((v) => new RegExp(`Bounding box ${label}`, 'i').test(v)));
  }
});

test('parts > 40 and triangles > 20 000 are disqualified', () => {
  const manyParts = createMeleeReferenceRobot('many_parts');
  manyParts.parts = Array.from({ length: 41 }, (_, i) => ({
    id: `p_${i}`,
    bodyId: 'chassis',
    role: i === 0 ? 'chassis' : 'decor',
    shape: 'box',
    offset: [0, 0, 0],
    size: [0.2, 0.2, 0.2],
    mass: 0.5,
    hp: 3,
    triangles: 12,
  }));
  const checkParts = validateRobotContract(manyParts);
  assert.equal(checkParts.valid, false);
  assert.ok(checkParts.violations.some((v) => /Part count 41/i.test(v)));

  const highPoly = createMeleeReferenceRobot('high_poly');
  highPoly.parts[0].triangles = 20001;
  const checkTris = validateRobotContract(highPoly);
  assert.equal(checkTris.valid, false);
  assert.ok(checkTris.violations.some((v) => /Triangle count/i.test(v)));
});

test('weapon limits enforce max 1 weapon, range <= 3 m, damage <= 30, cooldown >= 0.5 s', () => {
  const twoWeapons = createMeleeReferenceRobot('two_w');
  twoWeapons.parts[1].isWeapon = true;
  assert.equal(validateRobotContract(twoWeapons).valid, false);

  const longRange = createRangedReferenceRobot('long_r');
  longRange.weapon.range = 3.2;
  assert.equal(validateRobotContract(longRange).valid, false);

  const highDmg = createRangedReferenceRobot('high_d');
  highDmg.weapon.damage = 31;
  assert.equal(validateRobotContract(highDmg).valid, false);

  const fastCd = createRangedReferenceRobot('fast_c');
  fastCd.weapon.cooldown = 0.45;
  assert.equal(validateRobotContract(fastCd).valid, false);
});

test('armor > 50% is disqualified, and armor draws from energy when blocking hits', () => {
  const overArmor = createMeleeReferenceRobot('over_armor');
  overArmor.armorRating = 0.55;
  assert.equal(validateRobotContract(overArmor).valid, false);

  const combinedOver = createMeleeReferenceRobot('comb_over');
  combinedOver.armorRating = 0.35;
  combinedOver.guardArmorBonus = 0.2;
  assert.equal(validateRobotContract(combinedOver).valid, false);

  // Armor draws energy on mitigation and stops mitigating at 0 energy
  const bot = createMeleeReferenceRobot('armored');
  bot.armorRating = 0.4;
  bot.guardArmorBonus = 0.1;
  const attacker = createRangedReferenceRobot('atk');
  const match = createMatch({ seed: 3, robots: [bot, attacker] });
  const target = match.robots[0];
  const eBefore = target.energyQ;
  const dmgWithEnergy = applyDamage(match, target, toQ(20), match.robots[1], 'hull', 'test');
  assert.ok(target.energyQ < eBefore, 'armor mitigation must draw energy');
  assert.ok(dmgWithEnergy < 14, `expected armored damage < 14, got ${dmgWithEnergy}`);

  target.energyQ = 0;
  const dmgNoEnergy = applyDamage(match, target, toQ(20), match.robots[1], 'hull', 'test');
  assert.ok(dmgNoEnergy >= 19.5, `with 0 energy armor stops mitigating, got ${dmgNoEnergy}`);
});

test('AI exceeding 5 ms per tick idles that tick and records overtimeTicks', async () => {
  const slowSource = `
    export function update(sensors) {
      const start = Date.now();
      while (Date.now() - start < 15) {}
      return { drive: 1, turn: 1, weapon: true, guard: false };
    }
  `;
  // Date isn't even exposed in VM sandbox; test real CPU spin loop exceeding 5ms!
  const spinSource = `
    export function update(sensors) {
      let x = 0;
      for (let i = 0; i < 50000000; i++) x += i;
      return { drive: 1, turn: x > 0 ? 1 : 0, weapon: true, guard: false };
    }
  `;
  const sandbox = await createNodeAiSandbox(spinSource, { timeoutMs: 5 });
  const slowBot = createMeleeReferenceRobot('slow');
  slowBot.aiSandbox = sandbox;
  const fastBot = createRangedReferenceRobot('fast');

  const match = createMatch({ seed: 9, robots: [slowBot, fastBot] });
  stepMatch(match);

  const slowState = match.robots[0];
  assert.equal(slowState.stats.overtimeTicks, 1);
  assert.equal(slowState.lastCmd.drive, 0);
  assert.equal(slowState.lastCmd.turn, 0);
  assert.equal(slowState.lastCmd.weapon, false);
  assert.equal(slowState.lastCmd.guard, false);
  assert.ok(match.logs.some((l) => l.type === 'ai_timeout' && l.robotId === slowState.id));
  sandbox.dispose();
});

test('sandbox blocks network, storage, DOM, and hides other robots private state', async () => {
  assert.equal(auditAiSource('fetch("https://evil.test"); export function update(){ return {}; }').ok, false);
  assert.equal(auditAiSource('localStorage.getItem("x"); export function update(){ return {}; }').ok, false);
  assert.equal(auditAiSource('document.cookie; export function update(){ return {}; }').ok, false);

  // Even if someone obfuscates access to process/require/fetch/document in node:vm, they are undefined
  const probeSource = `
    export function update(sensors) {
      const g = (k) => (typeof globalThis !== 'undefined' ? globalThis[k] : undefined);
      const hasProcess = typeof process !== 'undefined' || Boolean(g('pro' + 'cess'));
      const hasRequire = typeof require !== 'undefined' || Boolean(g('req' + 'uire'));
      const hasFetch = Boolean(g('fet' + 'ch'));
      const hasDoc = Boolean(g('docu' + 'ment'));
      if (hasProcess || hasRequire || hasFetch || hasDoc) {
        return { drive: -1, turn: 0, weapon: false, guard: false };
      }
      const n = sensors.nearestRobot();
      return { drive: n.found ? 1 : 0, turn: 0, weapon: false, guard: false };
    }
  `;
  const sandbox = await createNodeAiSandbox(probeSource);
  const b1 = createMeleeReferenceRobot('probe');
  b1.aiSandbox = sandbox;
  const b2 = createRangedReferenceRobot('other');
  const match = createMatch({ seed: 4, robots: [b1, b2] });

  const snap = buildSensorSnapshot(match, match.robots[0]);
  assert.equal('energy' in snap.nearestRobot, false);
  assert.equal('aiUpdate' in snap.nearestRobot, false);
  assert.equal('cooldownRemaining' in snap.nearestRobot, false);

  const res = sandbox.runTick(snap);
  assert.equal(res.timedOut, false);
  assert.equal(res.cmd.drive, 1);
  sandbox.dispose();

  // Verify browser sandbox uses <iframe sandbox="allow-scripts"> without allow-same-origin
  const sandboxFile = fs.readFileSync(
    path.join(process.cwd(), 'assets/robot_battles/engine/ai_sandbox.js'),
    'utf8',
  );
  assert.match(sandboxFile, /setAttribute\('sandbox',\s*'allow-scripts'\)/);
  assert.doesNotMatch(sandboxFile, /allow-same-origin/);
});
