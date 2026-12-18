# The arena.ai browser: one ordinary Chromium on a virtual screen, shown in
# the admin dashboard and used there by hand. See README.md here and the
# arena-browser service in docker-compose.yml.
FROM node:24-bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates chromium tigervnc-standalone-server openbox \
       iptables libgl1-mesa-dri libegl-mesa0 libegl1 \
       fonts-liberation fonts-noto-cjk fonts-noto-color-emoji \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10301 arena \
    && useradd --uid 10301 --gid arena --home-dir /profile --no-create-home \
       --shell /bin/sh arena \
    && mkdir -p /control /profile /downloads

COPY policies.json /etc/chromium/policies/managed/luma.json
WORKDIR /app
COPY runner.mjs ./

# Root, but only with SETUID/SETGID (to become the arena user), CHOWN (to hand
# it its folders) and NET_ADMIN (the firewall at start); see the compose file.
# The browser and its screen never run as root.
CMD ["node", "/app/runner.mjs"]
