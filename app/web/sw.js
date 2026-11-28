// Service worker: permite abrir la app sin conexión después de la primera
// visita.
//  - Modelo de detección y MediaPipe (pose/, ~30 MB, cambian poco): primero la
//    copia guardada.
//  - Resto de la app: primero la red (siempre la versión nueva) y, sin
//    conexión, la copia guardada.
const CACHE_POSE = 'movimiento-pose-v1';
const CACHE_APP = 'movimiento-app-v1';

self.addEventListener('install', () => self.skipWaiting());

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
        const guardada = await cache.match(req);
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
        const guardada = await cache.match(req, { ignoreSearch: true });
        if (guardada) return guardada;
        if (req.mode === 'navigate') {
          const inicio = await cache.match(new URL('./', self.registration.scope).href);
          if (inicio) return inicio;
        }
        throw e;
      }
    })(),
  );
});
