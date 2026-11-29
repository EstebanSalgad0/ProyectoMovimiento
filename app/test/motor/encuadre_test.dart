import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/motor/encuadre.dart';
import 'package:medicina_app/motor/especificacion.dart';
import 'package:medicina_app/motor/puntos.dart';

import '../ayudantes.dart';

// Los escenarios compartidos están en un cuadro de 720 × 1280 px.
const _ancho = 720.0, _alto = 1280.0;

Fotograma _cuadro(String fixture, [int indice = 10]) {
  final fx = jsonDecode(File('../compartido/fixtures/$fixture.json').readAsStringSync()) as Map<String, dynamic>;
  final f = (fx['fotogramas'] as List)[indice] as Map<String, dynamic>;
  final puntos = (f['puntos'] as List).map((p) => p ?? [0.0, 0.0, 0.0, 0.0]).toList();
  return Fotograma.desdeListas(f['t_ms'] as int, puntos, f['mundo'] as List?);
}

/// Mismo cuadro con los puntos transformados.
Fotograma _transformar(Fotograma f, Punto Function(int i, Punto p) t) =>
    Fotograma(f.tMs, imagen: [for (var i = 0; i < numPuntos; i++) t(i, f.imagen![i])], mundo: f.mundo);

void main() {
  final spec = cargarEspecificacion();
  final sentadilla = spec.ejercicio('sentadilla');
  final curl = spec.ejercicio('curl_biceps_sentado');

  List<TipoConsejo> evaluar(Fotograma f, EjercicioSpec e, {double? luz}) => [
    for (final c in evaluarEncuadre(
      fotograma: f,
      ancho: _ancho,
      alto: _alto,
      ejercicio: e,
      globales: spec.globales,
      luz: luz,
    ))
      c.tipo,
  ];

  test('bien encuadrado (sentadilla de costado, curl de frente): sin consejos', () {
    expect(evaluar(_cuadro('sentadilla_lateral_correcta'), sentadilla), isEmpty);
    expect(evaluar(_cuadro('curl_frontal_correcto'), curl), isEmpty);
  });

  test('sin persona: lo primero es ponerse frente a la cámara (y bloquea)', () {
    final c = evaluarEncuadre(
      fotograma: const Fotograma(0),
      ancho: _ancho,
      alto: _alto,
      ejercicio: sentadilla,
      globales: spec.globales,
    );
    expect(c.single.tipo, TipoConsejo.sinPersona);
    expect(c.single.bloquea, isTrue);
  });

  test('sentadilla de frente: recomienda girarse de costado (sin bloquear)', () {
    final c = evaluarEncuadre(
      fotograma: _cuadro('sentadilla_frontal_valgo'),
      ancho: _ancho,
      alto: _alto,
      ejercicio: sentadilla,
      globales: spec.globales,
    );
    expect(c.map((x) => x.tipo), [TipoConsejo.girarDeCostado]);
    expect(c.single.bloquea, isFalse);
  });

  test('curl de costado: recomienda ponerse de frente', () {
    expect(evaluar(_cuadro('sentadilla_lateral_correcta'), curl), contains(TipoConsejo.ponerseDeFrente));
  });

  test('sentada y bien encuadrada no se considera lejos (ocupa menos alto que de pie)', () {
    expect(evaluar(_cuadro('sentarse_pararse_correcto'), spec.ejercicio('sentarse_pararse')), isEmpty);
  });

  test('persona muy chica en la imagen: acércate', () {
    final lejos = _transformar(
      _cuadro('sentadilla_lateral_correcta'),
      (_, p) => Punto(360 + (p.x - 360) * 0.5, 640 + (p.y - 640) * 0.5, p.z * 0.5, p.v),
    );
    expect(evaluar(lejos, sentadilla), [TipoConsejo.muyLejos]);
  });

  test('tobillos fuera de la imagen por abajo: se cortan las piernas', () {
    const tobillosYPies = {27, 28, 29, 30, 31, 32};
    final cortado = _transformar(
      _cuadro('sentadilla_lateral_correcta'),
      (i, p) => tobillosYPies.contains(i) ? Punto(p.x, _alto + 60, p.z, 0) : p,
    );
    final c = evaluarEncuadre(
      fotograma: cortado,
      ancho: _ancho,
      alto: _alto,
      ejercicio: sentadilla,
      globales: spec.globales,
    );
    expect(c.first.tipo, TipoConsejo.cortadoAbajo);
    expect(c.first.titulo, 'Se te cortan las piernas');
    expect(c.first.bloquea, isTrue);
  });

  test('tobillos visibles pero ya fuera de la imagen (dentro del margen del navegador): cortado', () {
    const tobillosYPies = {27, 28, 29, 30, 31, 32};
    final fuera = _transformar(
      _cuadro('sentadilla_lateral_correcta'),
      (i, p) => tobillosYPies.contains(i) ? Punto(p.x, _alto * 1.03, p.z, 0.99) : p,
    );
    final c = evaluar(fuera, sentadilla);
    expect(c.first, TipoConsejo.cortadoAbajo);
    expect(c, isNot(contains(TipoConsejo.muyLejos)));
  });

  test('de costado, el lado lejano tapado no cuenta como poca claridad', () {
    // Lado izquierdo (índices impares 11, 13, 15, 23, 25, 27…) bien visible; el derecho, tapado.
    final deCostado = _transformar(
      _cuadro('sentadilla_lateral_correcta'),
      (i, p) => i >= 11 && i.isEven ? Punto(p.x, p.y, p.z, 0) : Punto(p.x, p.y, p.z, 0.95),
    );
    expect(evaluar(deCostado, sentadilla), isNot(contains(TipoConsejo.pocaClaridad)));
  });

  test('persona al borde de la imagen: muévete al centro', () {
    final aUnLado = _transformar(_cuadro('sentadilla_lateral_correcta'), (_, p) => Punto(p.x + 290, p.y, p.z, p.v));
    expect(evaluar(aUnLado, sentadilla), contains(TipoConsejo.descentrado));
  });

  test('imagen oscura o puntos poco claros', () {
    expect(evaluar(_cuadro('sentadilla_lateral_correcta'), sentadilla, luz: 0.1), [TipoConsejo.pocaLuz]);
    final borroso = _transformar(_cuadro('sentadilla_lateral_correcta'), (_, p) => Punto(p.x, p.y, p.z, p.v * 0.6));
    expect(evaluar(borroso, sentadilla), [TipoConsejo.pocaClaridad]);
  });

  group('GuiaEncuadre', () {
    const lejos = ConsejoEncuadre(TipoConsejo.muyLejos, 'Estás muy lejos', '', '');
    const costado = ConsejoEncuadre(TipoConsejo.girarDeCostado, 'Gírate de costado', '', '');

    test('no muestra nada hasta tener algunos cuadros y no parpadea', () {
      final g = GuiaEncuadre();
      for (var i = 0; i < 3; i++) {
        g.agregar([lejos]);
      }
      expect(g.consejo, isNull, reason: 'pocos cuadros');
      g.agregar([lejos]);
      expect(g.consejo?.tipo, TipoConsejo.muyLejos);
      // Un cuadro suelto distinto no cambia el mensaje.
      g.agregar(const []);
      expect(g.consejo?.tipo, TipoConsejo.muyLejos);
    });

    test('muestra el más importante que se mantiene, y se va cuando se corrige', () {
      final g = GuiaEncuadre(ventana: 8);
      for (var i = 0; i < 8; i++) {
        g.agregar(const [lejos, costado]);
      }
      expect(g.consejo?.tipo, TipoConsejo.muyLejos);
      for (var i = 0; i < 8; i++) {
        g.agregar(const [costado]);
      }
      expect(g.consejo?.tipo, TipoConsejo.girarDeCostado);
      for (var i = 0; i < 8; i++) {
        g.agregar(const []);
      }
      expect(g.consejo, isNull);
    });
  });
}
