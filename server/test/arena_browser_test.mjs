import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import {
  BLOCKED_V4,
  BLOCKED_V6,
  MAX_FILE,
  PAGES,
  browserArgs,
  firewallCommands,
  parseDownloads,
  parseWindows,
  screenArgs,
  withGpuGroup,
} from '../arena_browser/runner.mjs';
import * as agent from '../agent_runner/runner.mjs';

// Checked-out text files may have Windows line endings.
const read = (rel) => fs.readFileSync(new URL(rel, import.meta.url), 'utf8').replace(/\r\n/g, '\n');

test('the browser is an ordinary one, with nothing that can drive its pages', () => {
  const args = [browserArgs(PAGES.random), browserArgs(PAGES.random, { gpu: true })].flat().join(' ');
  for (const flag of ['remote-debugging', 'enable-automation', 'headless', 'no-sandbox',
    'user-agent', 'AutomationControlled', 'load-extension']) {
    assert.ok(!args.includes(flag), flag);
  }
  for (const file of ['runner.mjs', 'Dockerfile']) {
    assert.doesNotMatch(read(`../arena_browser/${file}`), /puppeteer|playwright|xdotool|remote-debugging/i);
  }
});

test('the buttons only lead to arena.ai', () => {
  for (const url of Object.values(PAGES)) assert.equal(new URL(url).origin, 'https://arena.ai');
  const dart = read('../lib/arena_browser.dart');
  const modes = /const kArenaModes = [^{]*\{([^}]*)\}/.exec(dart)[1];
  assert.deepEqual([...modes.matchAll(/'(\w+)':/g)].map((m) => m[1]), Object.keys(PAGES));
  assert.match(dart, /kArenaMaxFileBytes = 60 \* 1024 \* 1024/);
  assert.equal(MAX_FILE, 60 * 1024 * 1024);
});

test('the screen opens no network port', () => {
  const args = screenArgs();
  assert.equal(args[args.indexOf('-rfbport') + 1], '-1');
  assert.ok(args.includes('-rfbunixpath'));
  assert.equal(args[args.indexOf('-nolisten') + 1], 'tcp');
});

test('3D draws on the GPU when there is one, else on the CPU', () => {
  assert.ok(browserArgs(PAGES.random).includes('--use-angle=swiftshader'));
  const args = browserArgs(PAGES.random, { gpu: true });
  assert.ok(args.includes('--use-angle=vulkan') && !args.includes('--use-angle=swiftshader'));
  assert.equal(args.at(-1), PAGES.random);
  const [cmd, setpriv] = withGpuGroup(990, 'chromium', ['x']);
  assert.equal(cmd, 'setpriv');
  assert.deepEqual(setpriv, ['--reuid=10301', '--regid=10301', '--groups=990', '--', 'chromium', 'x']);
});

test('window ids are read from wmctrl', () => {
  assert.deepEqual(parseWindows('0x00400002  0 host A page 0x1\n0x0040000a -1 host Sign in\n\nCannot open display.\n'),
    ['0x00400002', '0x0040000a']);
});

test('the firewall blocks what agent-runner blocks', () => {
  assert.deepEqual(BLOCKED_V4, agent.BLOCKED_V4);
  assert.deepEqual(BLOCKED_V6, agent.BLOCKED_V6);
  const theirs = JSON.stringify(agent.firewallCommands('iptables', BLOCKED_V4));
  assert.equal(JSON.stringify(firewallCommands('iptables', BLOCKED_V4)),
    theirs.replaceAll('LUMA_AGENT_OUT', 'LUMA_ARENA_OUT'));
});

test('only finished downloads are offered', () => {
  const line = (size, name) => `${size}\t1766050000.5\t${name}\0`;
  const files = parseDownloads(line(10, 'workspace.zip') + line(20, 'my page (1).html')
    + line(30, 'big.zip.crdownload') + line(0, '.org.chromium.Chromium.x') + 'nonsense\0');
  assert.deepEqual(files.map((f) => [f.name, f.size]), [['workspace.zip', 10], ['my page (1).html', 20]]);
});

test('the container shares nothing but its own folder and network', () => {
  const compose = read('../docker-compose.yml');
  const service = /\n {2}arena-browser:\n([\s\S]*?)\n {2}(?! )\S/.exec(compose)[1];
  const volumes = /\n {4}volumes:\n([\s\S]*?)\n {4}\w/.exec(service)[1]
    .split('\n').map((l) => l.trim()).filter((l) => l.startsWith('- '));
  assert.deepEqual(volumes, ['- /opt/luma-arena-browser:/control', '- arena_profile:/profile']);
  assert.match(service, /devices:\n {6}- \/dev\/dri\/renderD128:\/dev\/dri\/renderD128\n {4}\S/);
  assert.doesNotMatch(service, /env_file|ports:|docker\.sock|privileged/);
  assert.match(service, /read_only: true/);
  assert.equal(compose.match(/^ {6}- arena$/gm).length, 1);
});

test('the dashboard page keeps to its policy: no inline scripts or styles', () => {
  const html = read('../arena_browser/web/index.html');
  assert.doesNotMatch(html, /<script(?![^>]*\bsrc=)|<style|\sstyle=|\son\w+=/i);
  assert.match(read('../arena_browser/web/novnc.js').slice(0, 300), /noVNC 1\.7\.0.*MPL-2\.0/);
});
