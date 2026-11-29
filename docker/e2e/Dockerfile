# Pruebas de punta a punta: Chromium con una cámara simulada recorre la app
# servida por el servicio "web".
#
#   docker compose --profile pruebas run --rm e2e

FROM node:22-bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends chromium fonts-liberation python3 python3-pil \
    && rm -rf /var/lib/apt/lists/*
ENV CHROME=/usr/bin/chromium \
    URL_APP=https://web:8443/ \
    CAMARA=/e2e/camara/sentadilla.y4m
WORKDIR /e2e
# La cámara simulada se genera desde la animación 3D de la app.
COPY app/assets/animaciones/sentadilla_mujer.webp /proyecto/app/assets/animaciones/
COPY e2e/generar_camara.py ./
RUN python3 generar_camara.py /e2e/camara/sentadilla.y4m
COPY e2e/ ./
CMD ["node", "ejecutar.mjs"]
