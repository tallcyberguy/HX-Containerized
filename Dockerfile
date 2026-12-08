# HX Containerized: container packaging for FireEye's HXTool.
# The HXTool source is fetched unmodified from the upstream repository at a pinned commit.

# ---- stage 1: fetch upstream source ----
FROM debian:bookworm-slim AS src
ARG HXTOOL_REPO=https://github.com/fireeye/HXTool.git
ARG HXTOOL_COMMIT=d548598d2a672c38698eafc86602a5f930caf030
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
RUN git init -q . \
 && git remote add origin "$HXTOOL_REPO" \
 && git fetch -q --depth 1 origin "$HXTOOL_COMMIT" \
 && git checkout -q FETCH_HEAD \
 && rm -rf .git

# ---- stage 2: runtime ----
FROM python:3.12-slim-bookworm
ARG HXTOOL_COMMIT=d548598d2a672c38698eafc86602a5f930caf030

LABEL org.opencontainers.image.title="hx-containerized" \
      org.opencontainers.image.description="Container packaging for FireEye's HXTool (unmodified upstream source). Not affiliated with FireEye or Trellix." \
      org.opencontainers.image.source="https://github.com/tallcyberguy/HX-Containerized" \
      org.opencontainers.image.licenses="MIT AND LicenseRef-HXTool-2.0" \
      hxtool.upstream.repo="https://github.com/fireeye/HXTool" \
      hxtool.upstream.commit="${HXTOOL_COMMIT}"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    HOME=/opt/hxtool/data/home \
    XDG_DATA_HOME=/opt/hxtool/data/home/.local/share

# dbus + gnome-keyring: encrypted store for scheduler background credentials
# tini: PID 1 / signal handling; openssl: per-install TLS cert; curl: healthcheck
RUN apt-get update \
 && apt-get install -y --no-install-recommends dbus gnome-keyring tini openssl curl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/hxtool
COPY --from=src /src/requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY --from=src /src /opt/hxtool
COPY entrypoint.sh /usr/local/bin/hx-entrypoint.sh
COPY LICENSE LICENSE-HXTOOL /usr/share/doc/hx-containerized/

RUN useradd --system --uid 10001 --home-dir /opt/hxtool/data/home --shell /usr/sbin/nologin hxtool \
 && mkdir -p data/home bulkdownload log \
 && chown -R hxtool:hxtool /opt/hxtool \
 && chmod 0755 /usr/local/bin/hx-entrypoint.sh

USER hxtool
VOLUME ["/opt/hxtool/data", "/opt/hxtool/bulkdownload", "/opt/hxtool/log"]
EXPOSE 8080/tcp

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD curl -fsk -o /dev/null https://127.0.0.1:8080/login || exit 1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/hx-entrypoint.sh"]
