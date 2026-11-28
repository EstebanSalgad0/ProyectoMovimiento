# App web: se compila con Flutter y se sirve con Caddy (HTTPS con certificado
# propio, necesario para que la cámara abra en el celular).
#
#   docker compose up web                       → app en https://localhost:8443
#   docker compose run --rm pruebas-app         → formato, análisis y pruebas de Flutter

# Misma versión de Flutter que se usa para desarrollar. Se descarga el paquete
# oficial (las imágenes publicadas no siempre tienen la última versión).
ARG FLUTTER_VERSION=3.47.6

# ---------------------------------------------------------------- base
FROM debian:bookworm-slim AS base
ARG FLUTTER_VERSION
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL --retry 5 --retry-delay 3 \
        "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    | tar -xJ -C /opt
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}" \
    FLUTTER_SUPPRESS_ANALYTICS=true \
    CI=true
RUN git config --global --add safe.directory /opt/flutter \
    && flutter config --no-analytics --no-cli-animations >/dev/null \
    && flutter config --enable-web --no-enable-android --no-enable-ios --no-enable-linux-desktop >/dev/null \
    && flutter precache --web --no-android --no-ios \
    && flutter --version

WORKDIR /proyecto/app
# Primero solo las dependencias: se reutilizan mientras pubspec no cambie.
COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get
COPY app/ ./
# Las pruebas leen la especificación y los escenarios compartidos.
COPY compartido/ /proyecto/compartido/

# -------------------------------------------------------------- pruebas
FROM base AS pruebas
CMD ["sh", "-c", "dart format --output=none --set-exit-if-changed lib test test_capturas && flutter analyze && flutter test"]

# ---------------------------------------------------------- compilación
FROM base AS compilacion
RUN flutter build web --release --no-web-resources-cdn --no-wasm-dry-run

# ------------------------------------------------------------------ web
FROM caddy:2-alpine AS web
COPY docker/web/Caddyfile /etc/caddy/Caddyfile
COPY --from=compilacion /proyecto/app/build/web /srv
