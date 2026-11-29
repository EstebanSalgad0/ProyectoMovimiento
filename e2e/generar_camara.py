"""Genera la cámara simulada de las pruebas (e2e/camara/sentadilla.y4m) a
partir de la animación 3D de la sentadilla de la app.

Chrome la reproduce en bucle como si fuera la webcam
(--use-file-for-fake-video-capture). Requiere Pillow.

    python e2e/generar_camara.py
"""

import sys
from pathlib import Path

from PIL import Image

RAIZ = Path(__file__).resolve().parent.parent
ANIMACION = RAIZ / "app" / "assets" / "animaciones" / "sentadilla_mujer.webp"
if not ANIMACION.exists():  # dentro de la imagen de Docker
    ANIMACION = Path("/proyecto/app/assets/animaciones/sentadilla_mujer.webp")
DESTINO = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / "camara" / "sentadilla.y4m"
ANCHO, ALTO, LADO = 640, 480, 480
VUELTAS = 2  # Chrome repite el archivo; 2 vueltas bastan.


def main() -> None:
    im = Image.open(ANIMACION)
    DESTINO.parent.mkdir(parents=True, exist_ok=True)
    with open(DESTINO, "wb") as f:
        f.write(f"YUV4MPEG2 W{ANCHO} H{ALTO} F25:1 Ip A1:1 C420jpeg\n".encode())
        cuadros = []
        for i in range(im.n_frames):
            im.seek(i)
            fondo = Image.new("RGBA", (ANCHO, ALTO), (225, 228, 232, 255))
            fondo.alpha_composite(im.convert("RGBA").resize((LADO, LADO)), ((ANCHO - LADO) // 2, 0))
            y, u, v = fondo.convert("YCbCr").split()
            cuadros.append(
                y.tobytes() + u.resize((ANCHO // 2, ALTO // 2)).tobytes() + v.resize((ANCHO // 2, ALTO // 2)).tobytes()
            )
        for _ in range(VUELTAS):
            for c in cuadros:
                f.write(b"FRAME\n" + c)
    print(f"Cámara simulada: {DESTINO} ({DESTINO.stat().st_size // 1_000_000} MB)")


if __name__ == "__main__":
    main()
