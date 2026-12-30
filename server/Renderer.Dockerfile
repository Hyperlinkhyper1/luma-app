ARG NODE_IMAGE=node:24-bookworm-slim
FROM ${NODE_IMAGE}
# lute runs the Fishing Waters fish editor's model previews (POST /luau); the
# AI-written Luau they execute belongs in this sandbox, not the main server.
ARG LUTE_VERSION=v1.0.0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates wget unzip \
    && wget -qO /tmp/lute.zip "https://github.com/luau-lang/lute/releases/download/${LUTE_VERSION}/lute-linux-x86_64.zip" \
    && unzip -q /tmp/lute.zip -d /usr/local/bin \
    && chmod +x /usr/local/bin/lute \
    && rm /tmp/lute.zip \
    && apt-get purge -y wget unzip \
    && rm -rf /var/lib/apt/lists/* \
    && lute --version
# deploy-watcher.sh passes the week, so Chromium and the rest are fetched again
# once a week instead of coming from Docker's cache for good.
ARG PATCH_WEEK=none
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends chromium \
        libgl1-mesa-dri libegl-mesa0 libegl1 mesa-vulkan-drivers \
        fonts-liberation fonts-noto-cjk fonts-noto-color-emoji \
        fonts-crosextra-carlito fonts-crosextra-caladea ffmpeg \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 renderer \
    && useradd --uid 10001 --gid renderer --no-create-home renderer
WORKDIR /app/tool
COPY tool/package.json tool/package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund
COPY tool/render_previews.mjs tool/render_browser.mjs tool/renderer_network.mjs tool/renderer_service.mjs \
    tool/renderer_smoke.mjs tool/film_render.mjs tool/shot_control.mjs tool/benchmark_scene_file.mjs \
    tool/scene_page.mjs tool/scene_look.mjs \
    tool/robot_battles_eval.mjs tool/airline_game_eval.mjs ./
COPY tool/robot_battles_engine/ ./robot_battles_engine/
COPY tool/airline_game_engine/ ./airline_game_engine/
ENV LUMA_CHROMIUM_BIN=/usr/bin/chromium
# Only safe where the service is init's sole child: compose's `init: true`.
ENV LUMA_RENDERER_REAP_ORPHANS=1
ENV HOME=/tmp
ENV XDG_CONFIG_HOME=/tmp/chromium-config
ENV XDG_CACHE_HOME=/tmp/chromium-cache
USER renderer
EXPOSE 8081
CMD ["node", "renderer_service.mjs"]
