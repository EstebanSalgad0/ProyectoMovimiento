import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/demo/generador_movimiento.dart';

import '../ayudantes.dart';

void main() {
  final spec = cargarEspecificacion();
  const ejercicios = [
    'sentadilla', 'zancada', 'curl_biceps_sentado', 'press_hombros_sentado', 'elevacion_lateral', 'sentarse_pararse', //
  ];

  test('con buena calidad, el motor cuenta todas las repeticiones y casi sin correcciones', () {
    for (final e in ejercicios) {
      final s = generarSerie(spec, e, repeticiones: 6, calidad: 1, azar: Random(3), conEsqueleto: true);
      expect((s.resultado['repeticiones'] as List).length, 6, reason: e);
      expect(s.resultado['puntaje'] as int, greaterThanOrEqualTo(80), reason: e);
      expect(s.esqueleto, isNotNull);
    }
  });

  test('con calidad baja aparecen correcciones', () {
    for (final e in ejercicios) {
      var peor = 100;
      for (var semilla = 0; semilla < 4; semilla++) {
        final s = generarSerie(spec, e, repeticiones: 5, calidad: 0.2, azar: Random(semilla));
        peor = min(peor, s.resultado['puntaje'] as int);
      }
      // Al menos una corrección (una leve resta 5 puntos).
      expect(peor, lessThanOrEqualTo(95), reason: e);
    }
  });
}
