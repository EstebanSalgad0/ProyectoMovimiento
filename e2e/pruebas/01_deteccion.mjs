// El puente con el navegador: modelo, cámara, detección e IndexedDB. (El
// análisis de un video lo cubre la prueba 03.)
import { afirmar, esperarApp } from '../lib/app.mjs';

export const nombre = 'Detección: modelo, cámara, puntos 3D e IndexedDB';

export async function ejecutar(c) {
  await esperarApp(c);
  const r = await c.evaluar(`(async () => {
    const out = {};
    const m = await poseWeb.prepararModelo('full');
    if (m.error) return { error: 'modelo: ' + m.mensaje };
    out.delegado = m.delegado;

    const cam = await poseWeb.abrirCamara(true);
    if (cam.error) return { error: 'cámara: ' + cam.mensaje };
    // Visible y encima de todo, como en la app (un video tapado recibe pocos cuadros).
    Object.assign(cam.video.style, { position: 'fixed', top: '0', left: '0', width: '320px', height: '240px', zIndex: '9999' });
    document.body.appendChild(cam.video);
    let cuadros = 0, conPersona = 0, visibles = 0, conMundo = 0;
    const id = poseWeb.iniciarBucle(cam.video, (d) => {
      cuadros++;
      if (!d) return;
      conPersona++;
      for (let i = 0; i < 33; i++) if (d[i * 7 + 3] > 0.5) visibles++;
      if (!Number.isNaN(d[4])) conMundo++;
    });
    await new Promise((r) => setTimeout(r, 5000));
    poseWeb.detenerBucle(id);
    poseWeb.cerrarCamara(cam);
    Object.assign(out, { cuadros, conPersona, conMundo, puntosVisibles: conPersona ? visibles / conPersona : 0 });

    await almacenWeb.escribir('e2e/texto', 'ñandú');
    out.texto = await almacenWeb.leer('e2e/texto');
    const url = URL.createObjectURL(new Blob([new Uint8Array(2048)], { type: 'video/webm' }));
    await almacenWeb.guardarVideo('video/e2e', url);
    out.videoBytes = await almacenWeb.tamanoVideos('video/e2e');
    await almacenWeb.borrar('video/e2e');
    await almacenWeb.borrar('e2e/texto');
    out.videoBorrado = (await almacenWeb.urlVideo('video/e2e')) === null;
    return out;
  })()`);
  afirmar(!r.error, r.error);
  afirmar(['GPU', 'CPU'].includes(r.delegado), `delegado inesperado: ${r.delegado}`);
  // La velocidad en vivo la mide la prueba 02 (aquí la app sigue animándose detrás).
  afirmar(r.cuadros >= 1, 'no se analizó ningún cuadro en vivo');
  afirmar(r.conPersona >= r.cuadros * 0.8, `vio a la persona en ${r.conPersona} de ${r.cuadros} cuadros`);
  afirmar(r.puntosVisibles >= 25, `pocos puntos visibles por cuadro: ${r.puntosVisibles.toFixed(1)}`);
  afirmar(r.conMundo === r.conPersona, 'faltan coordenadas 3D (world landmarks)');
  afirmar(r.texto === 'ñandú', 'IndexedDB no devolvió el texto guardado');
  afirmar(r.videoBytes === 2048 && r.videoBorrado, 'IndexedDB no guardó o no borró el video');
  return `${r.delegado} · ${r.cuadros} cuadros con ${r.puntosVisibles.toFixed(0)} puntos visibles`;
}
