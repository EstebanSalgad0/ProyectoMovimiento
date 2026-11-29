import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/app.dart';
import 'package:medicina_app/estado/proveedores.dart';
import 'package:medicina_app/motor/puntos.dart';
import 'package:medicina_app/pantallas/analizando/analizando_pantalla.dart';
import 'package:medicina_app/plataforma/navegador.dart';
import 'package:medicina_app/plataforma/navegador_memoria.dart';
import 'package:medicina_app/rutas.dart';
import 'package:medicina_app/servicios/adjuntos_servicio.dart';
import 'package:medicina_app/servicios/evaluaciones_servicio.dart';
import 'package:medicina_app/servicios/historial_servicio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ayudantes.dart';

const _sesionIniciada = {'ajustes.bienvenida_vista': true, 'auth.sesion': 'usuario.prueba'};

const _video = VideoElegido(url: 'blob:video', nombre: 'video.mp4', tamano: 1000);

/// Navegador simulado: el "video" son los cuadros de un fixture compartido,
/// así se ejecuta el análisis real (servicio + motor) sin MediaPipe.
class _NavegadorFalso extends NavegadorMemoria {
  final String? fixture;
  final FalloVideo? error;
  _NavegadorFalso({this.fixture, this.error});

  @override
  Future<ResultadoVideo> analizarVideo(
    String url, {
    required double fps,
    required void Function(int tMs, CuadroDetectado? cuadro, Size tamano, double progreso) alCuadro,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (error != null) throw error!;
    final fx = jsonDecode(File('../compartido/fixtures/$fixture.json').readAsStringSync()) as Map<String, dynamic>;
    final cuadros = fx['fotogramas'] as List;
    const tamano = Size(720, 1280);
    for (var i = 0; i < cuadros.length; i++) {
      final m = cuadros[i] as Map<String, dynamic>;
      final f = Fotograma.desdeListas(m['t_ms'] as int, m['puntos'] as List?, m['mundo'] as List?);
      final imagen = f.imagen;
      alCuadro(f.tMs, imagen == null ? null : CuadroDetectado(imagen, f.mundo), tamano, (i + 1) / cuadros.length);
      if (i % 20 == 0) await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return ResultadoVideo(ancho: 720, alto: 1280, duracionMs: (cuadros.last as Map)['t_ms'] as int);
  }
}

Future<ProviderContainer> _montarConNavegador(
  WidgetTester tester,
  Navegador navegador, {
  AdjuntosMemoria? adjuntos,
}) async {
  SharedPreferences.setMockInitialValues(_sesionIniciada);
  final prefs = await SharedPreferences.getInstance();
  final contenedor = ProviderContainer(
    overrides: [
      preferenciasProvider.overrideWithValue(prefs),
      especificacionProvider.overrideWithValue(cargarEspecificacion()),
      historialServicioProvider.overrideWithValue(HistorialMemoria()),
      evaluacionesServicioProvider.overrideWithValue(EvaluacionesMemoria()),
      adjuntosServicioProvider.overrideWithValue(adjuntos ?? AdjuntosMemoria()),
      navegadorProvider.overrideWithValue(navegador),
    ],
  );
  addTearDown(contenedor.dispose);
  await tester.binding.setSurfaceSize(const Size(430, 932));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(UncontrolledProviderScope(container: contenedor, child: const MiApp()));
  await avanzar(tester);
  return contenedor;
}

void main() {
  testWidgets('bienvenida completa con "Siguiente"', (tester) async {
    await montarApp(tester);
    await tester.tap(find.text('Siguiente'));
    await avanzar(tester, 4);
    expect(find.textContaining('Correcciones'), findsOneWidget);
    await tester.tap(find.text('Siguiente'));
    await avanzar(tester, 4);
    expect(find.textContaining('Sigue tu progreso'), findsOneWidget);
    await tester.tap(find.text('Comenzar'));
    await avanzar(tester);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('progreso con datos: gráfico, correcciones frecuentes e historial', (tester) async {
    final spec = cargarEspecificacion();
    final ahora = DateTime.now();
    final sesiones = [
      sesionDePrueba(resultadoDeFixture(spec, 'sentadilla_lateral_correcta'), fecha: ahora, id: 'a'),
      sesionDePrueba(
        resultadoDeFixture(spec, 'sentadilla_lateral_poco_profunda'),
        fecha: ahora.subtract(const Duration(days: 1)),
        id: 'b',
      ),
      sesionDePrueba(
        resultadoDeFixture(spec, 'press_extension_incompleta'),
        fecha: ahora.subtract(const Duration(days: 3)),
        id: 'c',
      ),
    ];
    await montarApp(tester, preferencias: _sesionIniciada, sesiones: sesiones);
    await tester.tap(find.text('Progreso').last);
    await avanzar(tester);

    expect(find.text('Evolución del puntaje'), findsOneWidget);
    expect(find.text('Sesiones'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Sentadilla'));
    await avanzar(tester, 3);
    await tester.scrollUntilVisible(
      find.text('Correcciones más frecuentes'),
      300,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    expect(find.text('Profundidad insuficiente'), findsOneWidget);
  });

  testWidgets('preparación de video muestra opciones y consejos', (tester) async {
    final c = await montarApp(tester, preferencias: _sesionIniciada);
    c.read(routerProvider).push(Rutas.preparacionDe('zancada'));
    await avanzar(tester);
    expect(find.text('Zancada'), findsOneWidget);
    expect(find.text('Grabar'), findsOneWidget);
    expect(find.text('Galería'), findsOneWidget);
    expect(find.text('Elige un video para continuar'), findsOneWidget);
  });

  testWidgets('análisis de video que falla muestra el error y la ayuda', (tester) async {
    final c = await _montarConNavegador(
      tester,
      _NavegadorFalso(error: const FalloVideo('El video no tiene imagen o está vacío.')),
    );
    c
        .read(routerProvider)
        .push(
          Rutas.analizando,
          extra: const SolicitudAnalisis(video: _video, ejercicio: 'sentadilla'),
        );
    await avanzar(tester, 12);
    expect(find.text('No pudimos analizar el video'), findsOneWidget);
    expect(find.text('El video no tiene imagen o está vacío.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('análisis de video en el navegador guarda la sesión, el esqueleto y abre el resultado', (tester) async {
    final adjuntos = AdjuntosMemoria();
    final c = await _montarConNavegador(
      tester,
      _NavegadorFalso(fixture: 'press_extension_incompleta'),
      adjuntos: adjuntos,
    );
    c
        .read(routerProvider)
        .push(
          Rutas.analizando,
          extra: const SolicitudAnalisis(video: _video, ejercicio: 'press_hombros_sentado'),
        );
    await avanzar(tester, 3);
    expect(find.text('Preparando el detector'), findsOneWidget);
    await avanzar(tester, 20);
    expect(find.text('Tu resultado'), findsOneWidget);
    final sesiones = c.read(historialProvider).value!;
    expect(sesiones.length, 1);
    expect(sesiones.first.resultado.ejercicio, 'press_hombros_sentado');
    expect(sesiones.first.resultado.numeroRepeticiones, greaterThan(0));
    expect(
      adjuntos.esqueletos.containsKey(sesiones.first.id),
      isTrue,
      reason: 'el esqueleto se guarda para la revisión',
    );
  });
}
