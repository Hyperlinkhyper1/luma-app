# The arena.ai browser: one ordinary Chromium on a virtual screen, shown in
# the admin dashboard and used there by hand. See README.md here and the
# arena-browser service in docker-compose.yml.
# Debian 13: with the libraries of 12, Chromium cannot use the GPU (Vulkan) on
# this virtual screen.
FROM node:24-trixie-slim

# deploy-watcher.sh passes the week, so Chromium and the rest are fetched again
# once a week instead of coming from Docker's cache for good.
ARG PATCH_WEEK=none
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends \
       ca-certificates chromium tigervnc-standalone-server openbox wmctrl \
       iptables libgl1-mesa-dri libegl-mesa0 libegl1 libgl1 \
       mesa-vulkan-drivers \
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
