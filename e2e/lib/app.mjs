// Ayudas para recorrer la app (Flutter web). La interfaz se dibuja en un
// canvas: se usa el árbol de accesibilidad de Flutter (flt-semantics) para
// leer textos y saber dónde tocar.
import { esperar } from './cdp.mjs';

export class FalloPrueba extends Error {}

export function afirmar(condicion, mensaje) {
  if (!condicion) throw new FalloPrueba(mensaje);
}

/** Espera a que Flutter dibuje la primera pantalla y activa la accesibilidad. */
export async function esperarApp(c, maxMs = 60000) {
  const fin = Date.now() + maxMs;
  while (Date.now() < fin) {
    const lista = await c.evaluar(
      `!!document.querySelector('flutter-view, flt-glass-pane') && (!document.getElementById('carga') || document.getElementById('carga').classList.contains('oculta'))`,
    );
    if (lista) break;
    await esperar(300);
  }
  await esperar(800);
  for (let i = 0; i < 20; i++) {
    const activa = await c.evaluar(`(() => {
      const p = document.querySelector('flt-semantics-placeholder');
      if (p) p.click();
      return document.querySelectorAll('flt-semantics').length > 0;
    })()`);
    if (activa) return;
    await esperar(300);
  }
  throw new FalloPrueba('La app no terminó de cargar (sin árbol de accesibilidad).');
}

export function textos(c) {
  return c.evaluar(
    `[...document.querySelectorAll('flt-semantics')].map(n => (n.getAttribute('aria-label') || n.textContent || '').trim()).filter(Boolean).join(' | ')`,
  );
}

/** Espera a que aparezca [texto] (string o RegExp). Devuelve todo el texto visible. */
export async function esperarTexto(c, texto, maxMs = 30000) {
  const fin = Date.now() + maxMs;
  let ultimo = '';
  while (Date.now() < fin) {
    ultimo = await textos(c);
    if (typeof texto === 'string' ? ultimo.includes(texto) : texto.test(ultimo)) return ultimo;
    await esperar(400);
  }
  throw new FalloPrueba(`No apareció «${texto}». Pantalla: ${ultimo.slice(0, 300)}`);
}

/**
 * Toca el elemento más específico que contiene [texto]. Con [abajo], el que
 * esté más abajo en la pantalla (p. ej. el botón y no el título).
 */
export async function tocar(c, texto, { abajo = false } = {}) {
  const punto = await c.evaluar(`(() => {
    const t = ${JSON.stringify(texto)}.toLowerCase();
    const nodos = [...document.querySelectorAll('flt-semantics, flt-semantics *')].filter((n) => {
      const s = ((n.getAttribute('aria-label') || '') + ' ' + (n.textContent || '')).toLowerCase();
      const r = n.getBoundingClientRect();
      return s.includes(t) && r.width > 0 && r.height > 0;
    });
    const area = (n) => { const r = n.getBoundingClientRect(); return r.width * r.height; };
    nodos.sort((a, b) => ${abajo} ? b.getBoundingClientRect().y - a.getBoundingClientRect().y : area(a) - area(b));
    const n = nodos[0];
    if (!n) return null;
    const r = n.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  })()`);
  if (!punto) throw new FalloPrueba(`No encontré «${texto}» para tocarlo.`);
  for (const type of ['mousePressed', 'mouseReleased']) {
    await c.enviar('Input.dispatchMouseEvent', { type, x: punto.x, y: punto.y, button: 'left', clickCount: 1 });
  }
  await esperar(700);
}

/** Desde la bienvenida, entra con una cuenta de demostración. */
export async function entrarDemo(c, nombre = 'Carlos Muñoz') {
  const t = await esperarTexto(c, /Saltar|Iniciar sesión/);
  if (!t.includes('Iniciar sesión')) await tocar(c, 'Saltar');
  await esperarTexto(c, nombre);
  await tocar(c, nombre);
  await esperarTexto(c, 'Analizar video', 60000);
  await esperar(1000);
}
