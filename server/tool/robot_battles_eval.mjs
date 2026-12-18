import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(here, '../..');
const scoringUrl = new URL(
  'file:///' + path.join(repoRoot, 'assets/robot_battles/engine/scoring.js').replace(/\\/g, '/'),
);

const { evaluateContestant, normalizeContestantSubmission } = await import(scoringUrl.href);

async function readStdin() {
  const chunks = [];
  for await (const c of process.stdin) chunks.push(c);
  return Buffer.concat(chunks).toString('utf8');
}

const raw = await readStdin();
if (!raw.trim()) {
  console.error('Expected Robot Battles JSON or HTML bundle on stdin.');
  process.exit(2);
}

try {
  const contestant = normalizeContestantSubmission(raw);
  const evaluation = await evaluateContestant(contestant);
  process.stdout.write(JSON.stringify({
    evaluation,
    robot: {
      id: contestant.id,
      name: contestant.name,
      color: contestant.color ?? '#38bdf8',
      mass: contestant.mass,
      armorRating: contestant.armorRating ?? 0,
      bodies: contestant.bodies ?? [],
      parts: contestant.parts ?? [],
      joints: contestant.joints ?? [],
      weapon: contestant.weapon ?? null,
      animations: contestant.animations ?? {},
      blueprint: contestant.blueprint ?? {},
    },
  }));
} catch (err) {
  console.error(String(err?.message ?? err));
  process.exit(1);
}
