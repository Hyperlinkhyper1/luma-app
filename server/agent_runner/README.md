# agent-runner

Coding-agent CLIs that write benchmark scenes on their free tiers. In the
admin dashboard: **Tests → Add benchmark → Agent harness**. Scenes made this
way carry the **Agent** tag (one-call API runs carry **API**), in the
roster's `harness` field, at the start of their description, and as a pill on
the app's banners.

| Harness | Command it runs | Free how |
|---|---|---|
| OpenCode | `opencode run --model M --format json …` | OpenCode Zen's free models, no key |
| Kilo | `kilo run --auto --model M --format json …` | Kilo Gateway free models (Kilo account) |
| Cline | `cline --json --auto-approve true --model M …` | Cline's rotating free models (Cline account) |
| Gemini CLI | `gemini -p … --yolo -m M --output-format json` | Free sign-in moved to Antigravity CLI in June 2026; use an AI Studio key |
| Qwen Code | `qwen -p … --yolo -m M --output-format json` | Qwen OAuth free tier ended April 2026; use any OpenAI-compatible key |
| Kimi CLI | `kimi -p … --output-format stream-json` | Kimi Code sign-in |
| Freebuff | selects the model and types the prompt in the terminal UI | Account allowance, with metered one-hour sessions. Experimental |
| Mistral Vibe | `vibe -p … --auto-approve --output streaming --model M` | Vibe's free allowance with a Mistral account, no API key |

iFlow CLI shut down in April 2026, and Antigravity CLI has no headless mode,
so neither is here. To add a harness: an entry in `harnesses.mjs`, its
install in the `Dockerfile`, and the same id in `kAgentHarnessIds` /
`kAgentHarnessNames` (`lib/agent_jobs.dart`); `test/agent_runner_test.mjs`
fails until the two lists match.

## How it is kept apart

Free tiers often train on what they see, so an agent sees as little as possible.

- **Own container.** No `/data`, no `.env`, no server keys, no Docker
  socket. It shares only `/opt/luma-agent-jobs` with luma-sync (prompts in,
  pages out), a folder only luma-sync's user and root here can open.
- **Own network.** `agents` reaches the internet, and nothing else is on it.
  Before taking any job, `runner.mjs` rejects outbound traffic to private,
  loopback-other-than-DNS and link-local ranges, so an agent can't reach
  this host, the other containers or the home LAN. If that firewall fails
  to come up, the runner refuses every job.
- **A user per harness.** Each CLI runs as its own uid with a `0700` home
  (its sign-in) on the `agent_homes` volume and a `0700` work area on a
  tmpfs. One harness can't read another's credentials or work.
- **An empty folder per job.** The folder holds `PROMPT.md` and nothing
  else, and is deleted when the job ends, along with every process that
  harness's user left running.
- **Least privilege.** Root in the container keeps only SETUID/SETGID,
  CHOWN and NET_ADMIN. Harness users get no capabilities, and
  `no-new-privileges` stops them gaining any. The image is read-only, so
  the CLIs can't update themselves; bump the pins in the `Dockerfile`.

## Setting it up

On the server, in `~/luma-app/server`:

```sh
docker compose up -d --build agent-runner   # first build downloads ~1–2 GB
docker compose up -d luma-sync              # picks up LUMA_AGENT_JOBS_DIR
docker compose logs -f agent-runner         # "starting", then no firewall error
```

After this, every **Update & restart server** rebuilds the runner too.

In **Tests → Add benchmark → Agent harness**, click **Sign in** and follow
the CLI prompt in the dashboard. For Gemini and Qwen, **Configure API key**
saves the provider settings in the harness's private home. The runner keeps
one login or benchmark active per harness. Provider flows that require a
browser redirect to localhost need a separate sign-in method.

For host-side setup, sign each harness in as its own user:

```sh
docker compose exec agent-runner agent-login opencode          # optional: other providers
docker compose exec agent-runner agent-login kilo
docker compose exec agent-runner agent-login cline
docker compose exec agent-runner agent-login kimi
docker compose exec agent-runner agent-login freebuff          # then run it once:
docker compose exec agent-runner agent-login freebuff --       # accept first-run notices, then quit
docker compose exec agent-runner agent-login vibe              # browser sign-in, not "Use an API key"
docker compose exec agent-runner agent-login gemini shell      # write GEMINI_API_KEY=… to ~/.gemini/.env
docker compose exec agent-runner agent-login qwen shell        # write OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL to ~/.qwen/.env
```

Device-code and paste-a-key sign-ins work. A browser redirect to localhost
doesn't, because the container has no browser. Don't sign a harness in while
it has a test running: the end of a job stops every process its user has.

Mistral Vibe doesn't use `LUMA_MISTRAL_API_KEY`. It signs in to a Mistral
account with a device code and spends that account's Vibe allowance, so it
works without any API key. Leave pay-as-you-go off in the Mistral console and
it stops when the allowance runs out instead of charging. Its models appear in
the picker once it is signed in (`vibe_models.py` fetches the account's list);
those that need a paid plan are left out. Its connectors are off, so a test can't reach the account's mail or files.

The dialog's agent panel shows which harnesses are installed, signed in,
busy or queued.
It also shows the Freebuff account's available models, balance and reported
session prices. Freebuff applies its own account limits when the CLI starts a
session. Its catalog keys models by opaque ids (`m-8db1ccbba6`), so the picker
names them after the model instead (`freebuff:deepseek-v4.1-flash`) and offers
the reasoning levels the catalog lists for each. The benchmark runner checks
the selected model and level in the CLI before submitting the benchmark prompt
and gives each Freebuff job up to one hour.

## Settings (`server/.env`)

| Variable | Default | What |
|---|---|---|
| `LUMA_AGENT_MEMORY` | `4g` | Memory cap for the whole runner |
| `LUMA_AGENT_CPUS` | `2` | CPU cap |
| `LUMA_AGENT_WORK_SIZE` | `4g` | tmpfs for job folders |
| `LUMA_AGENT_ALLOW_LAN` | empty | `1` skips the firewall. Don't. |

A run may take 75 minutes, plus up to 45 more queued behind another run on
the same harness. Runs on one harness go one at a time; different harnesses
run side by side.
