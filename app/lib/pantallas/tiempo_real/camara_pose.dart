import 'package:flutter/widgets.dart';

import '../../motor/puntos.dart';
import '../../plataforma/navegador.dart';

enum EstadoCamara { iniciando, lista, sinPermiso, sinCamara, error }

/// Convierte coordenadas de la imagen (píxeles) a un lienzo con la misma
/// relación de aspecto que la imagen. Con la cámara frontal la vista previa se
/// muestra como un espejo, así que el esqueleto también se refleja.
Offset aLienzo(double x, double y, Size lienzo, Size tamanoImagen, bool espejo) {
  final px = x * lienzo.width / tamanoImagen.width;
  return Offset(espejo ? lienzo.width - px : px, y * lienzo.height / tamanoImagen.height);
}

/// Cámara + detección de pose con MediaPipe, en el navegador (no se envían
/// imágenes a ningún servidor). Se puede compartir entre varias series
/// (rutinas guiadas) sin volver a abrir la cámara.
class CamaraPose extends ChangeNotifier {
  final bool preferirFrontal;
  final ModeloPose modelo;
  final Navegador _navegador;

  /// Se llama con cada cuadro analizado (con o sin persona).
  void Function(Fotograma fotograma)? alFotograma;

  /// Con [ModeloPose.automatico], si el equipo analiza menos de estos cuadros
  /// por segundo de forma sostenida se pasa al modelo rápido: con muy pocos
  /// cuadros se pierden repeticiones aunque el modelo sea más preciso.
  static const cuadrosPorSegundoMinimo = 8.0;

  /// Segundos de medición antes de decidir.
  static const segundosMedicion = 4;

  /// El equipo ya resultó lento en esta visita: se parte con el modelo rápido.
  static bool _equipoLento = false;

  /// Solo para pruebas.
  @visibleForTesting
  static void reiniciarMedicion() => _equipoLento = false;

  CamaraPose({
    required this.preferirFrontal,
    this.modelo = ModeloPose.automatico,
    Navegador? fuente,
    @visibleForTesting this._relojMs,
  }) : _navegador = fuente ?? navegador;

  /// Reloj para las pruebas (por defecto, el tiempo real).
  final int Function()? _relojMs;

  CamaraNavegador? _camara;
  bool? _frontalActual;
  int _numCamaras = 0;
  bool _cerrado = false;
  int _apertura = 0;
  final Stopwatch _base = Stopwatch()..start();
  int _ultimoTMs = -1;
  int? _inicioMedicionMs;
  bool _cambiandoModelo = false;

  /// Cuándo quedó lista la cámara (para la telemetría de rendimiento).
  int? _listaDesdeMs;

  int _ahoraMs() => _relojMs?.call() ?? _base.elapsedMilliseconds;

  EstadoCamara estado = EstadoCamara.iniciando;
  String? mensajeError;
  List<Punto>? puntos;
  Size? tamanoImagen;

  /// "GPU" o "CPU", según dónde corre el detector.
  String? delegado;

  /// Brillo medio de la imagen (0–1), si el navegador lo pudo medir.
  double? luz;

  /// Modelo que se está usando (con automático, preciso o rápido).
  late ModeloPose modeloActivo = modelo == ModeloPose.automatico
      ? (_equipoLento ? ModeloPose.liviano : ModeloPose.preciso)
      : modelo;

  /// Verdadero si el modo automático pasó al modelo rápido en esta cámara.
  bool cambioAModeloRapido = false;

  /// Cuadros analizados por segundo (promedio móvil), útil para diagnosticar
  /// el rendimiento en cada equipo.
  double cuadrosPorSegundo = 0;

  bool get puedeCambiarCamara => _numCamaras > 1;
  bool get lista => estado == EstadoCamara.lista && _camara != null;

  /// La cámara está abierta y hay vista previa.
  bool get abierta => _camara != null;

  /// Vista previa: con la cámara frontal se ve como un espejo.
  bool get espejo => _camara?.espejo ?? preferirFrontal;

  /// Relación de aspecto (ancho/alto) de la imagen de la cámara.
  double get aspecto {
    final c = _camara;
    return c == null || c.alto == 0 ? 9 / 16 : c.ancho / c.alto;
  }

  /// Tamaño de la imagen de la cámara en píxeles.
  Size? get tamanoVista {
    final c = _camara;
    return c == null || c.alto == 0 ? null : Size(c.ancho.toDouble(), c.alto.toDouble());
  }

  Widget? vistaPrevia() => _camara?.vista();

  bool _completa = false;

  /// Ver la imagen completa (con franjas) en vez de recortada; se conserva al
  /// cambiar de cámara.
  void mostrarCompleta(bool completa) {
    _completa = completa;
    _camara?.mostrarCompleta(completa);
  }

  void _notificar() {
    if (!_cerrado) notifyListeners();
  }

  Future<void> iniciar() async {
    estado = EstadoCamara.iniciando;
    mensajeError = null;
    _notificar();
    if (!_navegador.soportaCamara) {
      _fallar(
        const FalloCamara(
          TipoFalloCamara.noSoportada,
          'Este navegador no permite usar la cámara. Abre la app con https:// en Chrome, Edge o Safari.',
        ),
      );
      return;
    }
    // El modelo y la cámara se preparan a la vez.
    final t0 = _ahoraMs();
    final modeloListo = _navegador.prepararModelo(modeloActivo);
    await _abrir(preferirFrontal);
    try {
      delegado = await modeloListo;
    } on FalloCamara catch (e) {
      await pausar();
      _fallar(e);
      return;
    }
    _navegador.registrarEvento('modelo_cargado', {
      'modelo': modeloActivo.name,
      'delegado': delegado,
      'ms': _ahoraMs() - t0,
      'automatico': modelo == ModeloPose.automatico,
      'motivo': 'inicio',
    });
    _listaDesdeMs = _ahoraMs();
    if (_cerrado) return;
    _numCamaras = await _navegador.contarCamaras();
    _notificar();
  }

  Future<void> _abrir(bool frontal) async {
    final apertura = ++_apertura;
    final anterior = _camara;
    _camara = null;
    _notificar();
    anterior?.cerrar();
    try {
      final c = await _navegador.abrirCamara(frontal: frontal);
      if (_cerrado || apertura != _apertura) {
        c.cerrar();
        return;
      }
      _camara = c;
      c.mostrarCompleta(_completa);
      _frontalActual = frontal;
      puntos = null;
      tamanoImagen = Size(c.ancho.toDouble(), c.alto.toDouble());
      c.iniciar(_alCuadro);
      estado = EstadoCamara.lista;
    } on FalloCamara catch (e) {
      _fallar(e);
      return;
    }
    _notificar();
  }

  void _fallar(FalloCamara e) {
    estado = switch (e.tipo) {
      TipoFalloCamara.sinPermiso => EstadoCamara.sinPermiso,
      TipoFalloCamara.sinCamara => EstadoCamara.sinCamara,
      TipoFalloCamara.noSoportada || TipoFalloCamara.otro => EstadoCamara.error,
    };
    mensajeError = e.mensaje;
    _navegador.registrarEvento('camara_fallo', {'tipo': e.tipo.name});
    _notificar();
  }

  Future<void> cambiarCamara() async {
    if (!puedeCambiarCamara) return;
    await _abrir(!(_frontalActual ?? preferirFrontal));
  }

  /// Libera la cámara (pestaña en segundo plano o al terminar).
  Future<void> pausar() async {
    _apertura++;
    final c = _camara;
    _camara = null;
    _notificar();
    c?.cerrar();
  }

  Future<void> reanudar() async {
    if (_cerrado || _camara != null || estado != EstadoCamara.lista) return;
    await _abrir(_frontalActual ?? preferirFrontal);
  }

  /// Modo automático: si tras unos segundos el equipo no alcanza
  /// [cuadrosPorSegundoMinimo], se cambia al modelo rápido.
  void _revisarRendimiento(int tMs) {
    if (modelo != ModeloPose.automatico || modeloActivo != ModeloPose.preciso || _cambiandoModelo) return;
    if (delegado == null) return; // el modelo aún se está cargando
    final inicio = _inicioMedicionMs ??= tMs;
    if (tMs - inicio < segundosMedicion * 1000) return;
    if (cuadrosPorSegundo >= cuadrosPorSegundoMinimo) {
      _inicioMedicionMs = tMs; // se sigue vigilando por si el equipo se pone lento
      return;
    }
    _cambiandoModelo = true;
    _equipoLento = true;
    debugPrint('Equipo lento (${cuadrosPorSegundo.toStringAsFixed(1)} cuadros/s): se usa el modelo rápido.');
    _navegador
        .prepararModelo(ModeloPose.liviano)
        .then((d) {
          delegado = d;
          modeloActivo = ModeloPose.liviano;
          cambioAModeloRapido = true;
          _navegador.registrarEvento('modelo_cargado', {
            'modelo': ModeloPose.liviano.name,
            'delegado': d,
            'automatico': true,
            'motivo': 'equipo_lento',
          });
          cuadrosPorSegundo = 0;
          _notificar();
        })
        .catchError((Object e) => debugPrint('No se pudo cambiar al modelo rápido: $e'))
        .whenComplete(() => _cambiandoModelo = false);
  }

  void _alCuadro(CuadroDetectado? cuadro, [double? luz]) {
    if (_cerrado) return;
    // Una medición fallida llega como null: el brillo pasa a ser desconocido
    // (no se conserva un "oscuro" anterior que ya no vale).
    this.luz = luz;
    var tMs = _ahoraMs();
    if (tMs <= _ultimoTMs) tMs = _ultimoTMs + 1;
    if (_ultimoTMs > 0) {
      final instantaneo = 1000 / (tMs - _ultimoTMs);
      cuadrosPorSegundo = cuadrosPorSegundo == 0 ? instantaneo : cuadrosPorSegundo * 0.9 + instantaneo * 0.1;
    }
    _ultimoTMs = tMs;
    _revisarRendimiento(tMs);
    final c = _camara;
    if (c != null) tamanoImagen = Size(c.ancho.toDouble(), c.alto.toDouble());

    final Fotograma fotograma;
    if (cuadro == null) {
      puntos = null;
      fotograma = Fotograma(tMs);
    } else {
      puntos = cuadro.imagen;
      fotograma = cuadro.fotograma(tMs);
    }
    try {
      alFotograma?.call(fotograma);
    } catch (e) {
      debugPrint('Error al procesar el cuadro: $e');
    }
    _notificar();
  }

  /// Puntos actuales en coordenadas de pantalla normalizadas (0–1), para
  /// grabar el esqueleto tal como lo vio la persona.
  Map<int, (Offset, double)>? puntosNormalizados(List<int> indices) {
    final p = puntos, t = tamanoImagen;
    if (p == null || t == null) return null;
    const lienzo = Size(1, 1);
    return {for (final i in indices) i: (aLienzo(p[i].x, p[i].y, lienzo, t, espejo), p[i].v)};
  }

  @override
  void dispose() {
    final desde = _listaDesdeMs;
    if (desde != null && cuadrosPorSegundo > 0) {
      _navegador.registrarEvento('rendimiento', {
        'modelo': modeloActivo.name,
        'delegado': delegado,
        'fps': (cuadrosPorSegundo * 10).round() / 10,
        'segundos': ((_ahoraMs() - desde) / 1000).round(),
      });
    }
    _cerrado = true;
    _apertura++;
    final c = _camara;
    _camara = null;
    c?.cerrar();
    super.dispose();
  }
}
