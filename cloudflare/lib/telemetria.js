// Validación de los eventos anónimos que envía la app (ver docs/TRAZABILIDAD.md).
//
// Solo se guardan los campos de esta lista: aunque la app (o alguien más)
// envíe otros datos, nunca llegan a la base. Nada de imágenes, nombres ni
// datos de salud.

/** Campos permitidos por tipo de evento. */
export const CAMPOS = {
  app_abierta: ['dispositivo', 'so', 'navegador', 'ancho', 'alto', 'idioma', 'instalada'],
  modelo_cargado: ['modelo', 'delegado', 'ms', 'automatico', 'motivo'],
  camara_fallo: ['tipo'],
  rendimiento: ['modelo', 'delegado', 'fps', 'segundos'],
  serie_terminada: ['ejercicio', 'origen', 'rutina', 'repeticiones', 'incompletas', 'puntaje', 'duracion_s', 'vista', 'codigos'],
  error: ['origen', 'mensaje', 'pila'],
};

/** Tamaño máximo de un envío (bytes) y eventos por envío. */
export const LIMITE_BYTES = 64 * 1024;
export const MAX_EVENTOS = 50;

const LARGO_TEXTO = { mensaje: 300, pila: 1500 };
const LARGO_TEXTO_DEFECTO = 60;
const MAX_LISTA = 20;
const ID = /^[A-Za-z0-9_-]{8,64}$/;
const VERSION = /^[A-Za-z0-9.+_-]{1,40}$/;

function limpiarValor(campo, valor) {
  if (typeof valor === 'boolean') return valor;
  if (typeof valor === 'number') return Number.isFinite(valor) ? Math.round(valor * 1000) / 1000 : undefined;
  if (typeof valor === 'string') return valor.slice(0, LARGO_TEXTO[campo] ?? LARGO_TEXTO_DEFECTO);
  if (Array.isArray(valor)) {
    return valor
      .filter((v) => typeof v === 'string')
      .slice(0, MAX_LISTA)
      .map((v) => v.slice(0, LARGO_TEXTO_DEFECTO));
  }
  return undefined;
}

/** Deja solo los campos permitidos para [tipo], con valores simples y acotados. */
export function limpiarDatos(tipo, datos) {
  const limpios = {};
  if (!datos || typeof datos !== 'object' || Array.isArray(datos)) return limpios;
  for (const campo of CAMPOS[tipo]) {
    const v = limpiarValor(campo, datos[campo]);
    if (v !== undefined) limpios[campo] = v;
  }
  return limpios;
}

function momentoValido(m) {
  if (typeof m !== 'string' || m.length > 40) return null;
  const fecha = new Date(m);
  return Number.isNaN(fecha.getTime()) ? null : fecha.toISOString();
}

/**
 * Revisa un envío de la app. Devuelve { ok: true, lote } con los eventos
 * limpios, o { ok: false, error } si el envío no tiene la forma esperada.
 * Los eventos de tipo desconocido se descartan sin rechazar el resto.
 */
export function validarLote(cuerpo) {
  if (!cuerpo || typeof cuerpo !== 'object' || Array.isArray(cuerpo)) return { ok: false, error: 'cuerpo inválido' };
  const { instalacion, sesion, version, automatizado, eventos } = cuerpo;
  if (typeof instalacion !== 'string' || !ID.test(instalacion)) return { ok: false, error: 'instalacion inválida' };
  if (sesion != null && (typeof sesion !== 'string' || !ID.test(sesion))) return { ok: false, error: 'sesion inválida' };
  if (version != null && (typeof version !== 'string' || !VERSION.test(version))) return { ok: false, error: 'version inválida' };
  if (!Array.isArray(eventos) || eventos.length === 0) return { ok: false, error: 'sin eventos' };
  if (eventos.length > MAX_EVENTOS) return { ok: false, error: `más de ${MAX_EVENTOS} eventos` };

  const limpios = [];
  for (const e of eventos) {
    if (!e || typeof e !== 'object' || !Object.hasOwn(CAMPOS, e.tipo)) continue;
    limpios.push({ tipo: e.tipo, momento: momentoValido(e.momento), datos: limpiarDatos(e.tipo, e.datos) });
  }
  if (limpios.length === 0) return { ok: false, error: 'ningún evento válido' };
  return {
    ok: true,
    lote: {
      instalacion,
      sesion: sesion ?? null,
      version: version ?? null,
      automatizado: automatizado === true,
      eventos: limpios,
    },
  };
}

/** Hora de la base (strftime de SQLite) desde la que se cuentan las últimas 24 h. */
export const HACE_24_HORAS = "strftime('%Y-%m-%dT%H:%M:%fZ', 'now', '-1 day')";
