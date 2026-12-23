# luma Sync Server — Setup Guide

luma can sync your data (notes, finance, passwords, calendar, …) between
devices through a small server that you run yourself. This guide takes you
from "I have nothing" to a working, secure sync server.

The server code lives in the [`server/`](server/) folder of this repo. This
guide covers *deploying* it; for the server's internals (architecture, API
reference, how auth/admin/rate-limiting work), see
[`server/README.md`](server/README.md) instead.

---

## 1. How it works (read this first)

```
┌────────────┐   HTTPS    ┌───────────┐        ┌──────────────────┐
│ luma (PC)  │ ─────────► │   Caddy   │ ─────► │ luma sync server │
└────────────┘            │ (TLS/443) │        │   (port 8080)    │
┌────────────┐            └───────────┘        └────────┬─────────┘
│ luma (web) │ ─────────►      ▲                        │
└────────────┘                 │               ┌────────▼─────────┐
                        Let's Encrypt          │  /data (volume)  │
                        certificate            │ encrypted blobs  │
                                               └──────────────────┘
```

**Security model (client-encrypted snapshots):**

- New sync snapshots are encrypted **on the device** with AES-256-GCM.
  Account derivation remains PBKDF2-HMAC-SHA256, normally 200,000 iterations,
  with HKDF subkeys. Legacy custom-cipher blobs remain readable. Metadata,
  account APIs, shared features and AI proxies are separate from encrypted
  snapshot contents. See [architecture and limitations](docs/security/SECURITY_ARCHITECTURE.md).
- The server never sees the account password either — the app sends a
  separate *auth key* derived from it, which the server hashes again
  before storing.
- Recovery depends on retained keys and trusted devices. There is no
  universal server recovery key or tested portable backup system. Losing
  all usable keys/devices can permanently lose data.
- Login tokens are stored hashed. Server compromise still exposes metadata,
  account verifiers and shared-feature content, and enables password guessing.
- Each account gets **3 GB** of storage by default (configurable).
- Settings sync is enabled for signed-in accounts; users select other collections in
  *Settings → Sync & account*.
- **The app does not contact the server at all until an account exists and
  has been approved.** A fresh install makes zero requests to it; the only
  calls allowed before approval are the four that create the account
  (`/auth/params`, `/auth/register`, `/auth/login`,
  `/auth/resend-verification`). Everything else — sync, the AI proxy, the
  plugin install counter — stays switched off, and the plugins that need
  the server (Cloud Files, Chat, cloud backups, product search, co-op
  rooms) show a "needs an approved account" screen instead of running.
  By default **you approve each account by hand** from the admin
  dashboard's Users tab (`LUMA_APPROVAL_MODE=manual`) — no email is sent
  and nobody waits on one. The server enforces the same rule as the app: a
  `pending` account gets `403 account_not_approved` on every authenticated
  route.

---

## 2. What you need

| Thing | Why | Cost |
|---|---|---|
| A Linux VPS (1 vCPU, 1 GB RAM, 25+ GB disk) | Runs the server 24/7 | ~€4–6/month (Hetzner, Netcup, DigitalOcean, …) |
| A domain or subdomain, e.g. `sync.yourdomain.com` | Needed for automatic HTTPS | ~€10/year (or free subdomain via DuckDNS) |
| 15–30 minutes | | |

Disk sizing: every account can store up to 3 GB, so plan
`25 GB + (3 GB × number of users)` to be safe. In practice luma snapshots
are tiny (kilobytes to a few MB).

> **No VPS? See section 9** for running it on a home PC (LAN-only) instead.

---

## 3. Prepare the VPS

SSH into the fresh server as root, then:

```bash
# Keep the system patched
apt update && apt upgrade -y

# Firewall: only SSH, HTTP and HTTPS are reachable
apt install -y ufw
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw enable

# Install Docker (official convenience script)
curl -fsSL https://get.docker.com | sh
```

Then lock SSH down to key logins. Bots try passwords on every SSH port
they find, around the clock. Put your public key on the server first
(`ssh-copy-id you@server` from your own computer), then on the server:

```bash
sudo bash ~/luma-app/server/harden-ssh.sh
```

It turns off password and keyboard-interactive logins and root login, lets
only your account in, and cuts a connection off after three wrong keys or
20 seconds. It won't run while your account has no key, and it checks the
new config with `sshd -t` before applying it. Keep your current session
open and test a new login before closing it. The script prints how to undo
it.

If SSH reaches the machine through a Cloudflare Tunnel (`ssh://localhost:22`
in the tunnel's ingress), put a Cloudflare Access application on that
hostname with a policy that allows only your own email. Without one, anyone
who knows the hostname can reach sshd with `cloudflared access ssh`.

Containers can reach your home network too: the router's admin page, every
device on the LAN, and this machine's own SSH port. Close that off, so that a
break-in stays in its container:

```bash
sudo bash ~/luma-app/server/harden-docker-network.sh
```

Containers keep the internet and each other. The rules come back at every
boot; `--undo` removes them.

---

## 4. Point your domain at the server

At your DNS provider, create an **A record**:

```
sync.yourdomain.com  →  <your VPS's public IPv4 address>
```

Wait until `ping sync.yourdomain.com` answers from the right IP (usually
minutes). HTTPS setup in the next step needs this to be live.

---

## 5. Deploy the server

Copy the `server/` folder from this repo to the VPS (or clone the repo):

```bash
# From your PC, in the repo root:
scp -r server root@<vps-ip>:/opt/luma-sync
```

Then on the VPS:

```bash
cd /opt/luma-sync

# Create your configuration
cp .env.example .env
nano .env
```

Fill in `.env`:

- `LUMA_DOMAIN` — your domain, e.g. `sync.yourdomain.com`
- `LUMA_ADMIN_KEY` — generate one with `openssl rand -hex 32`. You need it
  to reach `/admin`, which is where you approve accounts.
- Leave the rest at the defaults unless you know why you're changing them.
  Registration is **open** by default (anyone who knows the address can
  create an account) but every new account waits for **your approval**
  before it can do anything — see section 6.1. Once your accounts exist you
  can set `LUMA_ALLOW_REGISTRATION=false` and restart to close sign-ups
  entirely — see section 7.

Start it:

```bash
docker compose up -d --build
```

That's it. Caddy fetches a Let's Encrypt certificate automatically and
renews it forever. Check that everything is happy:

```bash
docker compose logs -f          # look for "listening on port 8080"
curl https://sync.yourdomain.com/health
# → {"ok":true,"name":"luma-sync-server","registration":"open"}
```

---

## 6. Connect the app

On each device, in luma:

1. **Settings → Sync & account → Sign in or create account**
2. Server address: `https://sync.yourdomain.com` (under *Self-hosted
   server*; the app fills in the default one otherwise)
3. First device: *Create account* tab → email + password. The app says the
   account is waiting for you to approve it (see 6.1). Other devices:
   *Sign in* with the same account — already-approved accounts sign in
   straight away.
4. Toggle on the features you want synced (they are all **off** by
   default). The storage bar shows usage against the 3 GB quota.

### 6.2 Optional: Continue with Google / GitHub

Fill in `LUMA_GOOGLE_OAUTH_CLIENT_ID`/`_SECRET` or the GitHub pair in `.env`
(each provider needs the callback URL registered on its side — the exact URLs
are in `.env.example`) and the sign-in screen grows a **Continue with Google**
/ **Continue with GitHub** button. Leave them blank and the buttons simply
don't appear.

The button replaces typing your address, not your passphrase. Because the
server can never see your encryption key, the app still asks for one
afterwards: a new passphrase the first time, and the existing one on every
device after that. Someone who already has an email + password account can
use the button as soon as the addresses match — the first such sign-in links
the two, and both ways in keep working.

### 6.1 Approving an account

Open `https://sync.yourdomain.com/admin` and sign in with your
`LUMA_ADMIN_KEY`. The **Users** tab lists accounts waiting for approval
first, each with an **Approve** button. Press it and the person can sign in
immediately — nothing is emailed, in either direction.

Want users to prove their email address first? Set
`LUMA_APPROVAL_MODE=email` and fill in the `LUMA_SMTP_*` settings. Entering
the emailed code creates the account officially, but it still waits for your
**Approve** (listed as "verified · awaiting approval") before it can sign in
or reach anything else on the server. Running a
server only you can reach and want no approval step at all? Set
`LUMA_APPROVAL_MODE=open`.

The **Cloud Files** plugin (install it from the plugin marketplace) uses the
same account to upload arbitrary files. They are end-to-end encrypted on the
device before upload and count against the same 3 GB quota, shown as a usage
bar inside the plugin.

Give the server address to anyone else who should be able to make an
account (each gets their own private, encrypted 3 GB).

**Password advice for users:** the account password is also the
encryption key. Long and unique; a password manager or a diceware phrase
is ideal. There is **no reset** — that's the price of the server not
being able to read anything.

---

## 7. Maintenance

### Backups

All state lives in a host directory bind-mounted into the container
(`/opt/luma-sync-data:/data` in docker-compose.yml) — back that directory
up directly, no container needed:

```bash
# Manual backup
tar czf /root/backups/luma-$(date +%F).tar.gz -C /opt/luma-sync-data .

# Automatic: crontab -e, then add (daily at 04:00, keep it simple):
0 4 * * * tar czf /root/backups/luma-$(date +\%F).tar.gz -C /opt/luma-sync-data . && find /root/backups -name 'luma-*.tar.gz' -mtime +14 -delete
```

The backups only contain ciphertext — safe to copy anywhere.

### Updating the server

The admin dashboard's "Update & restart server" button does this for you
(git pull + rebuild + recreate). It needs `LUMA_REPO_PATH` set in `.env`
(the absolute path to this repo's checkout on the host) and a small systemd
service installed once per host — the button can't safely run `docker
compose up -d --build` on its own container from inside that container, so
it hands the work to a watcher running directly on the host instead:

```bash
sudo cp server/luma-deploy-watcher.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now luma-deploy-watcher
```

The watcher heartbeats onto the shared data dir, so the dashboard says
plainly when it isn't running instead of the button appearing to do
nothing. If it reports that, check it:

```bash
systemctl status luma-deploy-watcher
```

#### System updates and rebooting from the dashboard

The dashboard's "System updates" and "Reboot server" buttons run through the
same watcher, which calls `sudo -n` (never prompts). Without a sudoers rule
those calls fail — updates are listed but not installed, and the reboot
reports FAILED. Allow exactly the command lines the watcher runs, and
nothing else (replace `youruser` with the user in
`luma-deploy-watcher.service`):

```bash
sudo tee /etc/sudoers.d/luma-deploy-watcher >/dev/null <<'EOF'
Defaults!/usr/bin/apt-get env_keep += "DEBIAN_FRONTEND"
youruser ALL=(root) NOPASSWD: /usr/bin/apt-get update -qq, /usr/bin/apt-get upgrade -y, /usr/bin/apt-get dist-upgrade -y, /usr/bin/apt-get autoremove -y, /usr/bin/ubuntu-drivers autoinstall, /usr/bin/systemctl reboot
EOF
sudo chmod 440 /etc/sudoers.d/luma-deploy-watcher
sudo visudo -c
```

Keep the arguments in those lines. An earlier version of this guide allowed
`/usr/bin/apt-get` with any arguments, and that is a root shell for anything
running as that user. For example,
`sudo apt-get update -o APT::Update::Pre-Invoke::=/bin/sh` runs a shell as
root with no password. If you set that version up, replace the file with
the one above.

After a reboot everything comes back on its own as long as Docker and the
watcher are enabled at boot (the containers already carry
`restart: unless-stopped`). Check once with:

```bash
systemctl is-enabled docker luma-deploy-watcher
```

Both should print `enabled`. A disk-encryption passphrase prompt at boot
would stop the machine before any of this starts — the dashboard gives up
waiting after ten minutes and says so.

The checkout at `LUMA_REPO_PATH` is a deploy target, not a workspace: the
watcher updates it with `git fetch` + `git reset --hard origin/<branch>`.
Local edits to tracked files (a hand-tweaked `server/docker-compose.yml`,
typically) used to abort the pull and wedge the button permanently — they
are now moved aside into a stash first, and the deploy carries on. Nothing
is lost; recover them on the host with:

```bash
git -C <LUMA_REPO_PATH> stash list
git -C <LUMA_REPO_PATH> stash show -p 'stash@{0}'
```

Anything you want to keep across deploys belongs in a commit (or in `.env`,
which is untracked and never touched).

To update manually instead:

```bash
cd /opt/luma-sync
# copy in the new server/ folder (or git pull), then:
docker compose up -d --build
```

### Changing the quota

Edit `LUMA_QUOTA_BYTES` in `.env` and `docker compose up -d`. This is the
default for **new** accounts; existing accounts keep the quota they were
created with (stored in `users.json` — you can edit it there while the
server is stopped).

### Removing a user / freeing space

Users can delete their own account in the app (Settings → Delete
account). To force-remove one yourself:

```bash
docker compose stop luma-sync
# edit /opt/luma-sync-data/users.json directly (remove the user's entry),
# delete /opt/luma-sync-data/blobs/<their-user-id>/
docker compose start luma-sync
```

### Approving accounts

`/admin` → **Users**. Pending accounts sort to the top with an **Approve**
button; the header's *Pending* counter tells you at a glance whether anyone
is waiting. Approving is instant and needs nothing from the user's side.

### Closing registration

Registration is open by default. Once everyone you care about has an
account, set `LUMA_ALLOW_REGISTRATION=false` in `.env` and restart
(`docker compose up -d`). Existing accounts keep working; no new ones can be
created. Remove the setting (or set it back to `true`) to reopen.

---

## 8. Security checklist

Things the setup above already gives you:

- [x] HTTPS everywhere (Caddy + Let's Encrypt, HSTS enabled)
- [x] The app refuses plain-HTTP servers on the public internet
- [x] Snapshot content encrypted client-side with authenticated envelopes;
      metadata/shared-feature APIs remain outside this protection
- [x] Passwords never reach the server; login secrets are PBKDF2-hashed
      again server-side with per-user salts
- [x] Login tokens stored hashed, 90-day sliding expiry
- [x] Rate limiting on all endpoints (brute-force protection)
- [x] Account enumeration prevented (fake KDF salts for unknown emails)
- [x] Per-account quota + per-upload size cap (disk exhaustion protection)
- [x] Registration can be closed once your accounts exist
      (`LUMA_ALLOW_REGISTRATION=false`)
- [x] Container runs as a non-root user; app port never exposed directly
- [x] Firewall limits the VPS to SSH/80/443
- [x] The data directory is `0700` and `secret.key` is `0600`; the server
      sets both on every start
- [x] The server container can't change anything the host runs. The wiki
      checkout is mounted read-only except for the two folders the website
      editor writes. The wiki's own compose file lives in `wiki-stack/`,
      which no container mounts, and the deploy watcher drives the wiki
      through its existing containers without running a compose file. No
      Docker socket is mounted, and the host's `/proc` (where every
      process's command line can be read) is only mounted when you set
      `LUMA_HOST_PROC_MOUNT=/proc`

Things that stay on your plate:

- [ ] Keep the VPS patched (`apt upgrade` monthly, or enable
      `unattended-upgrades`)
- [ ] Keep backups (section 7) — the server is the single copy of the
      *synced* snapshots
- [ ] Protect SSH: run `server/harden-ssh.sh` (section 3), and look through
      `~/.ssh/authorized_keys` for keys you no longer use
- [ ] Behind a Cloudflare Tunnel: set `LUMA_HTTP_LISTEN=127.0.0.1:80` and
      `LUMA_HTTPS_LISTEN=127.0.0.1:443` in `.env` so Caddy is reachable only
      through the tunnel. Docker publishes ports in front of ufw, so the
      firewall alone does not stop LAN or port-forwarded traffic. Also put a
      Cloudflare Access application (allow only your email) on the SSH
      hostname, and another on `/admin` of the sync hostname. Then bots never
      even see the admin login.
- [ ] An Access application covers one hostname. For every other one that
      reaches this server (`LUMA_EXTRA_DOMAINS`), the Caddyfile sends `/admin`
      to `LUMA_DOMAIN`; keep it that way when you add another
- [ ] Copies of `.env` hold the same keys. `chmod 600` them, and delete them
      once you no longer need them
- [ ] Don't pass secrets as command-line arguments on the host (for example
      `cloudflared --token …`). Every process can read every command line.
      Use an environment variable (`TUNNEL_TOKEN`) or a file instead.
- [ ] If your server is public, close registration once your accounts exist
      so strangers can't use your storage

---

## 9. Alternative: home server on your own PC (LAN only)

No VPS needed if syncing only needs to work inside your house/network.
The app allows plain `http://` for private addresses
(`192.168.x.x`, `10.x.x.x`, `localhost`) — traffic then stays on your LAN.

On the always-on PC (Windows works fine) the easiest path is the bundled
launcher, which compiles the server to a native exe on first run and starts
it:

```powershell
cd server
# Optionally edit the port at the top of run_local.ps1 first, then:
.\run_local.ps1
```

Or do it by hand:

```powershell
cd server
dart build cli --target bin/luma_server.dart -o build/local-bundle

$env:LUMA_DATA_DIR = "C:\luma-sync-data"
.\build\local-bundle\bundle\bin\luma_server.exe
```

> **Always run the compiled exe, not `dart run`.** The bundle reads
> nothing from the Dart pub cache at runtime, so it avoids the intermittent
> Windows "Het systeem kan het opgegeven pad niet vinden" (cannot find path)
> compile errors that antivirus scanning + a running IDE can cause. If the
> one-time `dart build cli` step itself hits that error, just run it again.
> See section 11.
>
> (`dart compile exe` no longer works: sqlite3 ships its native library via
> build hooks, which only `dart build` runs. Keep `bundle\bin\` and
> `bundle\lib\` together — the exe loads `sqlite3.dll` via `..\lib`.)

Allow it through the Windows firewall for private networks when prompted
(or: Settings → Windows Security → Firewall → Allow an app). Then in the
app use `http://<that-pc's-LAN-IP>:8080` as the server address.

To start it automatically: Task Scheduler → Create Task → trigger
"At startup" → action: run `luma_server.exe` (set the environment
variables in a small `.bat` wrapper).

> Don't port-forward this to the internet — that's what the VPS + HTTPS
> setup is for.

---

## 10. Troubleshooting

| Symptom | Fix |
|---|---|
| `curl https://…/health` fails | DNS not propagated yet, or ports 80/443 blocked. `docker compose logs caddy` shows certificate errors. |
| App says "This server does not accept new accounts" | Registration is closed (`LUMA_ALLOW_REGISTRATION=false`). Set it to `true` (or remove it) and restart to allow sign-ups. |
| App says an account is "waiting to be approved" | Working as intended: approve it from the admin dashboard's Users tab (section 6.1). Under `LUMA_APPROVAL_MODE=email` it either means the code hasn't been entered yet — the user can resend it from *Settings → Sync & account* — or, once it has ("verified · awaiting approval" on the dashboard), that the account is created and waiting for your Approve. You can approve either kind by hand. |
| A plugin shows "needs an approved account" | By design: it only works through the server, and this device has no approved account yet. Sign in once the account is approved and it switches on. |
| App says "Session expired" | Tokens expire after 90 days of inactivity — just sign in again. Data is untouched. |
| "Could not decrypt this snapshot" | The account's data was encrypted under a different password (e.g. password was changed on another device before it finished re-encrypting). Sign in again on the device that has the data and let it re-upload. |
| "Storage quota exceeded" | The account hit its 3 GB. Turn off + "delete from server" for features you don't need synced, or raise the quota (section 7). |
| Two devices edited the same feature while offline | The **newest edit wins** per feature; the older change is overwritten at the next sync. |
| Enabled a feature on a new device and local data disappeared | By design: the first time a device enables a feature that already has synced data, the server copy replaces the local one (prevents a fresh install from wiping real data). |
| Server disk full | Check `docker system df`, prune old images (`docker image prune`), grow the volume, or lower quotas. |

### API quick reference (for the curious)

See [`server/README.md`](server/README.md) for the full endpoint table, the
server's internal architecture, and how the admin dashboard's login works —
that's the developer-facing companion to this deployment guide.

---

## 11. Windows: "cannot find path" / pub-cache build errors

If `dart run` or a Flutter build fails with lots of errors like:

```
Error when reading '.../Pub/Cache/hosted/pub.dev/meta-1.18.3/lib/meta.dart':
Het systeem kan het opgegeven pad niet vinden
Error: Undefined name 'sealed'.  @sealed
```

…for packages that clearly exist, the compiler is being blocked from reading
the Dart **pub cache** mid-build. On Windows this is almost always **antivirus
(Windows Defender) real-time scanning** the cache while a build reads it,
often made worse by an IDE (IntelliJ/VS Code) whose Dart analysis server is
touching the same files at the same time. It is not a code problem — the files
exist and read fine a moment later.

**Fixes, in order of preference:**

1. **Run the server as a compiled exe** (`.\run_local.ps1`, or
   `dart build cli`). A compiled bundle reads nothing from the pub cache at
   runtime, so it never hits this. This is the recommended way to run the
   server locally.

2. **Exclude the dev directories from Windows Defender** (fixes it for the
   Flutter app too, which must read the cache on every debug run). Open
   **PowerShell as Administrator** and run:

   ```powershell
   Add-MpPreference -ExclusionPath "$env:LOCALAPPDATA\Pub\Cache"
   Add-MpPreference -ExclusionPath "$env:USERPROFILE\flutter"
   Add-MpPreference -ExclusionPath "C:\Users\ayden\Files\Intellij-Programs\luma-app"
   ```

   Excluding your SDK, package cache, and project folder from real-time
   scanning is a common and low-risk developer practice (you still download
   packages over HTTPS from pub.dev, and the rest of the system stays
   protected). Restart the build afterwards.

3. **Don't run two builds at once.** Building from a terminal while the IDE is
   also compiling/analyzing the same project multiplies the contention. Let
   one finish, or stop the app in the IDE before running a terminal build.

4. **Retry.** Because the failure is transient, simply running the command a
   second time often succeeds.
