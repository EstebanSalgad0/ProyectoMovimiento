// Coreografía de cada ejercicio: poses clave a lo largo del recorrido
// (0 = posición inicial, 1 = punto máximo) y el ritmo de cada fase, igual que
// las repeticiones que cuenta el motor: pausa → ida → sostén → vuelta.

import 'personaje.dart';

/// Silla (o banca) en la que se sienta el personaje.
class Silla {
  final double altoAsiento;
  final double zFrente;
  final double profundidad;
  final double ancho;
  final bool respaldo;
  const Silla({
    this.altoAsiento = 0.47,
    this.zFrente = 0.12,
    this.profundidad = 0.42,
    this.ancho = 0.46,
    this.respaldo = true,
  });
}

enum FaseAnimacion { inicio, ida, sosten, vuelta }

class Coreografia {
  /// Poses clave: (avance del recorrido entre 0 y 1, pose).
  final List<(double, Pose)> claves;

  /// Giro de la cámara: 0 = de frente, 90 = de costado (mirando a la derecha).
  final double giro;

  /// La cámara mira levemente desde arriba (grados).
  final double elevacion;
  final bool brazosEnTronco;
  final Silla? silla;
  final bool colchoneta;

  /// Eje de las mancuernas (null = sin mancuernas).
  final V3? ejeMancuerna;

  /// Duración de cada fase (s).
  final double pausa, ida, sosten, vuelta;

  /// Avance que se muestra en las imágenes fijas.
  final double avanceFijo;

  const Coreografia({
    required this.claves,
    required this.giro,
    this.elevacion = 9,
    this.brazosEnTronco = false,
    this.silla,
    this.colchoneta = false,
    this.ejeMancuerna,
    this.pausa = 0.7,
    this.ida = 1.4,
    this.sosten = 0.35,
    this.vuelta = 1.3,
    this.avanceFijo = 0.7,
  });

  double get ciclo => pausa + ida + sosten + vuelta;

  /// Fase del ciclo en el segundo [t].
  FaseAnimacion faseEn(double t) {
    final s = t % ciclo;
    if (s < pausa) return FaseAnimacion.inicio;
    if (s < pausa + ida) return FaseAnimacion.ida;
    if (s < pausa + ida + sosten) return FaseAnimacion.sosten;
    return FaseAnimacion.vuelta;
  }

  /// Avance del recorrido en el segundo [t] del ciclo.
  double avanceEn(double t) {
    var s = t % ciclo;
    if (s < pausa) return 0;
    s -= pausa;
    if (s < ida) return s / ida;
    s -= ida;
    if (s < sosten) return 1;
    s -= sosten;
    return 1 - s / vuelta;
  }

  Pose poseEn(double avance) {
    if (claves.length == 1) return claves.first.$2;
    final xs = [for (final c in claves) c.$1];
    final listas = [for (final c in claves) c.$2.aLista()];
    return Pose.desdeLista([
      for (var i = 0; i < listas.first.length; i++)
        interpolarMonotona(xs, [for (final l in listas) l[i]], avance.clamp(0.0, 1.0)),
    ]);
  }
}

// ------------------------------------------------------------- poses base
const _brazosColgando = PoseBrazo(5, 7, 9, 5);
const _pelvisDePie = V3(0, 0.925, 0);
const _pelvisSentado = V3(0, 0.555, -0.1);
const _silla = Silla();

final coreografias = <String, Coreografia>{
  'sentadilla': Coreografia(
    giro: 62,
    colchoneta: true,
    ida: 1.6,
    vuelta: 1.2,
    avanceFijo: 0.85,
    claves: [
      (0, Pose.simetrica(pelvis: _pelvisDePie, tronco: 2, brazos: _brazosColgando, punta: const V3(0.15, 0, 0.17))),
      (
        0.45,
        Pose.simetrica(
          pelvis: const V3(0, 0.76, -0.08),
          tronco: 16,
          cabeza: -6,
          brazos: const PoseBrazo(50, 9, 56, 8),
          punta: const V3(0.15, 0, 0.17),
        ),
      ),
      (
        1,
        Pose.simetrica(
          pelvis: const V3(0, 0.53, -0.25),
          tronco: 36,
          cabeza: -16,
          brazos: const PoseBrazo(84, 10, 90, 8),
          punta: const V3(0.15, 0, 0.17),
        ),
      ),
    ],
  ),

  // Paso adelante con la pierna derecha (la más cercana a la cámara).
  'zancada': Coreografia(
    giro: 78,
    colchoneta: true,
    ida: 1.9,
    vuelta: 1.6,
    avanceFijo: 1,
    claves: [
      (
        0,
        const Pose(
          pelvis: _pelvisDePie,
          brazoIzq: _brazosColgando,
          brazoDer: _brazosColgando,
          piernaIzq: PosePierna(V3(0.10, 0, 0.17)),
          piernaDer: PosePierna(V3(-0.10, 0, 0.17)),
        ),
      ),
      (
        0.22,
        const Pose(
          pelvis: V3(0, 0.91, 0.1),
          tronco: 2,
          brazoIzq: PoseBrazo(-8, 7, -4, 5),
          brazoDer: PoseBrazo(14, 7, 22, 5),
          piernaIzq: PosePierna(V3(0.10, 0, 0.17), talon: 14),
          piernaDer: PosePierna(V3(-0.10, 0.12, 0.52), talon: -12),
        ),
      ),
      (
        0.45,
        const Pose(
          pelvis: V3(0, 0.85, 0.31),
          tronco: 3,
          brazoIzq: PoseBrazo(-4, 7, 0, 5),
          brazoDer: PoseBrazo(10, 7, 16, 5),
          piernaIzq: PosePierna(V3(0.10, 0, 0.17), talon: 42),
          piernaDer: PosePierna(V3(-0.10, 0, 1.03)),
        ),
      ),
      (
        1,
        const Pose(
          pelvis: V3(0, 0.56, 0.43),
          tronco: 4,
          cabeza: -3,
          brazoIzq: PoseBrazo(2, 7, 6, 5),
          brazoDer: PoseBrazo(4, 7, 8, 5),
          piernaIzq: PosePierna(V3(0.10, 0, 0.17), talon: 62),
          piernaDer: PosePierna(V3(-0.10, 0, 1.03)),
        ),
      ),
    ],
  ),

  'curl_biceps_sentado': Coreografia(
    giro: 24,
    silla: _silla,
    ejeMancuerna: const V3(1, 0, 0),
    ida: 1.2,
    sosten: 0.25,
    vuelta: 1.5,
    avanceFijo: 0.8,
    claves: [
      (
        0,
        Pose.simetrica(
          pelvis: _pelvisSentado,
          tronco: -3,
          brazos: const PoseBrazo(4, 15, 8, 12),
          punta: const V3(0.16, 0, 0.47),
        ),
      ),
      (
        1,
        Pose.simetrica(
          pelvis: _pelvisSentado,
          tronco: -3,
          brazos: const PoseBrazo(10, 12, 146, 4),
          punta: const V3(0.16, 0, 0.47),
        ),
      ),
    ],
  ),

  'press_hombros_sentado': Coreografia(
    giro: 20,
    silla: _silla,
    ejeMancuerna: const V3(1, 0, 0),
    ida: 1.2,
    sosten: 0.3,
    vuelta: 1.4,
    avanceFijo: 0.75,
    claves: [
      (
        0,
        Pose.simetrica(
          pelvis: _pelvisSentado,
          tronco: -2,
          brazos: const PoseBrazo(12, 84, 10, 174),
          punta: const V3(0.16, 0, 0.47),
        ),
      ),
      (
        1,
        Pose.simetrica(
          pelvis: _pelvisSentado,
          tronco: -2,
          cabeza: -3,
          brazos: const PoseBrazo(8, 166, 6, 184),
          punta: const V3(0.16, 0, 0.47),
        ),
      ),
    ],
  ),

  'elevacion_lateral': Coreografia(
    giro: 14,
    colchoneta: true,
    ejeMancuerna: const V3(0, 0.25, 1),
    ida: 1.3,
    sosten: 0.3,
    vuelta: 1.5,
    avanceFijo: 0.9,
    claves: [
      (
        0,
        Pose.simetrica(
          pelvis: const V3(0, 0.92, 0),
          brazos: const PoseBrazo(8, 9, 12, 13),
          punta: const V3(0.13, 0, 0.17),
        ),
      ),
      (
        1,
        Pose.simetrica(
          pelvis: const V3(0, 0.915, 0),
          brazos: const PoseBrazo(10, 86, 14, 92),
          punta: const V3(0.13, 0, 0.17),
        ),
      ),
    ],
  ),

  // Brazos cruzados sobre el pecho, como en la prueba de 30 segundos.
  'sentarse_pararse': Coreografia(
    giro: 68,
    silla: _silla,
    brazosEnTronco: true,
    pausa: 0.6,
    ida: 1.3,
    sosten: 0.5,
    vuelta: 1.5,
    avanceFijo: 0.4,
    claves: [
      (
        0,
        Pose.simetrica(
          pelvis: const V3(0, 0.555, -0.12),
          tronco: 4,
          brazos: _brazosCruzados,
          punta: const V3(0.15, 0, 0.33),
        ),
      ),
      (
        0.35,
        Pose.simetrica(
          pelvis: const V3(0, 0.6, -0.02),
          tronco: 38,
          cabeza: -14,
          brazos: _brazosCruzados,
          punta: const V3(0.15, 0, 0.33),
        ),
      ),
      (
        0.68,
        Pose.simetrica(
          pelvis: const V3(0, 0.8, 0.09),
          tronco: 20,
          cabeza: -8,
          brazos: _brazosCruzados,
          punta: const V3(0.15, 0, 0.33),
        ),
      ),
      (
        1,
        Pose.simetrica(
          pelvis: const V3(0, 0.925, 0.14),
          tronco: 1,
          brazos: _brazosCruzados,
          punta: const V3(0.15, 0, 0.33),
        ),
      ),
    ],
  ),
};

const _brazosCruzados = PoseBrazo(28, -10, 72, -84);

Coreografia coreografiaDe(String ejercicioId) => coreografias[ejercicioId] ?? coreografias['sentadilla']!;
