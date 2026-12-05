// Voz con las reglas de Safari en iPhone: se simula speechSynthesis porque
// Chromium sin pantalla no trae voces y no aplica esas reglas.
//  - Si la primera frase no nace de un toque, se ignora sin dar error.
//  - Al interrumpir con cancel(), el aviso de término llega después.
import { esperar } from '../lib/cdp.mjs';
import { afirmar, entrarDemo, esperarApp, esperarTexto, tocar } from '../lib/app.mjs';

export const nombre = 'Voz en iPhone: habla durante el ejercicio';

export const script = `(() => {
  const dichas = (window.__dichas = []);
  let permitida = false;
  let actual = null;
  let cola = [];
  const enGesto = () => ['touchend', 'click', 'mouseup', 'keydown'].includes(window.event && window.event.type);
  const seguir = () => {
    if (actual || !cola.length) return;
    const u = (actual = cola.shift());
    const terminar = () => { if (actual === u) { actual = null; u.onend && u.onend({}); seguir(); } };
    setTimeout(() => {
      if (actual !== u) return;
      if (u.text.trim() && u.volume > 0) dichas.push({ texto: u.text, lang: u.lang, rate: u.rate });
      u.onstart && u.onstart({});
      setTimeout(terminar, u.text.trim() ? (300 + 60 * u.text.length) / u.rate : 0);
    }, 50);
  };
  const synth = {
    get speaking() { return !!actual; },
    get pending() { return cola.length > 0; },
    paused: false,
    getVoices: () => [{ name: 'Samantha', lang: 'en-US', localService: true }, { name: 'Mónica', lang: 'es-ES', localService: true }],
    speak(u) {
      if (!permitida) { if (!enGesto()) return; permitida = true; }
      cola.push(u);
      seguir();
    },
    cancel() {
      const u = actual;
      actual = null;
      cola = [];
      if (u) setTimeout(() => u.onerror && u.onerror({ error: 'canceled' }), 30);
    },
    pause() {}, resume() {}, addEventListener() {}, removeEventListener() {},
  };
  Object.defineProperty(window, 'speechSynthesis', { value: synth });
  window.SpeechSynthesisUtterance = function (texto) {
    Object.assign(this, { text: texto || '', lang: '', rate: 1, volume: 1, pitch: 1, voice: null });
  };
})();`;

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  await entrarDemo(c);
  await tocar(c, 'Entrenar en vivo');
  await esperarTexto(c, 'Sentadilla');
  await tocar(c, 'Sentadilla');

  // Interesa lo que se dice después de "Comienza": el número de cada repetición.
  let dichas = [];
  let numeros = [];
  const fin = Date.now() + 90000;
  while (Date.now() < fin && numeros.length < 3) {
    dichas = await c.evaluar('window.__dichas');
    const inicio = dichas.findIndex((d) => d.texto === 'Comienza');
    numeros = inicio < 0 ? [] : [...new Set(dichas.slice(inicio).map((d) => d.texto.match(/^\d+/)?.[0]).filter(Boolean))];
    await esperar(1000);
  }
  await captura('06_voz');
  const lista = dichas.map((d) => d.texto).join(' / ') || '(nada)';
  afirmar(dichas.some((d) => d.texto === 'Comienza'), `no dijo "Comienza". Dijo: ${lista}`);
  afirmar(numeros.length >= 3, `solo dijo ${numeros.length} repeticiones. Dijo: ${lista}`);
  afirmar(dichas.every((d) => d.lang.startsWith('es')), 'alguna frase no está en español');
  afirmar(dichas.every((d) => d.rate >= 0.75 && d.rate <= 1.25), `velocidad fuera de lo normal: ${dichas[0].rate}`);
  return `dijo: ${lista.slice(0, 120)}`;
}
