#!/usr/bin/env node
// CLI bridge that lets a coding-agent harness call luma's Longitude tools
// through runner.mjs's per-job loopback HTTP bridge (TOOL_BRIDGE_URL /
// TOOL_BRIDGE_TOKEN).

import fs from 'node:fs/promises';
import { realpathSync } from 'node:fs';
import http from 'node:http';
import { fileURLToPath } from 'node:url';

function usage() {
  return [
    'Usage:',
    '  luma-tool <tool_name> [--file <json-file> | @<json-file> | <json>]',
    '  luma-tool <tool_name> < args.json',
    '  luma-tool step [--file <markdown-file> | @<markdown-file> | <text>]',
    '  luma-tool step < step.md',
  ].join('\n');
}

async function readStdin() {
  if (process.stdin.isTTY) return '';
  const chunks = [];
  for await (const chunk of process.stdin) chunks.push(chunk);
  return Buffer.concat(chunks).toString('utf8');
}

export async function parseCliArgs(argv, { readFile = (p) => fs.readFile(p, 'utf8'), readStdinFn = readStdin } = {}) {
  const args = argv.slice(2);
  if (args.length === 0 || args[0] === '--help' || args[0] === '-h') {
    return { help: true };
  }
  const name = args[0].trim();
  const rest = args.slice(1);
  let payload = '';
  if (rest.length === 0) {
    payload = await readStdinFn();
  } else if ((rest[0] === '--file' || rest[0] === '-f') && rest[1]) {
    payload = await readFile(rest[1]);
  } else if (rest[0].startsWith('@') && rest[0].length > 1) {
    payload = await readFile(rest[0].slice(1));
  } else {
    payload = rest.join(' ');
  }
  if (name === 'step') {
    return { type: 'step', text: payload };
  }
  return { type: 'tool', name, argsRaw: payload.trim() ? payload : '{}' };
}

export function postBridge(url, token, body, { timeoutMs = 20 * 60 * 1000 } = {}) {
  return new Promise((resolve, reject) => {
    const parsed = new URL('/call', url);
    const data = Buffer.from(JSON.stringify(body), 'utf8');
    const req = http.request(
      {
        hostname: parsed.hostname,
        port: parsed.port,
        path: parsed.pathname,
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
          'Content-Length': data.length,
        },
        timeout: timeoutMs,
      },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          let json;
          try {
            json = JSON.parse(text);
          } catch {
            reject(new Error(`Bridge returned HTTP ${res.statusCode}: ${text.slice(0, 400)}`));
            return;
          }
          if (res.statusCode !== 200) {
            reject(new Error(json?.error || `Bridge returned HTTP ${res.statusCode}`));
            return;
          }
          resolve(json);
        });
      },
    );
    req.on('timeout', () => {
      req.destroy(new Error('Tool call timed out waiting for luma-sync.'));
    });
    req.on('error', reject);
    req.end(data);
  });
}

async function main() {
  const parsed = await parseCliArgs(process.argv);
  if (parsed.help) {
    console.log(usage());
    process.exit(0);
  }
  const url = process.env.TOOL_BRIDGE_URL;
  const token = process.env.TOOL_BRIDGE_TOKEN;
  if (!url || !token) {
    console.error('luma-tool is only available during a Longitude tool benchmark run.');
    process.exit(2);
  }
  const res = await postBridge(url, token, parsed);
  const answer = typeof res.answer === 'string' ? res.answer : '';
  if (answer) process.stdout.write(answer.endsWith('\n') ? answer : `${answer}\n`);
  process.exit(res.ok ? 0 : 1);
}

function isMain() {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
}

if (isMain()) {
  main().catch((e) => {
    console.error(String(e?.message ?? e));
    process.exit(2);
  });
}
