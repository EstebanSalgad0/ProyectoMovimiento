import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'navegador.dart';

/// Versión sin navegador (pruebas en la VM de Dart): sin cámara ni detector,
/// y almacenamiento en memoria.
class NavegadorMemoria implements Navegador {
  final Map<String, String> textos = {};
  final Map<String, int> videos = {};

  /// Archivos entregados (para verificarlos en las pruebas).
  final List<(String, Uint8List)> entregados = [];

  /// Frases dichas: texto, velocidad y si interrumpen (para las pruebas).
  final List<(String, double, bool)> frases = [];

  @override
  bool get soportaCamara => false;

  @override
  Future<String> prepararModelo(ModeloPose modelo) async => 'CPU';

  @override
  Future<int> contarCamaras() async => 0;

  @override
  Future<CamaraNavegador> abrirCamara({required bool frontal}) async =>
      throw const FalloCamara(TipoFalloCamara.noSoportada, 'Sin cámara en este entorno.');

  @override
  Future<ResultadoVideo> analizarVideo(
    String url, {
    required double fps,
    required void Function(int tMs, CuadroDetectado? cuadro, Size tamano, double progreso) alCuadro,
  }) async => throw const FalloVideo('El análisis de video solo funciona en el navegador.');

  @override
  void cancelarVideo() {}

  @override
  void hablar(String texto, {required double velocidad, required bool prioritario}) =>
      frases.add((texto, velocidad, prioritario));

  @override
  void callarVoz() {}

  @override
  Future<String?> leerTexto(String clave) async => textos[clave];

  @override
  Future<void> escribirTexto(String clave, String valor) async => textos[clave] = valor;

  @override
  Future<void> borrar(String clave) async {
    textos.remove(clave);
    videos.remove(clave);
  }

  @override
  Future<List<String>> claves(String prefijo) async => [
    for (final k in {...textos.keys, ...videos.keys})
      if (k.startsWith(prefijo)) k,
  ];

  @override
  Future<int> guardarVideo(String clave, String url) async => videos[clave] = 0;

  @override
  Future<String?> urlVideo(String clave) async => null;

  @override
  Future<int> tamanoVideos(String prefijo) async =>
      videos.entries.where((e) => e.key.startsWith(prefijo)).fold<int>(0, (t, e) => t + e.value);

  @override
  Future<void> persistir() async {}

  @override
  Future<void> entregarArchivo(String nombre, Uint8List bytes, {required String tipo, required String titulo}) async =>
      entregados.add((nombre, bytes));

  /// Telemetría: configuración vigente y eventos registrados (para las pruebas).
  ({bool activa, String instalacion, String version})? telemetria;
  final List<(String, Map<String, Object?>)> eventos = [];

  @override
  void configurarTelemetria({required bool activa, required String instalacion, required String version}) {
    telemetria = (activa: activa, instalacion: instalacion, version: version);
    if (!activa) eventos.clear();
  }

  @override
  void registrarEvento(String tipo, [Map<String, Object?> datos = const {}]) {
    if (telemetria?.activa == false) return;
    eventos.add((tipo, datos));
  }
}

final Navegador navegador = NavegadorMemoria();
