import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/demo/datos_demo.dart';
import 'package:medicina_app/modelos/logros.dart';
import 'package:medicina_app/servicios/adjuntos_servicio.dart';
import 'package:medicina_app/servicios/evaluaciones_servicio.dart';
import 'package:medicina_app/servicios/historial_servicio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ayudantes.dart';

void main() {
  final spec = cargarEspecificacion();
  final ahora = DateTime(2026, 10, 18, 12);

  test('las cuentas demo tienen historial, racha, evaluaciones y revisiones', () {
    for (final c in cuentasDemo) {
      final d = generarDatosDemo(spec, c.usuario, ahora: ahora);
      // El historial debe seguir siendo liviano para el teléfono.
      expect(utf8.encode(jsonEncode([for (final s in d.sesiones) s.toJson()])).length, lessThan(2 * 1024 * 1024));
      expect(d.sesiones, isNotEmpty);
      expect(d.evaluaciones, isNotEmpty);
      expect(d.esqueletos, isNotEmpty);
      expect(d.sesiones.every((s) => !s.fecha.isAfter(ahora)), isTrue);
      expect(d.sesiones.every((s) => s.resultado.numeroRepeticiones > 0), isTrue, reason: c.usuario);
      expect(rachaDias(d.sesiones.map((s) => s.fecha), hoy: ahora), greaterThanOrEqualTo(2));
      expect(d.sesiones.where((s) => s.tieneEsqueleto).length, d.esqueletos.length);
    }
  });

  test('la técnica de María mejora con el tiempo', () {
    final d = generarDatosDemo(spec, 'maria.demo', ahora: ahora);
    final orden = [...d.sesiones]..sort((a, b) => a.fecha.compareTo(b.fecha));
    double promedio(Iterable<int> v) => v.reduce((a, b) => a + b) / v.length;
    final tercio = orden.length ~/ 3;
    final inicio = promedio(orden.take(tercio).map((s) => s.puntaje));
    final fin = promedio(orden.skip(orden.length - tercio).map((s) => s.puntaje));
    expect(fin, greaterThan(inicio));
  });

  test('sembrar guarda sesiones, rutinas, objetivos y marca la cuenta', () async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final historial = HistorialMemoria();
    final evaluaciones = EvaluacionesMemoria();
    final adjuntos = AdjuntosMemoria();
    await sembrarDatosDemo(
      usuario: 'maria.demo',
      spec: spec,
      prefs: prefs,
      historial: historial,
      evaluaciones: evaluaciones,
      adjuntos: adjuntos,
      enOtroIsolate: false,
    );
    expect(await historial.obtener('maria.demo'), isNotEmpty);
    expect(await evaluaciones.obtener('maria.demo'), isNotEmpty);
    expect(adjuntos.esqueletos, isNotEmpty);
    expect(prefs.getString('rutinas.maria.demo'), contains('Rodilla post operatoria'));
    expect(prefs.getString('objetivos.maria.demo'), contains('SQ_PROFUNDIDAD'));
    expect(prefs.getBool(claveSembrado('maria.demo')), isTrue);
    expect(demoPendiente(prefs, 'maria.demo'), isFalse);
    expect(demoPendiente(prefs, 'maria.demo', ahora: DateTime.now().add(const Duration(days: 4))), isTrue);
    expect(demoPendiente(prefs, 'ana.perez'), isFalse); // las cuentas normales nunca se tocan
  });
}
