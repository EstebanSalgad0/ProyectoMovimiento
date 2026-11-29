"""Genera los íconos de la app web (pestaña, instalación y pantalla de inicio)
a partir de los PNG de 1024 px que dibuja test_capturas/icono_test.dart (el
mismo logo que se ve en la app).

    flutter test test_capturas/icono_test.dart --update-goldens
    python tool/generar_iconos.py

Requiere Pillow.
"""

from pathlib import Path

from PIL import Image

RAIZ = Path(__file__).resolve().parent.parent
ICONOS = RAIZ / "tool" / "icono"
WEB = RAIZ / "web"


def redimensionar(origen: Image.Image, lado: int) -> Image.Image:
    return origen.resize((lado, lado), Image.Resampling.LANCZOS)


def web() -> None:
    redondeado = Image.open(ICONOS / "icono_redondeado.png").convert("RGBA")
    # Los íconos "maskable" los recorta el sistema (círculo, gota…): fondo completo.
    cuadrado = Image.open(ICONOS / "icono_cuadrado.png").convert("RGBA")
    (WEB / "icons").mkdir(exist_ok=True)
    for lado in (192, 512):
        redimensionar(redondeado, lado).save(WEB / "icons" / f"Icon-{lado}.png", optimize=True)
        redimensionar(cuadrado, lado).save(WEB / "icons" / f"Icon-maskable-{lado}.png", optimize=True)
    # iOS no admite transparencia en el ícono de la pantalla de inicio.
    redimensionar(cuadrado.convert("RGB"), 180).save(WEB / "icons" / "apple-touch-icon.png", optimize=True)
    redimensionar(redondeado, 64).save(WEB / "favicon.png", optimize=True)


if __name__ == "__main__":
    web()
    print("Íconos generados.")
