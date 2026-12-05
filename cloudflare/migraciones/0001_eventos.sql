-- Telemetría anónima de la app (ver docs/TRAZABILIDAD.md).
-- Sin imágenes, nombres ni datos de salud: la función que recibe los eventos
-- solo guarda los campos de su lista (cloudflare/lib/telemetria.js).

CREATE TABLE eventos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  -- Hora del servidor (UTC) y del dispositivo, en ISO 8601.
  recibido TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
  momento TEXT,
  -- Sitio que envió el evento: producción o una vista previa.
  sitio TEXT,
  -- Identificador al azar del navegador (no de la persona) y de cada apertura.
  instalacion TEXT NOT NULL,
  sesion TEXT,
  version TEXT,
  tipo TEXT NOT NULL,
  pais TEXT,
  -- 1 si lo envió un navegador automatizado (pruebas de punta a punta).
  automatizado INTEGER NOT NULL DEFAULT 0,
  datos TEXT NOT NULL DEFAULT '{}'
);

CREATE INDEX eventos_recibido ON eventos (recibido);
CREATE INDEX eventos_tipo_recibido ON eventos (tipo, recibido);

-- Vistas para revisar desde la consola de D1. Solo producción y sin pruebas
-- automáticas.
CREATE VIEW eventos_reales AS
SELECT * FROM eventos
WHERE automatizado = 0 AND sitio = 'proyecto-movimiento.pages.dev';

-- Uso por día.
CREATE VIEW resumen_diario AS
SELECT substr(recibido, 1, 10) AS dia,
       COUNT(DISTINCT instalacion) AS navegadores,
       SUM(tipo = 'app_abierta') AS aperturas,
       SUM(tipo = 'serie_terminada') AS series,
       SUM(tipo = 'camara_fallo') AS fallos_camara,
       SUM(tipo = 'error') AS errores
FROM eventos_reales
GROUP BY dia
ORDER BY dia DESC;

-- Carga del modelo: dónde corre (GPU o CPU) y cuánto tarda.
CREATE VIEW carga_modelo AS
SELECT json_extract(datos, '$.modelo') AS modelo,
       json_extract(datos, '$.delegado') AS delegado,
       json_extract(datos, '$.motivo') AS motivo,
       COUNT(*) AS veces,
       ROUND(AVG(json_extract(datos, '$.ms'))) AS ms_promedio,
       MAX(json_extract(datos, '$.ms')) AS ms_maximo
FROM eventos_reales
WHERE tipo = 'modelo_cargado'
GROUP BY modelo, delegado, motivo
ORDER BY veces DESC;

-- Cuadros por segundo por tipo de equipo.
CREATE VIEW rendimiento AS
SELECT json_extract(r.datos, '$.modelo') AS modelo,
       json_extract(r.datos, '$.delegado') AS delegado,
       json_extract(a.datos, '$.dispositivo') AS dispositivo,
       json_extract(a.datos, '$.so') AS so,
       COUNT(*) AS camaras,
       ROUND(AVG(json_extract(r.datos, '$.fps')), 1) AS fps_promedio,
       ROUND(MIN(json_extract(r.datos, '$.fps')), 1) AS fps_minimo
FROM eventos_reales r
LEFT JOIN eventos a ON a.sesion = r.sesion AND a.tipo = 'app_abierta'
WHERE r.tipo = 'rendimiento'
GROUP BY modelo, delegado, dispositivo, so
ORDER BY camaras DESC;

-- Resultados por ejercicio.
CREATE VIEW ejercicios AS
SELECT json_extract(datos, '$.ejercicio') AS ejercicio,
       COUNT(*) AS series,
       ROUND(AVG(json_extract(datos, '$.repeticiones')), 1) AS reps_promedio,
       ROUND(AVG(json_extract(datos, '$.puntaje'))) AS puntaje_promedio,
       SUM(json_extract(datos, '$.repeticiones') = 0) AS series_sin_reps
FROM eventos_reales
WHERE tipo = 'serie_terminada'
GROUP BY ejercicio
ORDER BY series DESC;

-- Correcciones más frecuentes.
CREATE VIEW correcciones AS
SELECT json_extract(e.datos, '$.ejercicio') AS ejercicio,
       c.value AS codigo,
       COUNT(*) AS veces
FROM eventos_reales e, json_each(e.datos, '$.codigos') c
WHERE e.tipo = 'serie_terminada'
GROUP BY ejercicio, codigo
ORDER BY veces DESC;

-- Últimos errores de la app.
CREATE VIEW errores_recientes AS
SELECT recibido, version,
       json_extract(datos, '$.origen') AS origen,
       json_extract(datos, '$.mensaje') AS mensaje,
       json_extract(datos, '$.pila') AS pila
FROM eventos_reales
WHERE tipo = 'error'
ORDER BY recibido DESC
LIMIT 100;
