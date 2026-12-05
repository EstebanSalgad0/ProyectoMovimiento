// Entrenar en vivo: cuenta demo → sentadilla con la cámara simulada → resultado.
import { esperar } from '../lib/cdp.mjs';
import { afirmar, entrarDemo, esperarApp, esperarTexto, textos, tocar } from '../lib/app.mjs';

export const nombre = 'Entrenar en vivo: cuenta repeticiones y guarda el resultado';

const REPS_MINIMAS = 3;

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  await entrarDemo(c);
  await tocar(c, 'Entrenar en vivo');
  await esperarTexto(c, 'Sentadilla');
  await tocar(c, 'Sentadilla');

  // La serie empieza sola tras el encuadre y la cuenta regresiva.
  let reps = 0;
  const fin = Date.now() + 90000;
  while (Date.now() < fin && reps < REPS_MINIMAS) {
    // El contador se lee como "<número><fase>de 10" (p. ej. "5Bajandode 10").
    const m = [...(await textos(c)).matchAll(/(\d+)[^\d|]{0,20}de 10/g)].pop();
    if (m) reps = Number(m[1]);
    await esperar(1000);
  }
  await captura('02_serie');
  afirmar(reps >= REPS_MINIMAS, `en 90 s contó ${reps} repeticiones (se esperaban al menos ${REPS_MINIMAS})`);

  await tocar(c, 'Finalizar');
  const t = await esperarTexto(c, 'Tu resultado', 30000);
  // Si se finaliza a mitad de una repetición, la etiqueta dice "+1 incompletas".
  afirmar(/Repeticiones|incompletas/.test(t), 'el resultado no muestra las repeticiones');
  afirmar(t.includes('Revisar movimiento'), 'el resultado no ofrece revisar el movimiento');
  return `${reps}+ repeticiones contadas`;
}
