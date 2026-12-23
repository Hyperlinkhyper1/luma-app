#!/usr/bin/env bash
# Runs on the host, outside Docker. The admin dashboard's "Update & restart
# server" button can't run `docker compose up -d --build luma-sync` from
# inside the luma-sync container itself: that command tears its own
# container down partway through, killing the very process orchestrating
# the multi-step recreate (stop old -> rename -> create new -> start new ->
# remove old) before it reaches "start new". The result is a container
# stuck at "Created" and the deploy silently going nowhere.
#
# Instead, the container just drops a request file on the shared data
# volume; this script (running as a systemd service directly on the host)
# picks it up and does the actual git pull + rebuild from outside the
# container's blast radius, so it survives the recreate.
#
# Files on the shared volume, all of them read by DeployConsole.status():
#   deploy.request  the container asking for a deploy (deleted when claimed)
#   deploy.log      output of the run in progress, or the last one
#   deploy.status   exit code of the last finished run ("0" = success)
#   deploy.lock     present and freshly touched while a deploy is running
#   deploy.watcher  heartbeat; its mtime proves this script is alive
#
# This script owns every one of those except deploy.request. The container
# only ever asks; it never clears the log or the status, so there is no
# window where a request is pending and the previous run's artifacts have
# already been wiped — a state that read as "finished instantly".
#
# deploy.lock and deploy.watcher are both *freshness* signals, not mere
# presence: a background refresher (see refresher_start) re-touches them
# every few seconds for the whole duration of a deploy. Writing them once
# and walking away made any deploy longer than the container's staleness
# window report itself as dead while it was still going.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="/opt/luma-sync-data"
REQUEST_FILE="$DATA_DIR/deploy.request"
LOG_FILE="$DATA_DIR/deploy.log"
LOCK_FILE="$DATA_DIR/deploy.lock"
STATUS_FILE="$DATA_DIR/deploy.status"
HEARTBEAT_FILE="$DATA_DIR/deploy.watcher"

# "System updates" button (UpdateCheckConsole) — installs apt upgrades and
# driver updates for the host, then immediately restarts the server and wiki.
# Handled in the same loop so it shares the heartbeat file. It never touches
# deploy.lock: keeping them on separate lock files means a system update in
# flight never makes the deploy button report "already running".
UPDATE_REQUEST_FILE="$DATA_DIR/update-check.request"
UPDATE_LOG_FILE="$DATA_DIR/update-check.log"
UPDATE_LOCK_FILE="$DATA_DIR/update-check.lock"
UPDATE_DONE_FILE="$DATA_DIR/update-check.done"

# "Reboot server" button (UpdateCheckConsole.requestReboot). The container
# drops reboot.request; this script reboots the host with
# `sudo -n systemctl reboot` and writes what happened to reboot.log. Docker
# and this service are both enabled at boot, and the containers carry
# `restart: unless-stopped`, so everything comes back on its own.
# reboot-required mirrors the host's /var/run/reboot-required, which the
# container can't see, so the dashboard can say when a reboot is due.
REBOOT_REQUEST_FILE="$DATA_DIR/reboot.request"
REBOOT_LOG_FILE="$DATA_DIR/reboot.log"
REBOOT_REQUIRED_FILE="$DATA_DIR/reboot-required"

# The header's Start / Restart / Shut down buttons (PowerConsole). The
# container drops power.request holding "<action> <target> [<target>]":
#   stop|start wiki          the wiki only
#   stop|start agents        the agent runner only
#   stop|start wiki agents   both
#   restart all              the wiki, then the whole server stack
#   shutdown all             the wiki, then `docker compose stop` of the stack
# Output goes to power.log. Every heartbeat also writes wiki.state
# (running / stopped / none) and wiki.start-cmd, the command that starts the
# wiki by hand — the admin shutdown screen shows it, since after that
# nothing is left to ask.
POWER_REQUEST_FILE="$DATA_DIR/power.request"
POWER_LOG_FILE="$DATA_DIR/power.log"
WIKI_STATE_FILE="$DATA_DIR/wiki.state"
WIKI_START_CMD_FILE="$DATA_DIR/wiki.start-cmd"

# The agent runner (Add benchmark's coding-agent CLIs) is kept up by this
# script. Every ~30s, when luma-sync is running but agent-runner is not, it
# starts it in the background with `docker compose up -d agent-runner`,
# which builds the image the first time (a 1–2 GB download). It leaves it
# alone while agent-runner.stopped exists (the dashboard's Shut down button
# sets it, Start clears it) and while luma-sync is down, which means the
# whole stack was stopped on purpose. A failed start is tried again after
# AGENT_RETRY_SECONDS, or at once from the Start button. agent-runner.state
# is what the dashboard shows: running / starting / stopped / failed / down.
# The start's output goes to agent-runner.log.
#
# Only whether agent-runner.stopped exists is ever read. The container can
# create or delete it, which can do nothing the Start and Shut down buttons
# can't already.
AGENT_STOPPED_FILE="$DATA_DIR/agent-runner.stopped"
AGENT_STATE_FILE="$DATA_DIR/agent-runner.state"
AGENT_LOG_FILE="$DATA_DIR/agent-runner.log"
AGENT_RETRY_SECONDS=1800
AGENT_START_PID=""
AGENT_RETRY_AT=0

# The website editor's "publish" and "refresh fish library" buttons. The
# luma-sync container mounts the wiki checkout read-only (see
# docker-compose.yml), so it can't drop the builder's flag files itself; it
# queues them here instead and relay_wiki_requests moves them into the
# checkout. WIKI_CHECKOUT is the same ../wiki the compose file mounts.
WIKI_CHECKOUT="$(cd "$SCRIPT_DIR/.." && pwd)/wiki"
WIKI_BUILD_REQUEST_FILE="$DATA_DIR/wiki-build.request"
WIKI_FISH_REQUEST_FILE="$DATA_DIR/wiki-fish-refresh.request"

# Every path on $DATA_DIR is writable from inside the luma-sync container, so
# any of them may have been swapped for a symlink to a file on this host. A
# plain `>` follows it, which would let a compromised container overwrite
# ~/.bashrc or anything else this user can write. Nothing below writes to
# $DATA_DIR with `>` or `>>`; it goes through these three instead.
#
# write_to FILE CMD... runs CMD with stdout and stderr going to FILE, created
# fresh: whatever sat at FILE is removed, and bash's noclobber then opens the
# new file with O_EXCL, which refuses a symlink rather than following it.
# noclobber still opens an existing non-regular file (a device, a fifo), so
# the open fd must turn out to be a regular file as well.
write_to() {
  local file="$1"
  shift
  (
    rm -f -- "$file" 2>/dev/null
    set -C
    exec >"$file" 2>&1 || exit 125
    [ -f /dev/fd/1 ] || exit 125
    set +C
    "$@"
  )
}

# publish FILE CMD... is write_to through a temporary name, renamed over FILE
# in one step, for files the container may read mid-write. mv -T replaces
# whatever is at FILE, a symlink included, without following it.
publish() {
  local file="$1" tmp="$1.tmp.$$"
  shift
  write_to "$tmp" "$@" && mv -fT -- "$tmp" "$file" && return 0
  rm -f -- "$tmp" 2>/dev/null
  return 1
}

# freshen FILE bumps FILE's mtime, creating it when missing. touch -h never
# follows a symlink, so only a regular file is touched in place.
freshen() {
  if [ -f "$1" ] && [ ! -L "$1" ] && touch -h -- "$1" 2>/dev/null; then
    return 0
  fi
  write_to "$1" true
}

# Read LUMA_REPO_PATH from server/.env rather than hardcoding it, so this
# can never drift from the same value the container's gate check
# (Api._adminDeploy, via config.repoPathConfigured) is enforcing.
REPO_PATH="$(grep -m1 '^LUMA_REPO_PATH=' "$SCRIPT_DIR/.env" 2>/dev/null | cut -d= -f2-)"
if [ -z "$REPO_PATH" ]; then
  echo "[deploy-watcher] LUMA_REPO_PATH is not set in $SCRIPT_DIR/.env — exiting." >&2
  exit 1
fi

# Optional: the folder the wiki's compose stack was started from, when it
# isn't $REPO_PATH/wiki-stack (or $REPO_PATH/wiki, where it used to be).
# Without it the wiki is found by wiki_detect below.
WIKI_COMPOSE_DIR="$(grep -m1 '^LUMA_WIKI_COMPOSE_DIR=' "$SCRIPT_DIR/.env" 2>/dev/null | cut -d= -f2-)"
WIKI_COMPOSE_DIR="${WIKI_COMPOSE_DIR%/}"

# docker without sudo when this user is in the docker group, otherwise
# passwordless sudo — the same two routes check_updates already tries.
docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo -n docker "$@"
  fi
}

# The containers a compose stack started from directory $1, by the label
# compose stamps on each of them, one name per line.
#
# The wiki is driven through these containers, never by running
# `docker compose` in its folder. That folder is shared with containers
# (luma-sync's website editor, the wiki's own builder), so a compose file,
# override file or .env there is not necessarily the one the operator wrote.
# `docker compose up` on a planted one could start a privileged container
# with / mounted, which is the whole host. docker start/stop/restart only
# act on containers that already exist, and read nothing from that folder.
wiki_compose_containers() {
  docker_cmd ps -a --filter "label=com.docker.compose.project.working_dir=$1" \
    --format '{{.Names}}' 2>/dev/null
}

# Sets WIKI_KIND (compose / container / systemd) and WIKI_REF (directory,
# container name or unit name), and for compose WIKI_CONTAINERS (the stack's
# container names). Returns 1 when no wiki is found.
wiki_detect() {
  WIKI_KIND=""
  WIKI_REF=""
  WIKI_CONTAINERS=""
  local dir name svc
  for dir in "$WIKI_COMPOSE_DIR" "$REPO_PATH/wiki-stack" "$REPO_PATH/wiki"; do
    [ -n "$dir" ] || continue
    WIKI_CONTAINERS="$(wiki_compose_containers "$dir" | tr '\n' ' ')"
    WIKI_CONTAINERS="${WIKI_CONTAINERS% }"
    if [ -n "$WIKI_CONTAINERS" ]; then
      WIKI_KIND=compose
      WIKI_REF="$dir"
      return 0
    fi
  done
  for name in wiki wiki.js luma-wiki luma_wiki; do
    if docker_cmd inspect "$name" >/dev/null 2>&1; then
      WIKI_KIND=container
      WIKI_REF="$name"
      return 0
    fi
  done
  for svc in wiki wiki.js luma-wiki; do
    if systemctl cat "$svc.service" >/dev/null 2>&1; then
      WIKI_KIND=systemd
      WIKI_REF="$svc"
      return 0
    fi
  done
  return 1
}

# wiki_ctl start|stop|restart|status — status prints running/stopped/none.
wiki_ctl() {
  if ! wiki_detect; then
    if [ "$1" = status ]; then echo none; return 0; fi
    echo "No wiki found (looked for containers started from $REPO_PATH/wiki-stack or $REPO_PATH/wiki, a wiki container and a wiki systemd unit)."
    return 1
  fi
  case "$WIKI_KIND:$1" in
    compose:status)
      if [ -n "$(docker_cmd ps -q --filter status=running \
        --filter "label=com.docker.compose.project.working_dir=$WIKI_REF" 2>/dev/null)" ]; then
        echo running
      else
        echo stopped
      fi ;;
    # Container names are docker's own ([A-Za-z0-9_.-]), so splitting the
    # list into words is safe.
    # shellcheck disable=SC2086
    compose:*) docker_cmd "$1" $WIKI_CONTAINERS 2>&1 ;;
    container:status)
      if [ "$(docker_cmd inspect -f '{{.State.Running}}' "$WIKI_REF" 2>/dev/null)" = true ]; then
        echo running
      else
        echo stopped
      fi ;;
    container:*) docker_cmd "$1" "$WIKI_REF" 2>&1 ;;
    systemd:status)
      if systemctl is-active --quiet "$WIKI_REF"; then echo running; else echo stopped; fi ;;
    systemd:*) sudo -n systemctl "$1" "$WIKI_REF" 2>&1 ;;
  esac
}

wiki_start_cmd() {
  wiki_detect || { echo ""; return; }
  case "$WIKI_KIND" in
    compose) echo "docker start $WIKI_CONTAINERS" ;;
    container) echo "docker start $WIKI_REF" ;;
    systemd) echo "sudo systemctl start $WIKI_REF" ;;
  esac
}

sync_wiki_state() {
  publish "$WIKI_STATE_FILE" wiki_ctl status
  publish "$WIKI_START_CMD_FILE" wiki_start_cmd
}

# Moves the container's queued wiki requests into the checkout as the
# builder's flag files. Only a request's existence counts, never what it
# holds, and write_to refuses to follow a symlink planted at the flag's
# path (the builder container can write that folder).
relay_wiki_requests() {
  local request flag
  for request in "$WIKI_FISH_REQUEST_FILE" "$WIKI_BUILD_REQUEST_FILE"; do
    [ -e "$request" ] || [ -L "$request" ] || continue
    rm -f -- "$request"
    if [ "$request" = "$WIKI_FISH_REQUEST_FILE" ]; then
      flag=.fish-refresh-request
    else
      flag=.build-request
    fi
    if [ -d "$WIKI_CHECKOUT" ] && [ ! -L "$WIKI_CHECKOUT" ]; then
      write_to "$WIKI_CHECKOUT/$flag" date -Is
    fi
  done
}

agent_stopped() {
  [ -e "$AGENT_STOPPED_FILE" ] || [ -L "$AGENT_STOPPED_FILE" ]
}

# The server stack's running services, one per line.
stack_running() {
  (cd "$REPO_PATH/server" && docker_cmd compose ps --services --status running 2>/dev/null)
}

agent_runner_up() {
  echo "==> Starting the agent runner ($(date -Is))"
  echo "(The first start builds its image, a 1–2 GB download.)"
  cd "$REPO_PATH/server" && docker_cmd compose up -d agent-runner 2>&1
}

# A start in the background, so that a first build's several minutes don't
# hold up deploys or the dashboard's other buttons.
agent_start_async() {
  [ -z "$AGENT_START_PID" ] || return 0
  write_to "$AGENT_LOG_FILE" agent_runner_up &
  AGENT_START_PID=$!
}

# Waits for a background start to finish, so two compose runs never act on
# agent-runner at once. kill -0 rather than wait: power() runs in a subshell,
# where the start isn't a child.
agent_start_wait() {
  [ -n "$AGENT_START_PID" ] || return 0
  while kill -0 "$AGENT_START_PID" 2>/dev/null; do sleep 2; done
}

# One pass of the auto-start, ending with agent-runner.state up to date.
agent_runner_tick() {
  local code services state
  if [ -n "$AGENT_START_PID" ]; then
    if kill -0 "$AGENT_START_PID" 2>/dev/null; then
      publish "$AGENT_STATE_FILE" echo starting
      return 0
    fi
    wait "$AGENT_START_PID" 2>/dev/null
    code=$?
    AGENT_START_PID=""
    if [ "$code" -ne 0 ]; then
      AGENT_RETRY_AT=$(($(date +%s) + AGENT_RETRY_SECONDS))
    fi
  fi
  services="$(stack_running)"
  if printf '%s\n' "$services" | grep -qx agent-runner; then
    # Running despite the flag means someone started it by hand
    # (`docker compose up -d` after an admin shutdown, say): that wins.
    rm -f -- "$AGENT_STOPPED_FILE"
    AGENT_RETRY_AT=0
    state=running
  elif agent_stopped; then
    state=stopped
  elif ! printf '%s\n' "$services" | grep -qx luma-sync; then
    state=down
  elif [ "$(date +%s)" -lt "$AGENT_RETRY_AT" ]; then
    state=failed
  else
    agent_start_async
    state=starting
  fi
  publish "$AGENT_STATE_FILE" echo "$state"
}

# Runs the "<action> <target> [<target>]" read from power.request. The
# request is container-written, so nothing from it is echoed until every
# part has matched one of the fixed actions.
power() {
  local action="$1" target
  shift
  case "$action:$#:$*" in
    restart:1:all | shutdown:1:all) ;;
    stop:1:* | start:1:* | stop:2:* | start:2:*)
      for target in "$@"; do
        case "$target" in
          wiki | agents) ;;
          *)
            echo "==> Unknown power request — ignored ($(date -Is))"
            return 1 ;;
        esac
      done ;;
    *)
      echo "==> Unknown power request — ignored ($(date -Is))"
      return 1 ;;
  esac
  echo "==> $action $* requested from the admin dashboard ($(date -Is))"
  for target in "$@"; do
    case "$action:$target" in
      stop:wiki)
        step "Stopping the wiki"
        wiki_ctl stop || return 1 ;;
      start:wiki)
        step "Starting the wiki"
        wiki_ctl start || return 1 ;;
      stop:agents)
        step "Stopping the agent runner"
        write_to "$AGENT_STOPPED_FILE" date -Is
        agent_start_wait
        (cd "$REPO_PATH/server" && docker_cmd compose stop agent-runner 2>&1) || return 1
        echo "It stays stopped, through deploys and reboots, until Start." ;;
      start:agents)
        # The main loop starts it right after this, in the background.
        step "Starting the agent runner"
        rm -f -- "$AGENT_STOPPED_FILE"
        echo "Starting in the background. The first start builds its image, which takes a few minutes." ;;
      restart:all)
        step "Restarting the wiki"
        wiki_ctl restart || echo "(wiki restart failed — carrying on with the server)"
        step "Restarting the server stack"
        agent_start_wait
        (cd "$REPO_PATH/server" && docker_cmd compose restart 2>&1) || return 1
        # compose restart starts stopped services too; one shut down from
        # the dashboard stays down.
        if agent_stopped; then
          (cd "$REPO_PATH/server" && docker_cmd compose stop agent-runner 2>&1) || true
        fi ;;
      shutdown:all)
        step "Stopping the wiki"
        wiki_ctl stop || echo "(wiki stop failed — carrying on with the server)"
        step "Stopping the server stack"
        agent_start_wait
        (cd "$REPO_PATH/server" && docker_cmd compose stop 2>&1) || return 1
        echo
        echo "==> Everything is stopped. Start it again with:"
        echo "cd $REPO_PATH/server && docker compose up -d"
        wiki_start_cmd ;;
    esac
  done
}

run_power() {
  power "$@"
  local code=$?
  [ "$code" -eq 0 ] || echo "==> FAILED (exit $code)."
  return "$code"
}

step() {
  echo
  echo "==> $*"
}

touch_files() {
  freshen "$LOCK_FILE"
  freshen "$HEARTBEAT_FILE"
}

# A deploy runs synchronously in the main loop below, so nothing there can
# keep the freshness files current while `docker compose build` takes its
# several minutes. This subshell does it instead, and is killed the moment
# the deploy returns.
REFRESHER_PID=""
refresher_start() {
  ( while :; do touch_files; sleep 5; done ) &
  REFRESHER_PID=$!
}

refresher_stop() {
  if [ -n "$REFRESHER_PID" ]; then
    kill "$REFRESHER_PID" 2>/dev/null || true
    wait "$REFRESHER_PID" 2>/dev/null || true
    REFRESHER_PID=""
  fi
}

touch_update_files() {
  freshen "$UPDATE_LOCK_FILE"
  freshen "$HEARTBEAT_FILE"
}

# System updates can also take minutes (apt upgrade + driver autoinstall +
# docker restarts), so keep the update lock and heartbeat fresh the same way.
UPDATE_REFRESHER_PID=""
update_refresher_start() {
  ( while :; do touch_update_files; sleep 5; done ) &
  UPDATE_REFRESHER_PID=$!
}

update_refresher_stop() {
  if [ -n "$UPDATE_REFRESHER_PID" ]; then
    kill "$UPDATE_REFRESHER_PID" 2>/dev/null || true
    wait "$UPDATE_REFRESHER_PID" 2>/dev/null || true
    UPDATE_REFRESHER_PID=""
  fi
}

# Leaving the refresher alive after a `systemctl stop` would keep the lock
# looking fresh forever, and the button would refuse every later deploy.
trap 'refresher_stop; update_refresher_stop; exit 0' TERM INT

# A deploy can update this script itself, but the running copy keeps
# executing the old file (git swaps the inode, so the open fd survives).
# Comparing the checksum before and after tells us when to re-exec.
script_hash() {
  cksum "$SCRIPT_DIR/deploy-watcher.sh" 2>/dev/null | cut -d' ' -f1,2
}

deploy() {
  cd "$REPO_PATH" || {
    echo "LUMA_REPO_PATH ($REPO_PATH) is not a directory on this host."
    return 1
  }

  git config --global --add safe.directory "$REPO_PATH" >/dev/null 2>&1

  local branch
  branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [ -z "$branch" ] || [ "$branch" = "HEAD" ]; then
    branch="master"
  fi

  step "Fetching origin/$branch"
  git fetch --prune origin "$branch" || return 1

  # This checkout is a deploy target, not a workspace. A hand-edit to a
  # tracked file (docker-compose.yml, most often) makes `git pull` abort
  # with "Your local changes to the following files would be overwritten by
  # merge", which wedges the button permanently: every later deploy hits the
  # same wall. Park such edits in a stash instead — recoverable with
  # `git stash list` / `git stash show -p stash@{0}` — and carry on.
  if ! git diff --quiet HEAD --; then
    step "Local changes to tracked files — stashing them first"
    git status --short
    git stash push -m "deploy-watcher auto-stash $(date -Is)" ||
      return 1
    echo "Recover them later with: git -C $REPO_PATH stash list"
  fi

  step "Updating to origin/$branch"
  git reset --hard "origin/$branch" || return 1

  # This shell still holds the functions it started with. Without handing
  # over, a container added in the fetched commit would not be built until
  # the deploy after this one.
  if [ "$(script_hash)" != "$SELF_HASH" ]; then
    step "deploy-watcher.sh was updated — rebuilding with the new version"
    bash "$SCRIPT_DIR/deploy-watcher.sh" --rebuild
  else
    rebuild
  fi
}

# Builds the given services on the newest base images. Without --pull docker
# keeps the base, and every package installed on top of it, from the first
# build, so security updates never got into a container. PATCH_WEEK does the
# same for the images with a browser in them, whose updates come far more often
# than a new base. When the registry can't be reached, the old base has to do.
build_fresh() {
  docker compose build --pull --build-arg "PATCH_WEEK=$(date +%G-%V)" "$@" ||
    docker compose build "$@"
}

# The second half of a deploy: builds and starts what is checked out.
rebuild() {
  step "Rebuilding and restarting luma-sync"
  cd "$REPO_PATH/server" || return 1
  build_fresh luma-sync renderer || return 1
  docker compose up -d luma-sync || return 1

  # Both face the internet, and nothing else here updates them. Git replaces
  # the Caddyfile instead of rewriting it, and a running Caddy keeps the old
  # one mounted, so it is created anew to pick up a change.
  step "Updating Caddy and SearXNG"
  { build_fresh caddy && docker compose up -d --force-recreate --no-deps caddy; } ||
    echo "Caddy was not updated; luma-sync is deployed anyway."
  { docker compose pull -q searxng && docker compose up -d --no-deps searxng; } ||
    echo "SearXNG was not updated; luma-sync is deployed anyway."

  # The agent runner (Add benchmark's agent harnesses) rebuilds too, so CLI
  # version bumps in agent_runner/Dockerfile land. It is optional: a failed
  # build there leaves the deploy itself good. One shut down from the
  # dashboard gets the new image but stays stopped.
  if agent_stopped; then
    step "Rebuilding the agent runner (left stopped: it was shut down from the dashboard)"
    build_fresh agent-runner ||
      echo "agent-runner did not build; luma-sync is deployed anyway."
  else
    step "Rebuilding the agent runner"
    { build_fresh agent-runner && docker compose up -d agent-runner; } ||
      echo "agent-runner did not build; luma-sync is deployed anyway."
  fi

  # Blender for the Tests tab's "Add models", optional in the same way.
  step "Rebuilding the Blender runner"
  docker compose up -d --build blender-runner ||
    echo "blender-runner did not build; luma-sync is deployed anyway."

  # The document runner (the Excel, PowerPoint and Word benchmarks), likewise.
  # Its first build downloads LibreOffice, several hundred MB.
  step "Rebuilding the document runner"
  docker compose up -d --build document-runner ||
    echo "document-runner did not build; luma-sync is deployed anyway."

  # The arena.ai browser, likewise. A rebuild restarts it, so an open match is
  # cut off; the sign-in is on a volume and stays.
  step "Rebuilding the arena.ai browser"
  { build_fresh arena-browser && docker compose up -d arena-browser; } ||
    echo "arena-browser did not build; luma-sync is deployed anyway."
}

# deploy, plus the closing lines deploy.log has always ended with.
run_deploy() {
  ( deploy )
  local code=$?
  if [ "$code" -eq 0 ]; then
    echo "==> Deploy finished successfully."
    if [ "$(script_hash)" != "$SELF_HASH" ]; then
      echo "==> deploy-watcher.sh itself was updated — reloading it."
    fi
  else
    echo "==> Deploy FAILED (exit $code) — nothing was restarted."
  fi
  return "$code"
}

# Installs apt upgrades + graphics driver updates for the host, then
# immediately restarts the server and wiki. Runs on the host (not in the
# luma-sync container) for the same reason `deploy` does — the container's
# filesystem has nothing to do with the host's installed packages, so an
# in-container `apt` would just report the container's own minimal image as
# fully up to date.
check_updates() {
  step "Refreshing apt package lists"
  if command -v sudo >/dev/null 2>&1; then
    sudo -n apt-get update -qq 2>&1 || echo "(apt-get update needs passwordless sudo — showing the last cached package list instead)"
  else
    apt-get update -qq 2>&1 || true
  fi

  step "Upgradable packages (before)"
  apt list --upgradable 2>/dev/null | grep -v '^Listing...' || echo "(none, or apt is unavailable on this host)"

  step "Graphics / driver updates (before)"
  if command -v ubuntu-drivers >/dev/null 2>&1; then
    ubuntu-drivers devices 2>&1 || echo "ubuntu-drivers failed to run."
  else
    echo "ubuntu-drivers-common is not installed — skipping driver check."
  fi

  step "Installing package upgrades"
  if command -v sudo >/dev/null 2>&1; then
    # Not `sudo env DEBIAN_FRONTEND=… apt-get`: a sudoers rule allowing
    # /usr/bin/env allows every command. The sudoers file in
    # SERVER_SETUP.md keeps DEBIAN_FRONTEND across sudo for apt-get instead.
    DEBIAN_FRONTEND=noninteractive sudo -n apt-get upgrade -y 2>&1 || echo "apt-get upgrade needs passwordless sudo or failed — continuing."
    DEBIAN_FRONTEND=noninteractive sudo -n apt-get dist-upgrade -y 2>&1 || true
  else
    env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y 2>&1 || true
    env DEBIAN_FRONTEND=noninteractive apt-get dist-upgrade -y 2>&1 || true
  fi

  step "Installing driver updates"
  if command -v ubuntu-drivers >/dev/null 2>&1; then
    if command -v sudo >/dev/null 2>&1; then
      sudo -n ubuntu-drivers autoinstall 2>&1 || echo "ubuntu-drivers autoinstall needs passwordless sudo or failed."
    else
      ubuntu-drivers autoinstall 2>&1 || true
    fi
  else
    echo "ubuntu-drivers-common is not installed — skipping driver install."
  fi

  step "Upgradable packages (after)"
  apt list --upgradable 2>/dev/null | grep -v '^Listing...' || echo "(none, or apt is unavailable on this host)"

  step "Cleaning up"
  if command -v sudo >/dev/null 2>&1; then
    sudo -n apt-get autoremove -y 2>&1 || true
  else
    apt-get autoremove -y 2>&1 || true
  fi

  step "Restarting server and wiki"
  echo "Restarting luma-sync stack (server)…"
  if [ -d "$REPO_PATH/server" ]; then
    if (cd "$REPO_PATH/server" && docker compose restart 2>&1); then
      echo "luma-sync restarted via docker compose restart."
    elif (cd "$REPO_PATH/server" && sudo -n docker compose restart 2>&1); then
      echo "luma-sync restarted via sudo docker compose restart."
    elif (cd "$REPO_PATH/server" && docker compose up -d 2>&1); then
      echo "luma-sync restarted via docker compose up -d."
    elif (cd "$REPO_PATH/server" && sudo -n docker compose up -d 2>&1); then
      echo "luma-sync restarted via sudo docker compose up -d."
    else
      echo "Warning: could not restart luma-sync — docker compose not available or needs passwordless sudo."
    fi
    # Ensure caddy (fronting server and wiki) is also fresh
    (cd "$REPO_PATH/server" && (docker compose restart caddy 2>&1 || sudo -n docker compose restart caddy 2>&1)) || true
  else
    echo "Server directory $REPO_PATH/server not found — skipping luma-sync restart."
  fi

  echo "Restarting wiki…"
  if wiki_ctl restart; then
    echo "wiki restarted ($WIKI_KIND $WIKI_REF)."
  else
    echo "No separate wiki container/service restarted — wiki (if served via luma-sync/caddy) was already restarted with the server."
  fi

  # Kernel and driver updates only take effect after the host itself
  # reboots; restarting the containers doesn't load them. Say so rather than
  # rebooting the machine from a button.
  if [ -f /var/run/reboot-required ]; then
    echo
    echo "==> The host needs a reboot for some updates (kernel/drivers) to take effect:"
    cat /var/run/reboot-required.pkgs 2>/dev/null || true
  fi

  echo
  echo "==> System update and restart complete."
}

reboot_pkgs() {
  cat /var/run/reboot-required.pkgs 2>/dev/null || true
}

sync_reboot_required() {
  if [ -f /var/run/reboot-required ]; then
    publish "$REBOOT_REQUIRED_FILE" reboot_pkgs
  else
    rm -f "$REBOOT_REQUIRED_FILE"
  fi
}

reboot_host() {
  echo "==> Reboot requested from the admin dashboard ($(date -Is))"
  if sudo -n systemctl reboot 2>&1; then
    echo "==> Rebooting now."
  else
    echo "==> Reboot FAILED: this user needs passwordless sudo for systemctl reboot."
    echo "See 'System updates and rebooting from the dashboard' in SERVER_SETUP.md."
  fi
}

# The running watcher calls the copy it just fetched this way (see deploy).
# Before anything below: that watcher still holds the locks.
if [ "${1:-}" = "--rebuild" ]; then
  rebuild
  exit
fi

# systemd restarts this script on failure; a stale lock left behind by a
# killed run would otherwise make the button answer "a deploy is already in
# progress" until it aged out.
rm -f "$LOCK_FILE" "$UPDATE_LOCK_FILE"

SELF_HASH="$(script_hash)"
beat=0
agent_beat=0
while true; do
  # Heartbeat every ~10s. DeployConsole.status() reports the button as
  # unbacked when this file goes stale, so a stopped watcher says so
  # instead of the deploy just quietly never happening.
  if [ "$beat" -le 0 ]; then
    freshen "$HEARTBEAT_FILE"
    sync_reboot_required
    sync_wiki_state
    beat=5
    # The agent runner's auto-start, every third heartbeat (~30s).
    if [ "$agent_beat" -le 0 ]; then
      agent_runner_tick
      agent_beat=3
    fi
    agent_beat=$((agent_beat - 1))
  fi
  beat=$((beat - 1))

  # The re-exec after a deploy only covers deploys made through the button.
  # A checkout updated any other way (a manual `git pull` on the host) left
  # the old copy running, and an old copy answers the "System updates"
  # button with whatever that button used to do — for a while that was a
  # read-only listing that never restarted anything, while the dashboard
  # reported "server and wiki restarted". Swap onto the current file before
  # claiming any request, so a request is always handled by the script on
  # disk.
  if { [ -f "$REQUEST_FILE" ] || [ -f "$UPDATE_REQUEST_FILE" ] ||
       [ -f "$REBOOT_REQUEST_FILE" ] || [ -f "$POWER_REQUEST_FILE" ] ||
       [ -f "$WIKI_BUILD_REQUEST_FILE" ] || [ -f "$WIKI_FISH_REQUEST_FILE" ]; } &&
     [ "$(script_hash)" != "$SELF_HASH" ]; then
    echo "[deploy-watcher] script changed on disk — reloading before handling the request." >&2
    exec "$SCRIPT_DIR/deploy-watcher.sh"
  fi

  relay_wiki_requests

  if [ -f "$REQUEST_FILE" ]; then
    # Lock first, then drop the request: the container checks the lock
    # before the request, so an instant where both exist reads as "running",
    # whereas an instant where neither exists would read as "idle" and show
    # the previous run's log as if this one had finished already.
    touch_files
    rm -f "$REQUEST_FILE" "$STATUS_FILE"
    refresher_start
    # The deploy rebuilds agent-runner too; never alongside an auto-start.
    agent_start_wait
    write_to "$LOG_FILE" run_deploy
    code=$?
    refresher_stop
    # Status before lock: the container reads the lock to decide whether a
    # run is still going, so clearing it first would briefly expose a
    # finished deploy with no recorded exit code.
    publish "$STATUS_FILE" echo "$code"
    rm -f "$LOCK_FILE"
    beat=0

    # The deploy just shipped a new version of this script — swap onto it
    # now rather than waiting for someone to remember to restart the
    # service. systemd keeps tracking the same PID across the exec, and if
    # the new copy is broken, Restart=always brings it back.
    if [ "$code" -eq 0 ] && [ "$(script_hash)" != "$SELF_HASH" ]; then
      exec "$SCRIPT_DIR/deploy-watcher.sh"
    fi
  fi

  if [ -f "$UPDATE_REQUEST_FILE" ]; then
    touch_update_files
    rm -f "$UPDATE_REQUEST_FILE"
    update_refresher_start
    write_to "$UPDATE_LOG_FILE" check_updates
    update_refresher_stop
    publish "$UPDATE_DONE_FILE" date -Is
    rm -f "$UPDATE_LOCK_FILE"
    beat=0
  fi

  # Same two-minute rule as a reboot: a stale shutdown must never fire long
  # after whoever asked for it has moved on.
  if [ -f "$POWER_REQUEST_FILE" ]; then
    fresh="$(find "$POWER_REQUEST_FILE" -mmin -2 2>/dev/null)"
    # Only a regular file is read (never a symlink or FIFO), with a bounded
    # timeout so a hostile container cannot redirect reads or stall the loop.
    p_action=""
    p_target=""
    p_more=""
    if [ -f "$POWER_REQUEST_FILE" ] && [ ! -L "$POWER_REQUEST_FILE" ] && [ ! -p "$POWER_REQUEST_FILE" ]; then
      p_line="$(timeout 2 dd if="$POWER_REQUEST_FILE" iflag=nonblock bs=64 count=1 2>/dev/null || true)"
      IFS=' ' read -r p_action p_target p_more <<< "$p_line" || true
    fi
    if [ -n "$fresh" ]; then
      # Log before dropping the request, so the dashboard never sees
      # "no request, empty log" and reads it as finished.
      write_to "$POWER_LOG_FILE" echo "==> Working on it ($(date -Is))"
      rm -f "$POWER_REQUEST_FILE"
      write_to "$POWER_LOG_FILE" run_power "$p_action" "$p_target" ${p_more:+"$p_more"}
      # Start skips the wait after a failed auto-start.
      if [ "$p_action" = start ] && { [ "$p_target" = agents ] || [ "$p_more" = agents ]; }; then
        AGENT_RETRY_AT=0
      fi
    else
      rm -f "$POWER_REQUEST_FILE"
      write_to "$POWER_LOG_FILE" echo "==> Ignored a request older than two minutes ($(date -Is))."
    fi
    sync_wiki_state
    agent_runner_tick
    beat=0
  fi

  # Checked last, so a reboot asked for while a deploy or update was running
  # waits for it to finish. A request older than two minutes is dropped
  # rather than acted on: one left over from a time the watcher was down
  # would otherwise reboot the machine long after anyone expected it.
  if [ -f "$REBOOT_REQUEST_FILE" ]; then
    fresh="$(find "$REBOOT_REQUEST_FILE" -mmin -2 2>/dev/null)"
    rm -f "$REBOOT_REQUEST_FILE"
    if [ -n "$fresh" ]; then
      write_to "$REBOOT_LOG_FILE" reboot_host
    else
      write_to "$REBOOT_LOG_FILE" echo "==> Ignored a reboot request older than two minutes ($(date -Is))."
    fi
  fi
  sleep 2
done
