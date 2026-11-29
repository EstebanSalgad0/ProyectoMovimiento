"""Renderiza las animaciones de los ejercicios en Blender (4.5 LTS).

Crea un personaje 3D estilizado (cuerpo continuo con ropa por capas, cabeza
con cabello y coleta), la silla, las mancuernas y la colchoneta, y lo anima con
las poses exportadas por `exportar_poses_test.dart` (mismas coreografías que
usa la app para las fases). Renderiza con Cycles y fondo transparente.

Uso (desde app/):
  blender -b -P tool/animaciones/render_blender.py -- \
      --poses tool/animaciones/poses --salida build/animaciones \
      [--ejercicio sentadilla] [--apariencia mujer] [--prueba] [--muestras 48]

Después `python tool/animaciones/armar_webp.py` arma los WebP para la app.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

# --------------------------------------------------------------- utilidades


def args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--poses", default="tool/animaciones/poses")
    p.add_argument("--salida", default="build/animaciones")
    p.add_argument("--ejercicio", default=None)
    p.add_argument("--apariencia", default="mujer")
    p.add_argument("--prueba", action="store_true", help="solo 4 cuadros de muestra")
    p.add_argument("--muestras", type=int, default=48)
    p.add_argument("--tamano", type=int, default=720)
    return p.parse_args(argv)


def b(p):
    """Coordenadas de la app (x izquierda, y arriba, z adelante) → Blender (z arriba, mira a -Y)."""
    return Vector((p[0], -p[2], p[1]))


def srgb(hex_):
    """Color hex sRGB → lineal (lo que esperan los nodos)."""
    h = hex_.lstrip("#")
    c = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def material(nombre, color, rugosidad=0.5, **extra):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = srgb(color)
    bsdf.inputs["Roughness"].default_value = rugosidad
    for k, v in extra.items():
        if k in bsdf.inputs:
            bsdf.inputs[k].default_value = v
    return m


def limpiar():
    bpy.ops.wm.read_factory_settings(use_empty=True)


ESTILOS = {
    "mujer": dict(
        piel="#E9B48F", cabello="#3A2721", polera="#2F6FED", calzas="#232D47",
        zapatilla="#F4F6FA", suela="#12B5A5", ancho_pecho=0.150, ancho_cadera=0.165, coleta=True,
    ),
    "hombre": dict(
        piel="#D9A27C", cabello="#2A201C", polera="#2F6FED", calzas="#232D47",
        zapatilla="#F4F6FA", suela="#12B5A5", ancho_pecho=0.175, ancho_cadera=0.15, coleta=False,
    ),
}

# Cadena del esqueleto: (vértice, padre). Los puntos intermedios del tronco se
# interpolan entre la pelvis y el cuello.
# Puntos intermedios de cada hueso (volumen muscular): (nodo, desde, hasta, fracción).
INTERMEDIOS = [
    ("biceps", "hombro", "codo", 0.42),
    ("antebrazo", "codo", "muneca", 0.3),
    ("muslo", "cadera", "rodilla", 0.42),
    ("gemelo", "rodilla", "tobillo", 0.3),
]
_CADENA_BRAZO = ["hombro", "biceps", "codo", "antebrazo", "muneca", "mano"]
_CADENA_PIERNA = ["cadera", "muslo", "rodilla", "gemelo", "tobillo"]
NODOS = ["pelvis", "cintura", "pecho", "cuello", "cabeza_base"] + [
    n + s for s in ("_i", "_d") for n in _CADENA_BRAZO + _CADENA_PIERNA + ["punta", "talon"]
]
ARISTAS = [("pelvis", "cintura"), ("cintura", "pecho"), ("pecho", "cuello"), ("cuello", "cabeza_base")]
for _s in ("_i", "_d"):
    ARISTAS.append(("pecho", "hombro" + _s))
    ARISTAS += [(a + _s, c + _s) for a, c in zip(_CADENA_BRAZO, _CADENA_BRAZO[1:])]
    ARISTAS.append(("pelvis", "cadera" + _s))
    ARISTAS += [(a + _s, c + _s) for a, c in zip(_CADENA_PIERNA, _CADENA_PIERNA[1:])]
    ARISTAS += [("tobillo" + _s, "punta" + _s), ("tobillo" + _s, "talon" + _s)]


def puntos(cuadro):
    """Posiciones (Blender) de los nodos para un cuadro exportado."""
    q = {k: b(v) for k, v in cuadro.items() if k not in ("arriba_cabeza", "frente_cabeza")}
    pel, cue = q["pelvis"], q["cuello"]
    arriba = b(cuadro["arriba_cabeza"])
    q["cintura"] = pel.lerp(cue, 0.36)
    q["pecho"] = pel.lerp(cue, 0.74)
    q["cabeza_base"] = cue + arriba * 0.06
    for n, a, c, t in INTERMEDIOS:
        for s in ("_i", "_d"):
            q[n + s] = q[a + s].lerp(q[c + s], t)
    q["frente"] = b(cuadro["frente_cabeza"])
    q["arriba"] = arriba
    return q


# ------------------------------------------------------------------ cuerpo


def radios(estilo, prop):
    rb, ra, rm, rp = prop["r_brazo"], prop["r_antebrazo"], prop["r_muslo"], prop["r_pierna"]
    pecho, cadera = estilo["ancho_pecho"], estilo["ancho_cadera"]
    r = {
        "pelvis": (cadera, 0.105),
        "cintura": (pecho * 0.8, 0.095),
        "pecho": (pecho, 0.115),
        "cuello": (0.046, 0.047),
        "cabeza_base": (0.043, 0.043),
        "hombro": (rb * 1.3, rb * 1.25),
        "biceps": (rb * 1.12, rb * 1.18),
        "codo": (ra * 1.0, ra * 0.95),
        "antebrazo": (ra * 1.12, ra * 1.0),
        "muneca": (ra * 0.7, ra * 0.58),
        "mano": (0.04, 0.026),
        "cadera": (rm * 1.15, rm * 1.15),
        "muslo": (rm * 1.02, rm * 1.05),
        "rodilla": (rp * 1.02, rp * 1.05),
        "gemelo": (rp * 1.08, rp * 1.22),
        "tobillo": (rp * 0.7, rp * 0.72),
        "punta": (0.046, 0.032),
        "talon": (0.044, 0.042),
    }
    out = {}
    for n in NODOS:
        base = n.rsplit("_", 1)[0] if n.endswith(("_i", "_d")) else n
        out[n] = r[base]
    return out


def crear_cuerpo(reposo, estilo, prop):
    """Malla con modificador Skin a partir del esqueleto en reposo + armadura."""
    me = bpy.data.meshes.new("cuerpo")
    verts = [reposo[n] for n in NODOS]
    idx = {n: i for i, n in enumerate(NODOS)}
    me.from_pydata(verts, [(idx[a], idx[c]) for a, c in ARISTAS], [])
    obj = bpy.data.objects.new("cuerpo", me)
    bpy.context.collection.objects.link(obj)
    skin = obj.modifiers.new("Skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.6
    rs = radios(estilo, prop)
    datos = me.skin_vertices[0].data
    for n, i in idx.items():
        datos[i].radius = rs[n]
        datos[i].use_root = n == "pelvis"
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.skin_armature_create(modifier="Skin")
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    return obj, arm, idx


def nodo_mas_cercano(pos, reposo):
    return min(reposo, key=lambda n: (reposo[n] - pos).length)


def segmento_mas_cercano(pos, reposo, rs):
    """Arista más cercana a [pos] (distancia relativa a su grosor) y la fracción a lo largo de ella."""
    mejor, dmin = None, 1e9
    for a, c in ARISTAS:
        pa, pc = reposo[a], reposo[c]
        d = pc - pa
        t = max(0.0, min(1.0, (pos - pa).dot(d) / max(d.length_squared, 1e-9)))
        grosor = rs[a][0] * (1 - t) + rs[c][0] * t
        dist = (pa + d * t - pos).length / grosor
        if dist < dmin:
            mejor, dmin = (a, c, t), dist
    return mejor


def asignar_ropa(obj, reposo, mats, rs):
    """Aplica el Skin y asigna materiales por zona; separa la polera como capa."""
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Skin")
    me = obj.data
    for m in mats.values():
        me.materials.append(m)
    orden = list(mats.keys())
    cad_z = (reposo["cadera_i"].z + reposo["pelvis"].z) / 2
    for poly in me.polygons:
        c = poly.center
        a, fin, t = segmento_mas_cercano(c, reposo, rs)
        base_a, base_f = a.rsplit("_", 1)[0], fin.rsplit("_", 1)[0]
        zona = "piel"
        if base_a in ("pelvis", "cintura") and base_f in ("cintura", "pecho", "cadera"):
            zona = "polera" if c.z > cad_z + 0.07 else "calzas"
        elif base_a == "pecho":
            zona = "polera"
        elif base_a in ("hombro", "biceps"):
            lado = a[-2:]
            h, co = reposo["hombro" + lado], reposo["codo" + lado]
            u = (c - h).dot(co - h) / (co - h).length_squared
            zona = "polera" if u < 0.45 else "piel"
        elif base_a in ("cadera", "muslo", "rodilla", "gemelo"):
            zona = "calzas"
        elif base_a == "tobillo":
            zona = "suela" if c.z < 0.018 else "zapatilla"
        if zona == "calzas" and base_a == "gemelo" and t > 0.85 and c.z < reposo["tobillo_i"].z + 0.012:
            zona = "zapatilla"
        poly.material_index = orden.index(zona)
    return orden


def capa_polera(obj, orden):
    """Duplica las caras de la polera hacia afuera para que tenga borde y volumen."""
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    obj.active_material_index = orden.index("polera")
    bpy.ops.object.material_slot_select()
    bpy.ops.mesh.duplicate()
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    polera = next(o for o in bpy.context.selected_objects if o != obj)
    polera.name = "polera"
    sol = polera.modifiers.new("grosor", "SOLIDIFY")
    sol.thickness = 0.012
    sol.offset = 1.0
    sol.use_even_offset = False
    return polera


def crear_cabeza(estilo, prop, mats):
    """Cabeza, cabello, coleta, orejas, ojos y nariz (en el origen, mirando a -Y)."""
    r = prop["cabeza"] * 1.04
    partes = []

    def esfera(nombre, centro, escala, mat, seg=48):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1, location=centro)
        o = bpy.context.active_object
        o.name = nombre
        o.scale = escala
        bpy.ops.object.transform_apply(scale=True)
        bpy.ops.object.shade_smooth()
        o.data.materials.append(mat)
        partes.append(o)
        return o

    esfera("cara", (0, 0, 0), (r * 0.92, r * 0.98, r * 1.08), mats["piel"])
    # Cabello: esfera algo mayor, recortada en la cara.
    radios_cab = (r * 1.0, r * 1.07, r * 1.12)
    cab = esfera("cabello", (0, 0.016, 0.02), radios_cab, mats["cabello"])
    # Se recorta la cara (con flequillo a ~45 % de la altura) y la nuca.
    bm_borrar = []
    for v in cab.data.vertices:
        u = [v.co[i] / radios_cab[i] for i in range(3)]
        if (u[1] < -0.25 and u[2] < 0.45) or u[2] < -0.55:
            bm_borrar.append(v.index)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for i in bm_borrar:
        cab.data.vertices[i].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    s = cab.modifiers.new("grosor", "SOLIDIFY")
    s.thickness = 0.01
    if estilo["coleta"]:
        esfera("mono", (0, 0.105, 0.06), (0.045, 0.045, 0.042), mats["cabello"], seg=32)
        # Coleta: tubo curvo que cae hacia atrás.
        curva = bpy.data.curves.new("coleta", "CURVE")
        curva.dimensions = "3D"
        sp = curva.splines.new("BEZIER")
        sp.bezier_points.add(2)
        for bp, co, rad in zip(
            sp.bezier_points,
            [(0, 0.13, 0.06), (0, 0.2, -0.04), (0, 0.19, -0.17)],
            [1.0, 0.85, 0.25],
        ):
            bp.co = co
            bp.handle_left_type = bp.handle_right_type = "AUTO"
            bp.radius = rad
        curva.bevel_depth = 0.032
        curva.bevel_resolution = 6
        curva.resolution_u = 16
        col = bpy.data.objects.new("coleta", curva)
        bpy.context.collection.objects.link(col)
        col.data.materials.append(mats["cabello"])
        bpy.context.view_layer.objects.active = col
        col.select_set(True)
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.shade_smooth()
        partes.append(bpy.context.active_object)
        esfera("collet", (0, 0.13, 0.06), (0.03, 0.022, 0.03), mats["suela"], seg=24)
    for sx in (1, -1):
        esfera("ojo", (sx * 0.034, -r * 0.88, 0.012), (0.011, 0.007, 0.014), mats["ojo"], seg=20)
    esfera("nariz", (0, -r * 0.97, -0.02), (0.014, 0.018, 0.02), mats["piel"], seg=24)
    # Unir todo en un objeto
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in partes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = partes[0]
    bpy.ops.object.join()
    cabeza = bpy.context.active_object
    cabeza.name = "cabeza"
    return cabeza


# --------------------------------------------------------------- utilería


def caja_redondeada(nombre, desde, hasta, mat, bisel=0.01):
    centro = (Vector(desde) + Vector(hasta)) / 2
    dim = Vector(hasta) - Vector(desde)
    bpy.ops.mesh.primitive_cube_add(size=1, location=centro)
    o = bpy.context.active_object
    o.name = nombre
    o.scale = dim
    bpy.ops.object.transform_apply(scale=True)
    bv = o.modifiers.new("bisel", "BEVEL")
    bv.width = bisel
    bv.segments = 4
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat)
    return o


def crear_silla(s, mats):
    # Coordenadas de la app: x ancho, z profundidad (frente = z_frente).
    a, z1 = s["ancho"] / 2, s["z_frente"]
    z0 = z1 - s["profundidad"]
    alto = s["alto"]
    g = 0.034

    def caja(n, x0, y0, zz0, x1, y1, zz1, mat, bisel=0.008):
        p0, p1 = b((x0, y0, zz0)), b((x1, y1, zz1))
        lo = Vector((min(p0.x, p1.x), min(p0.y, p1.y), min(p0.z, p1.z)))
        hi = Vector((max(p0.x, p1.x), max(p0.y, p1.y), max(p0.z, p1.z)))
        return caja_redondeada(n, lo, hi, mat, bisel)

    for x in (a - g, -a):
        for z in (z1 - g, z0):
            caja("pata", x, 0, z, x + g, alto - 0.04, z + g, mats["madera_oscura"], 0.006)
    caja("asiento", -a, alto - 0.045, z0, a, alto, z1, mats["madera"], 0.014)
    if s["respaldo"]:
        for x in (a - g, -a):
            caja("poste", x, alto, z0, x + g, 0.93, z0 + g, mats["madera_oscura"], 0.006)
        caja("respaldo", -a + 0.01, 0.66, z0 - 0.005, a - 0.01, 0.92, z0 + 0.03, mats["madera"], 0.012)


def crear_mancuerna(mats, eje):
    """Mancuerna centrada en el origen con su eje en +X; se orienta según [eje]."""
    partes = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.012, depth=0.13, rotation=(0, math.pi / 2, 0))
    partes.append(bpy.context.active_object)
    partes[-1].data.materials.append(mats["metal"])
    for sx in (1, -1):
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=8, radius=0.046, depth=0.045, location=(sx * 0.085, 0, 0), rotation=(0, math.pi / 2, 0)
        )
        o = bpy.context.active_object
        bv = o.modifiers.new("bisel", "BEVEL")
        bv.width = 0.008
        bv.segments = 3
        o.data.materials.append(mats["suela"])
        partes.append(o)
    for o in partes:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    m = bpy.context.active_object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.shade_smooth()
    m.rotation_mode = "QUATERNION"
    m.rotation_quaternion = Vector((1, 0, 0)).rotation_difference(b(eje).normalized())
    return m


def crear_colchoneta(cuadros, mats):
    zs = [p for c in cuadros for k in ("punta_i", "punta_d", "talon_i", "talon_d") for p in [c[k][2]]]
    z0, z1 = min(zs) - 0.3, max(zs) + 0.28
    caja_redondeada("colchoneta", (-0.4, -z1, 0), (0.4, -z0, 0.012), mats["colchoneta"], 0.006)


# ------------------------------------------------------------- escena


def preparar_render(args):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    # Solo la GPU NVIDIA (con la CPU activada, Cycles hace un render híbrido más lento).
    pref = bpy.context.preferences.addons["cycles"].preferences
    tipo_usado = None
    for tipo in ("OPTIX", "CUDA"):
        try:
            pref.compute_device_type = tipo
            pref.refresh_devices()
        except TypeError:
            continue
        if any(d.type == tipo for d in pref.devices):
            tipo_usado = tipo
            break
    for d in pref.devices:
        d.use = d.type == tipo_usado
    sc.cycles.device = "GPU" if tipo_usado else "CPU"
    print("Dispositivo de render:", tipo_usado or "CPU")
    sc.cycles.samples = args.muestras
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = args.tamano
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    # Tono neutro: respeta los colores de marca (AgX los desatura).
    try:
        sc.view_settings.view_transform = "Khronos PBR Neutral"
    except TypeError:
        sc.view_settings.view_transform = "Standard"
    mundo = bpy.data.worlds.new("mundo")
    sc.world = mundo
    mundo.use_nodes = True
    fondo = mundo.node_tree.nodes["Background"]
    fondo.inputs[0].default_value = srgb("#DCE6F5")
    fondo.inputs[1].default_value = 0.4
    sc.view_settings.exposure = -0.35


def luces(objetivo):
    def area(nombre, pos, energia, tam, color="#FFFFFF"):
        d = bpy.data.lights.new(nombre, "AREA")
        d.energy = energia
        d.size = tam
        d.color = srgb(color)[:3]
        o = bpy.data.objects.new(nombre, d)
        bpy.context.collection.objects.link(o)
        o.location = objetivo + Vector(pos)
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = (objetivo - o.location).to_track_quat("-Z", "Y")
        return o

    area("clave", (-2.2, -2.6, 3.0), 520, 2.4, "#FFF6EC")
    area("relleno", (2.8, -1.6, 1.2), 160, 3.0, "#E8F0FF")
    area("contra", (0.6, 3.0, 2.6), 380, 1.6, "#DDF7F3")


def camara(datos, cuadros_q, objetivo_extra):
    g, e = math.radians(datos["giro"]), math.radians(datos["elevacion"] + 3)
    # Dirección hacia la cámara en coordenadas de la app → Blender.
    hacia = b((-math.sin(g) * math.cos(e), math.sin(e), math.cos(g) * math.cos(e))).normalized()
    adelante = -hacia
    derecha = adelante.cross(Vector((0, 0, 1))).normalized()
    arriba = derecha.cross(adelante).normalized()
    pts = [p for q in cuadros_q for k, p in q.items() if k not in ("frente", "arriba")] + objetivo_extra
    xs = [p.dot(derecha) for p in pts]
    ys = [p.dot(arriba) for p in pts]
    margen = 0.16
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2 + 0.02
    mitad = max(max(xs) - min(xs), max(ys) - min(ys) + 0.22) / 2 + margen
    centro = derecha * cx + arriba * cy
    prof = sum(p.dot(adelante) for p in pts) / len(pts)
    centro += adelante * prof
    cam_d = bpy.data.cameras.new("camara")
    cam_d.lens = 85
    cam_d.sensor_width = 36
    fov = 2 * math.atan(cam_d.sensor_width / 2 / cam_d.lens)
    dist = mitad / math.tan(fov / 2)
    cam = bpy.data.objects.new("camara", cam_d)
    bpy.context.collection.objects.link(cam)
    cam.location = centro + hacia * dist
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = adelante.to_track_quat("-Z", "Y")
    bpy.context.scene.camera = cam
    return centro


def suelo():
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, 0))
    s = bpy.context.active_object
    s.is_shadow_catcher = True


# ----------------------------------------------------------- animación


def animar(arm, cuerpo_objs, cabeza, idx_nodos, reposo, cuadros_q, mancuernas):
    """Empties por articulación + restricciones en los huesos."""
    empties = {}
    for n in NODOS:
        e = bpy.data.objects.new("e_" + n, None)
        bpy.context.collection.objects.link(e)
        empties[n] = e
    for f, q in enumerate(cuadros_q):
        for n, e in empties.items():
            e.location = q[n]
            e.keyframe_insert("location", frame=f)
        for mano, m in mancuernas:
            m.location = q[mano]
            m.keyframe_insert("location", frame=f)
    # Cada hueso sigue a sus articulaciones por separado (sin jerarquía): la
    # cabeza del hueso copia la posición y la cola apunta a la siguiente. El
    # generador de Blender agrega un hueso raíz que no corresponde a ninguna
    # arista: ese solo acompaña a la pelvis.
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        eb.use_connect = False
        eb.parent = None
    bpy.ops.object.mode_set(mode="POSE")
    huesos = {}

    def cercano(p):
        n = nodo_mas_cercano(p, reposo)
        return n if (reposo[n] - p).length < 0.02 else None

    for pb in arm.pose.bones:
        cab = cercano(arm.matrix_world @ pb.bone.head_local)
        col = cercano(arm.matrix_world @ pb.bone.tail_local)
        huesos[pb.name] = (cab, col)
        if cab:
            c1 = pb.constraints.new("COPY_LOCATION")
            c1.target = empties[cab]
        if cab and col:
            c2 = pb.constraints.new("DAMPED_TRACK")
            c2.target = empties[col]
    bpy.ops.object.mode_set(mode="OBJECT")
    # La cabeza sigue al hueso cuello → cabeza_base, apuntando con "arriba".
    hueso_cabeza = next(nm for nm, (c, t) in huesos.items() if t == "cabeza_base")
    return empties, hueso_cabeza


def unir_cabeza(cabeza, arm, hueso, reposo):
    # Ubicada sobre la base del cráneo en reposo y pegada al hueso con un grupo.
    cabeza.location = reposo["cabeza_base"] + Vector((0, 0, 0.075))
    bpy.context.view_layer.objects.active = cabeza
    for o in bpy.context.selected_objects:
        o.select_set(False)
    cabeza.select_set(True)
    bpy.ops.object.transform_apply(location=True)
    g = cabeza.vertex_groups.new(name=hueso)
    g.add([v.index for v in cabeza.data.vertices], 1.0, "REPLACE")
    mod = cabeza.modifiers.new("arm", "ARMATURE")
    mod.object = arm


def reposo_desde(cuadro0):
    """Esqueleto de reposo (pose en A) con los mismos largos del cuadro inicial."""
    q = puntos(cuadro0)
    r = dict(q)
    for lado, s in (("_i", 1), ("_d", -1)):
        h = q["hombro" + lado]
        largos = [(q[a + lado] - q[c + lado]).length for a, c in (("codo", "hombro"), ("muneca", "codo"), ("mano", "muneca"))]
        d = Vector((s * math.sin(math.radians(28)), -0.05, -math.cos(math.radians(28)))).normalized()
        r["codo" + lado] = h + d * largos[0]
        r["muneca" + lado] = r["codo" + lado] + d * largos[1]
        r["mano" + lado] = r["muneca" + lado] + d * largos[2]
    for n, a, c, t in INTERMEDIOS:
        for s in ("_i", "_d"):
            r[n + s] = r[a + s].lerp(r[c + s], t)
    return r


# ------------------------------------------------------------------- main


def renderizar(ruta_poses, args):
    with open(ruta_poses, encoding="utf-8") as f:
        datos = json.load(f)
    limpiar()
    estilo = ESTILOS[datos["apariencia"]]
    prop = datos["proporciones"]
    mats = {
        "piel": material("piel", estilo["piel"], 0.48, **{"Subsurface Weight": 0.12}),
        "polera": material("polera", estilo["polera"], 0.7),
        "calzas": material("calzas", estilo["calzas"], 0.42, **{"Sheen Weight": 0.2}),
        "zapatilla": material("zapatilla", estilo["zapatilla"], 0.5),
        "suela": material("suela", estilo["suela"], 0.45),
        "cabello": material("cabello", estilo["cabello"], 0.42, **{"Sheen Weight": 0.4}),
        "ojo": material("ojo", "#1C1C24", 0.25),
        "metal": material("metal", "#5F6B80", 0.25, Metallic=1.0),
        "madera": material("madera", "#C89B6D", 0.5),
        "madera_oscura": material("madera_oscura", "#9C7252", 0.5),
        "colchoneta": material("colchoneta", "#B9DDD8", 0.9),
    }
    preparar_render(args)
    cuadros = datos["cuadros"]
    cuadros_q = [puntos(c) for c in cuadros] + [puntos(datos["fijo"])]
    reposo = reposo_desde(datos["reposo"])

    cuerpo, arm, idx = crear_cuerpo(reposo, estilo, prop)
    ropa = {k: mats[k] for k in ("piel", "polera", "calzas", "zapatilla", "suela")}
    orden = asignar_ropa(cuerpo, reposo, ropa, radios(estilo, prop))
    polera = capa_polera(cuerpo, orden)
    for o in (cuerpo, polera):
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            if m.type == "ARMATURE":
                o.modifiers.remove(m)
        mod = o.modifiers.new("arm", "ARMATURE")
        mod.object = arm
        sub = o.modifiers.new("suave", "SUBSURF")
        sub.levels = sub.render_levels = 2
        bpy.ops.object.shade_smooth()

    cabeza = crear_cabeza(estilo, prop, mats)
    mancuernas = []
    if datos["mancuerna"]:
        for mano in ("mano_i", "mano_d"):
            mancuernas.append((mano, crear_mancuerna(mats, datos["mancuerna"])))
    if datos["silla"]:
        crear_silla(datos["silla"], mats)
    if datos["colchoneta"]:
        crear_colchoneta(cuadros, mats)
    suelo()

    _, hueso_cab = animar(arm, [cuerpo, polera], cabeza, idx, reposo, cuadros_q, mancuernas)
    unir_cabeza(cabeza, arm, hueso_cab, reposo)

    extra = []
    if datos["silla"]:
        s = datos["silla"]
        for x in (-s["ancho"] / 2, s["ancho"] / 2):
            for z in (s["z_frente"], s["z_frente"] - s["profundidad"]):
                extra += [b((x, 0, z)), b((x, 0.93 if s["respaldo"] else s["alto"], z))]
    for q in cuadros_q:
        extra.append(q["cuello"] + q["arriba"] * 0.3)
    objetivo = camara(datos, cuadros_q, extra)
    luces(objetivo)

    sc = bpy.context.scene
    n = len(cuadros)
    nombre = f"{datos['ejercicio']}_{datos['apariencia']}"
    carpeta = os.path.join(args.salida, nombre)
    os.makedirs(carpeta, exist_ok=True)
    lista = [0, n // 4, n // 2, n] if args.prueba else list(range(n + 1))
    for f in lista:
        ruta = os.path.join(carpeta, "portada.png" if f == n else f"{f:04d}.png")
        if os.path.exists(ruta) and not args.prueba:
            continue  # se puede reanudar un render interrumpido
        sc.frame_set(f)
        sc.render.filepath = ruta
        bpy.ops.render.render(write_still=True)
    with open(os.path.join(carpeta, "info.json"), "w", encoding="utf-8") as fo:
        json.dump({"fps": datos["fps"], "cuadros": n, "ciclo_s": datos["ciclo_s"], "fases_s": datos["fases_s"]}, fo)
    print(f"LISTO {nombre}: {len(lista)} cuadros")


def main():
    a = args()
    archivos = sorted(os.listdir(a.poses))
    for nombre in archivos:
        if not nombre.endswith(".json"):
            continue
        ej, ap = nombre[:-5].rsplit("_", 1)
        if a.ejercicio and ej != a.ejercicio:
            continue
        if a.apariencia != "todas" and ap != a.apariencia:
            continue
        renderizar(os.path.join(a.poses, nombre), a)


main()
