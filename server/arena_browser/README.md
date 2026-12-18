# arena-browser

One ordinary Chromium on the server, shown in the admin dashboard and used
there by hand, for benchmark entries from [arena.ai](https://arena.ai). In the
dashboard: **Tests → arena.ai browser** (`/admin/arena`).

## Playing a match

1. Sign in to arena.ai in the streamed browser, once. The sign-in is kept.
2. Pick the benchmark, then **Random 1v1** or **Pick two**, and press **Open
   on arena.ai**. **Agent** runs a single model in Arena's Agent Mode.
3. Press **Copy prompt to browser**, click Arena's text box and press Ctrl+V.
4. Compare the results and vote on their page. Arena shows the names after it.
5. Download each result there, or press its copy button and then **Use copied
   code**. Files appear under **Files**, already unpacked.
6. Fill in the names and who won, untick a model you don't want, and press
   **Add to benchmarks**.

A zip becomes one page: scripts, styles and pictures that `index.html` loads
from the zip are put into it. A project that still has to be built (a Vite or
Next.js source tree) is refused with that reason. `cathedral` and the tests
that use luma's own tools are not offered.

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

| Variable (`server/.env`) | Default | What |
|---|---|---|
| `LUMA_ARENA_MEMORY` | `4g` | Memory cap |
| `LUMA_ARENA_CPUS` | `3` | CPU cap. 3D previews are drawn on the CPU, so they are slow |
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
