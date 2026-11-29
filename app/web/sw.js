// Service worker: permite abrir la app sin conexión después de la primera
// visita.
//  - Modelo de detección y MediaPipe (pose/, ~30 MB, cambian poco): primero la
//    copia guardada.
//  - Resto de la app: primero la red (siempre la versión nueva) y, sin
//    conexión, la copia guardada.
const CACHE_POSE = 'movimiento-pose-v1';
const CACHE_APP = 'movimiento-app-v2';
// Al buscar se ignora "Vary": el servidor comprime (Vary: Accept-Encoding) y las
// copias guardadas desde aquí no llevan los mismos encabezados que el navegador.

// Lo mínimo para abrir la app sin conexión. El resto de lo que cargó la
// primera visita (motor gráfico, fuentes, imágenes) lo envía la página con un
// mensaje "precargar" (ver index.html).
const ESENCIALES = ['./', 'index.html', 'flutter_bootstrap.js', 'main.dart.js', 'plataforma.js', 'manifest.json', 'favicon.png'];

async function guardar(nombreCache, urls) {
  const cache = await caches.open(nombreCache);
  await Promise.all(
    urls.map(async (url) => {
      try {
        if (await cache.match(url, { ignoreVary: true })) return;
        const respuesta = await fetch(url, { cache: 'no-cache' });
        if (respuesta.ok) await cache.put(url, respuesta);
      } catch (_) {
        // Sin conexión o recurso inexistente: se guardará en la próxima visita.
      }
    }),
  );
}

self.addEventListener('install', (evento) => {
  evento.waitUntil(guardar(CACHE_APP, ESENCIALES.map((u) => new URL(u, self.registration.scope).href)).then(() => self.skipWaiting()));
});

self.addEventListener('message', (evento) => {
  const datos = evento.data || {};
  if (datos.tipo !== 'precargar' || !Array.isArray(datos.urls)) return;
  const propias = datos.urls.filter((u) => {
    try {
      return new URL(u).origin === self.location.origin;
    } catch (_) {
      return false;
    }
  });
  const pose = propias.filter((u) => u.includes('/pose/'));
  const app = propias.filter((u) => !u.includes('/pose/'));
  evento.waitUntil(Promise.all([guardar(CACHE_POSE, pose), guardar(CACHE_APP, app)]));
});

self.addEventListener('activate', (evento) => {
  evento.waitUntil(
    (async () => {
      const vigentes = [CACHE_POSE, CACHE_APP];
      for (const nombre of await caches.keys()) {
        if (!vigentes.includes(nombre)) await caches.delete(nombre);
      }
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('fetch', (evento) => {
  const req = evento.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (req.headers.has('range')) return; // videos: los maneja el navegador

  if (url.pathname.includes('/pose/')) {
    evento.respondWith(
      (async () => {
        const cache = await caches.open(CACHE_POSE);
        const guardada = await cache.match(req, { ignoreVary: true });
        if (guardada) return guardada;
        const respuesta = await fetch(req);
        if (respuesta.ok) cache.put(req, respuesta.clone());
        return respuesta;
      })(),
    );
    return;
  }

  evento.respondWith(
    (async () => {
      const cache = await caches.open(CACHE_APP);
      try {
        const respuesta = await fetch(req);
        if (respuesta.ok) cache.put(req, respuesta.clone());
        return respuesta;
      } catch (e) {
        const guardada = await cache.match(req, { ignoreSearch: true, ignoreVary: true });
        if (guardada) return guardada;
        if (req.mode === 'navigate') {
          const inicio = await cache.match(new URL('./', self.registration.scope).href, { ignoreVary: true });
          if (inicio) return inicio;
        }
        throw e;
      }
    })(),
  );
});
