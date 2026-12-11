#!/bin/sh
# Signs a harness in, as that harness's own user, so its credentials land in
# its private home and nowhere else.
#
#   docker compose exec agent-runner agent-login <harness>          its sign-in command
#   docker compose exec agent-runner agent-login <harness> shell    a shell as that user
#   docker compose exec agent-runner agent-login <harness> -- ARGS  the CLI with ARGS
#
# Harnesses: opencode kilo cline gemini qwen kimi freebuff vibe. Don't sign one in
# while it has a benchmark running: a job ends every process its user has.
set -eu

harness="${1:-}"
[ $# -gt 0 ] && shift
line="$(node -e '
  import("/app/harnesses.mjs").then(({ byId }) => {
    const h = byId.get(process.argv[1]);
    if (!h) process.exit(2);
    console.log([h.uid, h.bin, ...h.login].join(" "));
  });' "$harness")" || {
  echo "usage: agent-login <opencode|kilo|cline|gemini|qwen|kimi|freebuff|vibe> [shell | -- args]" >&2
  exit 2
}
uid="${line%% *}"
rest="${line#* }"
bin="${rest%% *}"
[ "$rest" = "$bin" ] && signin="" || signin="${rest#* }"

# The harness's own settings from harnesses.mjs; no value holds a space.
extra="$(node -e '
  import("/app/harnesses.mjs").then(({ byId }) => console.log(
    Object.entries(byId.get(process.argv[1]).env ?? {}).map((e) => e.join("=")).join(" ")));' "$harness")"

home="/agents/$harness"
run() {
  # shellcheck disable=SC2086
  exec setpriv --reuid="$uid" --regid="$uid" --clear-groups \
    --inh-caps=-all --no-new-privs \
    env -i HOME="$home" USER="$harness" LOGNAME="$harness" \
    PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 SHELL=/bin/sh \
    TERM="${TERM:-xterm-256color}" \
    XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
    XDG_CACHE_HOME="$home/.cache" XDG_STATE_HOME="$home/.local/state" \
    NO_BROWSER=true $extra /bin/sh -c 'cd "$HOME" && exec "$@"' sh "$@"
}

case "${1:-}" in
  shell) echo "Shell as $harness (HOME=$home). Exit when done."; run /bin/sh -l ;;
  --) shift; run "$bin" "$@" ;;
  "") echo "Signing in $harness. Device-code and paste-a-key flows work here; a"
      echo "browser redirect to localhost does not (no browser in this container)."
      # shellcheck disable=SC2086
      run "$bin" $signin ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac
