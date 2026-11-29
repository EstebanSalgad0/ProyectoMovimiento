import 'dart:ui';

import '../modelos/esqueleto.dart';
import '../modelos/resultado_analisis.dart';
import '../motor/analizador.dart';
import '../motor/especificacion.dart';
import '../motor/puntos.dart';
import '../plataforma/navegador.dart';
import 'adjuntos_servicio.dart';

class ResultadoVideoAnalizado {
  final ResultadoAnalisis resultado;
  final EsqueletoGrabado? esqueleto;
  const ResultadoVideoAnalizado(this.resultado, this.esqueleto);
}

/// Analiza un video en el propio navegador: MediaPipe detecta la pose cuadro a
/// cuadro y el motor de la app (el mismo del tiempo real, con las mismas reglas
/// que el servidor) cuenta y evalúa las repeticiones. El video no sale del
/// dispositivo.
class AnalisisVideoServicio {
  final Navegador _nav;
  final ModeloPose modelo;

  AnalisisVideoServicio(this._nav, {required this.modelo});

  /// [spec] debe traer los objetivos personales ya aplicados. [alProgreso]
  /// informa el avance entre 0 y 1. Devuelve null si se canceló.
  Future<ResultadoVideoAnalizado?> analizar(
    VideoElegido video,
    String ejercicio, {
    required Especificacion spec,
    void Function(double progreso)? alProgreso,
  }) async {
    await _nav.prepararModelo(modelo);
    final analizador = Analizador(spec, ejercicio);
    final grabador = GrabadorEsqueleto();
    final fps = spec.globales.fpsAnalisis <= 0 ? 12.0 : spec.globales.fpsAnalisis;
    var hayPersona = false;

    final r = await _nav.analizarVideo(
      video.url,
      fps: fps,
      alCuadro: (tMs, cuadro, tamano, progreso) {
        analizador.procesar(cuadro?.fotograma(tMs) ?? Fotograma(tMs));
        if (cuadro != null) hayPersona = true;
        grabador.agregar(tMs, cuadro == null ? null : normalizar(cuadro.imagen, tamano));
        alProgreso?.call(progreso);
      },
    );
    if (r.cancelado) return null;
    if (!hayPersona) {
      throw const FalloVideo(
        'No encontramos a una persona en el video. Graba de modo que se vea todo el cuerpo y con buena luz.',
      );
    }
    grabador.aspecto = r.alto == 0 ? 0.5625 : r.ancho / r.alto;
    return ResultadoVideoAnalizado(ResultadoAnalisis.fromJson(analizador.resultado()), grabador.resultado());
  }

  void cancelar() => _nav.cancelarVideo();

  /// Puntos del esqueleto en coordenadas 0–1 de la imagen (sin espejo: así se
  /// ve el video al revisarlo).
  static Map<int, (Offset, double)> normalizar(List<Punto> puntos, Size tamano) => {
    for (final i in indicesEsqueleto) i: (Offset(puntos[i].x / tamano.width, puntos[i].y / tamano.height), puntos[i].v),
  };
}
