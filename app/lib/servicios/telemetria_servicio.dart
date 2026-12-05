import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../plataforma/navegador.dart';

/// Telemetría anónima (ver docs/TRAZABILIDAD.md): si el modelo cargó, cuántos
/// cuadros por segundo logra cada equipo, ejercicios terminados y errores.
///
/// Nunca envía imágenes, nombres ni datos de salud. Se identifica cada
/// navegador con un código al azar que no se relaciona con la cuenta. La
/// persona la puede desactivar en Cuenta → Datos y privacidad.
class Telemetria {
  static const claveActiva = 'telemetria.activa';
  static const claveInstalacion = 'telemetria.instalacion';

  final SharedPreferences _p;
  final Navegador _navegador;

  Telemetria(this._p, this._navegador);

  bool get activa => _p.getBool(claveActiva) ?? true;

  /// Código al azar de este navegador; se crea la primera vez.
  String get instalacion {
    var id = _p.getString(claveInstalacion);
    if (id == null) {
      final azar = Random.secure();
      id = List.generate(16, (_) => azar.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      _p.setString(claveInstalacion, id);
    }
    return id;
  }

  /// Al abrir la app: aplica la preferencia y registra la apertura.
  void iniciar() {
    _aplicar();
    registrar('app_abierta');
  }

  Future<void> cambiarActiva(bool activa) async {
    await _p.setBool(claveActiva, activa);
    _aplicar();
  }

  void _aplicar() =>
      _navegador.configurarTelemetria(activa: activa, instalacion: instalacion, version: AppConfig.versionCompleta);

  void registrar(String tipo, [Map<String, Object?> datos = const {}]) => _navegador.registrarEvento(tipo, datos);

  /// Error no controlado de la app (Flutter o Dart).
  void error(String origen, Object error, StackTrace? pila) {
    registrar('error', {'origen': origen, 'mensaje': '$error', 'pila': pila?.toString() ?? ''});
  }

  /// Captura los errores no controlados sin cambiar cómo se muestran.
  void capturarErrores() {
    final anterior = FlutterError.onError;
    FlutterError.onError = (detalle) {
      error('flutter', detalle.exception, detalle.stack);
      (anterior ?? FlutterError.presentError)(detalle);
    };
    final anteriorPlataforma = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, pila) {
      error('dart', e, pila);
      return anteriorPlataforma?.call(e, pila) ?? false;
    };
  }
}
