// Writes lib/airline_game_prompt.dart: the brief for the algorithm test, with
// the rules in the engine's own words. Run from server/ after a change to the
// engine: node tool/airline_game_prompt.mjs
import fs from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

import { AIRLINE_NAMES } from './airline_game_engine/world.js';
import { Match } from './airline_game_engine/match.js';
import { ANSWER_FORMAT, rulesText } from './airline_game_engine/view.js';

export function promptFile() {
  const view = new Match({ names: AIRLINE_NAMES }).view(0);
  const { routes, rules, ...rest } = view;
  const sample = { ...rest, routes: [routes[0], '... all routes, also those nobody flies'], rules: { ...rules, bases: '...', aircraft: '...', service: '...', kinds: '...', rebate: '...' } };
  const text = `# AIRLINE GAME: WRITE THE ALGORITHM

Write an algorithm that runs an airline by itself for five years. It plays against the algorithms of three other AI models and an airline with fixed rules, all in one market. Nobody helps it while it plays: there is no model behind it, only your code.

It is called at the beginning of every quarter, 20 times in a match. It gets the state of its airline and gives back its orders. All airlines decide at the same time.

Your algorithm is judged over many matches with other good and bad months, other prices of fuel and other markets, so a plan that only works with good luck loses. A bankrupt airline is worth nothing.

# THE RULES

${rulesText(view)}

# WHAT YOUR CODE GETS

\`decide(state)\`, where \`state\` looks like this at the start of a match:

${JSON.stringify(sample, null, 1)}

- \`routes[].mine\` is what you fly now, or null. \`lastQuarter\` is your own result there: passengers, how full (0 to 1) and result before aircraft and crew. \`planned\` holds your plans that have not begun.
- \`routes[].others\` is what the others flew last quarter: \`{ airline, type, weekly, ticketAbout }\`. It is empty in month 1.
- \`rules.aircraft\`, \`rules.service\`, \`rules.kinds\` (with \`season\`, twelve numbers from January) and \`rules.bases\` hold every number above.
- \`months3\` is your last three months, \`history\` what you ordered before, \`fixedCosts\` your bills of the next three months.
- \`memory\` is what you gave back as \`memory\` last time (any JSON up to 20,000 characters), or null.

# WHAT IT GIVES BACK

An object like this, with everything you do not want to change left out:

${ANSWER_FORMAT}

- \`month\` in \`routes\` is the month from which a plan counts; without it, it is the earliest possible one.
- You can add \`memory\`.
- A decision counts as a whole. If anything in it is not possible, nothing of it happens that quarter, and there is no second try. So check cash, hours and limits yourself.

# LIMITS

- Plain JavaScript without modules, network, files, DOM, timers or a clock. \`Math.random()\` gives the same numbers in every match.
- At most one second for a decision and 200,000 characters of code.
- An error or a decision that takes too long means that nothing changes that quarter.

# YOUR ANSWER

One complete HTML page that explains your strategy to a reader in a few short paragraphs, with the algorithm in this element:

<script type="text/plain" id="airline-strategy" data-name="A short name for your strategy">
function decide(state) {
  return { note: "why" };
}
</script>

The code must not contain the text "</script". Test it in your head on month 1, on a quarter in which an ordered aircraft arrives, and on the last year.
`;
  if (text.includes("'''")) throw new Error('The brief can\'t hold three quotes.');
  return `// Written by tool/airline_game_prompt.mjs. Change the engine or that file instead.
const kAirlineAlgorithmPrompt = r'''
${text}''';
`;
}

if (process.argv[1]?.endsWith('airline_game_prompt.mjs')) {
  await fs.writeFile(fileURLToPath(new URL('../lib/airline_game_prompt.dart', import.meta.url)), promptFile());
}
