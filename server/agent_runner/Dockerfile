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
       ca-certificates git ripgrep procps iptables util-linux bsdutils findutils \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g --no-fund --no-audit \
       opencode-ai@1.19.6 \
       @kilocode/cli@7.8.40 \
       cline@3.0.76 \
       @google/gemini-cli@0.73.0 \
       @qwen-code/qwen-code@0.29.7 \
       freebuff@0.2.38 \
    && npm cache clean --force

# Kimi CLI and Mistral Vibe are Python (3.12+); uv brings its own interpreter, kept in /opt so
# every harness user can run it.
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_PYTHON_INSTALL_DIR=/opt/uv/python \
    UV_TOOL_DIR=/opt/uv/tools \
    UV_TOOL_BIN_DIR=/usr/local/bin
RUN uv tool install --python 3.13 kimi-cli==1.52.0 \
    && uv tool install --python 3.13 mistral-vibe==3.2.3 \
    && chmod -R a+rX /opt/uv \
    && rm -rf /root/.cache

WORKDIR /app
RUN npm install --no-fund --no-audit --no-save @xterm/headless@5.5.0 \
    && npm cache clean --force
COPY freebuff.mjs harnesses.mjs login.mjs luma-tool.mjs runner.mjs ./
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
