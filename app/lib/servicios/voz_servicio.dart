import 'package:flutter/foundation.dart';

import '../plataforma/navegador.dart';

/// Indicaciones por voz durante el entrenamiento en tiempo real.
class VozServicio {
  double _velocidad = 0.5;
  DateTime _ultima = DateTime.fromMillisecondsSinceEpoch(0);

  /// Velocidad de habla (0,4 lenta · 0,5 normal · 0,6 rápida).
  Future<void> cambiarVelocidad(double velocidad) async => _velocidad = velocidad;

  /// Si ahora se puede hablar sin interrumpir lo último que se dijo.
  bool disponible({Duration espera = const Duration(seconds: 2)}) => DateTime.now().difference(_ultima) >= espera;

  /// Habla [texto]. Si [prioritario] es falso y se habló hace poco, se omite
  /// para no saturar al usuario.
  Future<void> decir(String texto, {bool prioritario = false, Duration espera = const Duration(seconds: 2)}) async {
    if (!prioritario && !disponible(espera: espera)) return;
    _ultima = DateTime.now();
    try {
      // En el navegador la velocidad normal es 1 (en los ajustes, 0,5).
      navegador.hablar(texto, velocidad: _velocidad * 2, prioritario: prioritario);
    } catch (e) {
      debugPrint('Error de voz: $e');
    }
  }

  Future<void> detener() async {
    try {
      navegador.callarVoz();
    } catch (_) {}
  }
}
