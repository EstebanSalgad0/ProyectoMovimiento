# Trazabilidad — dónde revisar el estado de todo

La IA corre en el navegador de cada persona y sus datos se guardan solo ahí. Para saber cómo funciona la
app publicada existen tres fuentes: las **publicaciones** (qué versión está en línea), las **visitas**
(Cloudflare Web Analytics) y la **telemetría anónima** (qué pasa dentro de la app).

## Resumen: qué mirar y dónde

| Pregunta | Dónde |
|----------|-------|
| ¿Está en línea la app? ¿Funciona la base? | <https://proyecto-movimiento.pages.dev/api/salud> |
| ¿Qué versión está publicada? ¿Volver a una anterior? | Cloudflare → **Compute → Workers & Pages → proyecto-movimiento → Deployments** (cada versión con su commit; menú ⋯ → *Rollback*) |
| ¿Pasaron las pruebas de cada cambio? | GitHub → **Actions** (pruebas, capturas y resumen de cada publicación) |
| ¿Cuánta gente entra, desde dónde y con qué equipo? | Cloudflare → proyecto → **Metrics → Web Analytics** |
| ¿Carga el modelo? ¿GPU o CPU? ¿Cuántos cuadros por segundo? ¿Errores? ¿Ejercicios terminados? | Cloudflare → **Storage & databases → D1 → movimiento-telemetria → Console** (consultas abajo) |
| ¿Qué está enviando este navegador? | Consola del navegador: `telemetriaWeb.pendientes()` |

## Telemetría anónima

La app envía eventos en lotes (cada 20 s y al cerrar la página) a `POST /api/eventos`, una función de
Cloudflare Pages ([`cloudflare/functions/api/eventos.js`](../cloudflare/functions/api/eventos.js)) que
los guarda en la base **D1** `movimiento-telemetria`.

| Evento | Cuándo | Datos |
|--------|--------|-------|
| `app_abierta` | Al abrir la app | Tipo de equipo (móvil/escritorio), sistema, navegador, tamaño de pantalla, idioma, si está instalada |
| `modelo_cargado` | Al abrir la cámara o cambiar al modelo rápido | Modelo, GPU o CPU, milisegundos de carga, motivo (`inicio` o `equipo_lento`) |
| `rendimiento` | Al cerrar la cámara | Modelo, GPU o CPU, cuadros por segundo, segundos de uso |
| `camara_fallo` | Si la cámara no abre | Tipo (`sinPermiso`, `sinCamara`, `noSoportada`, `otro`) |
| `serie_terminada` | Al guardar un resultado | Ejercicio, en vivo o video, si fue parte de una rutina, repeticiones, puntaje, duración, vista, códigos de corrección |
| `error` | Error no controlado (Flutter, Dart o JavaScript) | Mensaje y pila, acortados (máx. 10 por visita) |

Cada evento lleva además: un **código al azar del navegador** (no se relaciona con la cuenta), un código
por apertura, la versión con su commit (`3.0.0+a1b2c3d`), el país (lo agrega Cloudflare) y si lo envió un
navegador automatizado (las pruebas de punta a punta).

**Lo que nunca se envía:** imágenes, video, puntos del cuerpo, nombre, usuario, correo, edad, perfil,
dolor ni esfuerzo. La función guarda solo los campos de su lista
([`cloudflare/lib/telemetria.js`](../cloudflare/lib/telemetria.js)): cualquier otro dato se descarta
antes de llegar a la base.

- Solo se envía desde el sitio publicado (`*.proyecto-movimiento.pages.dev`), no en desarrollo ni con
  Docker.
- La persona la puede desactivar en **Cuenta → Datos y privacidad → Compartir estadísticas anónimas**.

### Consultas (consola de D1)

La base trae vistas listas que muestran **solo producción y sin pruebas automáticas**:

```sql
SELECT * FROM resumen_diario;     -- navegadores, aperturas, series, fallos de cámara y errores por día
SELECT * FROM carga_modelo;       -- GPU o CPU y tiempo de carga del modelo
SELECT * FROM rendimiento;        -- cuadros por segundo por tipo de equipo y sistema
SELECT * FROM ejercicios;         -- series, repeticiones y puntaje promedio por ejercicio
SELECT * FROM correcciones;       -- correcciones más frecuentes por ejercicio
SELECT * FROM errores_recientes;  -- últimos 100 errores con su versión
```

Otras útiles:

```sql
-- Últimos eventos (todos los sitios, incluidas vistas previas y pruebas)
SELECT recibido, sitio, tipo, automatizado, datos FROM eventos ORDER BY id DESC LIMIT 50;

-- Errores por versión publicada
SELECT version, COUNT(*) AS errores FROM eventos_reales WHERE tipo = 'error' GROUP BY version ORDER BY version DESC;

-- Uso durante la feria (cambiar la fecha)
SELECT tipo, COUNT(*) FROM eventos_reales WHERE recibido LIKE '2026-12-10%' GROUP BY tipo;
```

La estructura de la base está en [`cloudflare/migraciones/`](../cloudflare/migraciones/): la CI la crea y
la actualiza en cada publicación (`wrangler d1 migrations apply`). Las vistas previas de los PR escriben
en la misma base, marcadas con su sitio.

### Límites del plan gratuito

D1 permite 100.000 escrituras y 5 millones de lecturas al día, y 5 GB. Las funciones, 100.000 peticiones
al día. Un visitante genera unos pocos envíos por visita: alcanza con holgura para la feria. Si se supera
un límite, Cloudflare rechaza los envíos hasta el día siguiente (no cobra) y la app sigue funcionando.

## Configuración (una sola vez)

1. **Permiso de D1 en el token.** En <https://dash.cloudflare.com/profile/api-tokens>, editar el token de
   GitHub Actions y agregar en la misma política de cuenta el permiso **D1 → Edit** (además de
   *Cloudflare Pages → Edit*). Sin él, la app se publica igual pero la telemetría no se guarda (la CI avisa
   con una advertencia).
2. **Web Analytics.** Cloudflare → *Workers & Pages* → **proyecto-movimiento** → **Metrics** → *Web
   Analytics* → **Enable**. Agrega solo un script liviano, sin cookies.

## Pruebas

```bash
node --test cloudflare/pruebas/telemetria.test.mjs   # validación, guardado y estado (base simulada)
cd app && flutter test test/servicios/telemetria_test.dart
```
