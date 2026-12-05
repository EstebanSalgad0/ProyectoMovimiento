// Movimientos sintéticos para las cuentas de demostración.
//
// Es el mismo modelo que `compartido/fixtures/generar_fixtures.py` (ángulos
// controlados → 33 puntos en píxeles), con variación entre repeticiones y un
// poco de ruido como el de una cámara real. Las secuencias pasan por el motor
// de análisis de la app, así cada sesión de demostración tiene repeticiones,
// gráfico, correcciones y esqueleto auténticos.

import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../modelos/esqueleto.dart';
import '../motor/analizador.dart';
import '../motor/especificacion.dart';
import '../motor/puntos.dart';

const _fps = 12;
const _escala = 400.0; // px por metro
const _centroX = 360.0, _sueloY = 900.0; // cuadro de 720 × 1280
const _anchoCuadro = 720.0, _altoCuadro = 1280.0;

// Medidas corporales (m)
const _pierna = 0.43, _muslo = 0.45, _tronco = 0.52;
const _brazo = 0.30, _antebrazo = 0.27;

typedef _P = (double, double, double); // x, y hacia arriba, z
typedef _Pose = Map<int, _P>;

_P _sumar(_P p, _P v, [double k = 1]) => (p.$1 + k * v.$1, p.$2 + k * v.$2, p.$3 + k * v.$3);

double _suave(double a, double b, double u) => a + (b - a) * (1 - math.cos(math.pi * u.clamp(0.0, 1.0))) / 2;

/// Valor del recorrido en el tiempo: pausa → ida → sostén → vuelta por cada pico.
class _LineaTiempo {
  final double reposo;
  final List<(double inicio, double ida, double sosten, double vuelta, double pico)> tramos;
  final double total;
  _LineaTiempo(this.reposo, this.tramos, this.total);

  factory _LineaTiempo.crear(
    double reposo,
    List<double> picos,
    math.Random azar, {
    required double ida,
    required double sosten,
    required double vuelta,
    required double pausa,
  }) {
    double var_(double v) => v * (0.88 + azar.nextDouble() * 0.24);
    final tramos = <(double, double, double, double, double)>[];
    var t = pausa;
    for (final pico in picos) {
      final i = var_(ida), s = var_(sosten), v = var_(vuelta), p = var_(pausa);
      tramos.add((t, i, s, v, pico));
      t += i + s + v + p;
    }
    return _LineaTiempo(reposo, tramos, t);
  }

  double valor(double tt) {
    for (final (inicio, ida, sosten, vuelta, pico) in tramos) {
      if (tt >= inicio && tt < inicio + ida) return _suave(reposo, pico, (tt - inicio) / ida);
      if (tt >= inicio + ida && tt < inicio + ida + sosten) return pico;
      final v0 = inicio + ida + sosten;
      if (tt >= v0 && tt < v0 + vuelta) return _suave(pico, reposo, (tt - v0) / vuelta);
    }
    return reposo;
  }
}

// ------------------------------------------------------------------ poses
void _pies(_Pose p, {required bool lateral}) {
  for (final k in [0, 1]) {
    final t = p[27 + k];
    if (t == null) continue;
    p[31 + k] = lateral ? _sumar(t, (0.16, -0.06, 0)) : _sumar(t, (0, -0.06, -0.15));
  }
}

_Pose _sentadillaLateral(double rodilla, double tronco) {
  final a = (180 - rodilla) / 2 * math.pi / 180;
  final t = tronco * math.pi / 180;
  final p = <int, _P>{};
  for (final (lado, z) in [(0, 0.1), (1, -0.1)]) {
    final tob = (0.0, 0.08, z);
    final rod = _sumar(tob, (math.sin(a), math.cos(a), 0), _pierna);
    final cad = _sumar(rod, (-math.sin(a), math.cos(a), 0), _muslo);
    final hom = _sumar(cad, (math.sin(t), math.cos(t), 0), _tronco);
    final codo = _sumar(hom, (0.28, -0.05, 0));
    p[27 + lado] = tob;
    p[25 + lado] = rod;
    p[23 + lado] = cad;
    p[11 + lado] = hom;
    p[13 + lado] = codo;
    p[15 + lado] = _sumar(codo, (0.27, 0, 0));
  }
  p[0] = _sumar(p[11]!, (math.sin(t) * 0.2 + 0.08, math.cos(t) * 0.22, -0.1));
  _pies(p, lateral: true);
  return p;
}

_Pose _sentadillaFrontal(double rodilla, double valgo, double tronco) {
  final a = (180 - rodilla) / 2 * math.pi / 180;
  final t = tronco * math.pi / 180;
  final p = <int, _P>{};
  for (final (lado, s) in [(0, 1.0), (1, -1.0)]) {
    final tob = (0.15 * s, 0.08, 0.0);
    final rod = (0.15 * s - valgo * s, tob.$2 + _pierna * math.cos(a), -_pierna * math.sin(a));
    final cad = (0.12 * s, rod.$2 + _muslo * math.cos(a), rod.$3 + _muslo * math.sin(a));
    final hom = (0.19 * s, cad.$2 + _tronco * math.cos(t), cad.$3 - _tronco * math.sin(t));
    final codo = _sumar(hom, (0, -0.05, -0.28));
    p[27 + lado] = tob;
    p[25 + lado] = rod;
    p[23 + lado] = cad;
    p[11 + lado] = hom;
    p[13 + lado] = codo;
    p[15 + lado] = _sumar(codo, (0, 0, -0.27));
  }
  p[0] = (0, p[11]!.$2 + 0.22, p[11]!.$3 - 0.08);
  _pies(p, lateral: false);
  return p;
}

void _piernasSentado(_Pose p) {
  for (final (lado, s) in [(0, 1.0), (1, -1.0)]) {
    p[23 + lado] = (0.12 * s, 0.5, 0.0);
    p[25 + lado] = (0.14 * s, 0.52, -0.45);
    p[27 + lado] = (0.14 * s, 0.08, -0.47);
  }
  _pies(p, lateral: false);
}

_Pose _curlFrontal(double codo, double balanceo) {
  final th = (180 - codo) * math.pi / 180;
  final b = balanceo * math.pi / 180;
  final p = <int, _P>{};
  _piernasSentado(p);
  for (final (lado, s) in [(0, 1.0), (1, -1.0)]) {
    final hom = (0.19 * s, 1.02, 0.52 * math.sin(b));
    final c = _sumar(hom, (0, -_brazo, 0));
    p[11 + lado] = hom;
    p[13 + lado] = c;
    p[15 + lado] = _sumar(c, (0, -math.cos(th), -math.sin(th)), _antebrazo);
  }
  p[0] = (0, 1.24, -0.05 + 0.74 * math.sin(b));
  return p;
}

_Pose _pressFrontal(double codo) {
  final alfa = math.max(0.0, (codo - 90) / 90 * 75) * math.pi / 180;
  final phi = alfa + (180 - codo) * math.pi / 180;
  final p = <int, _P>{};
  _piernasSentado(p);
  for (final (lado, s) in [(0, 1.0), (1, -1.0)]) {
    final hom = (0.19 * s, 1.02, 0.0);
    final c = _sumar(hom, (s * math.cos(alfa), math.sin(alfa), 0), _brazo);
    p[11 + lado] = hom;
    p[13 + lado] = c;
    p[15 + lado] = _sumar(c, (s * math.cos(phi), math.sin(phi), 0), _antebrazo);
  }
  p[0] = (0, 1.24, -0.05);
  return p;
}

_Pose _elevacionFrontal(double abduccion) {
  final a = abduccion * math.pi / 180, a2 = (abduccion + 15) * math.pi / 180;
  final p = <int, _P>{};
  for (final (lado, s) in [(0, 1.0), (1, -1.0)]) {
    p[23 + lado] = (0.12 * s, 0.95, 0.0);
    p[25 + lado] = (0.13 * s, 0.52, 0.0);
    p[27 + lado] = (0.14 * s, 0.08, 0.0);
    final hom = (0.19 * s, 1.47, 0.0);
    final c = _sumar(hom, (s * math.sin(a), -math.cos(a), 0), _brazo);
    p[11 + lado] = hom;
    p[13 + lado] = c;
    p[15 + lado] = _sumar(c, (s * math.sin(a2), -math.cos(a2), 0), _antebrazo);
  }
  p[0] = (0, 1.69, -0.05);
  _pies(p, lateral: false);
  return p;
}

/// s = 0 sentado, s = 1 de pie; [extension] = ángulo de rodilla al estar de pie.
_Pose _sentarseLateral(double s, double extension) {
  final rodilla = 95 + (extension - 95) * s;
  final a = (5 - 2 * s) * math.pi / 180;
  final b = (180 - rodilla) * math.pi / 180 - a;
  final t = (10 - 7 * s + 35 * math.sin(math.pi * s)) * math.pi / 180;
  final p = <int, _P>{};
  for (final (lado, z) in [(0, 0.1), (1, -0.1)]) {
    final tob = (0.0, 0.08, z);
    final rod = _sumar(tob, (math.sin(a), math.cos(a), 0), _pierna);
    final cad = _sumar(rod, (-math.sin(b), math.cos(b), 0), _muslo);
    final hom = _sumar(cad, (math.sin(t), math.cos(t), 0), _tronco);
    final codo = _sumar(hom, (0.12, -0.1, 0));
    p[27 + lado] = tob;
    p[25 + lado] = rod;
    p[23 + lado] = cad;
    p[11 + lado] = hom;
    p[13 + lado] = codo;
    p[15 + lado] = _sumar(codo, (-0.05, 0.15, 0));
  }
  p[0] = _sumar(p[11]!, (math.sin(t) * 0.2 + 0.08, math.cos(t) * 0.22, -0.1));
  _pies(p, lateral: true);
  return p;
}

/// Rodilla entre cadera y tobillo (en el plano x-y), doblada hacia adelante.
_P _rodillaIK(_P cad, _P tob) {
  final dx = tob.$1 - cad.$1, dy = tob.$2 - cad.$2;
  final d = math.sqrt(dx * dx + dy * dy).clamp(0.05, (_muslo + _pierna) * 0.9999);
  final cosA = ((_muslo * _muslo + d * d - _pierna * _pierna) / (2 * _muslo * d)).clamp(-1.0, 1.0);
  final ang = math.atan2(dy, dx) + math.acos(cosA); // gira hacia +x (adelante)
  return (cad.$1 + _muslo * math.cos(ang), cad.$2 + _muslo * math.sin(ang), cad.$3);
}

/// Zancada de costado. u: 0 de pie → 1 abajo. La pierna izquierda da el paso.
_Pose _zancadaLateral(double u, double profundidad, double tronco) {
  final paso = _suave(0, 1, u / 0.45);
  final base = _suave(0, 1, (u - 0.45) / 0.55);
  final bajada = base * profundidad;
  final cadX = 0.38 * paso;
  final cadY = 0.95 - 0.04 * paso - 0.36 * bajada;
  final t = tronco * base * math.pi / 180;
  final p = <int, _P>{};
  final tobDelantero = (0.8 * paso, 0.08 + 0.1 * math.sin(math.pi * paso) * (1 - bajada), 0.1);
  final tobTrasero = (0.0, 0.08 + 0.07 * paso, -0.1);
  for (final (lado, z, tob) in [(0, 0.1, tobDelantero), (1, -0.1, tobTrasero)]) {
    final cad = (cadX, cadY, z);
    final hom = _sumar(cad, (math.sin(t), math.cos(t), 0), _tronco);
    p[23 + lado] = cad;
    p[27 + lado] = tob;
    p[25 + lado] = _rodillaIK(cad, tob);
    p[11 + lado] = hom;
    final codo = _sumar(hom, (0.02, -_brazo, 0));
    p[13 + lado] = codo;
    p[15 + lado] = _sumar(codo, (0.04, -_antebrazo, 0));
  }
  p[0] = _sumar(p[11]!, (math.sin(t) * 0.2 + 0.08, math.cos(t) * 0.22, -0.1));
  _pies(p, lateral: true);
  return p;
}

// ------------------------------------------------------------- secuencias
class SerieSintetica {
  final Map<String, dynamic> resultado;
  final EsqueletoGrabado? esqueleto;
  const SerieSintetica(this.resultado, this.esqueleto);
}

/// Genera una serie de [repeticiones] de [ejercicio] y la analiza con el motor.
///
/// [calidad] entre 0 y 1: con valores bajos aparecen errores típicos del
/// ejercicio (poca profundidad, tronco inclinado, extensión incompleta…).
SerieSintetica generarSerie(
  Especificacion spec,
  String ejercicio, {
  required int repeticiones,
  required double calidad,
  required math.Random azar,
  bool conEsqueleto = false,
  AjustesEjercicios ajustes = const {},
}) {
  double jit(double a) => (azar.nextDouble() * 2 - 1) * a;
  bool falla(double umbral) => calidad < umbral && azar.nextDouble() < 0.8;
  final picos = <double>[];
  var conMundo = false;
  late final _LineaTiempo linea;
  late final _Pose Function(double) pose;

  switch (ejercicio) {
    case 'zancada':
      final poca = falla(0.7);
      final tronco = falla(0.6) ? 34.0 : 8.0;
      for (var i = 0; i < repeticiones; i++) {
        picos.add(1);
      }
      final prof = poca ? 0.5 : 1.0;
      linea = _LineaTiempo.crear(0, picos, azar, ida: 1.9, sosten: 0.4, vuelta: 1.6, pausa: 0.8);
      pose = (u) => _zancadaLateral(u, prof + jit(0.02), tronco);
    case 'curl_biceps_sentado':
      final corto = falla(0.75);
      final balanceo = falla(0.55) ? 13.0 : 0.0;
      for (var i = 0; i < repeticiones; i++) {
        picos.add((corto ? 78 : 45) + jit(6));
      }
      // Un curl corto tampoco extiende del todo al bajar. De frente, la
      // flexión de arriba no se mide (el antebrazo apunta a la cámara), pero
      // la extensión incompleta sí.
      linea = _LineaTiempo.crear(corto ? 145 : 165, picos, azar, ida: 1.2, sosten: 0.2, vuelta: 1.4, pausa: 0.6);
      pose = (c) => _curlFrontal(c, balanceo * (165 - c) / 120);
    case 'press_hombros_sentado':
      final corto = falla(0.8);
      for (var i = 0; i < repeticiones; i++) {
        picos.add((corto ? 147 : 168) + jit(4));
      }
      linea = _LineaTiempo.crear(85, picos, azar, ida: 1.2, sosten: 0.3, vuelta: 1.4, pausa: 0.6);
      pose = _pressFrontal;
    case 'elevacion_lateral':
      final baja = falla(0.8);
      for (var i = 0; i < repeticiones; i++) {
        picos.add((baja ? 60 : 86) + jit(5));
      }
      linea = _LineaTiempo.crear(5, picos, azar, ida: 1.4, sosten: 0.3, vuelta: 1.6, pausa: 0.6);
      pose = _elevacionFrontal;
    case 'sentarse_pararse':
      final extension = falla(0.7) ? 152.0 : 172.0;
      for (var i = 0; i < repeticiones; i++) {
        picos.add(1);
      }
      linea = _LineaTiempo.crear(0, picos, azar, ida: 1.2, sosten: 0.4, vuelta: 1.4, pausa: 0.8);
      pose = (s) => _sentarseLateral(s, extension + jit(2));
    default: // sentadilla
      final frontal = azar.nextDouble() < 0.3;
      conMundo = frontal;
      final poca = !frontal && falla(0.75);
      final troncoMax = (!frontal && falla(0.6)) ? 55.0 : 30.0;
      final valgo = (frontal && falla(0.75)) ? 0.08 : 0.01;
      for (var i = 0; i < repeticiones; i++) {
        picos.add((poca ? 117 : 96) + jit(5));
      }
      linea = _LineaTiempo.crear(175, picos, azar, ida: 1.7, sosten: 0.3, vuelta: 1.3, pausa: 0.8);
      pose = frontal
          ? (r) => _sentadillaFrontal(r, valgo * (175 - r) / 80, 20)
          : (r) => _sentadillaLateral(r, troncoMax * (175 - r) / 80);
  }

  final analizador = Analizador(spec.conAjustes(ajustes), ejercicio);
  final grabador = conEsqueleto ? (GrabadorEsqueleto()..aspecto = _anchoCuadro / _altoCuadro) : null;
  final n = (linea.total * _fps).floor() + 1;
  // Pequeño desplazamiento de toda la persona en el cuadro y ruido por punto.
  final dx = jit(40), dy = jit(30);
  for (var k = 0; k < n; k++) {
    final t = k / _fps;
    final tMs = (t * 1000).round();
    final puntos = pose(linea.valor(t));
    final imagen = List<Punto>.filled(numPuntos, Punto.ausente);
    final mundo = List<Punto>.filled(numPuntos, const Punto(0, 0, 0));
    puntos.forEach((i, p) {
      final ruido = 0.004;
      final x = p.$1 + jit(ruido), y = p.$2 + jit(ruido), z = p.$3;
      imagen[i] = Punto(_centroX + dx + _escala * x, _sueloY + dy - _escala * y, _escala * z, 0.97 + jit(0.02));
      mundo[i] = Punto(x, -y, z);
    });
    analizador.procesar(Fotograma(tMs, imagen: imagen, mundo: conMundo ? mundo : null));
    grabador?.agregar(tMs, {
      for (final i in indicesEsqueleto)
        if (imagen[i].v > 0) i: (Offset(imagen[i].x / _anchoCuadro, imagen[i].y / _altoCuadro), imagen[i].v),
    });
  }
  return SerieSintetica(analizador.resultado(), grabador?.resultado());
}
