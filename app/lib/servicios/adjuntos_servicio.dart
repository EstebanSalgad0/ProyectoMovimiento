import 'dart:convert';

import '../modelos/esqueleto.dart';
import '../plataforma/navegador.dart';

/// Video elegido o grabado por el usuario (en la web, una URL `blob:`).
class VideoElegido {
  final String url;
  final String nombre;
  final int? tamano;
  const VideoElegido({required this.url, required this.nombre, this.tamano});
}

/// Datos asociados a una sesión que no van dentro del historial (para que
/// este siga siendo liviano): el esqueleto grabado y la copia del video.
abstract class AdjuntosServicio {
  Future<void> guardarEsqueleto(String sesionId, EsqueletoGrabado esqueleto);
  Future<EsqueletoGrabado?> leerEsqueleto(String sesionId);

  /// Copia el video al almacenamiento de la app y devuelve su referencia
  /// (se guarda en `Sesion.videoRuta`).
  Future<String?> guardarVideo(String sesionId, VideoElegido origen);

  /// URL reproducible de un video guardado, o null si ya no existe.
  Future<String?> urlVideo(String videoRuta);
  Future<void> eliminar(String sesionId, {String? videoRuta});
  Future<int> tamanoVideos();
  Future<void> borrarVideos();
}

/// Adjuntos en el almacenamiento del navegador (IndexedDB).
class AdjuntosNavegador implements AdjuntosServicio {
  static const _esqueletos = 'esqueleto/';
  static const _videos = 'video/';

  final Navegador _nav;
  AdjuntosNavegador(this._nav);

  @override
  Future<void> guardarEsqueleto(String sesionId, EsqueletoGrabado esqueleto) =>
      _nav.escribirTexto('$_esqueletos$sesionId', jsonEncode(esqueleto.toJson()));

  @override
  Future<EsqueletoGrabado?> leerEsqueleto(String sesionId) async {
    try {
      final texto = await _nav.leerTexto('$_esqueletos$sesionId');
      if (texto == null) return null;
      return EsqueletoGrabado.fromJson(jsonDecode(texto) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> guardarVideo(String sesionId, VideoElegido origen) async {
    try {
      final clave = '$_videos$sesionId';
      await _nav.guardarVideo(clave, origen.url);
      return clave;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> urlVideo(String videoRuta) async {
    if (!videoRuta.startsWith(_videos)) return null;
    try {
      return await _nav.urlVideo(videoRuta);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> eliminar(String sesionId, {String? videoRuta}) async {
    try {
      await _nav.borrar('$_esqueletos$sesionId');
      if (videoRuta != null && videoRuta.startsWith(_videos)) await _nav.borrar(videoRuta);
    } catch (_) {}
  }

  @override
  Future<int> tamanoVideos() => _nav.tamanoVideos(_videos);

  @override
  Future<void> borrarVideos() async {
    for (final k in await _nav.claves(_videos)) {
      await _nav.borrar(k);
    }
  }
}

/// Implementación en memoria (tests).
class AdjuntosMemoria implements AdjuntosServicio {
  final Map<String, EsqueletoGrabado> esqueletos = {};

  @override
  Future<void> guardarEsqueleto(String sesionId, EsqueletoGrabado esqueleto) async => esqueletos[sesionId] = esqueleto;

  @override
  Future<EsqueletoGrabado?> leerEsqueleto(String sesionId) async => esqueletos[sesionId];

  @override
  Future<String?> guardarVideo(String sesionId, VideoElegido origen) async => null;

  @override
  Future<String?> urlVideo(String videoRuta) async => null;

  @override
  Future<void> eliminar(String sesionId, {String? videoRuta}) async => esqueletos.remove(sesionId);

  @override
  Future<int> tamanoVideos() async => 0;

  @override
  Future<void> borrarVideos() async {}
}
