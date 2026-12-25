ARG ANKICONNECT_VERSION=26.12.7.0
ARG ANKI_VERSION=26.05

# --- Build: Install Anki and AnkiConnect ---
FROM debian:13-slim AS build
ARG ANKICONNECT_VERSION
ARG ANKI_VERSION
# Target platform architecture (amd64/arm64), populated automatically by BuildKit;
# falls back to `uname -m` when building without BuildKit.
ARG TARGETARCH

RUN apt-get update && apt-get install --no-install-recommends -y \
        ca-certificates curl zstd \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    build_arch="${TARGETARCH:-$(uname -m)}"; \
    case "${build_arch}" in \
        amd64|x86_64) anki_arch=x86_64 ;; \
        arm64|aarch64) anki_arch=aarch64 ;; \
        *) echo "Unsupported architecture: ${build_arch}" >&2; exit 1 ;; \
    esac; \
    # Anki desktop bundle -> /usr/local
    curl -fL -o /tmp/anki.tar.zst \
        "https://github.com/ankitects/anki/releases/download/${ANKI_VERSION}/anki-${ANKI_VERSION}-linux-${anki_arch}.tar.zst"; \
    mkdir -p /tmp/anki; \
    tar -x --zstd -f /tmp/anki.tar.zst -C /tmp/anki --strip-components=1; \
    ( cd /tmp/anki && sed 's/xdg-mime/#/' install.sh | bash - ); \
    # AnkiConnect plugin
    mkdir -p /app/anki-connect; \
    curl -fL "https://github.com/FooSoft/anki-connect/archive/refs/tags/${ANKICONNECT_VERSION}.tar.gz" \
        | tar -xz -C /app/anki-connect --strip-components=1




# --- Final stage ---
FROM debian:13-slim

RUN apt-get update && apt-get install --no-install-recommends -y \
        ca-certificates jq mpv \
        libnss3 libxcb-xinerama0 libxcb-cursor0 \
        libxcb-icccm4 libxcb-keysyms1 \
        libxcomposite1 libxdamage1 libxtst6 libxkbcommon0 libxkbfile1 \
        libwebpdemux2 libminizip1t64 \
    && rm -rf /var/lib/apt/lists/*

# Dependencies

ENV LANG=C.UTF-8 LC_ALL=C.UTF-8

RUN useradd -m anki && mkdir /app && chown anki /app
WORKDIR /app

COPY --from=build /usr/local /usr/local
COPY --from=build /app/anki-connect /app/anki-connect
COPY startup.sh /app/startup.sh

# Anki profile + AnkiConnect wiring
ADD data /data
RUN mkdir -p /data/addons21 /export \
    && ln -sf /app/anki-connect/plugin /data/addons21/AnkiConnectDev \
    && jq '.webBindAddress = "0.0.0.0"' /app/anki-connect/plugin/config.json > /tmp/c \
    && mv /tmp/c /app/anki-connect/plugin/config.json \
    && chown -R anki:anki /app /data /export
VOLUME /data
VOLUME /export

USER anki

ENV ANKICONNECT_WILDCARD_ORIGIN="0"
ENV QMLSCENE_DEVICE=softwarecontext
ENV FONTCONFIG_PATH=/etc/fonts
ENV QT_XKB_CONFIG_ROOT=/usr/share/X11/xkb
ENV QT_QPA_PLATFORM="vnc"

CMD ["/bin/bash", "/app/startup.sh"]
