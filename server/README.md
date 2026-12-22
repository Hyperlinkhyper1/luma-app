# luma sync server — internals

This document is for people building or maintaining the server itself.

**Deploying your own server?** You want [`../SERVER_SETUP.md`](../SERVER_SETUP.md)
instead — it's a step-by-step guide for self-hosters and doesn't require
reading any of this.

---

## What it does

A small Dart HTTP server (`shelf` + `shelf_router`) that gives the luma app
somewhere to sync to. It's intentionally simple: file-backed JSON storage
(no database server), everything held in memory and written through with
atomic replace.

- **Blob sync** (`/api/v1/sync/<collection>`) — each feature the client
  turns on uploads one opaque, already-encrypted blob per collection with
  optimistic-locking (`X-Base-Version`). The server never sees plaintext.
- **Auth** (`/api/v1/auth/*`) — email/password accounts, but the server
  never sees the real password: the client sends an already-derived *auth
  key*, which the server hashes again (PBKDF2) before storing. Login
  sessions are bearer tokens, stored hashed.
- **Family** (`/api/v1/family/*`) — shared calendar events + membership.
  Deliberately *not* zero-knowledge (sharing across accounts is
  incompatible with per-account key derivation) — secured the same way as
  the rest of the API instead: bearer auth + explicit membership checks.
- **Chat** (`/api/v1/chat/*`) — a dumb relay for the Chat plugin. Stores
  each user's X25519 public key and, once two users connect, opaque
  ciphertext blobs. Never sees a plaintext message or a private key.
- **AI proxy** (`/api/v1/ai/*`) — proxies chat completions to Mistral and
  Google using operator-configured keys (`LUMA_MISTRAL_API_KEY` /
  `LUMA_GOOGLE_API_KEY`), so individual users don't need their own. Usage
  is metered per user against rolling token/message budgets.
- **Steam price history proxy** (`/api/v1/steam/itad/*`) — same idea for
  the Steam Tools plugin: proxies IsThereAnyDeal using an operator-configured
  key (`LUMA_ITAD_API_KEY`) so users never register for one themselves.
- **Admin dashboard** (`/admin`) — a self-contained HTML+JS page (no
  build step, no external assets) showing accounts, storage, activity,
  plugin download stats, live system metrics, and a "Control panel" tab
  that can trigger a self-update (`git pull` + recompile + restart) or
  proxy a groceries-database sync.

## Code layout

```
lib/
  api.dart              Route table + every HTTP handler + the admin dashboard's HTML/CSS/JS
  store.dart             Users, sessions, collection metadata; JSON-file persistence
  family_store.dart       Families, members, invites, shared calendar events
  chat_store.dart         Chat public keys, invites, conversations, messages
  ai_usage_store.dart     Per-user rolling token/message usage for the AI proxy
  mail.dart               SMTP sending (verification links, family/chat invite emails)
  metrics.dart            Live CPU/RAM/network/disk sampling (Windows: PowerShell, Linux: /proc)
  metrics_history.dart     Downsampled metrics history for the dashboard's graphs
  ai_lab.dart, ai_lab_dataset.dart, ai_lab_teacher.dart, api_ai_lab.dart, admin_ai_lab.dart   The AI Lab (below)
  activity.dart           Admin dashboard's persisted activity-feed event type
  rate_limit.dart          In-memory sliding-window rate limiter
  util.dart                PBKDF2, constant-time compare, atomic file writes, shared regexes
bin/
  luma_server.dart         Entry point: reads env, wires up Store/Api, starts the HTTP server
```

`Api` is one large class because every handler needs the same set of
dependencies (`Store`, `ServerConfig`, `Mailer`, …) — splitting it up would
mean threading all of them through multiple classes for no real benefit at
this size.

## Running locally

```powershell
cd server
dart run bin/luma_server.dart      # run from source
.\run_local.ps1                    # PowerShell helper that sets env vars for you
```

Environment variables are documented in [`.env.example`](.env.example) —
copy it to `.env` for local runs, or set the variables directly.

> **Windows tip:** if a local `dart run` intermittently fails with pub-cache
> "cannot find path" errors, that's Windows Defender scanning the pub cache
> mid-build, not a code problem — see section 11 of `../SERVER_SETUP.md`.
> Compiling (`dart build cli`, as `.\run_local.ps1` does) sidesteps it
> entirely, since the bundle reads nothing from the pub cache at runtime.

For a containerized run matching production, see `docker-compose.yml` /
`Dockerfile` / `Caddyfile` — covered in `../SERVER_SETUP.md`.

## Auth model

- The client derives two separate secrets from the account password via
  PBKDF2 (client-side, high iteration count): an *encryption key* (never
  leaves the device) and an *auth key* (sent to the server at login).
- The server hashes the auth key again server-side (PBKDF2, 20k
  iterations — see `_serverHashIterations` in `api.dart`) before comparing
  or storing it. A stolen `users.json` doesn't hand out usable credentials.
- Unknown emails get a stable, HMAC-derived fake KDF salt from
  `/auth/params` so the response looks identical to a real account —
  prevents enumerating registered emails.
- Session tokens are 256-bit random values; only their SHA-256 hash is
  stored. Sliding expiry (`LUMA_TOKEN_TTL_DAYS`, default 90) refreshes past
  the halfway point of the token's remaining life.

### Sign in with Google / GitHub

Optional, off unless the operator sets `LUMA_{GOOGLE,GITHUB}_OAUTH_CLIENT_ID`
and `_SECRET` (see `.env.example`). The server drives the code exchange, so
the client secrets never ship inside the app binary. `oauth.dart` has the
flow in full; the shape is:

```
POST /auth/oauth/start     {provider}          → {ticket, authUrl}
  (app opens authUrl in the system browser)
GET  /auth/oauth/callback/<provider>?code&state   ← the provider redirects here
POST /auth/oauth/poll      {ticket}            → pending | ready{email, …}
POST /auth/oauth/complete  {ticket, authKey, …} → {token, …}
```

Two things this deliberately does *not* do:

- **It does not replace the passphrase.** A provider settles *which account*;
  it cannot produce the encryption key, because the server never has it.
  `/complete` still checks a client-derived auth key against the stored hash,
  exactly as `/auth/login` does — so an existing account is unlocked with the
  password it already had, and a new one has to choose a passphrase before it
  exists at all.
- **It does not trust an unverified address.** Google's `email_verified` must
  not be false, and GitHub's addresses come from `/user/emails` filtered to
  `verified` (never the public profile field). Otherwise anyone could add
  someone else's address to their own provider account and be handed the luma
  account that owns it.

Matching a provider-verified address to an existing account is what *links*
the two: the account records the provider's immutable subject id, so both the
button and the password keep working afterwards, and a later address change at
the provider still resolves to the same account.

Flows live in memory only (`OAuthFlowStore`, 10 min TTL, 500 concurrent max).
The `state` travels through the browser; the `ticket` never does, and polling
requires the ticket — so a leaked state reveals nothing. Five wrong
passphrases burn the flow.

## Admin dashboard auth

`/admin/*` requires `LUMA_ADMIN_KEY` to be set — if it isn't, every admin
route 404s instead of being reachable unauthenticated.

The dashboard itself authenticates via a cookie session (`/admin/login`
form → `HttpOnly`, `SameSite=Strict` cookie, 12h TTL, persisted across restarts) so the
admin key never has to appear in a URL, browser history, or a reverse-proxy
access log line. Non-browser callers (curl, scripts) can still authenticate
directly with the `X-Admin-Key` header. Old `?key=` bookmarks redirect to
`/admin/login` with the key removed. Sessions are bound to the current admin
key using an HMAC under `secret.key`, so rotating the admin key signs everyone
out. The dashboard also offers **Sign out all admin sessions**. Legacy session
files require a fresh sign-in after upgrading. Browser writes require an
`Origin` matching the request host; header-authenticated scripts may omit it.

Every sign-in takes a second factor: the 30-second code from an
authenticator app (RFC 6238, SHA-1, 6 digits). The first sign-in with the key
shows a setup key (and an `otpauth://` link) and asks for one code back
before the secret is kept in `admin_totp.json`; after that the login form asks
for key + code every time, and each code works for one sign-in only.
`LUMA_ADMIN_TOTP_SECRET` can supply the key instead. Scripts send the code in
`X-Admin-Totp` next to `X-Admin-Key`. Sessions are also bound to the TOTP
secret, so re-enrolling signs everyone out. To re-enroll after losing the
phone, delete `admin_totp.json` on the host. `LUMA_ADMIN_KEY` must be at least
32 characters or the dashboard stays disabled.

Failed admin attempts (wrong key or wrong code) are rate-limited separately
from successful polling: 1 per minute per IP plus 20 per hour server-wide.
A valid session cookie is checked before either budget, so neither the
dashboard's own polling nor someone else's guesses ever lock out an operator
who is already signed in.

## Rate limiting

All in-memory sliding windows (`rate_limit.dart`), reset on restart:

| Limiter | Budget | Applies to |
|---|---|---|
| General | 300 req / min per IP | Everything not listed below |
| Auth | 15 req / 10 min per IP | `/api/v1/auth/*` (except logout) |
| Resend | 3 req / 15 min per email | `/auth/resend-verification` |
| Invite | 10 req / hour per user | `/family/*/invite`, `/chat/invite` (both send email to an arbitrary address) |
| Admin fail | 10 failures / 15 min per IP | `/admin/*` — only failed key attempts count |

## API reference

All endpoints under `https://<server>/api/v1` unless noted.

```
POST /auth/params                {email}                       → KDF salt + iterations
POST /auth/register              {email, authKey, kdfSalt, …}  → token
GET  /auth/verify                ?token=…                       HTML page
POST /auth/resend-verification   {email}
POST /auth/login                 {email, authKey}               → token
GET  /auth/oauth/providers                                      → configured providers
POST /auth/oauth/start           {provider}                     → {ticket, authUrl}
GET  /auth/oauth/callback/<p>    ?code&state                     HTML page
POST /auth/oauth/poll            {ticket}                       → pending | ready
POST /auth/oauth/complete        {ticket, authKey, kdfSalt, …}  → token
POST /auth/logout                                                (auth)
POST /auth/change                {currentAuthKey, newAuthKey,…} (auth)
GET  /auth/sessions                                              (auth) → active sessions
POST /auth/sessions/<id>/revoke                                  (auth)
GET  /account                                                    (auth) → usage, quota, status, collections
POST /account/delete             {authKey}                       (auth) → wipes everything
GET  /sync/<name>                                                (auth) → encrypted snapshot
PUT  /sync/<name>                (X-Base-Version header)         (auth) → optimistic-locked upload
DELETE /sync/<name>                                               (auth)
GET  /ai/status                                                   (auth) → shared-key usage %
POST /ai/mistral/chat            (OpenAI-compatible body)         (auth) → proxied completion
POST /ai/google/chat             (OpenAI-compatible body)         (auth) → proxied completion
POST /family, GET /family, POST /family/<id>/invite, …            (auth) → see api.dart
POST /chat/invite, GET /chat/conversations, …                     (auth) → see api.dart
POST /plugins/download           {pluginId, name}                (auth) → marketplace install counter
GET  /health                                                       public
```

Every `(auth)` route also requires the account to be **approved**: a user
still in `status: "pending"` gets `403 account_not_approved` even with a
valid token, and `/account` reports the same state in its `status` field.

`LUMA_APPROVAL_MODE` decides how an account leaves `pending`, and `/health`
reports which mode is in effect:

| Mode | Who approves | On register | `/auth/resend-verification` |
|---|---|---|---|
| `manual` (default) | The operator, from `/admin` → Users → Approve | account created `pending`, no mail sent, `{status: "pending_approval", approval: "manual"}` | no-op with an explanatory message |
| `email` | The user proves the address with the emailed code (`/auth/verify-code`, which records `emailVerifiedAtMs` but leaves the account `pending`), then the operator approves it from `/admin` | same, plus the mail | re-sends the code (3 / 15 min per address) until it has been entered |
| `open` | Nobody | account created `active`, token returned immediately | no-op |

`POST /auth/login` on a pending account returns `403
account_pending_approval` in every mode; only the message differs. Once the
address is verified but the operator has not approved yet, it returns `403
account_awaiting_approval` instead, so the app shows "created, waiting for
approval" rather than asking for a code again.
The app mirrors that — a device with no approved account sends nothing but
the four handshake calls (`/auth/params`, `/auth/register`, `/auth/login`,
`/auth/resend-verification`). That is why `/plugins/download` is
authenticated: anonymous stats pings no longer exist.

## AI Lab

The dashboard's AI Lab tab trains the operator's own language models on
Google Colab, up to 8B parameters. Nothing is trained on this server.

1. **Datasets**: upload JSONL, JSON, CSV or text, write examples by hand, or
   browse Hugging Face. Opening one there reads its first rows the way the
   trainer will and says whether it works. Uploads are kept in
   `/data/ai_lab/datasets`.
   **Learn from a bigger model** makes a dataset by distillation: a model you
   pick answers your questions, and the odds it gave its 20 likeliest tokens
   are kept with every answer. Only models whose makers allow distillation are
   offered, from OpenRouter and from the server's Hugging Face, Azure, NVIDIA,
   Cloudflare, Command Code, Kado, Groq and Ollama keys. OpenAI, Google and
   Z.ai forbid it in their terms. Groq and Ollama give answers without odds.
   OpenRouter's free models are there too, and mostly give answers without
   odds. The form estimates the cost, and the teacher stops before your
   spending limit; it can carry on later. For keys other than OpenRouter's,
   both go by OpenRouter's price for the same model. What teachers use is
   booked to the AI Usage plugin of the account in `benchmarkRepairOwner`, one
   entry per 50 questions or so.
2. **New model**: fine-tune an open model, or train a small one (7M to 98M
   parameters) from scratch. Under **Input** it can also learn to take in PNG
   images (JPG and WebP work too) and audio, up to 30 seconds at a time.
   Switching one on shows recommended Hugging Face datasets for it, and ticking
   one is enough to add it. The model still answers in text. Loaded outside the
   AI Lab it reads text only: the part that takes in files is in
   `senses.safetensors`, next to the model.
3. **Get a run code** and open `ai_lab/luma_ai_lab.ipynb` in Colab. The
   notebook needs a Hugging Face token with write access, saved in Colab's
   Secrets as `HF_TOKEN`. That token never reaches this server.
4. **Train further**, once a model is ready: the same model learns from other
   datasets, or to take in images and audio. One made from scratch can also grow each time, in steps up to 3B
   parameters. It starts out giving the same answers as before, with room to
   learn more. The finished model stays in its repo until the next one
   replaces it, so a training can be cancelled. A model too big for the GPU
   (from about 0.9B on a free T4) is trained a group of layers at a time.

The notebook fetches `ai_lab/trainer.py` from here, so a trainer fix only
needs a server deploy. Loss, logs and test answers come back every few
seconds. A checkpoint goes to a private Hugging Face repo every 250 steps
(a setting), so running the
notebook again with the same code carries on after a disconnect.

```
GET  /api/v1/ai-lab/trainer.py       (run code)
GET  /api/v1/ai-lab/job?session=     (run code) -> settings; this session now owns the run
GET  /api/v1/ai-lab/datasets/<id>    (run code) -> only the run's own datasets
POST /api/v1/ai-lab/report           (run code) -> {stop}
POST /api/v1/ai-lab/chat/<next|reply|close>  (run code)
```

A run code is a bearer token for one run. Only its hash is stored, it lasts
14 days, and making a new one ends the old. If Cloudflare's bot protection
challenges Colab, add a rule that skips it for `/api/v1/ai-lab/`.

Colab's free tier [may end a session](https://research.google.com/colaboratory/faq.html)
that is mostly used through a web page outside the notebook. The test chat
works that way, so keep it short there, or set "Test chat minutes" to 0.

## Benchmarks from outside the EU

Some models' providers refuse requests from the EU. With
`LUMA_BENCHMARK_PROXY` set, every Add benchmark and Repair request (streamed,
batched, and the provider listing) goes through that HTTP proxy instead of
the host's connection; nothing else does. Compose ships one under the `vpn`
profile: `gluetun`, a Proton VPN WireGuard tunnel with a US exit and an
unpublished proxy on `gluetun:8888`. If the tunnel drops, gluetun's firewall
blocks the traffic rather than letting it out from home. Setup is in
`.env.example`; the startup log's `benchmark requests:` line shows which
route is in use.

## Isolated benchmark renderer

Compose runs previews in the separate `renderer` service. The server sends
only the selected scene bytes and camera framing to `/render` and receives a
PNG. `LUMA_RENDERER_URL=http://renderer:8081` selects this path; a service
failure is recorded on the dashboard without falling back to local rendering.
The AI judge (Tests tab) uses the same service: `/look` opens a scene, carries
out steps such as orbiting, zooming and clicking, and returns one sheet of
pictures. Rebuild the renderer together with the server, or the judge says it is
too old.

The renderer runs as a non-root user with Chromium's sandbox enabled, a
read-only filesystem, a temporary workspace, and a dedicated internal network
without internet egress. It has no `/data` or wiki mounts and no `.env` file.
Only `/dev/dri` is mapped; remove that device mapping on a host without it.
Set `LUMA_RENDERER_RENDER_GID` to the host group ID reported by
`stat -c '%g' /dev/dri/renderD128`, and `LUMA_RENDERER_VIDEO_GID` to the ID for
`/dev/dri/card0`, in the compose `.env` file. These become supplementary groups
without granting root access. Without matching device groups, Chromium uses
SwiftShader. The defaults are unprivileged unused group IDs (65534 and 65533;
compose rejects two identical entries) rather than guessed host group IDs;
adapt device names to those present on the host.

Each render is a Chromium of its own, and on SwiftShader every frame it draws
costs CPU. Three settings keep that bounded: the container is capped at
`LUMA_RENDERER_CPUS` cores (default 2); at most `LUMA_RENDERER_CONCURRENCY`
scenes render at once and the rest queue (default half the cores, at most 2);
and scenes draw at most `LUMA_PREVIEW_MAX_FPS` frames a second while they settle
(default 20; Pagoda scenes are held at 10 by `shot_control.mjs`). The service
also remembers which WebGL backend worked, so it does not launch Chromium once
per candidate backend on every render.

Scene requests are intercepted: HTML and pinned Three.js versions, model-viewer
and Tween.js are supplied from local files. Other HTTP requests, local files,
frames and forms are blocked. A dead browser proxy also blocks worker and
WebSocket connections. When a new scene needs another library version, add an
explicit pinned dependency and allowlist entry before rendering it.

`renderer-seccomp.json` is the [Playwright Chromium sandbox profile](https://github.com/microsoft/playwright/blob/v1.56.1/utils/docker/seccomp_profile.json),
licensed under Apache-2.0. It extends Docker's default profile with user
namespace calls, as described in [Playwright's Docker guide](https://playwright.dev/docs/docker).
Puppeteer's standard image recommends `SYS_ADMIN`; this setup uses the narrower
user namespace profile. The security workflow builds the image and verifies a
real PNG, sandbox startup, and blocked network requests in the isolated network.
The profile includes Docker's `clone3` ENOSYS compatibility rule so Bookworm's
glibc falls back to `clone` instead of failing to start threads. It also
allows `chroot` unconditionally: Docker drops the default `CAP_SYS_CHROOT`-gated
rule when every capability is dropped, and Chromium's sandbox chroots inside
its own user namespace (`Check failed: sys_chroot("/proc/self/fdinfo/")`
otherwise). The kernel still refuses `chroot` to the capability-less renderer
user outside that namespace.

Hosts with `kernel.apparmor_restrict_unprivileged_userns = 1` (Ubuntu 23.10
and later) deny user namespaces to Docker's default AppArmor profile, so
Chromium is killed on launch and every render fails with "Renderer failed."
`renderer-apparmor` is Docker's default profile plus `userns`. Load it with
`sudo apparmor_parser -r -W renderer-apparmor` (again after a reboot, or copy
it to `/etc/apparmor.d/`), then set `LUMA_RENDERER_APPARMOR_PROFILE=luma-renderer`
in `.env`. Check the host with `sysctl kernel.apparmor_restrict_unprivileged_userns`.

Local render commands still need Node, the dependencies in `server/tool`, and
an installed Chromium. Child processes started by `PreviewRenderService`
receive only a small runtime environment, excluding server/provider keys and
Node injection settings.

The full route table (including every family/chat sub-route and `/admin/*`)
lives at the top of `Api.handler` in `api.dart` — that's the source of
truth if this list drifts.
