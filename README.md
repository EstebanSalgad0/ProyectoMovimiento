# Proyecto Movimiento — Análisis de movimiento con IA (app web)

**App web** que analiza la técnica de ejercicios con la cámara del teléfono o del computador. Funciona
en el navegador (Chrome, Edge, Safari, Firefox) y se puede instalar como app. Detecta 33 puntos del
cuerpo, cuenta repeticiones, evalúa cada una y entrega correcciones claras, en tiempo real o a partir de
un video. **Todo el análisis ocurre en el dispositivo**: las imágenes no se envían a ningún servidor.

<p align="center">
  <img src="docs/capturas/40_web_escritorio_vivo.png" width="80%" alt="App web en el computador: entrenamiento en vivo con el esqueleto sobre la cámara">
</p>

> Prototipo en desarrollo (TRL 3–4). Es un apoyo para la práctica de ejercicio y **no reemplaza la
> evaluación de un profesional de la salud**. Los umbrales del análisis aún deben validarse clínicamente.

<p align="center">
  <img src="docs/capturas/03_inicio.png" width="23%" alt="Inicio con meta semanal">
  <img src="docs/capturas/15_rutinas.png" width="23%" alt="Rutinas guiadas">
  <img src="docs/capturas/19_evaluaciones.png" width="23%" alt="Evaluaciones funcionales">
  <img src="docs/capturas/08_resultado.png" width="23%" alt="Resultado">
</p>
<p align="center">
  <img src="docs/capturas/25_revision.png" width="23%" alt="Revisión del movimiento">
  <img src="docs/capturas/26_progreso_calendario.png" width="23%" alt="Progreso">
  <img src="docs/capturas/21_perfil.png" width="23%" alt="Perfil">
  <img src="docs/capturas/12_inicio_oscuro.png" width="23%" alt="Modo oscuro">
</p>

<p align="center">
  <img src="docs/capturas/31_animaciones.png" width="60%" alt="Animaciones 3D de los 6 ejercicios">
</p>

## Qué hace

- **Tiempo real en el dispositivo** (sin servidor; sin internet una vez instalada): guía de encuadre inteligente (te dice si estás lejos, cortado, de lado o con poca luz), cuenta regresiva,
  esqueleto sobre la cámara, contador de repeticiones, avisos visuales y por voz.
- **Rutinas guiadas:** 4 rutinas recomendadas y rutinas propias (editor de ejercicios, series,
  repeticiones y descansos). La cámara sigue abierta, cada serie termina sola, los descansos tienen
  cuenta regresiva y al final hay un resumen.
- **Evaluaciones funcionales:** prueba de sentarse y pararse en 30 s con referencias del CDC (STEADI)
  por edad y sexo, y goniómetro con la cámara (hombro, codo, cadera y rodilla).
- **Análisis de video** en el navegador (grabar o elegir un archivo), con el esqueleto dibujado sobre
  el video al revisarlo.
- **Resultado detallado:** puntaje, gráfico del movimiento, detalle por repetición, correcciones
  priorizadas, esfuerzo y dolor percibidos, y **revisión del movimiento** (repetición del esqueleto con
  marcas de cada repetición).
- **Objetivos personalizados:** ajustar umbrales o desactivar revisiones por ejercicio (por ejemplo, menos
  profundidad tras una cirugía); se aplican en vivo y en los videos.
- **Progreso y motivación:** meta semanal, calendario de 12 semanas, tendencias de puntaje, dolor y
  esfuerzo, evaluaciones, logros y recomendaciones "Para ti".
- **Cuenta:** perfil completo con configuración inicial, cambio de contraseña, reporte PDF para el
  profesional, exportación de datos (JSON) y eliminación de la cuenta.
- **6 ejercicios:** sentadilla, zancada, curl de bíceps sentado, press de hombros sentado, elevación
  lateral y sentarse-pararse, cada uno con una **animación 3D renderizada en Blender** (personaje
  mujer u hombre según el perfil, ritmo de una repetición real, indicador de fase, pausa y cámara lenta).
- **Interfaz con movimiento:** secciones que aparecen escalonadas, números que cuentan, gráficos que se
  trazan, tarjetas que responden al toque y una tarjeta animada con el entrenamiento del día.
- **Cuentas de demostración** con historial ficticio completo para mostrar la app (ver abajo).

Detalle de cada función, estado y próximos pasos: [plan de funciones](docs/PLAN_FUNCIONES.md).

## Cómo funciona

```
compartido/ejercicios.json   ← reglas únicas: ejercicios, umbrales, códigos y mensajes
        │
        ├── app/lib/motor/      motor en Dart   → app web: en vivo y videos, con MediaPipe en el navegador
        └── servidor/motor/     motor en Python → API opcional y herramienta de webcam (MediaPipe)
```

Ambos motores aplican las mismas reglas y se verifican con los mismos escenarios de prueba
(`compartido/fixtures/`), por lo que un ejercicio se evalúa igual en vivo que por video.

Por cada ejercicio, el motor: (1) calcula ángulos y alineaciones (normalizados por tamaño corporal),
(2) los suaviza (filtro One Euro), (3) detecta repeticiones con una máquina de estados y (4) evalúa cada
repetición con reglas por severidad, considerando la vista de la cámara (frente o costado).

## Estructura

| Carpeta | Contenido |
|---------|-----------|
| `app/` | App web en Flutter (Riverpod, go_router, cámara + MediaPipe en el navegador, gráficos). Ver [app/README.md](app/README.md). |
| `servidor/` | API FastAPI + motor Python + herramienta de webcam (opcional: la app web no lo necesita). Ver [servidor/README.md](servidor/README.md). |
| `compartido/` | Especificación de ejercicios y escenarios de prueba comunes. |
| `docs/` | [Plan de funciones](docs/PLAN_FUNCIONES.md), [propuesta de mejoras](docs/PROPUESTA_MEJORAS.md), [plan de implementación](docs/PLAN_IMPLEMENTACION.md) y capturas. |

## Inicio rápido

### Con Docker (recomendado)

Solo requiere [Docker Desktop](https://www.docker.com/products/docker-desktop/). Levanta todo, separado
por partes, con un comando:

```powershell
.\levantar.ps1              # Windows  (macOS/Linux: ./levantar.sh)
```

| Parte | Qué es | Dirección |
|-------|--------|-----------|
| `web` | App web compilada y servida con HTTPS (Caddy) | <https://localhost:8443> y `https://<IP del PC>:8443` desde el celular |
| `servidor` | API Python con el mismo motor y modelo (opcional para la app) | <http://localhost:8000/docs> |
| `pruebas-app`, `pruebas-servidor`, `e2e` | Pruebas automáticas de cada parte y de punta a punta (Chromium con cámara simulada, [guía](e2e/README.md)) | `.\levantar.ps1 -Pruebas` |
| `validacion` | Mide el modelo con videos anotados ([guía](validacion/README.md)) | `.\levantar.ps1 -Validar` |

- El script detecta la IP del computador en la red Wi-Fi y la guarda en `.env` (ver `.env.example`).
- **Desde el celular** (misma red Wi-Fi): la primera vez el navegador avisa que la conexión no es
  privada porque el certificado es local; se acepta con *Configuración avanzada → Continuar*. Para
  quitar el aviso se puede instalar el certificado raíz desde `https://<IP del PC>:8443/certificado-raiz.crt`.
  Si no carga, revisa que el firewall de Windows permita Docker en redes privadas.
- Apagar: `.\levantar.ps1 -Apagar`. Ver qué pasa: `docker compose logs -f web servidor`.
- La detección de pose sigue corriendo en el navegador de cada dispositivo; Docker solo sirve la app.

### Sin Docker

Requiere Flutter 3.44 o superior (probado con 3.47).

```bash
cd app
flutter pub get
flutter run -d chrome                                  # desarrollo
flutter build web --release --no-web-resources-cdn     # sitio estático en app/build/web
```

`app/build/web` se publica en cualquier hosting con **HTTPS**. No necesita backend. La cámara solo se
abre en `https://` o en `localhost`. Detalles en [app/README.md](app/README.md).

### Publicada en la nube

La app se publica gratis en **Cloudflare Pages** (<https://proyecto-movimiento.pages.dev>) desde GitHub
Actions cada vez que se actualiza `main` y pasan las pruebas; cada *pull request* tiene su vista previa.
Configuración y consejos para mostrarla en una feria: [docs/DESPLIEGUE.md](docs/DESPLIEGUE.md).

El servidor Python (`servidor/`) ya no es necesario para la app; se mantiene como API opcional y para
calibrar con la webcam (ver [servidor/README.md](servidor/README.md)).

### Cuentas de demostración

En la pantalla de login, la tarjeta **Cuentas de demostración** entra con un toque (clave `1234`). Los
datos son ficticios y se generan la primera vez que se entra: movimientos sintéticos que pasan por el
motor real de análisis, así cada sesión tiene repeticiones, gráfico, correcciones y esqueleto para
**Revisar movimiento**.

| Usuario | Perfil | Qué muestra |
|---------|--------|-------------|
| `maria.demo` | María González, 69 años, prótesis de rodilla | 8 semanas de rehabilitación: rutina propia indicada por su kinesióloga, técnica que mejora, dolor que baja, prueba de 30 s (7 → 13) y rango de rodilla (92° → 122°), objetivos personalizados. |
| `carlos.demo` | Carlos Muñoz, 35 años, fuerza | 6 semanas de entrenamiento intenso, racha de 6 días, rutinas de pierna y tren superior, análisis de video. |
| `usuario.prueba` | Cuenta general, 45 años | 5 semanas de uso variado con los 6 ejercicios. |

Los datos se renuevan solos si tienen más de 3 días (así la racha y la semana siempre se ven al día).
Para volver al estado inicial en cualquier momento: **Cuenta → Datos y privacidad → Restablecer datos de
demostración**.

<p align="center">
  <img src="docs/capturas/33_demo_inicio.png" width="23%" alt="Inicio de María">
  <img src="docs/capturas/34_demo_inicio_actividad.png" width="23%" alt="Entrenamiento de hoy y actividad">
  <img src="docs/capturas/35_demo_progreso.png" width="23%" alt="Progreso de María">
  <img src="docs/capturas/37_demo_logros.png" width="23%" alt="Logros de María">
</p>

## Validación del modelo

Para medir con videos reales qué tan bien cuenta repeticiones y detecta errores: graben y anoten videos
según [validacion/README.md](validacion/README.md) y ejecuten `.\levantar.ps1 -Validar`. El reporte
(conteo exacto, precisión y sensibilidad por código de error, por ejercicio, vista y condición) queda en
`validacion/resultados/ultimo_reporte.md`. Los videos no se suben a GitHub.

## Pruebas

```bash
cd servidor && pip install -r requirements-dev.txt && pytest      # 45 tests
cd app && flutter analyze && flutter test                         # 117 tests
cd e2e && node ejecutar.mjs                                       # 5 pruebas de punta a punta (ver e2e/README.md)
cd app && flutter test test_capturas --update-goldens             # regenera docs/capturas (pantallas y animaciones)
```

## Cómo probarla

Abre la app publicada (o `localhost`) en el teléfono o el computador y acepta el permiso de la cámara.
En el teléfono puedes instalarla: Chrome → menú → **Instalar app**; Safari → Compartir → **Agregar a
inicio**.

1. Entra con una cuenta de demostración (`maria.demo`, `carlos.demo` o `usuario.prueba`, clave `1234`)
   o crea una cuenta y completa la configuración inicial.
2. **Entrenar → Rutinas →** "Activación diaria" → **Comenzar rutina**: apoya el teléfono o el computador donde se vea
   todo tu cuerpo y sigue las series; al final verás el resumen y podrás registrar cómo te sentiste.
3. **Entrenar → Evaluaciones →** prueba de 30 segundos y goniómetro.
4. En un resultado, toca **Revisar movimiento** para ver el esqueleto grabado.
5. **Progreso** (calendario, tendencias, logros) y **Cuenta → Datos y privacidad** (reporte PDF).

## Documentación

- [Plan de funciones](docs/PLAN_FUNCIONES.md): catálogo de funciones nuevas (implementadas y planificadas)
  y cómo probarlas.
- [Propuesta de mejoras](docs/PROPUESTA_MEJORAS.md): diagnóstico del prototipo original, qué se
  implementó y qué falta (modelo, app, escala y cumplimiento).
- [Plan de implementación](docs/PLAN_IMPLEMENTACION.md): fases hacia TRL 4–5 con tareas y criterios de
  aceptación.
- [Despliegue](docs/DESPLIEGUE.md): publicación en Cloudflare Pages y preparación para la feria.
- [Trazabilidad](docs/TRAZABILIDAD.md): dónde revisar el estado, las versiones, las visitas y la
  telemetría anónima.

## Autores

- **Esteban Salgado** — Responsable del desarrollo del modelo de IA, el backend y la integración del análisis de movimiento.
- **Martín Ulloa (MartinUlloaG)** — Responsable del apartado visual y del desarrollo de la aplicación móvil en Flutter.
