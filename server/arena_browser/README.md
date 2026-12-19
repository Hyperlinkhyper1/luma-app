# arena-browser

One ordinary Chromium on the server, shown in the admin dashboard and used
there by hand, for benchmark entries from [arena.ai](https://arena.ai). In the
dashboard: **Tests → arena.ai browser** (`/admin/arena`).

## Playing a match

1. Sign in to arena.ai in the streamed browser, once. The sign-in is kept.
2. Pick the benchmark, then **Random 1v1** or **Pick two**, and press **Open
   on arena.ai**. **Agent** runs a single model in Arena's Agent Mode: fill in
   the model and reasoning level to see which benchmarks it still needs, and
   click one to pick it. Any entry counts as done, however it was made.
3. Press **Copy prompt to browser**, click Arena's text box and press Ctrl+V.
4. Compare the results and vote on their page. Arena shows the names after it.
5. Download each result there, or press its copy button and then **Use copied
   code**. Files appear under **Files**, already unpacked.
6. Fill in the names and who won, untick a model you don't want, and press
   **Add to benchmarks**.

A zip becomes one page: scripts, styles and pictures that `index.html` loads
from the zip are put into it. A project that still has to be built (a Vite or
Next.js source tree) is refused with that reason, and its whole zip is
committed to the benchmarks repository as `broken/<name>-<id>.zip`, to be fixed
by hand. That needs `LUMA_BENCHMARK_GITHUB_TOKEN`. Nothing reads the folder
back: add the fixed page to `scenes/` and the manifest. `cathedral` and the tests
that use luma's own tools are not offered.

Saved entries also appear in AI Usage, under the project "arena.ai
(estimated)". Arena shows no token counts, so they come from the test, the
reasoning level and the model (`lib/arena_usage.dart`). An entry counts when its
description mentions arena.ai: add that to an older one to include it.

## What stays manual, and why

Arena's [terms](https://help.arena.ai/articles/5629909088-terms-of-use) allow
one account per person, and no programmatic access or extraction. So there is
one browser with one account, and luma does nothing on the page: no debugging
port, no automation, no reading of what is on it. Typing, voting and
downloading are the operator's own clicks. Keep it that way. The terms also
limit distributing output, so publishing an entry is the operator's call.

Models that are needed in bulk belong on Arena's official API or another key
under **Add benchmark**.

## How it is kept apart

- **Own container and network.** No `/data`, no `.env`, no server keys, no
  Docker socket. `runner.mjs` rejects outbound traffic to private and
  link-local ranges before the browser may start, and the browser stays off if
  that fails.
- **No open port.** The screen is a Unix socket in `/opt/luma-arena-browser`,
  which only luma-sync's user and root here can open. luma-sync hands it to a
  signed-in dashboard session as a WebSocket, checks that the page asking is
  its own, and cuts it when that session ends.
- **Least privilege.** The screen and browser run as `arena`, without
  capabilities and with Chromium's sandbox on. The image is read-only.
- **The sign-in** lives on the `arena_profile` volume. To forget it, remove
  the container and that volume.

## Setting it up

**Update & restart server** builds and starts it. By hand, in
`~/luma-app/server`:

```sh
docker compose up -d --build luma-sync arena-browser
docker compose logs -f arena-browser
```

Chromium's sandbox needs the same host setup as the renderer: on Ubuntu 23.10
and later, load `renderer-apparmor` and set
`LUMA_RENDERER_APPARMOR_PROFILE=luma-renderer` (see `../README.md`).

Nothing runs until someone opens the screen. It stops after 60 minutes without
a viewer, so a long generation survives closing the tab.

The window is minimized after 20 seconds without a viewer, and a dashboard tab
left in the background for 20 seconds stops being one. A generation goes on,
but 3D previews stop drawing, which otherwise costs whole cores. `wmctrl` does
that; it manages windows and can't click or type in a page.

3D is drawn on the host's GPU through `/dev/dri/renderD128`, the only device in
the container. The log says which one it uses: `browser started, drawing on the
GPU`. On a host without that device, remove it from the compose file.

| Variable (`server/.env`) | Default | What |
|---|---|---|
| `LUMA_ARENA_MEMORY` | `4g` | Memory cap |
| `LUMA_ARENA_CPUS` | `3` | CPU cap |
| `LUMA_ARENA_GPU` | `auto` | `off` draws 3D on the CPU, which is slow |
| `LUMA_ARENA_IDLE_MINUTES` | `60` | Minutes without a viewer before it stops |

## The VNC client

`web/novnc.js` is noVNC 1.7.0 (MPL-2.0, `web/novnc.LICENSE.txt`), unmodified
and bundled into one file:

```sh
npm i --ignore-scripts @novnc/novnc@1.7.0 esbuild@0.28.2
npx esbuild node_modules/@novnc/novnc/core/rfb.js --bundle --minify \
  --format=esm --target=es2022 --outfile=novnc.js
```

Keep the licence line at the top of the file when updating it.
