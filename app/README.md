# App web — Proyecto Movimiento

App web (Flutter web) que funciona en el navegador del teléfono o del computador y se puede instalar
como app (PWA). La guía general del proyecto está en el [README principal](../README.md).

## Requisitos

- Flutter 3.44+ (probado con 3.47.6) · Dart 3.12+
- Navegador: Chrome o Edge (computador y Android), Safari 16.4+ (iPhone, iPad y Mac), Firefox.
- La cámara solo se abre en **https://** o en `localhost` (exigencia de los navegadores).

```bash
flutter pub get
flutter run -d chrome                                    # desarrollo
flutter build web --release --no-web-resources-cdn       # versión para publicar → build/web
```

`--no-web-resources-cdn` incluye el motor gráfico de Flutter en la compilación, así la app no depende de
servidores externos y funciona sin conexión después de la primera visita.

Para probar la compilación en este computador:

```bash
cd build/web && python -m http.server 8080               # abrir http://localhost:8080
```

### Publicar

`build/web` es un sitio estático: sirve cualquier hosting con HTTPS (GitHub Pages, Netlify, Vercel,
Firebase Hosting, un servidor propio). Si se publica en una subcarpeta, compilar con
`--base-href /subcarpeta/`. No hace falta backend: todo el análisis ocurre en el navegador.

Para probar con un teléfono en la misma red Wi-Fi hace falta HTTPS (la cámara no abre en `http://` con
una IP); la forma más simple es publicar en un hosting o usar un túnel HTTPS.

## Cómo funciona en el navegador

```
web/plataforma.js         puente con el navegador:
  ├─ poseWeb              cámara (getUserMedia) + MediaPipe Pose Landmarker (en vivo y sobre videos)
  ├─ almacenWeb           IndexedDB: historial, evaluaciones, esqueletos y copias de los videos
  └─ archivosWeb          entrega de archivos (descarga en computador, menú compartir en teléfono)
web/pose/                 MediaPipe Tasks Vision 1.2.3 (JS + WASM) y modelos lite/full (~30 MB)
web/sw.js                 service worker: uso sin conexión (el modelo queda guardado tras la 1ª visita)
lib/plataforma/           interfaz Dart (Navegador) + implementación web (dart:js_interop) y en memoria
                          (pruebas en la VM)
```

- **Detección de pose:** MediaPipe Pose Landmarker (el mismo modelo `full` que usaba el servidor), en la
  GPU del dispositivo (WebGL) o, si no hay, en la CPU (WASM). Entrega los 33 puntos en píxeles y en
  metros (coordenadas 3D); el motor usa las 3D para los ángulos, así no dependen de la perspectiva.
  En **Cuenta → Detección del movimiento** se elige *Automático* (por defecto), *Preciso* (`full`) o
  *Rápido* (`lite`). Automático usa el preciso y, si tras 4 s el equipo analiza menos de 8 cuadros por
  segundo, pasa al rápido (y lo recuerda durante la visita): con tan pocos cuadros se pierden
  repeticiones aunque el modelo sea mejor. En Automático los videos se analizan con el preciso (ahí
  la velocidad no importa).
- **Tiempo real:** `CamaraPose` abre la cámara del navegador, muestra el video (como espejo si es la
  frontal) y entrega cada cuadro analizado; `ControladorTiempoReal` maneja la serie igual que antes.
  Si la imagen es horizontal (webcam) y la vista vertical, se muestra completa con franjas en vez de
  recortarla, para que la persona vea lo mismo que el modelo.
- **Guía de encuadre** (`motor/encuadre.dart`): antes de empezar revisa cada cuadro y dice qué corregir,
  con texto y voz: no te vemos, se te cortan las piernas o la cabeza (aléjate o inclina la cámara),
  estás al borde o descentrado, estás muy lejos, gírate de costado / ponte de frente según el ejercicio,
  falta luz (brillo medido en el navegador) o no te vemos con claridad. Los consejos se suavizan en el
  tiempo para que no parpadeen. Los que impiden analizar bloquean el inicio; las recomendaciones (vista,
  distancia, luz) esperan hasta 6 s a que se corrijan y luego se empieza igual.
- **Videos:** se analizan en el navegador (`AnalisisVideoServicio`): se recorre el video a 12 cuadros
  por segundo (igual que el servidor), se pasa por el mismo motor del tiempo real y se graba el esqueleto
  para **Revisar movimiento**. El video no se sube a ningún servidor.
- **Datos:** IndexedDB del navegador (no hay cuenta en la nube todavía). Borrar los datos del sitio en
  el navegador borra el historial; **Cuenta → Datos y privacidad → Exportar** guarda una copia.
- **Pantallas anchas:** en computador la app se muestra con ancho de teléfono, centrada sobre un fondo
  de la marca (`core/widgets/marco_web.dart`).

## Arquitectura

```
lib/
├── main.dart, app.dart        Arranque: preferencias + especificación + ProviderScope + marco web
├── rutas.dart                 go_router: barra inferior (inicio, entrenar, progreso, cuenta) y redirecciones
├── core/                      Configuración, tema, utilidades, animaciones y componentes
├── demo/                      Cuentas de demostración (movimientos sintéticos que pasan por el motor)
├── estado/proveedores.dart    Riverpod: ajustes, sesión, historial, evaluaciones, rutinas, objetivos, logros
├── modelos/                   Usuario, Sesion, Rutina, EvaluacionFuncional, EsqueletoGrabado, logros…
├── motor/                     Motor de análisis (port 1:1 de servidor/motor, Dart puro) + objetivos personales
├── plataforma/                Navegador: cámara, detección de pose, IndexedDB y archivos
├── servicios/                 Auth (local), historial, evaluaciones y adjuntos (IndexedDB), análisis de
│                              video en el navegador, voz (Web Speech), exportación JSON y reporte PDF
└── pantallas/
    ├── inicio, entrenar, progreso, cuenta   pestañas
    ├── tiempo_real/           CamaraPose (cámara + MediaPipe), ControladorTiempoReal y la vista de cámara
    ├── analizando/            análisis de un video en el navegador
    ├── rutinas/               lista, detalle, editor, sesión guiada y resumen
    ├── evaluaciones/          prueba de 30 s, goniómetro y panel
    ├── revision/              repetición del esqueleto o video con el esqueleto encima
    └── cuenta/                perfil, logros, datos y privacidad
```

- **Especificación:** `assets/especificacion/ejercicios.json` es copia exacta de
  `../compartido/ejercicios.json` (un test verifica que sean iguales):

  ```bash
  cp ../compartido/ejercicios.json assets/especificacion/ejercicios.json
  ```

## Animaciones de los ejercicios

Cada ejercicio es una animación 3D renderizada en Blender (WebP animado en `assets/animaciones/`, en
versión mujer y hombre). Cómo regenerarlas: [tool/animaciones/README.md](tool/animaciones/README.md).

## Ícono

El ícono es el mismo logo que se dibuja en la app (`core/widgets/logo.dart`):

```bash
flutter test test_capturas/icono_test.dart --update-goldens   # tool/icono/*.png a 1024 px
python tool/generar_iconos.py                                 # íconos web (pestaña, instalación, iOS)
```

## Pruebas

```bash
flutter analyze
flutter test                                  # motor, modelos, servicios, datos demo y flujos (117)
flutter test test_capturas --update-goldens   # regenera ../docs/capturas
```

Las pruebas corren en la VM de Dart con `NavegadorMemoria` (sin cámara ni MediaPipe).
`test/pantallas/mas_flujos_test.dart` simula un video con los fotogramas de un fixture y ejecuta el
análisis real (servicio + motor) hasta guardar la sesión.

### Verificado en Chrome

Con Chrome automatizado y una cámara simulada que reproduce las animaciones 3D de la sentadilla
(`--use-file-for-fake-video-capture`):

- El modelo carga en la GPU y detecta ~32 de 33 puntos por cuadro.
- **Entrenar en vivo:** cuenta las 6 repeticiones de la animación y guarda el resultado.
- **Analizar video:** un webm de 10 s se analiza en ~15 s y encuentra las 3 repeticiones; la revisión
  reproduce el video guardado en IndexedDB con el esqueleto encima.

Falta probarlo con personas reales y en teléfonos (Android y iPhone).
