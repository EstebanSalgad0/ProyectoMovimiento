// Después de la primera visita, la app abre sin conexión (service worker).
import { esperar } from '../lib/cdp.mjs';
import { afirmar, esperarApp, esperarTexto } from '../lib/app.mjs';

export const nombre = 'Sin conexión: la app abre tras la primera visita';

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  // Espera a que el service worker esté activo y haya guardado lo esencial.
  let estado = {};
  for (let i = 0; i < 60; i++) {
    estado = await c.evaluar(`(async () => {
      if (!('serviceWorker' in navigator)) return { soportado: false };
      const reg = await navigator.serviceWorker.getRegistration();
      const claves = [];
      for (const n of await caches.keys()) {
        for (const r of await (await caches.open(n)).keys()) claves.push(r.url);
      }
      return {
        soportado: true,
        activo: !!(reg && reg.active),
        principal: claves.some((u) => u.endsWith('/main.dart.js')),
        pagina: claves.some((u) => u.endsWith('/') || u.endsWith('/index.html')),
        motor: claves.some((u) => u.includes('/canvaskit/')),
        total: claves.length,
      };
    })()`);
    if (estado.activo && estado.principal && estado.pagina && estado.motor) break;
    await esperar(1000);
  }
  afirmar(estado.soportado, 'el navegador no soporta service workers');
  afirmar(estado.activo, 'el service worker no se activó (¿la página no está en https?)');
  afirmar(estado.principal && estado.pagina, `no se guardó lo esencial de la app: ${JSON.stringify(estado)}`);
  afirmar(estado.motor, `no se guardó el motor gráfico de la primera visita: ${JSON.stringify(estado)}`);

  await c.enviar('Network.enable');
  await c.enviar('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
  const recargada = c.proximoEvento('Page.loadEventFired');
  await c.enviar('Page.reload', { ignoreCache: false });
  await Promise.race([recargada, esperar(20000)]);
  await esperarApp(c);
  await esperarTexto(c, /Saltar|Iniciar sesión|Entrenar/);
  await captura('05_sin_conexion');
  return `${estado.total} archivos guardados; abre sin red`;
}
