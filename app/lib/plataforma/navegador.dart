import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../motor/puntos.dart';
import 'navegador_memoria.dart' if (dart.library.js_interop) 'navegador_web.dart' as impl;

/// Modelo de detección de pose (MediaPipe Pose Landmarker).
enum ModeloPose {
  /// Usa el preciso y pasa al rápido solo si el equipo no alcanza a analizar
  /// suficientes cuadros por segundo (ver [CamaraPose]).
  automatico(null, 'Automático', 'Usa el modelo preciso y cambia al rápido solo si tu equipo va lento'),

  /// Más preciso (el mismo que usa el servidor).
  preciso('full', 'Preciso', 'Detecta mejor brazos, piernas y giros, pero pide más al equipo'),

  /// Más rápido; para equipos modestos (menos preciso).
  liviano('lite', 'Rápido', 'Para equipos o teléfonos antiguos; es menos preciso');

  final String? _archivo;
  final String etiqueta;
  final String detalle;
  const ModeloPose(this._archivo, this.etiqueta, this.detalle);

  /// Archivo del modelo (`pose_landmarker_<archivo>.task`).
  String get archivo => _archivo ?? 'full';

  static ModeloPose desde(String? nombre) =>
      values.firstWhere((m) => m.name == nombre, orElse: () => ModeloPose.automatico);
}

/// Pose detectada en un cuadro: 33 puntos en píxeles y, si existen, en metros.
class CuadroDetectado {
  final List<Punto> imagen;
  final List<Punto>? mundo;
  const CuadroDetectado(this.imagen, this.mundo);

  /// Convierte el formato del puente JS (7 valores por punto).
  factory CuadroDetectado.desdeValores(List<double> v) {
    final imagen = List<Punto>.generate(numPuntos, (i) {
      final o = i * 7;
      return Punto(v[o], v[o + 1], v[o + 2], v[o + 3]);
    });
    final hayMundo = !v[4].isNaN;
    final mundo = hayMundo
        ? List<Punto>.generate(numPuntos, (i) {
            final o = i * 7;
            return Punto(v[o + 4], v[o + 5], v[o + 6]);
          })
        : null;
    return CuadroDetectado(imagen, mundo);
  }

  Fotograma fotograma(int tMs) => Fotograma(tMs, imagen: imagen, mundo: mundo);
}

enum TipoFalloCamara { sinPermiso, sinCamara, noSoportada, otro }

class FalloCamara implements Exception {
  final TipoFalloCamara tipo;
  final String mensaje;
  const FalloCamara(this.tipo, this.mensaje);

  /// Traduce el nombre del error del navegador (DOMException).
  factory FalloCamara.desdeNavegador(String nombre, String mensaje) => FalloCamara(switch (nombre) {
    'NotAllowedError' || 'SecurityError' || 'PermissionDeniedError' => TipoFalloCamara.sinPermiso,
    'NotFoundError' || 'OverconstrainedError' || 'DevicesNotFoundError' => TipoFalloCamara.sinCamara,
    'NotSupportedError' || 'TypeError' => TipoFalloCamara.noSoportada,
    _ => TipoFalloCamara.otro,
  }, mensaje);

  @override
  String toString() => mensaje;
}

class FalloVideo implements Exception {
  final String mensaje;
  const FalloVideo(this.mensaje);
  @override
  String toString() => mensaje;
}

/// Cámara abierta en el navegador.
abstract class CamaraNavegador {
  int get ancho;
  int get alto;

  /// Cámara frontal: la vista previa se muestra como un espejo.
  bool get espejo;

  /// Vista previa (elemento de video del navegador).
  Widget vista();

  /// Mostrar la imagen completa (con franjas) en vez de recortarla para llenar
  /// la vista.
  void mostrarCompleta(bool completa);

  /// Empieza a analizar cada cuadro nuevo. [luz]: brillo medio de la imagen
  /// (0–1), o null si no se pudo medir.
  void iniciar(void Function(CuadroDetectado? cuadro, double? luz) alCuadro);
  void cerrar();
}

class ResultadoVideo {
  final int ancho;
  final int alto;
  final int duracionMs;
  final bool cancelado;
  const ResultadoVideo({required this.ancho, required this.alto, required this.duracionMs, this.cancelado = false});
}

/// Capacidades del navegador que usa la app: cámara, detección de pose,
/// almacenamiento (IndexedDB) y entrega de archivos.
abstract class Navegador {
  bool get soportaCamara;

  /// Carga el modelo (una vez). Devuelve "GPU" o "CPU".
  Future<String> prepararModelo(ModeloPose modelo);
  Future<int> contarCamaras();
  Future<CamaraNavegador> abrirCamara({required bool frontal});

  /// Recorre un video (URL del navegador) y entrega la pose de cada cuadro.
  Future<ResultadoVideo> analizarVideo(
    String url, {
    required double fps,
    required void Function(int tMs, CuadroDetectado? cuadro, Size tamano, double progreso) alCuadro,
  });
  void cancelarVideo();

  /// Dice [texto] en español. [velocidad]: 1 = normal. Si no es [prioritario] y
  /// se está hablando, se omite; si lo es, interrumpe.
  void hablar(String texto, {required double velocidad, required bool prioritario});
  void callarVoz();

  // Almacenamiento
  Future<String?> leerTexto(String clave);
  Future<void> escribirTexto(String clave, String valor);
  Future<void> borrar(String clave);
  Future<List<String>> claves(String prefijo);

  /// Copia el video [url] al almacenamiento con [clave]. Devuelve su tamaño.
  Future<int> guardarVideo(String clave, String url);

  /// URL reproducible del video guardado, o null.
  Future<String?> urlVideo(String clave);
  Future<int> tamanoVideos(String prefijo);

  /// Pide que el navegador no borre los datos de la app por falta de espacio.
  Future<void> persistir();

  /// Descarga o comparte un archivo generado por la app.
  Future<void> entregarArchivo(String nombre, Uint8List bytes, {required String tipo, required String titulo});

  // Telemetría anónima (ver docs/TRAZABILIDAD.md)
  /// Activa o desactiva el envío de eventos. [instalacion]: identificador al
  /// azar de este navegador (no de la persona).
  void configurarTelemetria({required bool activa, required String instalacion, required String version});

  /// Registra un evento anónimo; se envía en lotes. Sin efecto si el envío
  /// está desactivado o fuera del sitio publicado.
  void registrarEvento(String tipo, [Map<String, Object?> datos = const {}]);
}

/// Implementación según la plataforma: navegador real en la web, memoria en
/// las pruebas.
Navegador get navegador => impl.navegador;
