# Pruebas de punta a punta

Abren la app real en Chromium con una **cámara simulada** (la animación 3D de la sentadilla de la app) y
la recorren como un usuario:

| Prueba | Qué verifica |
|--------|--------------|
| `01_deteccion` | El modelo carga (GPU o CPU), la cámara abre, se detectan los 33 puntos con coordenadas 3D e IndexedDB guarda y borra datos. |
| `02_entrenar_en_vivo` | Cuenta demo → Entrenar en vivo → Sentadilla: la serie empieza sola, cuenta al menos 3 repeticiones y muestra el resultado. |
| `03_analizar_video` | Graba un video webm, lo elige en "Analizar video", lo analiza en el navegador (≥ 2 de ~3 repeticiones) y abre la revisión con el video guardado. |
| `04_escritorio` | En pantalla ancha la app se ve centrada con el panel de presentación (y el panel es accesible). |
| `05_sin_conexion` | Tras la primera visita, el service worker guardó la app y el motor gráfico, y la app abre sin red. |
| `06_voz_iphone` | Con `speechSynthesis` simulado con las reglas de Safari en iPhone (solo habla tras un toque; `cancel()` avisa tarde), la voz dice "Comienza" y el número de cada repetición, en español y a velocidad normal. |
| `07_telemetria` | En el sitio publicado: la apertura se registra con el tipo de equipo y sin datos personales, sale de la cola y la API la cuenta (`/api/salud`). En Docker o local comprueba que está apagada. |

No usan dependencias: Node 22+ controla Chromium con el protocolo DevTools (`lib/cdp.mjs`). La
interfaz se lee con el árbol de accesibilidad de Flutter (`lib/app.mjs`).

## Con Docker (recomendado)

```powershell
.\levantar.ps1 -Pruebas                               # app + servidor + punta a punta
docker compose --profile pruebas run --rm e2e         # solo punta a punta
```

Prueban la app que sirve el servicio `web` (`https://web:8443`). Las capturas quedan en
`e2e/resultados/` (también en la CI de GitHub, como artefacto).

## Sin Docker

Requiere Node 22+, Chrome y Python con Pillow:

```bash
python e2e/generar_camara.py                  # e2e/camara/sentadilla.y4m (una vez)
cd e2e && node ejecutar.mjs                   # contra https://localhost:8443/
URL_APP=http://localhost:8080/ node ejecutar.mjs vivo   # otra dirección; solo las que dicen "vivo"
```

Variables: `URL_APP`, `CAMARA` (archivo `.y4m`) y `CHROME` (ruta del navegador).

## Notas

- Chromium corre sin pantalla y con WebGL por software (SwiftShader): es más lento que un equipo
  real, por eso las pruebas piden mínimos (3 repeticiones, ≥ 2 en el video) y no velocidad.
- Si una prueba falla, se guarda `<prueba>_falla.png` y se muestran los errores de la consola.
- Las excepciones de la página se informan aunque la prueba pase (así apareció y se corrigió un error
  sin capturar al cerrar la animación de bienvenida).
- La prueba sin conexión destapó que el service worker por defecto de Flutter se daba de baja y
  reemplazaba al de la app: por eso `web/flutter_bootstrap.js` arranca Flutter sin él.
