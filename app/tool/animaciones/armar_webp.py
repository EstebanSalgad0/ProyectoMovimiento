"""Arma los WebP de la app a partir de los cuadros renderizados en Blender.

Por cada carpeta <ejercicio>_<apariencia>/ con 0000.png… y portada.png genera:
  assets/animaciones/<ejercicio>_<apariencia>.webp          animación (bucle)
  assets/animaciones/<ejercicio>_<apariencia>_portada.webp  imagen fija (miniaturas)
y una hoja de contacto en ../docs/capturas/31_animaciones.png.

Uso (desde app/):  python tool/animaciones/armar_webp.py --cuadros build/animaciones
Requiere Pillow.
"""

from __future__ import annotations

import argparse
import json
import os

from PIL import Image

EJERCICIOS = [
    "sentadilla", "zancada", "curl_biceps_sentado", "press_hombros_sentado", "elevacion_lateral", "sentarse_pararse",
]


def recortar_comun(cuadros: list[Image.Image], margen: int = 8) -> tuple[int, int, int, int]:
    """Caja que contiene lo visible en todos los cuadros (para quitar aire sobrante)."""
    caja = None
    for im in cuadros:
        b = im.getchannel("A").point(lambda a: 255 if a > 6 else 0).getbbox()
        if b is None:
            continue
        caja = b if caja is None else (min(caja[0], b[0]), min(caja[1], b[1]), max(caja[2], b[2]), max(caja[3], b[3]))
    w, h = cuadros[0].size
    if caja is None:
        return 0, 0, w, h
    x0, y0, x1, y1 = caja
    # Cuadrado centrado en lo visible.
    lado = max(x1 - x0, y1 - y0) + 2 * margen
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    x0 = int(max(0, min(w - lado, cx - lado / 2)))
    y0 = int(max(0, min(h - lado, cy - lado / 2)))
    lado = min(lado, w, h)
    return x0, y0, x0 + lado, y0 + lado


def cuantizar_sombra(im: Image.Image, paso: int = 6) -> Image.Image:
    """Menos niveles de transparencia en la sombra (imperceptible): el WebP pesa ~55 % menos."""
    r, g, b, a = im.split()
    tabla = [v if v >= 230 else min(255, round(v / paso) * paso) for v in range(256)]
    tabla = [0 if v < 4 else v for v in tabla]
    return Image.merge("RGBA", (r, g, b, a.point(tabla)))


def mascara_bordes(lado: int, fraccion: float = 0.12) -> Image.Image:
    """Desvanece la transparencia cerca de los bordes, para que la sombra no quede cortada."""
    borde = max(1, int(lado * fraccion))
    fila = [min(1.0, min(i, lado - 1 - i) / borde) for i in range(lado)]
    fila = [v * v * (3 - 2 * v) for v in fila]  # suavizado
    m = Image.new("L", (lado, lado))
    m.putdata([int(255 * min(fx, fy)) for fy in fila for fx in fila])
    return m


def aplicar_mascara(im: Image.Image, mascara: Image.Image) -> Image.Image:
    """Aplica la máscara solo a la sombra (lo semitransparente); el personaje queda intacto."""
    r, g, b, a = im.split()
    desvanecida = Image.composite(a, Image.new("L", im.size, 0), mascara)
    solido = a.point(lambda v: 255 if v >= 200 else 0)
    return Image.merge("RGBA", (r, g, b, Image.composite(a, desvanecida, solido)))


def armar(carpeta: str, destino: str, lado: int, calidad: int) -> Image.Image:
    info = json.load(open(os.path.join(carpeta, "info.json"), encoding="utf-8"))
    n = info["cuadros"]
    cuadros = [Image.open(os.path.join(carpeta, f"{i:04d}.png")).convert("RGBA") for i in range(n)]
    portada = Image.open(os.path.join(carpeta, "portada.png")).convert("RGBA")
    caja = recortar_comun(cuadros + [portada])
    mascara = mascara_bordes(lado)
    cuadros = [
        cuantizar_sombra(aplicar_mascara(im.crop(caja).resize((lado, lado), Image.LANCZOS), mascara)) for im in cuadros
    ]
    portada = aplicar_mascara(portada.crop(caja).resize((lado, lado), Image.LANCZOS), mascara)
    nombre = os.path.basename(carpeta.rstrip("/\\"))
    duracion = round(1000 / info["fps"])
    cuadros[0].save(
        os.path.join(destino, f"{nombre}.webp"),
        save_all=True,
        append_images=cuadros[1:],
        duration=duracion,
        loop=0,
        quality=calidad,
        alpha_quality=100,
        method=4,
        minimize_size=True,
    )
    portada.save(
        os.path.join(destino, f"{nombre}_portada.webp"), quality=88, method=6
    )
    return portada.resize((280, 280), Image.LANCZOS), [cuadros[i] for i in (0, n // 4, n // 2)]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--cuadros", default="build/animaciones")
    p.add_argument("--destino", default="assets/animaciones")
    p.add_argument("--lado", type=int, default=432)
    p.add_argument("--calidad", type=int, default=72)
    p.add_argument("--hoja", default="../docs/capturas/31_animaciones.png")
    p.add_argument("--solo", default=None, help="armar solo este ejercicio")
    a = p.parse_args()
    os.makedirs(a.destino, exist_ok=True)
    filas = []
    for ap in ("mujer", "hombre"):
        for ej in EJERCICIOS:
            carpeta = os.path.join(a.cuadros, f"{ej}_{ap}")
            if a.solo and ej != a.solo:
                continue
            if not os.path.exists(os.path.join(carpeta, "info.json")):
                print(f"falta {carpeta}")
                continue
            _, muestras = armar(carpeta, a.destino, a.lado, a.calidad)
            if ap == "mujer":
                filas.append(muestras)
            tam = os.path.getsize(os.path.join(a.destino, f"{ej}_{ap}.webp")) // 1024
            print(f"{ej}_{ap}: {tam} KB")
    if filas:
        t = 220
        hoja = Image.new("RGBA", (t * 3, t * len(filas)), (236, 242, 252, 255))
        for j, fila in enumerate(filas):
            for i, im in enumerate(fila):
                hoja.alpha_composite(im.resize((t, t), Image.LANCZOS), (i * t, j * t))
        hoja.convert("RGB").save(a.hoja, optimize=True)


if __name__ == "__main__":
    main()
