// POST /api/eventos — recibe los eventos anónimos de la app y los guarda en D1.
// Responde 204 aunque la base no esté configurada: la app nunca espera esta
// respuesta ni muestra errores por ella.
import { LIMITE_BYTES, validarLote } from '../../lib/telemetria.js';

const sinContenido = (extra = {}) => new Response(null, { status: 204, headers: { 'Cache-Control': 'no-store', ...extra } });
const error = (status, mensaje) => Response.json({ error: mensaje }, { status, headers: { 'Cache-Control': 'no-store' } });

function mismoSitio(request) {
  const origen = request.headers.get('Origin');
  if (!origen) return true; // sendBeacon desde la misma página puede no enviarlo
  try {
    return new URL(origen).host === new URL(request.url).host;
  } catch {
    return false;
  }
}

export async function onRequestPost({ request, env }) {
  if (!mismoSitio(request)) return error(403, 'origen no permitido');
  const texto = await request.text();
  if (texto.length > LIMITE_BYTES) return error(413, 'envío demasiado grande');
  let cuerpo;
  try {
    cuerpo = JSON.parse(texto);
  } catch {
    return error(400, 'JSON inválido');
  }
  const r = validarLote(cuerpo);
  if (!r.ok) return error(400, r.error);
  if (!env.DB) return sinContenido({ 'X-Telemetria': 'sin-base' });

  const { lote } = r;
  const sitio = new URL(request.url).host;
  const pais = request.cf?.country ?? null;
  const insertar = env.DB.prepare(
    'INSERT INTO eventos (momento, sitio, instalacion, sesion, version, tipo, pais, automatizado, datos) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
  );
  await env.DB.batch(
    lote.eventos.map((e) =>
      insertar.bind(e.momento, sitio, lote.instalacion, lote.sesion, lote.version, e.tipo, pais, lote.automatizado ? 1 : 0, JSON.stringify(e.datos)),
    ),
  );
  return sinContenido();
}
