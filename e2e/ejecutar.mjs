// Pruebas de punta a punta: abre la app real en Chrome con una cámara
// simulada y la recorre como un usuario.
//
//   node ejecutar.mjs                      todas
//   node ejecutar.mjs vivo                 solo las que contienen "vivo"
//
// Variables: URL_APP (por defecto https://localhost:8443/), CAMARA (archivo
// .y4m; por defecto e2e/camara/sentadilla.y4m), CHROME (ruta del navegador).
import { mkdirSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { abrirNavegador } from './lib/cdp.mjs';

const DIR = dirname(fileURLToPath(import.meta.url));
const URL_APP = process.env.URL_APP || 'https://localhost:8443/';
const CAMARA = process.env.CAMARA || join(DIR, 'camara', 'sentadilla.y4m');
const RESULTADOS = join(DIR, 'resultados');
const filtro = process.argv[2];

mkdirSync(RESULTADOS, { recursive: true });
const archivos = readdirSync(join(DIR, 'pruebas'))
  .filter((f) => f.endsWith('.mjs') && (!filtro || f.includes(filtro)))
  .sort();

console.log(`Pruebas de punta a punta contra ${URL_APP}\n`);
let fallas = 0;
for (const archivo of archivos) {
  const prueba = await import(pathToFileURL(join(DIR, 'pruebas', archivo)).href);
  const base = archivo.replace('.mjs', '');
  const t0 = Date.now();
  let c;
  try {
    c = await abrirNavegador({ url: URL_APP, camara: CAMARA, ...(prueba.ventana ?? {}), script: prueba.script });
    const detalle = await prueba.ejecutar(c, { captura: (n) => c.captura(join(RESULTADOS, `${n}.png`)) });
    console.log(`✓ ${prueba.nombre} (${((Date.now() - t0) / 1000).toFixed(0)} s)${detalle ? ' — ' + detalle : ''}`);
    const excepciones = c.consola.filter((l) => l.startsWith('[excepción]'));
    if (excepciones.length) console.log('    Aviso, excepciones en la página:\n      ' + excepciones.slice(0, 5).join('\n      '));
  } catch (e) {
    fallas++;
    console.log(`✗ ${prueba.nombre} (${((Date.now() - t0) / 1000).toFixed(0)} s)\n    ${e.message}`);
    if (c) {
      await c.captura(join(RESULTADOS, `${base}_falla.png`)).catch(() => {});
      const errores = c.consola.filter((l) => /error|excep/i.test(l) && !/Speech/.test(l)).slice(0, 5);
      if (errores.length) console.log('    Consola:\n      ' + errores.join('\n      '));
    }
  } finally {
    c?.cerrar();
  }
}
console.log(`\n${archivos.length - fallas} de ${archivos.length} pruebas pasaron. Capturas en ${RESULTADOS}`);
process.exit(fallas ? 1 : 0);
