# The agent runner: coding-agent CLIs that write benchmark scenes for free
# tiers, isolated from the rest of luma (see README.md here and the
# agent-runner service in docker-compose.yml).
#
# Every CLI is pinned. The image is read-only at runtime, so their
# self-updaters can't change them; bump a version here and rebuild.
FROM ghcr.io/astral-sh/uv:0.13.13 AS uv

FROM node:22.23.5-bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl git ripgrep procps iptables util-linux bsdutils findutils \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g --no-fund --no-audit \
       opencode-ai@1.19.6 \
       @kilocode/cli@7.8.40 \
       cline@3.0.76 \
       @google/gemini-cli@0.73.0 \
       @qwen-code/qwen-code@0.29.7 \
       freebuff@0.2.38 \
    && npm cache clean --force

# Mistral Vibe is Python (3.12+); uv brings its own interpreter, kept in /opt so
# every harness user can run it.
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_PYTHON_INSTALL_DIR=/opt/uv/python \
    UV_TOOL_DIR=/opt/uv/tools \
    UV_TOOL_BIN_DIR=/usr/local/bin
RUN uv tool install --python 3.13 mistral-vibe==3.2.3 \
    && chmod -R a+rX /opt/uv \
    && rm -rf /root/.cache

# Kimi Code CLI replaced the retired Python kimi-cli. Pin its standalone binary
# so it runs without changing the container's Node 22 base image.
ARG KIMI_CODE_VERSION=2.11.0
RUN set -eu; \
    case "$(uname -m)" in \
      x86_64|amd64) target=linux-x64; sha=6c2beb8e2c9aa8f5e98e5d0aca1be6e760a489943ad859946ae5bb61939210f6 ;; \
      aarch64|arm64) target=linux-arm64; sha=1a404e7b5918590c03454d99b323cdffb8334752fef20bee955000f7dbf557e3 ;; \
      *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;; \
    esac; \
    tmp="$(mktemp -d)"; \
    trap 'rm -rf "$tmp"' EXIT; \
    curl -fsSL "https://code.kimi.com/kimi-code/binaries/${KIMI_CODE_VERSION}/kimi-code-${target}.tar.gz" \
      | tar -xzf - -C "$tmp"; \
    echo "${sha}  ${tmp}/kimi" | sha256sum -c -; \
    install -m 0755 "${tmp}/kimi" /usr/local/bin/kimi

WORKDIR /app
RUN npm install --no-fund --no-audit --no-save @xterm/headless@5.5.0 \
    && npm cache clean --force
COPY freebuff.mjs harnesses.mjs login.mjs luma-tool.mjs runner.mjs vibe_models.py ./
COPY agent-login.sh /usr/local/bin/agent-login
RUN chmod 0755 /usr/local/bin/agent-login /app/luma-tool.mjs \
    && ln -sf /app/luma-tool.mjs /usr/local/bin/luma-tool \
    && mkdir -p /control /agents /work

# One user per harness, uids as in harnesses.mjs. Some tools (git, Python's
# getpass) want a passwd entry, not just a number.
RUN node -e 'import("/app/harnesses.mjs").then(({ HARNESSES }) => \
      console.log(HARNESSES.map((h) => `${h.uid} ${h.id}`).join("\n")))' \
    | while read -r uid name; do \
        groupadd -g "$uid" "agent-$name" \
        && useradd -u "$uid" -g "$uid" -d "/agents/$name" -M -s /bin/sh "agent-$name"; \
      done

# Root, but only with SETUID/SETGID (to become a harness's user), CHOWN (to
# hand it its folders) and NET_ADMIN (the firewall at start); see the compose
# file. Jobs never run as root.
CMD ["node", "/app/runner.mjs"]
