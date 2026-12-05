import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/plataforma/navegador.dart';
import 'package:medicina_app/plataforma/navegador_memoria.dart' hide navegador;
import 'package:medicina_app/servicios/voz_servicio.dart';

void main() {
  final memoria = navegador as NavegadorMemoria;
  setUp(memoria.frases.clear);

  test('la velocidad normal de los ajustes (0,5) es la normal del navegador (1)', () async {
    final voz = VozServicio();
    await voz.decir('Comienza', prioritario: true);
    await voz.cambiarVelocidad(0.4);
    await voz.decir('Lenta', prioritario: true);
    expect(memoria.frases, [('Comienza', 1.0, true), ('Lenta', 0.8, true)]);
  });

  test('una frase no prioritaria se omite si se habló hace poco; una prioritaria no', () async {
    final voz = VozServicio();
    await voz.decir('1', prioritario: true);
    await voz.decir('Aléjate un poco');
    await voz.decir('2', prioritario: true);
    expect([for (final f in memoria.frases) f.$1], ['1', '2']);
  });
}
