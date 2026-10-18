// Esqueleto 3D del personaje de las animaciones de ejercicios.
//
// Una pose se describe con pocos valores (posición de la pelvis, inclinación
// del tronco, ángulos de los brazos y apoyo de los pies). A partir de ellos se
// calculan las articulaciones con huesos de largo fijo: los brazos con
// cinemática directa y las piernas con cinemática inversa, así los pies quedan
// fijos en el suelo y nada se estira al animar.
//
// Ejes (metros): x hacia la izquierda del personaje, y hacia arriba, z hacia
// donde mira. El suelo está en y = 0.

import 'dart:math' as math;

class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);

  static const cero = V3(0, 0, 0);

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double punto(V3 o) => x * o.x + y * o.y + z * o.z;
  double get largo => math.sqrt(punto(this));
  V3 get unitario {
    final l = largo;
    return l < 1e-9 ? this : this * (1 / l);
  }

  static V3 lerp(V3 a, V3 b, double t) => a + (b - a) * t;
}

double rad(double grados) => grados * math.pi / 180;

/// Rota [v] alrededor del eje x: ángulos positivos inclinan "arriba" hacia adelante.
V3 rotarX(V3 v, double grados) {
  final a = rad(grados), c = math.cos(a), s = math.sin(a);
  return V3(v.x, v.y * c - v.z * s, v.y * s + v.z * c);
}

/// Dirección de un hueso del brazo. Parte apuntando hacia abajo; [abduccion]
/// lo abre hacia el costado (90 = horizontal, 180 = arriba, negativo = cruza
/// el cuerpo) y [flexion] lo lleva hacia adelante (90 = al frente).
V3 direccionHueso(double flexion, double abduccion, double lado) {
  final a = rad(abduccion) * lado;
  final x = math.sin(a), y = -math.cos(a);
  final f = rad(flexion);
  return V3(x, y * math.cos(f), -y * math.sin(f));
}

/// Gira el pie alrededor de la punta: [grados] positivos levantan el talón.
V3 _rotarPie(V3 v, double grados) {
  final t = rad(grados), c = math.cos(t), s = math.sin(t);
  return V3(v.x, v.y * c - v.z * s, v.z * c + v.y * s);
}

/// Cinemática inversa de dos huesos: codo o rodilla entre [a] y [c], doblado
/// hacia el lado de [polo].
V3 resolverDosHuesos(V3 a, V3 c, double l1, double l2, V3 polo) {
  final d = c - a;
  final dist = d.largo.clamp((l1 - l2).abs() + 1e-4, (l1 + l2) * 0.9999);
  final u = d.unitario;
  final cosA = ((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)).clamp(-1.0, 1.0);
  final sinA = math.sqrt(1 - cosA * cosA);
  final v = (polo - u * polo.punto(u)).unitario;
  return a + (u * cosA + v * sinA) * l1;
}

enum Apariencia { mujer, hombre }

/// Medidas del cuerpo (m). Personaje de ~1,70 m.
class Proporciones {
  final double hombro; // mitad del ancho de hombros
  final double cadera; // mitad del ancho de caderas
  final double tronco; // pelvis → base del cuello
  final double cuello;
  final double cabeza; // radio
  final double brazo;
  final double antebrazo;
  final double mano;
  final double muslo;
  final double pierna;
  final double tobillo; // altura del tobillo
  final double pie; // tobillo → punta (horizontal)
  final double talon; // tobillo → talón

  // Grosores (radios)
  final double rBrazo;
  final double rAntebrazo;
  final double rMuslo;
  final double rPierna;
  final double rTorso;

  const Proporciones({
    required this.hombro,
    required this.cadera,
    required this.rBrazo,
    required this.rAntebrazo,
    required this.rMuslo,
    required this.rPierna,
    required this.rTorso,
    this.tronco = 0.50,
    this.cuello = 0.05,
    this.cabeza = 0.115,
    this.brazo = 0.29,
    this.antebrazo = 0.25,
    this.mano = 0.07,
    this.muslo = 0.44,
    this.pierna = 0.42,
    this.tobillo = 0.08,
    this.pie = 0.17,
    this.talon = 0.06,
  });

  static const mujer = Proporciones(
    hombro: 0.165,
    cadera: 0.1,
    rBrazo: 0.046,
    rAntebrazo: 0.037,
    rMuslo: 0.085,
    rPierna: 0.058,
    rTorso: 0.112,
  );
  static const hombre = Proporciones(
    hombro: 0.19,
    cadera: 0.092,
    rBrazo: 0.054,
    rAntebrazo: 0.043,
    rMuslo: 0.085,
    rPierna: 0.06,
    rTorso: 0.125,
  );

  static Proporciones de(Apariencia a) => a == Apariencia.mujer ? mujer : hombre;
}

/// Ángulos (grados) del brazo y el antebrazo; ver [direccionHueso].
class PoseBrazo {
  final double flexBrazo, abdBrazo, flexAntebrazo, abdAntebrazo;
  const PoseBrazo(this.flexBrazo, this.abdBrazo, this.flexAntebrazo, this.abdAntebrazo);
}

/// Punta del pie (en el suelo o en el aire) y elevación del talón (grados).
class PosePierna {
  final V3 punta;
  final double talon;
  const PosePierna(this.punta, {this.talon = 0});
}

class Pose {
  final V3 pelvis;

  /// Inclinación del tronco hacia adelante (grados).
  final double tronco;

  /// Inclinación extra de la cabeza (negativo = mira hacia arriba).
  final double cabeza;
  final PoseBrazo brazoIzq, brazoDer;
  final PosePierna piernaIzq, piernaDer;

  const Pose({
    required this.pelvis,
    this.tronco = 0,
    this.cabeza = 0,
    required this.brazoIzq,
    required this.brazoDer,
    required this.piernaIzq,
    required this.piernaDer,
  });

  /// Pose con brazos y pies simétricos (el pie derecho se refleja en x).
  factory Pose.simetrica({
    required V3 pelvis,
    double tronco = 0,
    double cabeza = 0,
    required PoseBrazo brazos,
    required V3 punta,
    double talon = 0,
  }) => Pose(
    pelvis: pelvis,
    tronco: tronco,
    cabeza: cabeza,
    brazoIzq: brazos,
    brazoDer: brazos,
    piernaIzq: PosePierna(punta, talon: talon),
    piernaDer: PosePierna(V3(-punta.x, punta.y, punta.z), talon: talon),
  );

  List<double> aLista() => [
    pelvis.x, pelvis.y, pelvis.z, tronco, cabeza, //
    for (final b in [brazoIzq, brazoDer]) ...[b.flexBrazo, b.abdBrazo, b.flexAntebrazo, b.abdAntebrazo],
    for (final p in [piernaIzq, piernaDer]) ...[p.punta.x, p.punta.y, p.punta.z, p.talon],
  ];

  factory Pose.desdeLista(List<double> v) {
    PoseBrazo b(int i) => PoseBrazo(v[i], v[i + 1], v[i + 2], v[i + 3]);
    // La punta nunca atraviesa el suelo aunque la interpolación se pase.
    PosePierna p(int i) => PosePierna(V3(v[i], math.max(0, v[i + 1]), v[i + 2]), talon: v[i + 3]);
    return Pose(
      pelvis: V3(v[0], v[1], v[2]),
      tronco: v[3],
      cabeza: v[4],
      brazoIzq: b(5),
      brazoDer: b(9),
      piernaIzq: p(13),
      piernaDer: p(17),
    );
  }
}

/// Articulaciones de un lado del cuerpo.
class Lado3D {
  final V3 hombro, codo, muneca, mano, cadera, rodilla, tobillo, talon, punta;
  const Lado3D({
    required this.hombro,
    required this.codo,
    required this.muneca,
    required this.mano,
    required this.cadera,
    required this.rodilla,
    required this.tobillo,
    required this.talon,
    required this.punta,
  });
}

class Cuerpo3D {
  final V3 pelvis, cuello, cabeza;

  /// Dirección "arriba" de la cabeza y hacia dónde mira.
  final V3 arribaCabeza, frenteCabeza;

  /// Lado izquierdo (x > 0) y derecho.
  final Lado3D izq, der;

  const Cuerpo3D({
    required this.pelvis,
    required this.cuello,
    required this.cabeza,
    required this.arribaCabeza,
    required this.frenteCabeza,
    required this.izq,
    required this.der,
  });

  Iterable<V3> get puntos sync* {
    yield pelvis;
    yield cuello;
    yield cabeza;
    for (final l in [izq, der]) {
      yield* [l.hombro, l.codo, l.muneca, l.mano, l.cadera, l.rodilla, l.tobillo, l.talon, l.punta];
    }
  }
}

/// Calcula las articulaciones de [pose]. Con [brazosEnTronco] los ángulos de
/// los brazos son relativos al tronco (p. ej. brazos cruzados sobre el pecho).
Cuerpo3D resolverCuerpo(Pose pose, Proporciones m, {bool brazosEnTronco = false}) {
  final arriba = rotarX(const V3(0, 1, 0), pose.tronco);
  final cuello = pose.pelvis + arriba * m.tronco;
  final arribaCabeza = rotarX(const V3(0, 1, 0), pose.tronco + pose.cabeza);
  final frenteCabeza = rotarX(const V3(0, 0, 1), pose.tronco + pose.cabeza);
  final cabeza = cuello + arribaCabeza * (m.cuello + m.cabeza);

  Lado3D lado(double s, PoseBrazo b, PosePierna p) {
    final hombro = cuello + rotarX(V3(s * m.hombro, -0.035, -0.01), pose.tronco);
    var dBrazo = direccionHueso(b.flexBrazo, b.abdBrazo, s);
    var dAnte = direccionHueso(b.flexAntebrazo, b.abdAntebrazo, s);
    if (brazosEnTronco) {
      dBrazo = rotarX(dBrazo, pose.tronco);
      dAnte = rotarX(dAnte, pose.tronco);
    }
    final codo = hombro + dBrazo * m.brazo;
    final muneca = codo + dAnte * m.antebrazo;
    final mano = muneca + dAnte * (m.mano * 0.5);

    final cadera = pose.pelvis + V3(s * m.cadera, 0, 0);
    final tobillo = p.punta + _rotarPie(V3(0, m.tobillo, -m.pie), p.talon);
    final talon = p.punta + _rotarPie(V3(0, 0, -m.pie - m.talon), p.talon);
    // La rodilla se dobla hacia adelante y apenas hacia afuera.
    final polo = cadera + V3(s * 0.12, 0, 1);
    final rodilla = resolverDosHuesos(cadera, tobillo, m.muslo, m.pierna, polo);
    return Lado3D(
      hombro: hombro,
      codo: codo,
      muneca: muneca,
      mano: mano,
      cadera: cadera,
      rodilla: rodilla,
      tobillo: tobillo,
      talon: talon,
      punta: p.punta,
    );
  }

  return Cuerpo3D(
    pelvis: pose.pelvis,
    cuello: cuello,
    cabeza: cabeza,
    arribaCabeza: arribaCabeza,
    frenteCabeza: frenteCabeza,
    izq: lado(1, pose.brazoIzq, pose.piernaIzq),
    der: lado(-1, pose.brazoDer, pose.piernaDer),
  );
}

/// Interpolación cúbica monótona (Fritsch–Carlson) de una serie de valores:
/// pasa por cada clave sin pasarse de largo, así un pie apoyado no se desliza.
double interpolarMonotona(List<double> xs, List<double> ys, double x) {
  final n = xs.length;
  if (n == 1 || x <= xs.first) return ys.first;
  if (x >= xs.last) return ys.last;
  var k = 0;
  while (k < n - 2 && x > xs[k + 1]) {
    k++;
  }
  final deltas = [for (var i = 0; i < n - 1; i++) (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])];
  double tangente(int i) {
    if (i == 0 || i == n - 1) return 0; // arranca y termina con suavidad
    final a = deltas[i - 1], b = deltas[i];
    if (a == 0 || b == 0 || a.sign != b.sign) return 0;
    final h0 = xs[i] - xs[i - 1], h1 = xs[i + 1] - xs[i];
    final w1 = 2 * h1 + h0, w2 = h1 + 2 * h0;
    return (w1 + w2) / (w1 / a + w2 / b);
  }

  final h = xs[k + 1] - xs[k];
  final t = (x - xs[k]) / h;
  final t2 = t * t, t3 = t2 * t;
  return (2 * t3 - 3 * t2 + 1) * ys[k] +
      (t3 - 2 * t2 + t) * h * tangente(k) +
      (-2 * t3 + 3 * t2) * ys[k + 1] +
      (t3 - t2) * h * tangente(k + 1);
}
