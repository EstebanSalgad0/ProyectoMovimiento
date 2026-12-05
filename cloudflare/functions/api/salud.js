// GET /api/salud — estado del sitio publicado y de la base de telemetría.
//   { estado: "ok" | "degradado", base: "ok" | "sin configurar" | "error", eventos_24h, hora }
import { HACE_24_HORAS } from '../../lib/telemetria.js';

export async function onRequestGet({ env }) {
  const r = { estado: 'ok', base: 'sin configurar', hora: new Date().toISOString() };
  if (env.DB) {
    try {
      const fila = await env.DB.prepare(`SELECT COUNT(*) AS n FROM eventos WHERE recibido >= ${HACE_24_HORAS}`).first();
      r.base = 'ok';
      r.eventos_24h = fila?.n ?? 0;
    } catch {
      r.base = 'error';
      r.estado = 'degradado';
    }
  }
  return Response.json(r, { status: r.estado === 'ok' ? 200 : 503, headers: { 'Cache-Control': 'no-store' } });
}
