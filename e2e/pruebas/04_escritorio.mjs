// En pantallas anchas la app se ve con ancho de teléfono y el panel de
// presentación al lado.
import { afirmar, esperarApp, esperarTexto } from '../lib/app.mjs';

export const nombre = 'Escritorio: app centrada con panel de presentación';
export const ventana = { ancho: 1366, alto: 820, movil: false };

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  const t = await esperarTexto(c, 'Instálala desde el navegador');
  afirmar(t.includes('Saltar') || t.includes('Iniciar sesión'), 'no se ve la app junto al panel');
  // El botón "Saltar" de la bienvenida (el nodo más pequeño con ese texto).
  const x = await c.evaluar(`(() => {
    const nodos = [...document.querySelectorAll('flt-semantics')]
      .filter(n => (n.getAttribute('aria-label') || n.textContent || '').trim() === 'Saltar');
    const r = nodos.map(n => n.getBoundingClientRect()).filter(r => r.width > 0).sort((a, b) => a.width * a.height - b.width * b.height)[0];
    return r ? r.x : null;
  })()`);
  afirmar(x !== null && x > 683, `la app no está a la derecha del panel (Saltar en x=${x})`);
  await captura('04_escritorio');
  return 'marco web correcto';
}
