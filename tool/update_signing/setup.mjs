// Turns on signed updates, once: makes the Ed25519 key pair, saves a backup of
// the private key outside the repository, and hands both halves to GitHub for
// release.yml.
//
//   node tool/update_signing/setup.mjs            create and install the keys
//   node tool/update_signing/setup.mjs --check    test the key format only
//
// Keep the backup. An app built with the public key installs nothing that isn't
// signed with the matching private key, so losing it ends in-app updates.

import { spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PRIVATE = 'UPDATE_SIGNING_PRIVATE_KEY';
const PUBLIC = 'UPDATE_SIGNING_PUBLIC_KEY';
const backup = path.join(os.homedir(), 'luma-update-signing-key.txt');

const base64 = (urlSafe) => Buffer.from(urlSafe, 'base64url').toString('base64');

/** A key pair as release.yml and the app read it: 32 raw bytes, base64. */
function makeKeys() {
  const { privateKey, publicKey } = crypto.generateKeyPairSync('ed25519');
  const seed = base64(privateKey.export({ format: 'jwk' }).d);
  const pub = base64(publicKey.export({ format: 'jwk' }).x);

  const readSeed = crypto.createPrivateKey({
    key: Buffer.concat([
      Buffer.from('302e020100300506032b657004220420', 'hex'),
      Buffer.from(seed, 'base64'),
    ]),
    format: 'der',
    type: 'pkcs8',
  });
  const readPub = crypto.createPublicKey({
    key: { kty: 'OKP', crv: 'Ed25519', x: Buffer.from(pub, 'base64').toString('base64url') },
    format: 'jwk',
  });
  const message = Buffer.from('luma');
  const signature = crypto.sign(null, message, readSeed);
  const sizesFit = [seed, pub].every((k) => Buffer.from(k, 'base64').length === 32);
  if (!sizesFit || !crypto.verify(null, message, readPub, signature)) {
    throw new Error('The new keys do not work together. Nothing was changed.');
  }
  return { seed, pub };
}

function gh(args, input) {
  const result = spawnSync('gh', args, { input, encoding: 'utf8' });
  if (result.error || result.status !== 0) {
    throw new Error(`gh ${args.slice(0, 2).join(' ')} failed: ${result.error?.message ?? result.stderr.trim()}`);
  }
  return result.stdout;
}

function main() {
  const keys = makeKeys();
  if (process.argv.includes('--check')) {
    console.log('The key format is right. Nothing was saved or uploaded.');
    return;
  }

  const existing = [
    ...JSON.parse(gh(['secret', 'list', '--json', 'name'])),
    ...JSON.parse(gh(['variable', 'list', '--json', 'name'])),
  ].map((entry) => entry.name);
  if (existing.includes(PRIVATE) || existing.includes(PUBLIC)) {
    throw new Error('GitHub already has a signing key. Replacing it would stop updates for everyone who has that key built in.');
  }

  fs.writeFileSync(backup, `${keys.seed}\n`, { flag: 'wx', mode: 0o600 });
  // The private half goes first: an app that knows the public key refuses a
  // release that nobody signed.
  gh(['secret', 'set', PRIVATE], keys.seed);
  gh(['variable', 'set', PUBLIC, '--body', keys.pub]);
  console.log(`Signed updates are on from the next release.

The private key is saved in ${backup}
Move it to your password manager, then delete that file.`);
}

try {
  main();
} catch (e) {
  console.error(e.code === 'EEXIST' ? `${backup} already exists. Move it away first.` : e.message);
  process.exitCode = 1;
}
