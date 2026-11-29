"""Validación del modelo con videos reales anotados.

Analiza cada video de ``validacion/videos/`` con el mismo modelo (MediaPipe) y
las mismas reglas que la app, lo compara con lo anotado a mano en
``validacion/anotaciones.csv`` y escribe un reporte en ``validacion/resultados/``:

- Conteo de repeticiones: % exacto, % con ±1 y error medio.
- Errores de técnica por código: aciertos, falsas alarmas y errores no
  detectados (precisión y sensibilidad).
- Lo mismo separado por ejercicio, por vista y por condición (poca luz, lejos…).
- La lista de videos que conviene revisar.

Los puntos detectados se guardan en ``validacion/.cache``: al cambiar umbrales
en ``compartido/ejercicios.json`` la nueva medición tarda segundos.

Uso:
    python validar.py                       # valida validacion/
    python validar.py --modelo lite         # con el modelo rápido
    python validar.py --ejercicio sentadilla
    python validar.py --codigos             # escribe validacion/codigos.md
    python validar.py --demo                # prueba con las animaciones 3D de la app

Con Docker:  docker compose --profile validacion run --rm validacion [opciones]
"""

from __future__ import annotations

import os

# Sin los mensajes internos de MediaPipe/LiteRT (se definen antes de importarlo).
os.environ.setdefault("GLOG_minloglevel", "2")
os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")

import argparse
import contextlib
import csv
import gzip
import hashlib
import json
import re
import sys
import time
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Set, Tuple

import numpy as np

from motor import Analizador, Fotograma, cargar_especificacion
from motor.especificacion import Especificacion

DIR = Path(__file__).resolve().parent
RAIZ = DIR.parent
CARPETA_POR_DEFECTO = RAIZ / "validacion"
DIR_ANIMACIONES = RAIZ / "app" / "assets" / "animaciones"
# "heavy" (el más preciso y lento, 30 MB) no viene en el repositorio: se
# descarga la primera vez que se pide, para compararlo con los otros.
URL_MODELO = "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_{0}/float16/latest/pose_landmarker_{0}.task"
MODELOS_DISPONIBLES = ("lite", "full", "heavy")


def ruta_modelo(nombre: str, carpeta: Path) -> Path:
    local = DIR / f"pose_landmarker_{nombre}.task"
    if local.exists():
        return local
    descargado = carpeta / ".cache" / "modelos" / f"pose_landmarker_{nombre}.task"
    if not descargado.exists():
        import urllib.request

        descargado.parent.mkdir(parents=True, exist_ok=True)
        print(f"Descargando el modelo {nombre}…", flush=True)
        temporal = descargado.with_suffix(".tmp")
        urllib.request.urlretrieve(URL_MODELO.format(nombre), temporal)
        temporal.replace(descargado)
    return descargado
EXTENSIONES_VIDEO = {".mp4", ".mov", ".webm", ".mkv", ".avi", ".m4v", ".3gp"}
COLUMNAS = ["archivo", "ejercicio", "vista", "repeticiones", "errores", "persona", "condiciones", "notas"]
VISTAS = {"frontal", "lateral"}
# Avisos generales del motor que no son errores de técnica.
CODIGOS_GENERALES = {"REPETICIONES_INCOMPLETAS", "SIN_REPETICIONES", "CALIDAD_BAJA", "VISTA_RECOMENDADA"}
VERSION_CACHE = 1


# ------------------------------------------------------------- anotaciones
@dataclass
class Anotacion:
    fila: int
    archivo: str
    ejercicio: str
    vista: Optional[str]
    repeticiones: int
    errores: Set[str]
    persona: str = ""
    condiciones: Set[str] = field(default_factory=set)
    notas: str = ""


def _separar(texto: str) -> List[str]:
    return [t for t in re.split(r"[\s,;|+]+", (texto or "").strip()) if t]


def leer_anotaciones(ruta: Path, spec: Especificacion) -> Tuple[List[Anotacion], List[str]]:
    """Lee el CSV (separado por coma o punto y coma, como lo guarda Excel)."""
    avisos: List[str] = []
    texto = ruta.read_text(encoding="utf-8-sig")
    primera = texto.splitlines()[0] if texto.strip() else ""
    separador = ";" if primera.count(";") > primera.count(",") else ","
    anotaciones: List[Anotacion] = []
    lector = csv.DictReader(texto.splitlines(), delimiter=separador)
    faltan = [c for c in ("archivo", "ejercicio", "repeticiones") if c not in (lector.fieldnames or [])]
    if faltan:
        raise SystemExit(f"{ruta.name}: faltan las columnas {', '.join(faltan)}. Usa la plantilla de validacion/.")
    for n, fila in enumerate(lector, start=2):
        fila = {k.strip().lower(): (v or "").strip() for k, v in fila.items() if k}
        archivo = fila.get("archivo", "")
        if not archivo or archivo.startswith("#"):
            continue
        ejercicio = fila.get("ejercicio", "")
        if ejercicio not in spec.ejercicios:
            avisos.append(f"Fila {n} ({archivo}): ejercicio «{ejercicio}» desconocido; se omite.")
            continue
        try:
            repeticiones = int(fila.get("repeticiones", ""))
        except ValueError:
            avisos.append(f"Fila {n} ({archivo}): «repeticiones» debe ser un número; se omite.")
            continue
        vista = fila.get("vista", "").lower() or None
        if vista and vista not in VISTAS:
            avisos.append(f"Fila {n} ({archivo}): vista «{vista}» no válida (frontal o lateral); se usa la detectada.")
            vista = None
        validos = {v.codigo for v in spec.ejercicio(ejercicio).verificaciones}
        errores = set()
        for c in _separar(fila.get("errores", "")):
            c = c.upper()
            if c in validos:
                errores.add(c)
            else:
                avisos.append(f"Fila {n} ({archivo}): código «{c}» no existe para {ejercicio}; se ignora (ver codigos.md).")
        anotaciones.append(
            Anotacion(
                fila=n,
                archivo=archivo,
                ejercicio=ejercicio,
                vista=vista,
                repeticiones=repeticiones,
                errores=errores,
                persona=fila.get("persona", ""),
                condiciones={c.lower() for c in _separar(fila.get("condiciones", ""))},
                notas=fila.get("notas", ""),
            )
        )
    return anotaciones, avisos


# --------------------------------------------------- detección (con caché)
def huella(ruta: Path) -> str:
    h = hashlib.sha1()
    with open(ruta, "rb") as f:
        for bloque in iter(lambda: f.read(1 << 20), b""):
            h.update(bloque)
    return h.hexdigest()[:16]


def _a_json(f: Fotograma) -> List[Any]:
    img = None if f.imagen is None else np.round(f.imagen, 2).tolist()
    mundo = None if f.mundo is None else np.round(f.mundo, 4).tolist()
    return [f.t_ms, img, mundo]


def _desde_json(d: Sequence[Any], ancho: Optional[int], alto: Optional[int]) -> Fotograma:
    t, img, mundo = d
    return Fotograma(
        t_ms=int(t),
        imagen=None if img is None else np.asarray(img, dtype=np.float64),
        mundo=None if mundo is None else np.asarray(mundo, dtype=np.float64),
        ancho=ancho,
        alto=alto,
    )


@contextlib.contextmanager
def _sin_mensajes_internos():
    """MediaPipe/LiteRT escriben avisos técnicos directo en stderr (desde C++):
    se descartan mientras se detecta, para que la salida se pueda leer."""
    try:
        fd = sys.stderr.fileno()
    except (AttributeError, OSError, ValueError):
        yield
        return
    sys.stderr.flush()
    copia = os.dup(fd)
    with open(os.devnull, "w") as nulo:
        os.dup2(nulo.fileno(), fd)
        try:
            yield
        finally:
            sys.stderr.flush()
            os.dup2(copia, fd)
            os.close(copia)


def detectar(ruta: Path, modelo: str, fps: float, cache: Optional[Path], archivo_modelo: Optional[Path] = None) -> Tuple[List[Fotograma], bool]:
    """Puntos de cada cuadro del video. Devuelve (fotogramas, venía_de_caché)."""
    archivo_cache = None
    if cache is not None:
        archivo_cache = cache / f"{huella(ruta)}_{modelo}_{fps:g}fps.json.gz"
        if archivo_cache.exists():
            with gzip.open(archivo_cache, "rt", encoding="utf-8") as f:
                datos = json.load(f)
            if datos.get("version") == VERSION_CACHE:
                return [_desde_json(d, datos.get("ancho"), datos.get("alto")) for d in datos["fotogramas"]], True

    from motor.video import fotogramas_desde_video  # importación diferida (MediaPipe/OpenCV)

    with _sin_mensajes_internos():
        fotogramas = list(fotogramas_desde_video(str(ruta), str(archivo_modelo or DIR / f"pose_landmarker_{modelo}.task"), fps))
    if archivo_cache is not None:
        archivo_cache.parent.mkdir(parents=True, exist_ok=True)
        ancho = next((f.ancho for f in fotogramas if f.ancho), None)
        alto = next((f.alto for f in fotogramas if f.alto), None)
        with gzip.open(archivo_cache, "wt", encoding="utf-8") as f:
            json.dump({"version": VERSION_CACHE, "ancho": ancho, "alto": alto, "fotogramas": [_a_json(x) for x in fotogramas]}, f)
    return fotogramas, False


# --------------------------------------------------------------- evaluación
@dataclass
class ResultadoVideo:
    anot: Anotacion
    detectadas: int = 0
    incompletas: int = 0
    porcentaje_validos: float = 0.0
    vista_detectada: Optional[str] = None
    puntaje: int = 0
    codigos_detectados: Set[str] = field(default_factory=set)
    aplicables: Set[str] = field(default_factory=set)
    error: Optional[str] = None
    segundos: float = 0.0

    @property
    def vista(self) -> Optional[str]:
        return self.anot.vista or self.vista_detectada

    @property
    def diferencia(self) -> int:
        return self.detectadas - self.anot.repeticiones

    @property
    def esperados(self) -> Set[str]:
        return self.anot.errores & self.aplicables

    @property
    def no_detectados(self) -> Set[str]:
        return self.esperados - self.codigos_detectados

    @property
    def de_mas(self) -> Set[str]:
        return (self.codigos_detectados & self.aplicables) - self.anot.errores

    @property
    def no_evaluables(self) -> Set[str]:
        """Errores anotados que el motor no puede ver con esta vista de cámara."""
        return self.anot.errores - self.aplicables

    @property
    def para_revisar(self) -> bool:
        return bool(self.error or self.diferencia or self.no_detectados or self.de_mas)


def evaluar(anot: Anotacion, fotogramas: Iterable[Fotograma], spec: Especificacion) -> ResultadoVideo:
    ej = spec.ejercicio(anot.ejercicio)
    analizador = Analizador(spec, anot.ejercicio)
    for f in fotogramas:
        analizador.procesar(f)
    res = analizador.resultado()
    r = ResultadoVideo(anot=anot)
    r.detectadas = int(res["metricas"]["repeticiones"])
    r.incompletas = int(res["metricas"].get("repeticiones_incompletas", 0))
    r.porcentaje_validos = float(res["calidad"]["porcentaje_validos"])
    r.vista_detectada = res["calidad"].get("vista")
    r.puntaje = int(res["puntaje"])
    r.codigos_detectados = {
        h["codigo"] for h in res["hallazgos"] if h["severidad"] != "info" and h["codigo"] not in CODIGOS_GENERALES
    }
    vista = r.vista
    r.aplicables = {v.codigo for v in ej.verificaciones if not v.vistas or (vista is not None and vista in v.vistas)}
    return r


# ------------------------------------------------------------------ métricas
def _pct(a: float, b: float) -> Optional[float]:
    return None if b == 0 else 100.0 * a / b


def agregar(resultados: Sequence[ResultadoVideo]) -> Dict[str, Any]:
    ok = [r for r in resultados if not r.error]
    n = len(ok)
    tp = sum(len(r.esperados & r.codigos_detectados) for r in ok)
    fp = sum(len(r.de_mas) for r in ok)
    fn = sum(len(r.no_detectados) for r in ok)
    precision = _pct(tp, tp + fp)
    sensibilidad = _pct(tp, tp + fn)
    f1 = None
    if precision is not None and sensibilidad is not None and precision + sensibilidad > 0:
        f1 = 2 * precision * sensibilidad / (precision + sensibilidad)
    return {
        "videos": len(resultados),
        "analizados": n,
        "con_error": len(resultados) - n,
        "conteo_exacto": _pct(sum(1 for r in ok if r.diferencia == 0), n),
        "conteo_mas_menos_1": _pct(sum(1 for r in ok if abs(r.diferencia) <= 1), n),
        "error_medio_reps": None if n == 0 else sum(abs(r.diferencia) for r in ok) / n,
        "cuenta_de_mas": sum(1 for r in ok if r.diferencia > 0),
        "cuenta_de_menos": sum(1 for r in ok if r.diferencia < 0),
        "cuadros_con_persona": None if n == 0 else sum(r.porcentaje_validos for r in ok) / n,
        "errores_acertados": tp,
        "falsas_alarmas": fp,
        "errores_no_detectados": fn,
        "precision": precision,
        "sensibilidad": sensibilidad,
        "f1": f1,
        "videos_tecnica_exacta": _pct(sum(1 for r in ok if not r.no_detectados and not r.de_mas), n),
    }


def por_codigo(resultados: Sequence[ResultadoVideo], spec: Especificacion) -> List[Dict[str, Any]]:
    filas = []
    for ej in spec.ejercicios.values():
        del_ej = [r for r in resultados if not r.error and r.anot.ejercicio == ej.id]
        if not del_ej:
            continue
        for v in ej.verificaciones:
            evaluados = [r for r in del_ej if v.codigo in r.aplicables]
            if not evaluados:
                continue
            tp = sum(1 for r in evaluados if v.codigo in r.anot.errores and v.codigo in r.codigos_detectados)
            fp = sum(1 for r in evaluados if v.codigo not in r.anot.errores and v.codigo in r.codigos_detectados)
            fn = sum(1 for r in evaluados if v.codigo in r.anot.errores and v.codigo not in r.codigos_detectados)
            tn = len(evaluados) - tp - fp - fn
            filas.append(
                {
                    "ejercicio": ej.id,
                    "codigo": v.codigo,
                    "titulo": v.titulo,
                    "videos": len(evaluados),
                    "con_error": tp + fn,
                    "acertados": tp,
                    "falsas_alarmas": fp,
                    "no_detectados": fn,
                    "correctos_sin_error": tn,
                    "precision": _pct(tp, tp + fp),
                    "sensibilidad": _pct(tp, tp + fn),
                }
            )
    return filas


# ------------------------------------------------------------------- reporte
def _f(v: Optional[float], sufijo: str = " %", dec: int = 0) -> str:
    if v is None:
        return "—"
    return f"{v:.{dec}f}".replace(".", ",") + sufijo


def _tabla(encabezados: Sequence[str], filas: Iterable[Sequence[Any]]) -> str:
    lineas = ["| " + " | ".join(encabezados) + " |", "|" + "|".join("---" for _ in encabezados) + "|"]
    for f in filas:
        lineas.append("| " + " | ".join(str(x) for x in f) + " |")
    return "\n".join(lineas)


def _fila_resumen(nombre: str, m: Dict[str, Any]) -> List[str]:
    return [
        nombre,
        str(m["analizados"]),
        _f(m["conteo_exacto"]),
        _f(m["conteo_mas_menos_1"]),
        _f(m["error_medio_reps"], "", 2),
        _f(m["precision"]),
        _f(m["sensibilidad"]),
        _f(m["cuadros_con_persona"]),
    ]


ENCABEZADO_RESUMEN = ["", "Videos", "Conteo exacto", "Conteo ±1", "Error medio (reps)", "Precisión errores", "Sensibilidad errores", "Cuadros con persona"]


def reporte_markdown(
    resultados: Sequence[ResultadoVideo],
    spec: Especificacion,
    avisos: Sequence[str],
    config: Dict[str, Any],
) -> str:
    ok = [r for r in resultados if not r.error]
    total = agregar(resultados)
    partes = [
        f"# Validación del modelo — {config['fecha']}",
        "",
        f"Modelo **{config['modelo']}** · {config['fps']:g} cuadros/s · especificación {spec.version} · "
        f"{total['videos']} videos ({total['con_error']} con error de lectura).",
        "",
        "## Resumen",
        "",
        _tabla(ENCABEZADO_RESUMEN, [_fila_resumen("**Total**", total)]),
        "",
        f"- Cuenta de más en {total['cuenta_de_mas']} videos y de menos en {total['cuenta_de_menos']}.",
        f"- Errores de técnica: {total['errores_acertados']} acertados, {total['falsas_alarmas']} falsas alarmas, "
        f"{total['errores_no_detectados']} no detectados. Videos con la técnica evaluada exactamente igual que la "
        f"anotación: {_f(total['videos_tecnica_exacta'])}.",
        "",
        "**Cómo leerlo.** *Conteo exacto*: videos donde contó justo las repeticiones anotadas. *Precisión*: de los "
        "errores que marcó la app, cuántos eran reales (baja = falsas alarmas). *Sensibilidad*: de los errores "
        "reales, cuántos detectó (baja = se le pasan). *Cuadros con persona*: % del video en que vio el cuerpo "
        "completo (bajo = problemas de encuadre, luz o distancia).",
        "",
    ]

    def seccion(titulo: str, grupos: Dict[str, List[ResultadoVideo]]) -> None:
        if len(grupos) < 1:
            return
        partes.extend([f"## {titulo}", "", _tabla(ENCABEZADO_RESUMEN, [_fila_resumen(k, agregar(v)) for k, v in sorted(grupos.items())]), ""])

    por_ej: Dict[str, List[ResultadoVideo]] = {}
    por_vista: Dict[str, List[ResultadoVideo]] = {}
    por_cond: Dict[str, List[ResultadoVideo]] = {}
    for r in resultados:
        por_ej.setdefault(spec.ejercicio(r.anot.ejercicio).nombre, []).append(r)
        por_vista.setdefault(r.vista or "sin detectar", []).append(r)
        for c in r.anot.condiciones or {"normal"}:
            por_cond.setdefault(c, []).append(r)
    seccion("Por ejercicio", por_ej)
    seccion("Por vista de la cámara", por_vista)
    if len(por_cond) > 1 or "normal" not in por_cond:
        seccion("Por condición de grabación", por_cond)

    codigos = por_codigo(resultados, spec)
    if codigos:
        partes.extend(
            [
                "## Errores de técnica por código",
                "",
                "Solo cuenta los videos donde el error se puede ver con esa vista de cámara.",
                "",
                _tabla(
                    ["Ejercicio", "Código", "Error", "Videos", "Con el error", "Acertados", "Falsas alarmas", "No detectados", "Precisión", "Sensibilidad"],
                    [
                        [
                            spec.ejercicio(c["ejercicio"]).nombre,
                            f"`{c['codigo']}`",
                            c["titulo"],
                            c["videos"],
                            c["con_error"],
                            c["acertados"],
                            c["falsas_alarmas"],
                            c["no_detectados"],
                            _f(c["precision"]),
                            _f(c["sensibilidad"]),
                        ]
                        for c in codigos
                    ],
                ),
                "",
            ]
        )

    revisar = [r for r in resultados if r.para_revisar]
    partes.extend(["## Videos para revisar", ""])
    if not revisar:
        partes.extend(["Ninguno: todos los videos coinciden con la anotación.", ""])
    else:
        partes.append(
            _tabla(
                ["Video", "Ejercicio", "Reps (anotadas → app)", "Errores no detectados", "Errores de más", "Cuadros con persona", "Vista (anotada / app)"],
                [
                    [
                        f"`{r.anot.archivo}`",
                        spec.ejercicio(r.anot.ejercicio).nombre,
                        "⚠ " + r.error if r.error else f"{r.anot.repeticiones} → {r.detectadas}" + (" ✗" if r.diferencia else ""),
                        " ".join(f"`{c}`" for c in sorted(r.no_detectados)) or "—",
                        " ".join(f"`{c}`" for c in sorted(r.de_mas)) or "—",
                        "—" if r.error else _f(r.porcentaje_validos),
                        f"{r.anot.vista or '—'} / {r.vista_detectada or '—'}",
                    ]
                    for r in revisar
                ],
            )
        )
        partes.append("")

    no_eval = [r for r in ok if r.no_evaluables]
    if no_eval:
        partes.extend(["## Errores anotados que no se pueden ver con esa vista", ""])
        for r in no_eval:
            partes.append(f"- `{r.anot.archivo}` ({r.vista}): {', '.join(sorted(r.no_evaluables))}")
        partes.append("")
    if avisos:
        partes.extend(["## Avisos de las anotaciones", ""] + [f"- {a}" for a in avisos] + [""])
    return "\n".join(partes)


def guardar_detalle_csv(ruta: Path, resultados: Sequence[ResultadoVideo]) -> None:
    with open(ruta, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, delimiter=";")
        w.writerow(
            [
                "archivo", "ejercicio", "vista_anotada", "vista_detectada", "reps_anotadas", "reps_detectadas",
                "diferencia", "incompletas", "errores_anotados", "errores_detectados", "no_detectados", "de_mas",
                "cuadros_con_persona", "puntaje", "persona", "condiciones", "error_lectura", "segundos",
            ]
        )
        for r in resultados:
            w.writerow(
                [
                    r.anot.archivo, r.anot.ejercicio, r.anot.vista or "", r.vista_detectada or "", r.anot.repeticiones,
                    "" if r.error else r.detectadas, "" if r.error else r.diferencia, r.incompletas,
                    " ".join(sorted(r.anot.errores)), " ".join(sorted(r.codigos_detectados)),
                    " ".join(sorted(r.no_detectados)), " ".join(sorted(r.de_mas)),
                    "" if r.error else f"{r.porcentaje_validos:.1f}".replace(".", ","), r.puntaje,
                    r.anot.persona, " ".join(sorted(r.anot.condiciones)), r.error or "", f"{r.segundos:.1f}".replace(".", ","),
                ]
            )


# -------------------------------------------------------------- utilidades
def escribir_codigos(carpeta: Path, spec: Especificacion) -> Path:
    lineas = [
        "# Códigos de error por ejercicio",
        "",
        "Úsalos en la columna `errores` de `anotaciones.csv` (separados por espacio). Déjala vacía si la técnica",
        "es correcta. *Vista* indica con qué cámara se puede ver el error (si no dice nada, con ambas).",
        "",
    ]
    for ej in spec.ejercicios.values():
        lineas.extend([f"## {ej.nombre} — `{ej.id}`", "", f"Vista recomendada: **{ej.vista_recomendada}**.", ""])
        lineas.append(_tabla(["Código", "Error", "Vista", "Qué significa"], [
            [f"`{v.codigo}`", v.titulo, ", ".join(v.vistas) if v.vistas else "ambas", v.mensaje] for v in ej.verificaciones
        ]))
        lineas.append("")
    ruta = carpeta / "codigos.md"
    ruta.write_text("\n".join(lineas), encoding="utf-8")
    return ruta


def generar_demo(carpeta: Path, spec: Especificacion, vueltas: int = 4) -> None:
    """Videos de prueba desde las animaciones 3D de la app (técnica correcta)."""
    import cv2
    from PIL import Image

    videos = carpeta / "videos"
    videos.mkdir(parents=True, exist_ok=True)
    filas = []
    for ej in spec.ejercicios.values():
        for persona in ("mujer", "hombre"):
            origen = DIR_ANIMACIONES / f"{ej.id}_{persona}.webp"
            if not origen.exists():
                continue
            nombre = f"{ej.id}_{persona}.mp4"
            destino = videos / nombre
            if not destino.exists():
                im = Image.open(origen)
                ancho, alto, lado = 640, 480, 480
                escritor = cv2.VideoWriter(str(destino), cv2.VideoWriter_fourcc(*"mp4v"), 25, (ancho, alto))
                cuadros = []
                for i in range(getattr(im, "n_frames", 1)):
                    im.seek(i)
                    fondo = Image.new("RGBA", (ancho, alto), (225, 228, 232, 255))
                    fondo.alpha_composite(im.convert("RGBA").resize((lado, lado)), ((ancho - lado) // 2, 0))
                    cuadros.append(cv2.cvtColor(np.asarray(fondo.convert("RGB")), cv2.COLOR_RGB2BGR))
                for _ in range(vueltas):
                    for c in cuadros:
                        escritor.write(c)
                escritor.release()
            filas.append([nombre, ej.id, ej.vista_recomendada, vueltas, "", f"animacion_{persona}", "animacion_3d", "Animación 3D de la app"])
    with open(carpeta / "anotaciones.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(COLUMNAS)
        w.writerows(filas)
    print(f"Demo: {len(filas)} videos en {videos}")


# --------------------------------------------------------------------- main
def main(argv: Optional[Sequence[str]] = None) -> int:
    p = argparse.ArgumentParser(description="Valida el modelo con videos anotados.")
    p.add_argument("--carpeta", type=Path, default=None, help="Carpeta con videos/ y anotaciones.csv (por defecto validacion/)")
    p.add_argument("--modelo", choices=MODELOS_DISPONIBLES, default="full", help="lite (rápido), full (el de la app) o heavy (más preciso, se descarga)")
    p.add_argument("--fps", type=float, default=None, help="Cuadros por segundo a analizar (por defecto, el de la especificación)")
    p.add_argument("--ejercicio", default=None, help="Validar solo un ejercicio")
    p.add_argument("--sin-cache", action="store_true", help="Volver a detectar aunque haya puntos guardados")
    p.add_argument("--codigos", action="store_true", help="Solo escribir codigos.md con los códigos de error")
    p.add_argument("--demo", action="store_true", help="Generar y validar videos con las animaciones 3D de la app")
    a = p.parse_args(argv)

    spec = cargar_especificacion()
    carpeta = a.carpeta or (CARPETA_POR_DEFECTO / "demo" if a.demo else CARPETA_POR_DEFECTO)
    carpeta.mkdir(parents=True, exist_ok=True)
    if a.codigos:
        print(f"Escrito {escribir_codigos(carpeta, spec)}")
        return 0
    if a.demo:
        generar_demo(carpeta, spec)

    ruta_anot = carpeta / "anotaciones.csv"
    if not ruta_anot.exists():
        print(f"No existe {ruta_anot}. Copia la plantilla y anota tus videos (ver validacion/README.md).", file=sys.stderr)
        return 2
    anotaciones, avisos = leer_anotaciones(ruta_anot, spec)
    if a.ejercicio:
        anotaciones = [x for x in anotaciones if x.ejercicio == a.ejercicio]
    dir_videos = carpeta / "videos"
    anotados = {x.archivo for x in anotaciones}
    if dir_videos.exists():
        for v in sorted(dir_videos.iterdir()):
            if v.suffix.lower() in EXTENSIONES_VIDEO and v.name not in anotados and not a.ejercicio:
                avisos.append(f"`{v.name}` está en videos/ pero no tiene anotación; no se validó.")
    if not anotaciones:
        print("No hay videos anotados para validar.", file=sys.stderr)
        return 2

    fps = a.fps or spec.globales.fps_analisis
    cache = None if a.sin_cache else carpeta / ".cache"
    archivo_modelo = ruta_modelo(a.modelo, carpeta)
    resultados: List[ResultadoVideo] = []
    inicio = time.time()
    for i, anot in enumerate(anotaciones, 1):
        ruta = dir_videos / anot.archivo
        print(f"[{i}/{len(anotaciones)}] {anot.archivo} ", end="", flush=True)
        t0 = time.time()
        if not ruta.exists():
            r = ResultadoVideo(anot=anot, error="no se encontró el archivo")
        else:
            try:
                fotogramas, de_cache = detectar(ruta, a.modelo, fps, cache, archivo_modelo)
                r = evaluar(anot, fotogramas, spec)
                print("(guardado) " if de_cache else "", end="")
            except Exception as exc:  # un video dañado no detiene la validación
                r = ResultadoVideo(anot=anot, error=f"no se pudo analizar: {exc}")
        r.segundos = time.time() - t0
        resultados.append(r)
        if r.error:
            print(f"⚠ {r.error}")
        else:
            marca = "✓" if not r.para_revisar else "✗"
            print(f"{marca} reps {r.anot.repeticiones}→{r.detectadas} · persona {r.porcentaje_validos:.0f} % · {r.segundos:.1f} s")

    ahora = datetime.now()
    config = {"fecha": ahora.strftime("%d-%m-%Y %H:%M"), "modelo": a.modelo, "fps": fps}
    salida = carpeta / "resultados" / ahora.strftime("%Y-%m-%d_%H%M%S")
    salida.mkdir(parents=True, exist_ok=True)
    md = reporte_markdown(resultados, spec, avisos, config)
    (salida / "reporte.md").write_text(md, encoding="utf-8")
    (carpeta / "resultados" / "ultimo_reporte.md").write_text(md, encoding="utf-8")
    guardar_detalle_csv(salida / "detalle.csv", resultados)
    resumen = {
        "config": config,
        "especificacion": spec.version,
        "total": agregar(resultados),
        "por_codigo": por_codigo(resultados, spec),
    }
    (salida / "resumen.json").write_text(json.dumps(resumen, ensure_ascii=False, indent=2), encoding="utf-8")

    t = resumen["total"]
    print()
    print(f"Conteo exacto: {_f(t['conteo_exacto'])} · ±1: {_f(t['conteo_mas_menos_1'])} · "
          f"precisión errores: {_f(t['precision'])} · sensibilidad: {_f(t['sensibilidad'])} "
          f"({time.time() - inicio:.0f} s)")
    print(f"Reporte: {salida / 'reporte.md'}")
    if avisos:
        print(f"{len(avisos)} avisos en las anotaciones (ver el reporte).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
