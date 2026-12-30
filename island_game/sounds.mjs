// Takes the game's sound effects out of the Unity Asset Store packs on this PC: node sounds.mjs
//
// The packs may be used in a game but not handed on as files, so what this writes is not in the repository. Get the
// packs below for free with "Add to My Assets", then download them once in Unity's Package Manager (My Assets).
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const store = path.join(process.env.APPDATA, 'Unity', 'Asset Store-5.x');
const here = path.resolve(import.meta.dirname);
const work = path.join(here, 'Library', 'SoundPacks');
const to = path.join(here, 'Assets', 'Resources', 'Sounds');

const packs = {
  casual: 'Dustyroom/AudioSound FX/FREE Casual Game SFX Pack.unitypackage',
  nature: 'lumino/AudioSound FX/Nature Sound FX.unitypackage',
  vehicle: 'NoxSound/AudioSound FXTransportation/Vehicle - Essentials.unitypackage',
  starter: 'Olivier Girardot/AudioSound FX/Free Sound Effects Pack Starter - All categories.unitypackage',
  engine: 'Skril Studio/AudioSound FXTransportation/i6 German - Free Engine Sound Pack.unitypackage',
};

// from and to are seconds in the original, rise and fall fade it in and out, peak is how loud it ends up.
const sounds = {
  tap: { pack: 'casual', file: 'DM-CGS-21', peak: .5 },
  hover: { pack: 'casual', file: 'DM-CGS-44', peak: .12 },
  next: { pack: 'casual', file: 'DM-CGS-32', peak: .4 },
  goal: { pack: 'casual', file: 'DM-CGS-26', peak: .45 },
  treasure: { pack: 'casual', file: 'DM-CGS-18', peak: .6 },
  cheer: { pack: 'casual', file: 'DM-CGS-11', peak: .6 },
  pickup: { pack: 'casual', file: 'DM-CGS-07', peak: .5 },
  ding: { pack: 'casual', file: 'DM-CGS-45', peak: .45 },
  paper: { pack: 'casual', file: 'DM-CGS-19', peak: .4 },
  voice: { pack: 'casual', file: 'DM-CGS-03', to: .1, fall: .04, peak: .5 },
  step_wood: { pack: 'casual', file: 'DM-CGS-22', peak: .3 },
  step_stone: { pack: 'casual', file: 'DM-CGS-41', peak: .22 },
  step_grass: { pack: 'vehicle', file: 'Vehicle_Van_Drive_Grass_Exterior_Loop', from: 1, to: 1.14, rise: .03, fall: .09, peak: .28 },
  step_sand: { pack: 'vehicle', file: 'Vehicle_Van_Drive_Dirty_Ground_Exterior_Loop', from: 1, to: 1.16, rise: .04, fall: .1, peak: .25 },
  door: { pack: 'vehicle', file: 'Vehicle_Van_BackDoor_Closing_Exterior_01', peak: .6 },
  car_door: { pack: 'vehicle', file: 'Vehicle_Car_Door_Closing_Exterior_01', peak: .7 },
  chest: { pack: 'vehicle', file: 'Vehicle_Van_BackDoor_Opening_Exterior_02', from: .08, peak: .6 },
  swing: { pack: 'nature', file: 'Sword (9)', from: .1, to: .42, fall: .05, peak: .35 },
  chop: { pack: 'nature', file: 'Sword_hitting the body (6)', peak: .8 },
  strike: { pack: 'nature', file: 'Sword_hitting the brick (1)', peak: .75 },
  crumble: { pack: 'nature', file: 'Avalanche (3)', from: .16, to: 1.5, rise: .01, fall: .9, peak: .8 },
  splash: { pack: 'nature', file: 'Water (3) Loop', from: 2, to: 4.2, rise: .06, fall: 1.7, peak: .8 },
  fall: { pack: 'starter', file: 'Heavy Object Impact 4', to: 1.4, fall: .4, peak: .85 },
  jungle: { pack: 'nature', file: 'Jungle (7) Loop', peak: .5 },
  waves: { pack: 'nature', file: 'Beach (8) Loop', peak: .6 },
  street: { pack: 'vehicle', file: 'Vehicle_Van_Drive_Exterior_Loop_02', peak: .25 },
  car: { pack: 'vehicle', file: 'Vehicle_Car_Drive_Interior_Loop_02', peak: .6 },
  propeller: { pack: 'engine', file: 'low_on', peak: .5 },
};

function read(file) {
  const b = fs.readFileSync(file);
  let form, data;
  for (let p = 12; p + 8 <= b.length;) {
    const id = b.toString('latin1', p, p + 4), size = b.readUInt32LE(p + 4);
    if (id === 'fmt ') form = { kind: b.readUInt16LE(p + 8), channels: b.readUInt16LE(p + 10), rate: b.readUInt32LE(p + 12), bits: b.readUInt16LE(p + 22) };
    if (id === 'data') data = b.subarray(p + 8, Math.min(b.length, p + 8 + size));
    p += 8 + size + (size & 1);
  }
  const bytes = form.bits / 8, one = q => form.bits === 16 ? data.readInt16LE(q) / 0x8000 : form.bits === 24 ? data.readIntLE(q, 3) / 0x800000 : form.kind === 3 ? data.readFloatLE(q) : data.readInt32LE(q) / 0x80000000;
  const mono = new Float32Array(Math.floor(data.length / bytes / form.channels));
  for (let i = 0; i < mono.length; i++) for (let c = 0; c < form.channels; c++) mono[i] += one((i * form.channels + c) * bytes) / form.channels;
  return { rate: form.rate, mono };
}

function write(file, { rate, mono }) {
  const b = Buffer.alloc(44 + mono.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + mono.length * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16);
  b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(rate, 24); b.writeUInt32LE(rate * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(mono.length * 2, 40);
  mono.forEach((v, i) => b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), 44 + i * 2));
  fs.writeFileSync(file, b);
}

const tar = path.join(process.env.SystemRoot, 'System32', 'tar.exe');
fs.mkdirSync(to, { recursive: true });
let made = 0;
for (const [pack, file] of Object.entries(packs)) {
  const from = path.join(store, file);
  if (!fs.existsSync(from)) { console.log(`MISSING pack: ${path.basename(file, '.unitypackage')}`); continue; }
  const out = path.join(work, pack);
  fs.mkdirSync(out, { recursive: true });
  if (!fs.existsSync(path.join(out, 'done'))) {
    execFileSync(tar, ['-xzf', from, '-C', out, '--exclude', '*preview.png', '--exclude', '*asset.meta']);
    fs.writeFileSync(path.join(out, 'done'), '');
  }
  const names = new Map();
  for (const id of fs.readdirSync(out)) {
    const label = path.join(out, id, 'pathname');
    if (fs.existsSync(label)) names.set(path.basename(fs.readFileSync(label, 'utf8').split('\n')[0].trim(), '.wav'), path.join(out, id, 'asset'));
  }
  for (const [name, s] of Object.entries(sounds).filter(([, s]) => s.pack === pack)) {
    if (!names.has(s.file)) { console.log(`MISSING ${name}: ${s.file}`); continue; }
    const { rate, mono } = read(names.get(s.file));
    const part = mono.slice(Math.round((s.from ?? 0) * rate), s.to ? Math.round(s.to * rate) : undefined);
    let loudest = 1e-6;
    for (const v of part) loudest = Math.max(loudest, Math.abs(v));
    const rise = (s.rise ?? 0) * rate, fall = (s.fall ?? 0) * rate;
    for (let i = 0; i < part.length; i++) part[i] *= s.peak / loudest * (rise ? Math.min(1, i / rise) : 1) * (fall ? Math.min(1, (part.length - i) / fall) ** 1.5 : 1);
    write(path.join(to, `${name}.wav`), { rate, mono: part });
    made++;
  }
}
console.log(`${made} of ${Object.keys(sounds).length} sounds`);

// The music. Any one of these packs will do; the first that is there is used, and without one the game has no music.
const music = path.join(here, 'Assets', 'Resources', 'Music');
const songs = [
  { pack: /15 .*Loops in 5 Styles/i, home: /starry|night|cozy/i, travel: /harvest|festival/i, island: /morning|dew/i },
  { pack: /Casual.*Relaxing.*Music/i },
];
const everything = fs.existsSync(store) ? fs.readdirSync(store, { recursive: true }).filter(f => f.endsWith('.unitypackage')) : [];
const choice = songs.map(s => ({ ...s, file: everything.find(f => s.pack.test(path.basename(f))) })).find(s => s.file);
if (!choice) console.log('MISSING music: see the packs at the end of sounds.mjs');
else {
  const out = path.join(work, 'music');
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  execFileSync(tar, ['-xzf', path.join(store, choice.file), '-C', out, '--exclude', '*preview.png', '--exclude', '*asset.meta']);
  const tracks = fs.readdirSync(out).map(id => path.join(out, id)).filter(d => fs.existsSync(path.join(d, 'asset')))
    .map(d => ({ name: fs.readFileSync(path.join(d, 'pathname'), 'utf8').split('\n')[0].trim(), file: path.join(d, 'asset') }))
    .filter(t => /\.(wav|ogg|mp3)$/i.test(t.name)).sort((a, b) => a.name.localeCompare(b.name));
  fs.rmSync(music, { recursive: true, force: true });
  fs.mkdirSync(music, { recursive: true });
  ['home', 'travel', 'island'].forEach((song, i) => {
    const t = choice[song] && tracks.find(t => choice[song].test(path.basename(t.name))) || tracks[i % tracks.length];
    fs.copyFileSync(t.file, path.join(music, `song_${song}${path.extname(t.name).toLowerCase()}`));
    console.log(`song ${song}: ${path.basename(t.name)}`);
  });
  fs.writeFileSync(path.join(work, 'music.txt'), path.basename(choice.file, '.unitypackage'));
}
