// En el computador la app ocupa toda la ventana (ya no se encierra en un marco
// de teléfono): navegación lateral y el inicio repartido en dos columnas.
import { esperar } from '../lib/cdp.mjs';
import { afirmar, entrarDemo, esperarApp, esperarTexto } from '../lib/app.mjs';

export const nombre = 'Escritorio: diseño de computador a pantalla completa';
export const ventana = { ancho: 1366, alto: 820, movil: false };

/** Rectángulo del nodo más pequeño cuya etiqueta empieza con [texto] (o lo contiene, con [contiene]). */
const rect = (c, texto, contiene = false) =>
  c.evaluar(`(() => {
    const t = ${JSON.stringify(texto)};
    const r = [...document.querySelectorAll('flt-semantics')]
      .filter((n) => {
        const s = (n.getAttribute('aria-label') || n.textContent || '').trim();
        return ${contiene} ? s.includes(t) : s.startsWith(t);
      })
      .map((n) => n.getBoundingClientRect())
      .filter((r) => r.width > 0)
      .sort((a, b) => a.width * a.height - b.width * b.height)[0];
    return r ? { x: r.x, y: r.y, ancho: r.width } : null;
  })()`);

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  await entrarDemo(c);

  // Navegación lateral (no abajo) y el contenido usa el ancho de la ventana.
  const inicio = await rect(c, 'Inicio');
  afirmar(inicio && inicio.x < 240 && inicio.y < 400, `la navegación no está al costado (Inicio en ${JSON.stringify(inicio)})`);
  const acceso = await rect(c, 'Entrenar en vivo');
  afirmar(acceso && acceso.x > 240, 'el contenido quedó bajo la navegación');
  // La actividad reciente (sesiones de la cuenta demo) va en la columna derecha.
  const sesion = await rect(c, ' reps.', true);
  afirmar(sesion && sesion.x > 683, `el inicio no usa dos columnas (sesión reciente en x=${sesion?.x})`);
  await esperar(500);
  await captura('04_escritorio');
  await esperarTexto(c, 'Progreso');
  return 'navegación lateral e inicio en dos columnas';
}
