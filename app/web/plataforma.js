// Puente entre la app (Flutter web) y las capacidades del navegador:
//   - poseWeb:     cámara + detección de pose con MediaPipe Pose Landmarker
//                  (en vivo y sobre un video), en el mismo dispositivo.
//   - almacenWeb:  datos de la app en IndexedDB (historial, esqueletos, videos).
//   - vozWeb:      indicaciones por voz (speechSynthesis).
//   - telemetriaWeb: eventos anónimos de uso y errores (solo en el sitio publicado).
//   - archivosWeb: entregar un archivo generado (PDF, JSON) al usuario.
//
// La app llama a estas funciones desde lib/plataforma/*_web.dart.
(function () {
  'use strict';

  const NUM_PUNTOS = 33;
  // Por punto: x, y, z en píxeles (z con la escala del ancho), visibilidad y
  // x, y, z en metros (world landmarks). Mismo formato que usa el servidor.
  const VALORES_POR_PUNTO = 7;
  // Un punto fuera de la imagen (con este margen) se marca como no visible,
  // igual que en servidor/motor/puntos.py.
  const MARGEN_FUERA = 0.05;

  const base = () => new URL('pose/', document.baseURI).href;

  // ------------------------------------------------------------- detector
  let promesaVision = null;
  let detector = null; // { modelo, promesa }
  let ultimoTs = 0;
  let desfaseTs = 0;
  let delegado = null;

  function vision() {
    if (!promesaVision) promesaVision = import(base() + 'vision_bundle.mjs');
    return promesaVision;
  }

  async function crear(modelo, delegate) {
    const v = await vision();
    const archivos = await v.FilesetResolver.forVisionTasks(base() + 'wasm');
    return v.PoseLandmarker.createFromOptions(archivos, {
      baseOptions: { modelAssetPath: base() + 'modelos/pose_landmarker_' + modelo + '.task', delegate },
      runningMode: 'VIDEO',
      numPoses: 1,
      minPoseDetectionConfidence: 0.5,
      minPosePresenceConfidence: 0.5,
      minTrackingConfidence: 0.5,
    });
  }

  /** Carga (una vez) el modelo pedido: 'lite' o 'full'. Usa la GPU si existe. */
  function cargarModelo(modelo) {
    if (detector && detector.modelo === modelo) return detector.promesa.then(() => delegado);
    const anterior = detector;
    const promesa = (async () => {
      if (anterior) {
        try {
          (await anterior.promesa).close();
        } catch (_) {}
      }
      try {
        const d = await crear(modelo, 'GPU');
        delegado = 'GPU';
        return d;
      } catch (e) {
        console.warn('Detector en GPU no disponible; se usa la CPU.', e);
        const d = await crear(modelo, 'CPU');
        delegado = 'CPU';
        return d;
      }
    })();
    detector = { modelo, promesa, listo: null };
    const actual = detector;
    promesa.then(
      (d) => {
        actual.listo = d;
      },
      () => {
        if (detector === actual) detector = null;
      },
    );
    return promesa.then(() => delegado);
  }

  /** Igual que cargarModelo, pero nunca falla: devuelve { delegado } o { error }. */
  async function prepararModelo(modelo) {
    try {
      return { delegado: await cargarModelo(modelo) };
    } catch (e) {
      return { error: (e && e.name) || 'Error', mensaje: String((e && e.message) || e) };
    }
  }

  /** Detecta la pose en el cuadro actual de [fuente]. tMs: tiempo de la sesión. */
  function detectar(fuente, tMs, ancho, alto) {
    const d = detector && detector.listo;
    if (!d || !ancho || !alto) return null;
    // MediaPipe exige marcas de tiempo crecientes en todo el ciclo de vida del
    // detector, aunque se cambie de sesión o de video.
    let ts = Math.round(tMs) + desfaseTs;
    if (ts <= ultimoTs) {
      desfaseTs += ultimoTs + 1 - ts;
      ts = ultimoTs + 1;
    }
    ultimoTs = ts;
    const r = d.detectForVideo(fuente, ts);
    const img = r.landmarks && r.landmarks[0];
    if (!img) return null;
    const mundo = r.worldLandmarks && r.worldLandmarks[0];
    const salida = new Float32Array(NUM_PUNTOS * VALORES_POR_PUNTO);
    for (let i = 0; i < NUM_PUNTOS; i++) {
      const p = img[i];
      const o = i * VALORES_POR_PUNTO;
      const fuera = p.x < -MARGEN_FUERA || p.x > 1 + MARGEN_FUERA || p.y < -MARGEN_FUERA || p.y > 1 + MARGEN_FUERA;
      salida[o] = p.x * ancho;
      salida[o + 1] = p.y * alto;
      salida[o + 2] = p.z * ancho;
      salida[o + 3] = fuera ? 0 : p.visibility == null ? 1 : p.visibility;
      const w = mundo && mundo[i];
      salida[o + 4] = w ? w.x : NaN;
      salida[o + 5] = w ? w.y : NaN;
      salida[o + 6] = w ? w.z : NaN;
    }
    return salida;
  }

  // ---------------------------------------------------------------- cámara
  function soportaCamara() {
    return !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia);
  }

  async function contarCamaras() {
    try {
      const dispositivos = await navigator.mediaDevices.enumerateDevices();
      return dispositivos.filter((d) => d.kind === 'videoinput').length;
    } catch (_) {
      return 0;
    }
  }

  function esperarEvento(el, nombre) {
    return new Promise((resolver, rechazar) => {
      const ok = () => {
        limpiar();
        resolver();
      };
      const mal = () => {
        limpiar();
        rechazar(el.error || new Error('No se pudo cargar el video'));
      };
      const limpiar = () => {
        el.removeEventListener(nombre, ok);
        el.removeEventListener('error', mal);
      };
      el.addEventListener(nombre, ok);
      el.addEventListener('error', mal);
    });
  }

  /**
   * Abre la cámara. Devuelve { video, ancho, alto, frontal } o, si falla,
   * { error, mensaje } (error: NotAllowedError, NotFoundError, …).
   */
  async function abrirCamara(frontal) {
    try {
      return await abrirCamaraOFallar(frontal);
    } catch (e) {
      return { error: (e && e.name) || 'Error', mensaje: String((e && e.message) || e) };
    }
  }

  async function abrirCamaraOFallar(frontal) {
    if (!soportaCamara()) {
      const e = new Error('Este navegador no permite usar la cámara (se necesita HTTPS).');
      e.name = 'NotSupportedError';
      throw e;
    }
    const stream = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: {
        facingMode: { ideal: frontal ? 'user' : 'environment' },
        width: { ideal: 1280 },
        height: { ideal: 720 },
      },
    });
    const video = document.createElement('video');
    video.setAttribute('playsinline', '');
    video.muted = true;
    video.autoplay = true;
    video.style.width = '100%';
    video.style.height = '100%';
    video.style.objectFit = 'cover';
    video.style.pointerEvents = 'none';
    video.srcObject = stream;
    if (video.readyState < 1) await esperarEvento(video, 'loadedmetadata');
    try {
      await video.play();
    } catch (_) {}
    const ajustes = stream.getVideoTracks()[0]?.getSettings?.() || {};
    // Las webcams de computador no informan "facingMode": se tratan como frontales.
    const esFrontal = ajustes.facingMode ? ajustes.facingMode !== 'environment' : frontal;
    if (esFrontal) video.style.transform = 'scaleX(-1)';
    return { video, ancho: video.videoWidth, alto: video.videoHeight, frontal: esFrontal };
  }

  function cerrarCamara(camara) {
    if (!camara || !camara.video) return;
    const stream = camara.video.srcObject;
    if (stream) stream.getTracks().forEach((t) => t.stop());
    camara.video.srcObject = null;
    camara.video.remove();
  }

  const bucles = new Map();
  let siguienteBucle = 1;

  /**
   * Analiza cada cuadro nuevo de la cámara y llama a alCuadro(datos | null,
   * ancho, alto, luz). luz: brillo medio 0–1 (o -1 si no se pudo medir). Si el
   * detector tarda, se procesa siempre el cuadro más reciente.
   */
  function iniciarBucle(video, alCuadro) {
    const id = siguienteBucle++;
    const estado = { activo: true };
    bucles.set(id, estado);
    const inicio = performance.now();
    const usarRvfc = 'requestVideoFrameCallback' in HTMLVideoElement.prototype;
    const siguiente = () => {
      if (!estado.activo) return;
      if (usarRvfc) video.requestVideoFrameCallback(paso);
      else requestAnimationFrame(paso);
    };
    let ultimoTiempoVideo = -1;
    let ultimoProceso = performance.now();
    // Brillo medio de la imagen (0–1), medido en una miniatura cada ~10 cuadros:
    // sirve para avisar "falta luz" en la guía de encuadre.
    const lienzo = document.createElement('canvas');
    lienzo.width = 32;
    lienzo.height = 18;
    const ctx = lienzo.getContext('2d', { willReadFrequently: true });
    let luz = -1;
    let cuadrosDesdeLuz = 10;
    const medirLuz = () => {
      try {
        ctx.drawImage(video, 0, 0, lienzo.width, lienzo.height);
        const d = ctx.getImageData(0, 0, lienzo.width, lienzo.height).data;
        let suma = 0;
        for (let i = 0; i < d.length; i += 4) suma += 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2];
        luz = suma / (d.length / 4) / 255;
      } catch (_) {
        luz = -1;
      }
    };
    const procesar = () => {
      ultimoProceso = performance.now();
      try {
        if (video.readyState >= 2 && video.currentTime !== ultimoTiempoVideo && detector && detector.listo) {
          ultimoTiempoVideo = video.currentTime;
          if (++cuadrosDesdeLuz >= 10) {
            cuadrosDesdeLuz = 0;
            medirLuz();
          }
          const datos = detectar(video, performance.now() - inicio, video.videoWidth, video.videoHeight);
          alCuadro(datos, video.videoWidth, video.videoHeight, luz);
        }
      } catch (e) {
        console.error('Error de detección', e);
      }
    };
    const paso = () => {
      if (!estado.activo) return;
      procesar();
      siguiente();
    };
    // Respaldo: si el navegador deja de avisar cuadros nuevos (video aún no
    // visible, pestaña en segundo plano), se sigue analizando cada ~150 ms.
    estado.vigilante = setInterval(() => {
      if (estado.activo && performance.now() - ultimoProceso > 300) procesar();
    }, 150);
    siguiente();
    return id;
  }

  function detenerBucle(id) {
    const e = bucles.get(id);
    if (e) {
      e.activo = false;
      clearInterval(e.vigilante);
    }
    bucles.delete(id);
  }

  // ------------------------------------------------------ análisis de video
  let cancelado = false;

  function cancelarVideo() {
    cancelado = true;
  }

  async function buscar(video, t) {
    const p = esperarEvento(video, 'seeked');
    video.currentTime = t;
    await p;
  }

  /**
   * Recorre el video [url] a [fps] cuadros por segundo y llama a
   * alCuadro(tMs, datos | null, ancho, alto, progreso). Devuelve
   * { ancho, alto, duracionMs, cancelado } o { error, mensaje }.
   */
  async function analizarVideo(url, fps, alCuadro) {
    try {
      return await analizarVideoOFallar(url, fps, alCuadro);
    } catch (e) {
      return { error: (e && e.name) || 'Error', mensaje: String((e && e.message) || e) };
    }
  }

  async function analizarVideoOFallar(url, fps, alCuadro) {
    cancelado = false;
    const video = document.createElement('video');
    video.muted = true;
    video.setAttribute('playsinline', '');
    video.preload = 'auto';
    video.src = url;
    try {
      if (video.readyState < 2) await esperarEvento(video, 'loadeddata');
      // Algunos navegadores (Safari) no pintan cuadros al buscar si el video nunca se reprodujo.
      try {
        await video.play();
        video.pause();
      } catch (_) {}
      let duracion = video.duration;
      if (!isFinite(duracion)) {
        // Videos grabados en el navegador (webm) a veces no informan su duración.
        await buscar(video, 1e7);
        duracion = video.duration;
        if (!isFinite(duracion)) duracion = video.currentTime;
      }
      const ancho = video.videoWidth;
      const alto = video.videoHeight;
      if (!ancho || !alto || !duracion) throw new Error('El video no tiene imagen o está vacío.');
      const paso = 1 / fps;
      for (let t = 0; t <= duracion; t += paso) {
        if (cancelado) return { ancho, alto, duracionMs: Math.round(duracion * 1000), cancelado: true };
        await buscar(video, Math.min(t, Math.max(0, duracion - 0.001)));
        const tMs = Math.round(t * 1000);
        const datos = detectar(video, tMs, ancho, alto);
        alCuadro(tMs, datos, ancho, alto, Math.min(1, t / duracion));
        // Deja respirar a la interfaz cada cierto tiempo.
        if (Math.round(t * fps) % 6 === 0) await new Promise((r) => setTimeout(r, 0));
      }
      return { ancho, alto, duracionMs: Math.round(duracion * 1000), cancelado: false };
    } finally {
      video.removeAttribute('src');
      video.load();
    }
  }

  window.poseWeb = {
    soportaCamara,
    contarCamaras,
    prepararModelo,
    abrirCamara,
    cerrarCamara,
    iniciarBucle,
    detenerBucle,
    analizarVideo,
    cancelarVideo,
    delegado: () => delegado,
  };

  // ------------------------------------------------------------- IndexedDB
  const NOMBRE_DB = 'proyecto-movimiento';
  const TABLA = 'datos';
  let promesaDb = null;

  function db() {
    if (!promesaDb) {
      promesaDb = new Promise((resolver, rechazar) => {
        const req = indexedDB.open(NOMBRE_DB, 1);
        req.onupgradeneeded = () => req.result.createObjectStore(TABLA);
        req.onsuccess = () => resolver(req.result);
        req.onerror = () => rechazar(req.error);
      });
      promesaDb.catch(() => {
        promesaDb = null;
      });
    }
    return promesaDb;
  }

  async function operar(modo, fn) {
    const d = await db();
    return new Promise((resolver, rechazar) => {
      const tx = d.transaction(TABLA, modo);
      const req = fn(tx.objectStore(TABLA));
      tx.oncomplete = () => resolver(req ? req.result : undefined);
      tx.onerror = () => rechazar(tx.error);
      tx.onabort = () => rechazar(tx.error);
    });
  }

  const almacenWeb = {
    leer: (clave) => operar('readonly', (t) => t.get(clave)).then((v) => (v === undefined ? null : v)),
    escribir: (clave, valor) => operar('readwrite', (t) => t.put(valor, clave)),
    borrar: (clave) => operar('readwrite', (t) => t.delete(clave)),
    claves: async (prefijo) => {
      const todas = await operar('readonly', (t) => t.getAllKeys());
      return todas.filter((k) => typeof k === 'string' && k.startsWith(prefijo));
    },
    /** Copia un video (URL blob: del archivo elegido) a IndexedDB. */
    guardarVideo: async (clave, url) => {
      const blob = await (await fetch(url)).blob();
      await operar('readwrite', (t) => t.put(blob, clave));
      return blob.size;
    },
    /** URL reproducible de un video guardado, o null si no existe. */
    urlVideo: async (clave) => {
      const blob = await operar('readonly', (t) => t.get(clave));
      return blob instanceof Blob ? URL.createObjectURL(blob) : null;
    },
    tamanoVideos: async (prefijo) => {
      const d = await db();
      return new Promise((resolver, rechazar) => {
        let total = 0;
        const req = d.transaction(TABLA, 'readonly').objectStore(TABLA).openCursor();
        req.onsuccess = () => {
          const c = req.result;
          if (!c) return resolver(total);
          if (typeof c.key === 'string' && c.key.startsWith(prefijo) && c.value instanceof Blob) total += c.value.size;
          c.continue();
        };
        req.onerror = () => rechazar(req.error);
      });
    },
    /** Pide al navegador que no borre los datos si falta espacio. */
    persistir: async () => {
      try {
        return navigator.storage && navigator.storage.persist ? await navigator.storage.persist() : false;
      } catch (_) {
        return false;
      }
    },
  };
  window.almacenWeb = almacenWeb;

  // --------------------------------------------------------------------- voz
  // Safari (iPhone) tiene reglas propias:
  //  - ignora speak(), sin dar error, hasta que se llama dentro de un toque. Las
  //    indicaciones salen al analizar un cuadro de la cámara, así que en cada
  //    toque se dice una frase muda hasta que el navegador la acepta.
  //  - tras cancel(), una frase inmediata puede perderse: se espera un momento.
  const PAUSA_TRAS_CANCELAR_MS = 60;
  const sintesis = window.speechSynthesis;
  let vozHabilitada = false;
  let fraseActual = null; // se conserva: si se libera, Chrome no avisa que terminó
  let esperaVoz = null;
  let vigilanteVoz = null;

  function habilitarVoz() {
    if (!sintesis || vozHabilitada || fraseActual) return;
    const muda = new SpeechSynthesisUtterance(' ');
    muda.volume = 0;
    muda.onstart = muda.onend = () => {
      vozHabilitada = true;
    };
    sintesis.speak(muda);
  }

  function idiomaVoz() {
    const idiomas = sintesis.getVoices().map((v) => v.lang.replace('_', '-'));
    if (idiomas.includes('es-ES')) return 'es-ES';
    return idiomas.find((i) => i.toLowerCase().startsWith('es')) || 'es-ES';
  }

  function callarVoz() {
    clearTimeout(esperaVoz);
    clearTimeout(vigilanteVoz);
    fraseActual = null;
    if (sintesis) sintesis.cancel();
  }

  /** Dice [texto]. Si no es prioritario y se está hablando, se omite. */
  function hablar(texto, velocidad, prioritario) {
    if (!sintesis || !texto || (fraseActual && !prioritario)) return;
    const ocupada = !!fraseActual || sintesis.speaking || sintesis.pending;
    if (ocupada) callarVoz();
    const u = new SpeechSynthesisUtterance(texto);
    u.lang = idiomaVoz();
    u.rate = velocidad;
    const soltar = () => {
      if (fraseActual !== u) return;
      clearTimeout(vigilanteVoz);
      fraseActual = null;
    };
    // Si el navegador nunca avisa el inicio o el término, no se queda muda.
    const vigilar = (ms) => {
      clearTimeout(vigilanteVoz);
      vigilanteVoz = setTimeout(soltar, ms);
    };
    u.onstart = () => {
      if (fraseActual === u) vigilar(15000);
    };
    u.onend = u.onerror = soltar;
    fraseActual = u;
    const decir = () => {
      vigilar(3000);
      sintesis.resume();
      sintesis.speak(u);
    };
    if (ocupada) esperaVoz = setTimeout(decir, PAUSA_TRAS_CANCELAR_MS);
    else decir();
  }

  for (const evento of ['touchend', 'mouseup', 'click', 'keydown']) {
    window.addEventListener(evento, habilitarVoz, { capture: true, passive: true });
  }
  // Al volver de otra app, iOS puede pedir otro toque.
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) return;
    callarVoz();
    vozHabilitada = false;
  });

  window.vozWeb = { hablar, callar: callarVoz };

  // ------------------------------------------------------------- telemetría
  // Eventos anónimos de uso y errores (ver docs/TRAZABILIDAD.md): si el modelo
  // cargó, cuántos cuadros por segundo logra el equipo, ejercicios terminados y
  // errores. Nunca imágenes, nombres ni datos de salud (el servidor además
  // descarta todo campo que no esté en su lista).
  //  - Solo se envían desde el sitio publicado, no en desarrollo ni en Docker.
  //  - Hasta que la app dice si están activados, se guardan en una cola; si
  //    están desactivados, la cola se descarta.
  //  - Se envían en lotes cada 20 s y al cerrar o esconder la página.
  const SITIO_PUBLICADO = /(^|\.)proyecto-movimiento\.pages\.dev$/.test(location.hostname);
  const URL_EVENTOS = new URL('api/eventos', document.baseURI).href;
  const ENVIO_CADA_MS = 20000;
  const MAX_COLA = 100;
  const MAX_LOTE = 50;
  const MAX_ERRORES = 10;

  const idAzar = () =>
    window.crypto && crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36) + Math.random().toString(36).slice(2, 12);
  const telemetria = {
    activa: null, // null: la app aún no lo indica
    instalacion: null,
    version: null,
    sesion: idAzar(),
    cola: [],
    errores: 0,
  };

  function infoDispositivo() {
    const ua = navigator.userAgent;
    const ipad = /Macintosh/.test(ua) && navigator.maxTouchPoints > 1; // iPadOS se presenta como Mac
    const so = /iPhone|iPad|iPod/.test(ua) || ipad ? 'iOS'
      : /Android/.test(ua) ? 'Android'
      : /Windows/.test(ua) ? 'Windows'
      : /Mac OS X/.test(ua) ? 'macOS'
      : /CrOS/.test(ua) ? 'ChromeOS'
      : /Linux/.test(ua) ? 'Linux' : 'otro';
    const navegadorUsado = /Edg(A|iOS)?\//.test(ua) ? 'Edge'
      : /SamsungBrowser/.test(ua) ? 'Samsung'
      : /Firefox|FxiOS/.test(ua) ? 'Firefox'
      : /OPR\//.test(ua) ? 'Opera'
      : /Chrome\/|CriOS/.test(ua) ? 'Chrome'
      : /Safari\//.test(ua) ? 'Safari' : 'otro';
    const movil = /Mobi|Android|iPhone|iPod/.test(ua) || ipad || /iPad/.test(ua);
    return {
      dispositivo: movil ? 'movil' : 'escritorio',
      so,
      navegador: navegadorUsado,
      ancho: screen.width,
      alto: screen.height,
      idioma: navigator.language,
      instalada: (window.matchMedia && matchMedia('(display-mode: standalone)').matches) || navigator.standalone === true,
    };
  }

  function registrarEvento(tipo, datos) {
    if (!SITIO_PUBLICADO || telemetria.activa === false) return;
    if (tipo === 'error' && ++telemetria.errores > MAX_ERRORES) return;
    if (tipo === 'app_abierta') datos = Object.assign(infoDispositivo(), datos);
    telemetria.cola.push({ tipo, momento: new Date().toISOString(), datos: datos || {} });
    if (telemetria.cola.length > MAX_COLA) telemetria.cola.splice(0, telemetria.cola.length - MAX_COLA);
  }

  function enviarEventos() {
    if (!telemetria.activa || !telemetria.instalacion || telemetria.cola.length === 0) return;
    while (telemetria.cola.length) {
      const eventos = telemetria.cola.splice(0, MAX_LOTE);
      const cuerpo = JSON.stringify({
        instalacion: telemetria.instalacion,
        sesion: telemetria.sesion,
        version: telemetria.version,
        automatizado: navigator.webdriver === true,
        eventos,
      });
      try {
        const enviado = navigator.sendBeacon && navigator.sendBeacon(URL_EVENTOS, new Blob([cuerpo], { type: 'application/json' }));
        if (!enviado) {
          fetch(URL_EVENTOS, { method: 'POST', body: cuerpo, headers: { 'Content-Type': 'application/json' }, keepalive: true }).catch(() => {});
        }
      } catch (_) {
        // Sin conexión o bloqueado: los eventos se pierden, la app sigue igual.
      }
    }
  }

  window.addEventListener('error', (e) => {
    registrarEvento('error', {
      origen: 'js',
      mensaje: String((e && e.message) || 'error'),
      pila: String((e && e.error && e.error.stack) || `${e.filename || ''}:${e.lineno || ''}`),
    });
  });
  window.addEventListener('unhandledrejection', (e) => {
    const r = e && e.reason;
    registrarEvento('error', { origen: 'promesa', mensaje: String((r && r.message) || r), pila: String((r && r.stack) || '') });
  });
  setInterval(enviarEventos, ENVIO_CADA_MS);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) enviarEventos();
  });
  window.addEventListener('pagehide', enviarEventos);

  window.telemetriaWeb = {
    /** La app indica si el envío está activado (Cuenta → Datos y privacidad). */
    configurar(activa, instalacion, version) {
      telemetria.activa = activa;
      telemetria.instalacion = instalacion;
      telemetria.version = version;
      if (!activa) telemetria.cola = [];
    },
    /** [datosJson]: objeto JSON con los datos del evento. */
    registrar(tipo, datosJson) {
      let datos = {};
      try {
        datos = JSON.parse(datosJson || '{}');
      } catch (_) {}
      registrarEvento(tipo, datos);
    },
    enviar: enviarEventos,
    /** Para revisar desde la consola del navegador qué se enviará. */
    pendientes: () => telemetria.cola.slice(),
  };

  // ---------------------------------------------------------------- archivos
  window.archivosWeb = {
    /**
     * Entrega un archivo: en teléfonos abre el menú de compartir (si el
     * navegador lo permite); en computadores lo descarga.
     */
    entregar: async (nombre, bytes, tipo, titulo) => {
      const archivo = new File([bytes], nombre, { type: tipo });
      const tactil = window.matchMedia && window.matchMedia('(pointer: coarse)').matches;
      if (tactil && navigator.canShare && navigator.canShare({ files: [archivo] })) {
        try {
          await navigator.share({ files: [archivo], title: titulo });
          return 'compartido';
        } catch (e) {
          if (e && e.name === 'AbortError') return 'cancelado';
        }
      }
      const url = URL.createObjectURL(archivo);
      const a = document.createElement('a');
      a.href = url;
      a.download = nombre;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 30000);
      return 'descargado';
    },
  };
})();
