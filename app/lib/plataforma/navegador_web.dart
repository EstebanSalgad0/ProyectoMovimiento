import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'navegador.dart';

// Funciones definidas en web/plataforma.js.
@JS('poseWeb')
external _PoseJs get _pose;

@JS('almacenWeb')
external _AlmacenJs get _almacen;

@JS('vozWeb')
external _VozJs get _voz;

@JS('archivosWeb')
external _ArchivosJs get _archivos;

@JS('telemetriaWeb')
external _TelemetriaJs get _telemetria;

extension type _PoseJs._(JSObject _) implements JSObject {
  external bool soportaCamara();
  external JSPromise<JSNumber> contarCamaras();
  external JSPromise<_ResultadoJs> prepararModelo(String modelo);
  external JSPromise<_CamaraJs> abrirCamara(bool frontal);
  external void cerrarCamara(_CamaraJs camara);
  external int iniciarBucle(web.HTMLVideoElement video, JSFunction alCuadro);
  external void detenerBucle(int id);
  external JSPromise<_ResultadoJs> analizarVideo(String url, double fps, JSFunction alCuadro);
  external void cancelarVideo();
}

/// Respuesta genérica: { error, mensaje } si algo falló.
extension type _ResultadoJs._(JSObject _) implements JSObject {
  external String? get error;
  external String? get mensaje;
  external String? get delegado;
  external int? get ancho;
  external int? get alto;
  external int? get duracionMs;
  external bool? get cancelado;
}

extension type _CamaraJs._(JSObject _) implements _ResultadoJs {
  external web.HTMLVideoElement get video;
  external bool get frontal;
}

extension type _AlmacenJs._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> leer(String clave);
  external JSPromise<JSAny?> escribir(String clave, JSAny valor);
  external JSPromise<JSAny?> borrar(String clave);
  external JSPromise<JSArray<JSString>> claves(String prefijo);
  external JSPromise<JSNumber> guardarVideo(String clave, String url);
  external JSPromise<JSString?> urlVideo(String clave);
  external JSPromise<JSNumber> tamanoVideos(String prefijo);
  external JSPromise<JSAny?> persistir();
}

extension type _VozJs._(JSObject _) implements JSObject {
  external void hablar(String texto, double velocidad, bool prioritario);
  external void callar();
}

extension type _ArchivosJs._(JSObject _) implements JSObject {
  external JSPromise<JSString> entregar(String nombre, JSUint8Array bytes, String tipo, String titulo);
}

extension type _TelemetriaJs._(JSObject _) implements JSObject {
  external void configurar(bool activa, String instalacion, String version);
  external void registrar(String tipo, String datosJson);
}

CuadroDetectado? _cuadro(JSFloat32Array? datos) {
  if (datos == null) return null;
  return CuadroDetectado.desdeValores(datos.toDart);
}

class _CamaraWeb implements CamaraNavegador {
  static int _contador = 0;

  final _CamaraJs _js;
  final String _tipoVista;
  final web.HTMLDivElement _contenedor;
  int? _bucle;

  _CamaraWeb._(this._js, this._tipoVista, this._contenedor);

  factory _CamaraWeb(_CamaraJs js) {
    final tipo = 'camara-pose-${_contador++}';
    final contenedor = web.document.createElement('div') as web.HTMLDivElement;
    contenedor.style
      ..width = '100%'
      ..height = '100%'
      ..overflow = 'hidden'
      ..backgroundColor = 'black';
    contenedor.append(js.video);
    ui_web.platformViewRegistry.registerViewFactory(tipo, (int _) => contenedor);
    return _CamaraWeb._(js, tipo, contenedor);
  }

  @override
  int get ancho => _js.ancho ?? 0;

  @override
  int get alto => _js.alto ?? 0;

  @override
  bool get espejo => _js.frontal;

  @override
  Widget vista() => HtmlElementView(viewType: _tipoVista);

  @override
  void mostrarCompleta(bool completa) {
    final ajuste = completa ? 'contain' : 'cover';
    if (_js.video.style.objectFit != ajuste) _js.video.style.objectFit = ajuste;
  }

  @override
  void iniciar(void Function(CuadroDetectado? cuadro, double? luz) alCuadro) {
    final anterior = _bucle;
    if (anterior != null) _pose.detenerBucle(anterior);
    _bucle = _pose.iniciarBucle(
      _js.video,
      ((JSFloat32Array? datos, int ancho, int alto, double luz) => alCuadro(_cuadro(datos), luz < 0 ? null : luz)).toJS,
    );
  }

  @override
  void cerrar() {
    final b = _bucle;
    if (b != null) _pose.detenerBucle(b);
    _bucle = null;
    _pose.cerrarCamara(_js);
    _contenedor.remove();
  }
}

class NavegadorWeb implements Navegador {
  @override
  bool get soportaCamara => _pose.soportaCamara();

  @override
  Future<String> prepararModelo(ModeloPose modelo) async {
    final r = await _pose.prepararModelo(modelo.archivo).toDart;
    final error = r.error;
    if (error != null) throw FalloCamara(TipoFalloCamara.otro, 'No se pudo cargar el detector: ${r.mensaje ?? error}');
    return r.delegado ?? 'CPU';
  }

  @override
  Future<int> contarCamaras() async => (await _pose.contarCamaras().toDart).toDartInt;

  @override
  Future<CamaraNavegador> abrirCamara({required bool frontal}) async {
    final r = await _pose.abrirCamara(frontal).toDart;
    final error = r.error;
    if (error != null) throw FalloCamara.desdeNavegador(error, r.mensaje ?? error);
    return _CamaraWeb(r);
  }

  @override
  Future<ResultadoVideo> analizarVideo(
    String url, {
    required double fps,
    required void Function(int tMs, CuadroDetectado? cuadro, Size tamano, double progreso) alCuadro,
  }) async {
    final r = await _pose
        .analizarVideo(
          url,
          fps,
          ((int tMs, JSFloat32Array? datos, int ancho, int alto, double progreso) => alCuadro(
            tMs,
            _cuadro(datos),
            Size(ancho.toDouble(), alto.toDouble()),
            progreso,
          )).toJS,
        )
        .toDart;
    final error = r.error;
    if (error != null) throw FalloVideo(r.mensaje ?? error);
    return ResultadoVideo(
      ancho: r.ancho ?? 0,
      alto: r.alto ?? 0,
      duracionMs: r.duracionMs ?? 0,
      cancelado: r.cancelado ?? false,
    );
  }

  @override
  void cancelarVideo() => _pose.cancelarVideo();

  @override
  void hablar(String texto, {required double velocidad, required bool prioritario}) =>
      _voz.hablar(texto, velocidad, prioritario);

  @override
  void callarVoz() => _voz.callar();

  @override
  Future<String?> leerTexto(String clave) async {
    final v = await _almacen.leer(clave).toDart;
    return v.isA<JSString>() ? (v as JSString).toDart : null;
  }

  @override
  Future<void> escribirTexto(String clave, String valor) async => _almacen.escribir(clave, valor.toJS).toDart;

  @override
  Future<void> borrar(String clave) async => _almacen.borrar(clave).toDart;

  @override
  Future<List<String>> claves(String prefijo) async => [
    for (final k in (await _almacen.claves(prefijo).toDart).toDart) k.toDart,
  ];

  @override
  Future<int> guardarVideo(String clave, String url) async =>
      (await _almacen.guardarVideo(clave, url).toDart).toDartInt;

  @override
  Future<String?> urlVideo(String clave) async => (await _almacen.urlVideo(clave).toDart)?.toDart;

  @override
  Future<int> tamanoVideos(String prefijo) async => (await _almacen.tamanoVideos(prefijo).toDart).toDartInt;

  @override
  Future<void> persistir() async {
    try {
      await _almacen.persistir().toDart;
    } catch (_) {}
  }

  @override
  Future<void> entregarArchivo(String nombre, Uint8List bytes, {required String tipo, required String titulo}) async {
    await _archivos.entregar(nombre, bytes.toJS, tipo, titulo).toDart;
  }

  @override
  void configurarTelemetria({required bool activa, required String instalacion, required String version}) =>
      _telemetria.configurar(activa, instalacion, version);

  @override
  void registrarEvento(String tipo, [Map<String, Object?> datos = const {}]) {
    try {
      _telemetria.registrar(tipo, jsonEncode(datos, toEncodable: (o) => o.toString()));
    } catch (e) {
      debugPrint('Telemetría: $e');
    }
  }
}

final Navegador navegador = NavegadorWeb();
