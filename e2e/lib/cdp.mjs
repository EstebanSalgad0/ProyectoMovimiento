// Abre Chrome/Chromium y lo controla con el protocolo DevTools (CDP), sin
// dependencias: Node 22+ trae fetch y WebSocket.
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const CANDIDATOS = [
  process.env.CHROME,
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
  '/usr/bin/google-chrome',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].filter(Boolean);

export const esperar = (ms) => new Promise((r) => setTimeout(r, ms));

function puertoLibre() {
  return new Promise((resolver, rechazar) => {
    const s = createServer();
    s.unref();
    s.on('error', rechazar);
    s.listen(0, '127.0.0.1', () => {
      const { port } = s.address();
      s.close(() => resolver(port));
    });
  });
}

/**
 * Abre el navegador con una cámara simulada ([camara]: archivo .y4m) en [url].
 * [script]: código que corre en la página antes que la app.
 * Devuelve { enviar, evaluar, captura, proximoEvento, consola, cerrar }.
 */
export async function abrirNavegador({ url, camara, ancho = 430, alto = 900, movil = true, script }) {
  const chrome = CANDIDATOS.find((c) => existsSync(c));
  if (!chrome) throw new Error('No encontré Chrome/Chromium. Indica la ruta con la variable CHROME.');
  if (camara && !existsSync(camara)) throw new Error(`No existe la cámara simulada ${camara} (ver e2e/README.md).`);
  const puerto = await puertoLibre();
  const perfil = mkdtempSync(join(tmpdir(), 'e2e-movimiento-'));
  const args = [
    `--remote-debugging-port=${puerto}`,
    `--user-data-dir=${perfil}`,
    '--headless=new',
    '--use-fake-ui-for-media-stream',
    '--use-fake-device-for-media-stream',
    '--autoplay-policy=no-user-gesture-required',
    '--enable-unsafe-swiftshader',
    '--ignore-gpu-blocklist',
    // Certificado local de Caddy (en Docker) o del servidor de pruebas.
    '--ignore-certificate-errors',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-dev-shm-usage',
    `--window-size=${ancho},${alto}`,
  ];
  if (camara) args.push(`--use-file-for-fake-video-capture=${camara}`);
  if (process.getuid?.() === 0) args.push('--no-sandbox'); // Chromium como root (Docker)
  args.push('about:blank');
  const proceso = spawn(chrome, args, { stdio: 'ignore' });

  let ws;
  for (let i = 0; i < 80 && !ws; i++) {
    try {
      const paginas = await (await fetch(`http://127.0.0.1:${puerto}/json`)).json();
      const p = paginas.find((x) => x.type === 'page');
      if (p) {
        ws = new WebSocket(p.webSocketDebuggerUrl);
        await new Promise((ok, mal) => {
          ws.onopen = ok;
          ws.onerror = mal;
        });
      }
    } catch (_) {
      ws = undefined;
    }
    if (!ws) await esperar(250);
  }
  if (!ws) {
    proceso.kill();
    throw new Error('No se pudo conectar con el navegador');
  }

  let id = 0;
  const pendientes = new Map();
  const oyentes = [];
  const consola = [];
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pendientes.has(d.id)) {
      pendientes.get(d.id)(d);
      pendientes.delete(d.id);
      return;
    }
    for (const o of [...oyentes]) {
      if (o.metodo === d.method) {
        oyentes.splice(oyentes.indexOf(o), 1);
        o.resolver(d.params);
      }
    }
    if (d.method === 'Runtime.consoleAPICalled') {
      consola.push(`[${d.params.type}] ` + d.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
    } else if (d.method === 'Runtime.exceptionThrown') {
      const e = d.params.exceptionDetails;
      const donde = e.url ? ` (${e.url.split('/').pop()}:${e.lineNumber})` : '';
      const pila = (e.stackTrace?.callFrames ?? []).slice(0, 4).map((f) => `${f.functionName || '?'}@${f.url.split('/').pop()}:${f.lineNumber}`).join(' < ');
      consola.push('[excepción] ' + (e.exception?.description ?? e.text) + donde + (process.env.E2E_DETALLE && pila ? `
        ${pila}` : ''));
    }
  };
  const enviar = (method, params = {}) =>
    new Promise((resolver) => {
      const i = ++id;
      pendientes.set(i, resolver);
      ws.send(JSON.stringify({ id: i, method, params }));
    });
  const evaluar = async (expresion, timeout = 180000) => {
    const r = await enviar('Runtime.evaluate', { expression: expresion, awaitPromise: true, returnByValue: true, timeout });
    if (r.error) throw new Error(r.error.message);
    if (r.result?.exceptionDetails) {
      const e = r.result.exceptionDetails;
      throw new Error((e.exception?.description ?? e.text ?? 'error').slice(0, 500));
    }
    return r.result?.result?.value;
  };
  const proximoEvento = (metodo) => new Promise((resolver) => oyentes.push({ metodo, resolver }));
  const captura = async (ruta) => {
    const r = await enviar('Page.captureScreenshot', { format: 'png' });
    if (r.result?.data) writeFileSync(ruta, Buffer.from(r.result.data, 'base64'));
  };
  const cerrar = () => {
    try {
      ws.close();
    } catch (_) {}
    proceso.kill();
    setTimeout(() => {
      try {
        rmSync(perfil, { recursive: true, force: true });
      } catch (_) {}
    }, 1000);
  };

  await enviar('Runtime.enable');
  await enviar('Page.enable');
  await enviar('Emulation.setDeviceMetricsOverride', { width: ancho, height: alto, deviceScaleFactor: 1, mobile: movil });
  if (script) await enviar('Page.addScriptToEvaluateOnNewDocument', { source: script });
  const cargada = proximoEvento('Page.loadEventFired');
  await enviar('Page.navigate', { url });
  await Promise.race([cargada, esperar(30000)]);
  return { enviar, evaluar, captura, proximoEvento, consola, cerrar };
}
