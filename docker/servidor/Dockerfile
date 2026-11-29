# Servidor Python: API FastAPI + motor + MediaPipe (el mismo modelo que la app).
# La app web no lo necesita; sirve para analizar videos en lote, validar el
# modelo y comparar resultados.
#
#   docker compose up servidor                  → http://localhost:8000/docs
#   docker compose run --rm pruebas-servidor    → pytest

FROM python:3.12-slim AS base
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1
# MediaPipe y OpenCV necesitan estas librerías aunque no haya pantalla.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libegl1 libgles2 libgl1 libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /proyecto/servidor
COPY servidor/requirements.txt ./
RUN pip install -r requirements.txt
COPY compartido/ /proyecto/compartido/
COPY servidor/ ./

# -------------------------------------------------------------- pruebas
FROM base AS pruebas
RUN pip install pytest httpx
# Una prueba verifica que la app use la misma especificación que el servidor.
COPY app/assets/especificacion/ /proyecto/app/assets/especificacion/
CMD ["pytest", "-q"]

# ------------------------------------------------------------- servidor
FROM base AS servidor
RUN useradd --create-home --uid 1000 movimiento
USER movimiento
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/salud', timeout=4)"
CMD ["uvicorn", "servidor:app", "--host", "0.0.0.0", "--port", "8000"]
