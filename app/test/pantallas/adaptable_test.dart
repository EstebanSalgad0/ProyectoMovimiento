// Diseño adaptable: la app se reorganiza según el tamaño de la pantalla.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/core/widgets/panel_marca.dart';

import '../ayudantes.dart';

const _sesionIniciada = {'ajustes.bienvenida_vista': true, 'auth.sesion': 'usuario.prueba'};

Future<void> _enPantalla(WidgetTester tester, Size tamano, {Map<String, Object> preferencias = _sesionIniciada}) async {
  await montarApp(tester, preferencias: preferencias);
  tamanoPantalla(tester, tamano);
  await avanzar(tester, 4);
}

void main() {
  testWidgets('teléfono: barra de navegación abajo', (tester) async {
    await _enPantalla(tester, const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('tablet: barra lateral compacta', (tester) async {
    await _enPantalla(tester, const Size(820, 1180));
    expect(find.byType(NavigationBar), findsNothing);
    final barra = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(barra.extended, isFalse);
  });

  testWidgets('computador: barra lateral con nombres y contenido a todo el ancho', (tester) async {
    await _enPantalla(tester, const Size(1366, 768));
    final barra = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(barra.extended, isTrue);
    // Ya no se encierra en un marco de teléfono: el inicio usa el ancho disponible.
    final inicio = tester.getRect(find.text('Entrenar en vivo'));
    expect(inicio.left, greaterThan(232));
    expect(tester.takeException(), isNull);

    // La barra lateral cambia de sección.
    await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Progreso')));
    await avanzar(tester);
    expect(find.text('Tu evolución y las correcciones más frecuentes.'), findsOneWidget);
  });

  testWidgets('computador: el inicio de sesión muestra la marca al costado', (tester) async {
    await _enPantalla(tester, const Size(1366, 768), preferencias: const {'ajustes.bienvenida_vista': true});
    expect(find.byType(PanelMarca), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('teléfono: el inicio de sesión sin el panel de marca', (tester) async {
    await _enPantalla(tester, const Size(390, 844), preferencias: const {'ajustes.bienvenida_vista': true});
    expect(find.byType(PanelMarca), findsNothing);
    expect(find.text('Iniciar sesión'), findsWidgets);
  });

  testWidgets('computador: la bienvenida pone la ilustración y el texto lado a lado', (tester) async {
    await _enPantalla(tester, const Size(1366, 768), preferencias: const {});
    final titulo = tester.getRect(find.textContaining('analizado con IA'));
    expect(titulo.left, greaterThan(683), reason: 'el texto va en la mitad derecha');
    expect(tester.takeException(), isNull);
  });
}
