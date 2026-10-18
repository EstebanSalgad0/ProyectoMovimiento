// Exporta las coreografías (lib/core/animacion/coreografias.dart) como
// posiciones 3D de cada articulación, cuadro a cuadro, para renderizar las
// animaciones en Blender (tool/animaciones/render_blender.py).
//
//   flutter test tool/animaciones/exportar_poses_test.dart
//
// Escribe tool/animaciones/poses/<ejercicio>.json.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/core/animacion/coreografias.dart';
import 'package:medicina_app/core/animacion/personaje.dart';

const fps = 24;

List<double> _v(V3 p) => [
  double.parse(p.x.toStringAsFixed(4)),
  double.parse(p.y.toStringAsFixed(4)),
  double.parse(p.z.toStringAsFixed(4)),
];

Map<String, List<double>> _articulaciones(Cuerpo3D c) => {
  'pelvis': _v(c.pelvis),
  'cuello': _v(c.cuello),
  'cabeza': _v(c.cabeza),
  'arriba_cabeza': _v(c.arribaCabeza),
  'frente_cabeza': _v(c.frenteCabeza),
  for (final (sufijo, l) in [('_i', c.izq), ('_d', c.der)]) ...{
    'hombro$sufijo': _v(l.hombro),
    'codo$sufijo': _v(l.codo),
    'muneca$sufijo': _v(l.muneca),
    'mano$sufijo': _v(l.mano),
    'cadera$sufijo': _v(l.cadera),
    'rodilla$sufijo': _v(l.rodilla),
    'tobillo$sufijo': _v(l.tobillo),
    'talon$sufijo': _v(l.talon),
    'punta$sufijo': _v(l.punta),
  },
};

void main() {
  test('exportar poses de las coreografías', () {
    final dir = Directory('tool/animaciones/poses')..createSync(recursive: true);
    for (final MapEntry(key: id, value: c) in coreografias.entries) {
      for (final ap in Apariencia.values) {
        final m = Proporciones.de(ap);
        final n = (c.ciclo * fps).round();
        final cuadros = [
          for (var i = 0; i < n; i++)
            _articulaciones(resolverCuerpo(c.poseEn(c.avanceEn(i / fps)), m, brazosEnTronco: c.brazosEnTronco)),
        ];
        final fijo = _articulaciones(resolverCuerpo(c.poseEn(c.avanceFijo), m, brazosEnTronco: c.brazosEnTronco));
        // Esqueleto de reposo (de pie) para modelar el cuerpo.
        final reposo = _articulaciones(
          resolverCuerpo(
            Pose.simetrica(
              pelvis: const V3(0, 0.925, 0),
              brazos: const PoseBrazo(5, 7, 9, 5),
              punta: const V3(0.13, 0, 0.17),
            ),
            m,
          ),
        );
        final s = c.silla;
        final datos = {
          'ejercicio': id,
          'apariencia': ap.name,
          'fps': fps,
          'ciclo_s': c.ciclo,
          'fases_s': {'pausa': c.pausa, 'ida': c.ida, 'sosten': c.sosten, 'vuelta': c.vuelta},
          'giro': c.giro,
          'elevacion': c.elevacion,
          'colchoneta': c.colchoneta,
          'mancuerna': c.ejeMancuerna == null ? null : _v(c.ejeMancuerna!.unitario),
          'silla': s == null
              ? null
              : {
                  'alto': s.altoAsiento,
                  'z_frente': s.zFrente,
                  'profundidad': s.profundidad,
                  'ancho': s.ancho,
                  'respaldo': s.respaldo,
                },
          'proporciones': {
            'r_brazo': m.rBrazo,
            'r_antebrazo': m.rAntebrazo,
            'r_muslo': m.rMuslo,
            'r_pierna': m.rPierna,
            'r_torso': m.rTorso,
            'cabeza': m.cabeza,
            'hombro': m.hombro,
            'cadera': m.cadera,
          },
          'fijo': fijo,
          'reposo': reposo,
          'cuadros': cuadros,
        };
        File('${dir.path}/${id}_${ap.name}.json').writeAsStringSync(jsonEncode(datos));
      }
    }
  });
}
