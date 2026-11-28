"""Herramienta de validación (validar.py): anotaciones, comparación y métricas.

Usa los escenarios compartidos en lugar de videos: se prueba la parte que no
depende de MediaPipe.
"""

import json

import pytest

import validar
from conftest import DIR_FIXTURES
from motor import Fotograma, cargar_especificacion

SPEC = cargar_especificacion()


def fotogramas(nombre):
    datos = json.loads((DIR_FIXTURES / f"{nombre}.json").read_text(encoding="utf-8"))
    salida = []
    for f in datos["fotogramas"]:
        puntos = f.get("puntos")
        if puntos is not None:  # un punto ausente viene como null
            puntos = [p if p is not None else [0.0, 0.0, 0.0, 0.0] for p in puntos]
        salida.append(Fotograma.desde_listas(f["t_ms"], puntos, f.get("mundo")))
    return salida


def anotacion(**campos):
    base = dict(fila=2, archivo="v.mp4", ejercicio="sentadilla", vista=None, repeticiones=3, errores=set())
    base.update(campos)
    return validar.Anotacion(**base)


def test_lee_csv_de_excel_con_punto_y_coma_y_avisa_codigos_desconocidos(tmp_path):
    ruta = tmp_path / "anotaciones.csv"
    ruta.write_text(
        "﻿archivo;ejercicio;vista;repeticiones;errores;persona;condiciones;notas\n"
        "a.mp4;sentadilla;lateral;5;sq_profundidad SQ_TRONCO NO_EXISTE;p1;poca_luz lejos;\n"
        "b.mp4;burpee;;3;;;;\n"
        "c.mp4;zancada;diagonal;x;;;;\n",
        encoding="utf-8",
    )
    anot, avisos = validar.leer_anotaciones(ruta, SPEC)
    assert len(anot) == 1
    a = anot[0]
    assert (a.archivo, a.vista, a.repeticiones) == ("a.mp4", "lateral", 5)
    assert a.errores == {"SQ_PROFUNDIDAD", "SQ_TRONCO"}
    assert a.condiciones == {"poca_luz", "lejos"}
    assert any("NO_EXISTE" in x for x in avisos)
    assert any("burpee" in x for x in avisos)
    assert any("repeticiones" in x for x in avisos)


def test_video_bien_anotado_coincide():
    a = anotacion(errores={"SQ_PROFUNDIDAD", "SQ_TRONCO"})
    r = validar.evaluar(a, fotogramas("sentadilla_lateral_poco_profunda"), SPEC)
    assert r.detectadas == 3 and r.diferencia == 0
    assert r.vista == "lateral"
    assert r.esperados == {"SQ_PROFUNDIDAD", "SQ_TRONCO"}
    assert not r.no_detectados and not r.de_mas
    assert not r.para_revisar


def test_distingue_falsas_alarmas_errores_no_detectados_y_conteo():
    # Anotado como correcto y con 4 repeticiones: la app ve 3 y dos errores.
    r = validar.evaluar(anotacion(repeticiones=4), fotogramas("sentadilla_lateral_poco_profunda"), SPEC)
    assert r.diferencia == -1
    assert r.de_mas == {"SQ_PROFUNDIDAD", "SQ_TRONCO"}
    # Anotado con un error que la app no marca.
    r2 = validar.evaluar(anotacion(errores={"SQ_RITMO"}), fotogramas("sentadilla_lateral_correcta"), SPEC)
    assert r2.no_detectados == {"SQ_RITMO"}
    assert r2.para_revisar


def test_errores_que_no_se_ven_con_esa_vista_no_cuentan():
    # El valgo solo se ve de frente: en un video lateral no es acierto ni error.
    r = validar.evaluar(anotacion(errores={"SQ_VALGO"}), fotogramas("sentadilla_lateral_correcta"), SPEC)
    assert "SQ_VALGO" not in r.aplicables
    assert r.no_evaluables == {"SQ_VALGO"}
    assert not r.no_detectados


def test_metricas_agregadas_y_por_codigo():
    bien = validar.evaluar(anotacion(errores={"SQ_PROFUNDIDAD", "SQ_TRONCO"}), fotogramas("sentadilla_lateral_poco_profunda"), SPEC)
    mal = validar.evaluar(anotacion(repeticiones=4), fotogramas("sentadilla_lateral_poco_profunda"), SPEC)
    fallido = validar.ResultadoVideo(anot=anotacion(archivo="roto.mp4"), error="no se pudo analizar")
    m = validar.agregar([bien, mal, fallido])
    assert (m["videos"], m["analizados"], m["con_error"]) == (3, 2, 1)
    assert m["conteo_exacto"] == pytest.approx(50)
    assert m["conteo_mas_menos_1"] == pytest.approx(100)
    assert (m["errores_acertados"], m["falsas_alarmas"], m["errores_no_detectados"]) == (2, 2, 0)
    assert m["precision"] == pytest.approx(50)
    assert m["sensibilidad"] == pytest.approx(100)

    filas = {f["codigo"]: f for f in validar.por_codigo([bien, mal], SPEC)}
    assert filas["SQ_PROFUNDIDAD"]["acertados"] == 1
    assert filas["SQ_PROFUNDIDAD"]["falsas_alarmas"] == 1
    assert "SQ_VALGO" not in filas  # no aplica a videos laterales


def test_reporte_y_detalle(tmp_path):
    r = validar.evaluar(anotacion(repeticiones=4), fotogramas("sentadilla_lateral_poco_profunda"), SPEC)
    md = validar.reporte_markdown([r], SPEC, ["un aviso"], {"fecha": "hoy", "modelo": "full", "fps": 12})
    assert "Videos para revisar" in md and "`v.mp4`" in md and "4 → 3" in md
    assert "un aviso" in md
    validar.guardar_detalle_csv(tmp_path / "detalle.csv", [r])
    contenido = (tmp_path / "detalle.csv").read_text(encoding="utf-8-sig")
    assert contenido.splitlines()[0].startswith("archivo;ejercicio")


def test_cache_de_puntos_ida_y_vuelta():
    originales = fotogramas("sentadilla_lateral_correcta")[:5]
    vuelta = [validar._desde_json(validar._a_json(f), 720, 1280) for f in originales]
    for a, b in zip(originales, vuelta):
        assert a.t_ms == b.t_ms
        assert (a.imagen is None) == (b.imagen is None)
        if a.imagen is not None:
            assert abs(a.imagen - b.imagen).max() < 0.01


def test_codigos_md(tmp_path):
    ruta = validar.escribir_codigos(tmp_path, SPEC)
    texto = ruta.read_text(encoding="utf-8")
    assert "`SQ_VALGO`" in texto and "frontal" in texto
