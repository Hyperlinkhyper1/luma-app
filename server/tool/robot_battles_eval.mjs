// The engine is a copy of assets/robot_battles/engine, which the renderer's
// image can't reach. renderer_isolation_test.mjs checks that they are the same.
import { evaluateContestant, normalizeContestantSubmission } from './robot_battles_engine/scoring.js';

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
