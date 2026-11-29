// Analizar un video elegido desde el equipo y revisarlo con el esqueleto.
import { writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { esperar } from '../lib/cdp.mjs';
import { afirmar, entrarDemo, esperarApp, esperarTexto, tocar } from '../lib/app.mjs';

export const nombre = 'Analizar video: elegir archivo, analizar y revisar con esqueleto';

export async function ejecutar(c, { captura }) {
  await esperarApp(c);
  // Un video webm real, grabado con la cámara simulada.
  const b64 = await c.evaluar(`(async () => {
    const s = await navigator.mediaDevices.getUserMedia({ video: true });
    const rec = new MediaRecorder(s, { mimeType: 'video/webm' });
    const partes = []; rec.ondataavailable = (e) => partes.push(e.data);
    rec.start(); await new Promise((r) => setTimeout(r, 10000)); rec.stop();
    await new Promise((r) => (rec.onstop = r)); s.getTracks().forEach((t) => t.stop());
    const buf = new Uint8Array(await new Blob(partes).arrayBuffer());
    let bin = ''; for (let i = 0; i < buf.length; i += 0x8000) bin += String.fromCharCode(...buf.subarray(i, i + 0x8000));
    return btoa(bin);
  })()`);
  const ruta = join(tmpdir(), `e2e_sentadilla_${Date.now()}.webm`);
  writeFileSync(ruta, Buffer.from(b64, 'base64'));

  await entrarDemo(c);
  await tocar(c, 'Analizar video');
  await esperarTexto(c, 'Galería');
  await c.enviar('Page.setInterceptFileChooserDialog', { enabled: true });
  const selector = c.proximoEvento('Page.fileChooserOpened');
  await tocar(c, 'Galería');
  const ev = await Promise.race([selector, esperar(10000).then(() => null)]);
  afirmar(ev, 'no se abrió el selector de archivos');
  await c.enviar('DOM.setFileInputFiles', { files: [ruta], backendNodeId: ev.backendNodeId });
  await esperarTexto(c, 'Video listo', 20000);

  await tocar(c, 'Analizar video', { abajo: true });
  await esperarTexto(c, 'Tu resultado', 180000);
  await esperar(3000); // animación de entrada del resultado
  const t = await esperarTexto(c, 'Repeticiones');
  await captura('03_resultado');
  const m = /(\d+)\s*\|?\s*Repeticiones/.exec(t);
  const reps = m ? Number(m[1]) : 0;
  afirmar(reps >= 2, `el video de 10 s tiene ~3 sentadillas y la app contó ${reps}`);
  afirmar(t.includes('Ver video con esqueleto'), 'no se guardó la copia del video');

  await tocar(c, 'Ver video con esqueleto');
  await esperarTexto(c, 'Revisar movimiento');
  await esperar(1500);
  await captura('03_revision');
  return `${reps} repeticiones en el video`;
}
