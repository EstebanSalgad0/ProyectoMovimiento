import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/estado/proveedores.dart';
import 'package:medicina_app/modelos/sesion.dart';
import 'package:medicina_app/plataforma/navegador_memoria.dart';
import 'package:medicina_app/servicios/telemetria_servicio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ayudantes.dart';

const _sesionIniciada = {'ajustes.bienvenida_vista': true, 'auth.sesion': 'usuario.prueba'};

void main() {
  test('cada navegador tiene un código al azar que se conserva', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final id = Telemetria(prefs, NavegadorMemoria()).instalacion;
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(Telemetria(prefs, NavegadorMemoria()).instalacion, id);
  });

  test('al abrir registra la apertura; desactivada no registra nada', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final nav = NavegadorMemoria();
    final t = Telemetria(prefs, nav)..iniciar();
    expect(nav.telemetria?.activa, isTrue);
    expect(nav.eventos.map((e) => e.$1), ['app_abierta']);

    await t.cambiarActiva(false);
    t.registrar('serie_terminada', {'ejercicio': 'sentadilla'});
    expect(nav.telemetria?.activa, isFalse);
    expect(nav.eventos, isEmpty);
    expect(Telemetria(prefs, nav).activa, isFalse, reason: 'la preferencia se guarda');
  });

  testWidgets('al guardar una serie se registra el resultado, sin datos de la persona', (tester) async {
    final nav = NavegadorMemoria();
    final c = await montarApp(tester, preferencias: _sesionIniciada, navegador: nav);
    final r = resultadoDeFixture(cargarEspecificacion(), 'sentadilla_lateral_poco_profunda');
    await c.read(historialProvider.notifier).registrar(r, OrigenSesion.tiempoReal);
    await avanzar(tester);

    final (tipo, datos) = nav.eventos.lastWhere((e) => e.$1 == 'serie_terminada');
    expect(tipo, 'serie_terminada');
    expect(datos['ejercicio'], 'sentadilla');
    expect(datos['origen'], 'tiempoReal');
    expect(datos['repeticiones'], r.repeticiones.length);
    expect(datos['puntaje'], r.puntaje);
    expect(datos['codigos'], contains('SQ_PROFUNDIDAD'));
    final texto = '$datos';
    expect(texto, isNot(contains('usuario.prueba')));
    expect(datos.keys, isNot(contains('usuario')));
  });

  testWidgets('se puede desactivar en Cuenta → Datos y privacidad', (tester) async {
    final nav = NavegadorMemoria();
    final c = await montarApp(tester, preferencias: _sesionIniciada, navegador: nav);
    await tester.tap(find.text('Cuenta').last);
    await avanzar(tester);
    final lista = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.scrollUntilVisible(find.text('Datos y privacidad'), 300, scrollable: lista);
    await tester.tap(find.text('Datos y privacidad'));
    await avanzar(tester);
    final interruptor = find.widgetWithText(SwitchListTile, 'Compartir estadísticas anónimas');
    await tester.ensureVisible(interruptor);
    await avanzar(tester);
    expect(tester.widget<SwitchListTile>(interruptor).value, isTrue);

    await tester.tap(interruptor);
    await avanzar(tester);
    expect(c.read(ajustesProvider).estadisticasAnonimas, isFalse);
    expect(nav.telemetria?.activa, isFalse);
  });
}
