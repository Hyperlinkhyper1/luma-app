// Points every plugins/<id>/manifest.json at the screenshots rendered into
// plugins/<id>/screenshots/. The first entry is the detail page's hero
// background, the rest fill the column beside the write-up.
//
//   node tool/plugin_screenshots/update_manifests.cjs

const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..', '..', 'plugins');

// The shot that shows a plugin at its best goes behind its header.
const hero = {
  calculator: 'graph.jpg',
  'data-management': 'chart.jpg',
  'groceries-list': 'list.jpg',
  'mind-map': 'map.jpg',
  school: 'timetable.jpg',
  'small-games': 'blackjack.jpg',
  'subway-builder': 'map.jpg',
};

for (const id of fs.readdirSync(root)) {
  const manifestPath = path.join(root, id, 'manifest.json');
  if (!fs.existsSync(manifestPath)) continue;
  const dir = path.join(root, id, 'screenshots');
  const shots = fs.existsSync(dir)
    ? fs.readdirSync(dir).filter((f) => /\.(jpe?g|png|webp)$/i.test(f)).sort()
    : [];
  const lead = hero[id];
  if (lead && shots.includes(lead)) shots.splice(0, 0, ...shots.splice(shots.indexOf(lead), 1));

  const text = fs.readFileSync(manifestPath, 'utf8');
  const list = `"screenshots": [${shots.map((s) => JSON.stringify(s)).join(', ')}]`;
  let next;
  if (/"screenshots"\s*:\s*\[[^\]]*\]/.test(text)) {
    next = text.replace(/"screenshots"\s*:\s*\[[^\]]*\]/, list);
  } else {
    next = text.replace(/\n(\s*)"i18n"\s*:/, (m, indent) => `\n${indent}${list},\n${indent}"i18n":`);
    if (next === text) next = text.replace(/\n\}\s*$/, `,\n  ${list}\n}\n`);
  }
  JSON.parse(next);
  if (next !== text) fs.writeFileSync(manifestPath, next);
  console.log(`${id.padEnd(22)} ${shots.length ? shots.join(', ') : '(none)'}`);
}
