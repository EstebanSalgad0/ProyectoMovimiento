// Pruebas de la telemetría en Cloudflare:  node --test cloudflare/pruebas/
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { onRequestPost } from '../functions/api/eventos.js';
import { onRequestGet } from '../functions/api/salud.js';
import { MAX_EVENTOS, limpiarDatos, validarLote } from '../lib/telemetria.js';

const URL_EVENTOS = 'https://proyecto-movimiento.pages.dev/api/eventos';
const lote = (eventos, extra = {}) => ({ instalacion: 'abc12345def', sesion: 'ses12345', version: '3.0.0+a1b2c3d', eventos, ...extra });

/** Base D1 simulada: guarda lo que se insertaría. */
function baseFalsa({ falla = false, conteo = 0 } = {}) {
  const filas = [];
  return {
    filas,
    prepare(sql) {
      return {
        bind: (...valores) => ({ sql, valores }),
        first: async () => {
          if (falla) throw new Error('D1 caída');
          return { n: conteo };
        },
      };
    },
    async batch(sentencias) {
      for (const s of sentencias) filas.push(s.valores);
    },
  };
}

const pedir = (cuerpo, headers = {}) =>
  new Request(URL_EVENTOS, { method: 'POST', body: typeof cuerpo === 'string' ? cuerpo : JSON.stringify(cuerpo), headers });

test('solo guarda los campos permitidos: nunca nombres ni otros datos', () => {
  const d = limpiarDatos('serie_terminada', {
    ejercicio: 'sentadilla',
    repeticiones: 8,
    puntaje: 92.123456,
    codigos: ['SQ_TRONCO', 7, 'SQ_RITMO'],
    nombre: 'María González',
    edad: 69,
    dolor: 4,
  });
  assert.deepEqual(d, { ejercicio: 'sentadilla', repeticiones: 8, puntaje: 92.123, codigos: ['SQ_TRONCO', 'SQ_RITMO'] });
});

test('acorta textos largos y descarta valores no simples', () => {
  const d = limpiarDatos('error', { origen: 'js', mensaje: 'x'.repeat(1000), pila: { a: 1 } });
  assert.equal(d.mensaje.length, 300);
  assert.equal(d.pila, undefined);
});

test('rechaza envíos sin identificador válido o con demasiados eventos', () => {
  assert.equal(validarLote(lote([{ tipo: 'app_abierta' }], { instalacion: 'mal id!' })).ok, false);
  assert.equal(validarLote(lote([])).ok, false);
  const muchos = Array.from({ length: MAX_EVENTOS + 1 }, () => ({ tipo: 'app_abierta' }));
  assert.equal(validarLote(lote(muchos)).ok, false);
});

test('descarta eventos de tipo desconocido sin rechazar el resto', () => {
  const r = validarLote(lote([{ tipo: 'otra_cosa', datos: {} }, { tipo: 'app_abierta', momento: 'no es fecha', datos: { so: 'iOS' } }]));
  assert.equal(r.ok, true);
  assert.deepEqual(r.lote.eventos, [{ tipo: 'app_abierta', momento: null, datos: { so: 'iOS' } }]);
});

test('POST /api/eventos guarda cada evento en la base', async () => {
  const DB = baseFalsa();
  const cuerpo = lote([
    { tipo: 'app_abierta', momento: '2026-12-05T21:00:00.000Z', datos: { dispositivo: 'movil', so: 'Android' } },
    { tipo: 'modelo_cargado', datos: { modelo: 'preciso', delegado: 'GPU', ms: 1834 } },
  ], { automatizado: true });
  const req = pedir(cuerpo, { Origin: 'https://proyecto-movimiento.pages.dev' });
  Object.defineProperty(req, 'cf', { value: { country: 'CL' } });

  const res = await onRequestPost({ request: req, env: { DB } });
  assert.equal(res.status, 204);
  assert.equal(DB.filas.length, 2);
  const [momento, sitio, instalacion, sesion, version, tipo, pais, automatizado, datos] = DB.filas[1];
  assert.deepEqual(
    { momento, sitio, instalacion, sesion, version, tipo, pais, automatizado },
    { momento: null, sitio: 'proyecto-movimiento.pages.dev', instalacion: 'abc12345def', sesion: 'ses12345', version: '3.0.0+a1b2c3d', tipo: 'modelo_cargado', pais: 'CL', automatizado: 1 },
  );
  assert.deepEqual(JSON.parse(datos), { modelo: 'preciso', delegado: 'GPU', ms: 1834 });
});

test('POST /api/eventos rechaza otros sitios, JSON roto y envíos enormes', async () => {
  const DB = baseFalsa();
  const ok = lote([{ tipo: 'app_abierta' }]);
  assert.equal((await onRequestPost({ request: pedir(ok, { Origin: 'https://otro-sitio.com' }), env: { DB } })).status, 403);
  assert.equal((await onRequestPost({ request: pedir('{roto'), env: { DB } })).status, 400);
  assert.equal((await onRequestPost({ request: pedir('x'.repeat(70 * 1024)), env: { DB } })).status, 413);
  assert.equal(DB.filas.length, 0);
});

test('POST /api/eventos sin base configurada responde igual (la app no espera nada)', async () => {
  const res = await onRequestPost({ request: pedir(lote([{ tipo: 'app_abierta' }])), env: {} });
  assert.equal(res.status, 204);
  assert.equal(res.headers.get('X-Telemetria'), 'sin-base');
});

test('GET /api/salud informa el estado de la base', async () => {
  let r = await (await onRequestGet({ env: { DB: baseFalsa({ conteo: 42 }) } })).json();
  assert.equal(r.estado, 'ok');
  assert.equal(r.base, 'ok');
  assert.equal(r.eventos_24h, 42);

  const caida = await onRequestGet({ env: { DB: baseFalsa({ falla: true }) } });
  assert.equal(caida.status, 503);
  assert.equal((await caida.json()).base, 'error');

  r = await (await onRequestGet({ env: {} })).json();
  assert.equal(r.base, 'sin configurar');
});
