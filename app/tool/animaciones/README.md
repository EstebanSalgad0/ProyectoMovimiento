# Animaciones 3D de los ejercicios

Las animaciones de la app son renders 3D hechos con Blender a partir de las mismas coreografías que
usa la app para las fases ("Bajando", "Subiendo"). Todo el proceso está en código, así se puede
cambiar el personaje, la ropa, la luz o un ejercicio y volver a generar todo.

```
lib/core/animacion/coreografias.dart   poses clave y ritmo de cada ejercicio
        │  exportar_poses_test.dart     posiciones 3D de cada articulación, cuadro a cuadro (24 fps)
        ▼
tool/animaciones/poses/*.json
        │  render_blender.py            personaje, silla, mancuernas, luces y render (Cycles)
        ▼
build/animaciones/<ejercicio>_<mujer|hombre>/0000.png …, portada.png
        │  armar_webp.py                WebP animado + portada + hoja de contacto
        ▼
assets/animaciones/*.webp               lo que usa la app (IlustracionEjercicio)
```

## Regenerar

Requisitos: [Blender 4.5 LTS](https://www.blender.org/download/lts/) (sirve la versión portátil, sin
instalar) y Python con Pillow (`pip install pillow`). Con una GPU NVIDIA el render usa OptiX.

```bash
cd app
flutter test tool/animaciones/exportar_poses_test.dart
blender -b -P tool/animaciones/render_blender.py -- --apariencia todas --muestras 40 --tamano 600
python tool/animaciones/armar_webp.py
```

- Probar un ejercicio rápido (4 cuadros): `-- --ejercicio sentadilla --prueba --muestras 24 --tamano 360`.
- Si el render se interrumpe, al volver a ejecutarlo continúa desde el último cuadro guardado.
- Unos 1.200 cuadros en total (6 ejercicios × 2 personajes); con una RTX 4050, ~2–3 s por cuadro.

## Qué se puede cambiar

| Qué | Dónde |
|-----|-------|
| Movimiento, ritmo, ángulo de cámara, silla, mancuernas | `coreografias.dart` (luego exportar y renderizar) |
| Colores de piel, cabello, polera, calzas, zapatillas | `ESTILOS` en `render_blender.py` |
| Grosor del cuerpo (brazos, muslos, pecho, cadera) | `radios()` en `render_blender.py` |
| Peinado, cara | `crear_cabeza()` |
| Luces y fondo | `luces()` y `preparar_render()` |
| Tamaño y calidad de los WebP | `--lado` y `--calidad` en `armar_webp.py` |

## Cómo está hecho el personaje

El cuerpo es una sola malla creada con el modificador *Skin* sobre un esqueleto (con puntos
intermedios para dar forma a bíceps, antebrazos, muslos y gemelos) y suavizada con *Subdivision*. La
ropa se asigna por zonas del cuerpo y la polera es una capa aparte con grosor. Cada hueso sigue a su
articulación con restricciones (*Copy Location* + *Damped Track*), así el movimiento es exactamente
el de la coreografía y los pies no se deslizan. El suelo es un *shadow catcher*: la imagen tiene fondo
transparente con sombra real, y se ve bien en modo claro y oscuro.
