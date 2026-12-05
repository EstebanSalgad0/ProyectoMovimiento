// Telemetría anónima (docs/TRAZABILIDAD.md). Solo funciona en el sitio publicado
// (producción o vista previa); en Docker o en local está apagada a propósito y
// esta prueba se omite.
import { esperar } from '../lib/cdp.mjs';
import { afirmar, esperarApp } from '../lib/app.mjs';

export const nombre = 'Telemetría: registra la apertura sin datos personales y la API la recibe';

export async function ejecutar(c) {
  await esperarApp(c);
  const publicado = await c.evaluar(`/(^|\\.)proyecto-movimiento\\.pages\\.dev$/.test(location.hostname)`);
  if (!publicado) {
    const pendientes = await c.evaluar('window.telemetriaWeb.pendientes().length');
    afirmar(pendientes === 0, `fuera del sitio publicado no debe encolar eventos (hay ${pendientes})`);
    return 'apagada fuera del sitio publicado (correcto)';
  }

  const salud = () => c.evaluar(`fetch('api/salud', { cache: 'no-store' }).then((r) => r.json())`);
  const antes = await salud();

  let eventos = [];
  for (let i = 0; i < 20 && !eventos.some((e) => e.tipo === 'app_abierta'); i++) {
    eventos = await c.evaluar('window.telemetriaWeb.pendientes()');
    await esperar(500);
  }
  const apertura = eventos.find((e) => e.tipo === 'app_abierta');
  afirmar(apertura, `no se registró la apertura. Pendientes: ${JSON.stringify(eventos)}`);
  for (const campo of ['dispositivo', 'so', 'navegador']) {
    afirmar(apertura.datos[campo], `la apertura no trae "${campo}": ${JSON.stringify(apertura.datos)}`);
  }
  const texto = JSON.stringify(eventos);
  afirmar(!/demo|usuario|correo|@/.test(texto), `un evento parece traer datos personales: ${texto}`);

  await c.evaluar('window.telemetriaWeb.enviar()');
  afirmar((await c.evaluar('window.telemetriaWeb.pendientes().length')) === 0, 'los eventos no salieron de la cola');
  if (antes.base !== 'ok') return `eventos enviados; la base está "${antes.base}" (falta el permiso de D1)`;

  let despues = antes;
  for (let i = 0; i < 10 && despues.eventos_24h <= antes.eventos_24h; i++) {
    await esperar(1000);
    despues = await salud();
  }
  afirmar(despues.eventos_24h > antes.eventos_24h, `la API no registró los eventos (${antes.eventos_24h} → ${despues.eventos_24h})`);
  return `la base recibió los eventos (${antes.eventos_24h} → ${despues.eventos_24h} en 24 h)`;
}
