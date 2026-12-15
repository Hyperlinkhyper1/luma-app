# Headless Blender for the dashboard's "Add models" and Cathedral runs (see runner.py and the
# blender-runner service in docker-compose.yml).
FROM debian:bookworm-slim
ARG BLENDER_VERSION=4.5.17
ARG BLENDER_SHA256=b7d09d1aa7c346fed1e56390e815dbf1589d47324734fbad9e2007fe75ca0b8d
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3-minimal libpython3-stdlib \
       ca-certificates curl xz-utils \
       libx11-6 libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 \
       libsm6 libice6 libgl1 libegl1 libgomp1 \
    && curl -fsSL -o /tmp/blender.tar.xz \
       "https://download.blender.org/release/Blender4.5/blender-${BLENDER_VERSION}-linux-x64.tar.xz" \
    && echo "${BLENDER_SHA256}  /tmp/blender.tar.xz" | sha256sum -c - \
    && mkdir /opt/blender \
    && tar -xJf /tmp/blender.tar.xz -C /opt/blender --strip-components=1 \
    && rm /tmp/blender.tar.xz \
    && apt-get purge -y curl xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN useradd --uid 21001 --user-group --no-create-home --shell /usr/sbin/nologin builder \
    && /opt/blender/blender -b --version
COPY build_model.py runner.py /app/
# Root, but only to become the builder user; see runner.py.
CMD ["python3", "-u", "/app/runner.py"]
