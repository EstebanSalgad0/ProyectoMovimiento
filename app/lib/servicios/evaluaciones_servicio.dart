import 'dart:convert';

import '../modelos/evaluacion.dart';
import '../plataforma/navegador.dart';
import 'historial_servicio.dart';

/// Pruebas funcionales y mediciones de rango articular del usuario.
abstract class EvaluacionesServicio {
  Future<List<EvaluacionFuncional>> obtener(String usuario);
  Future<void> guardar(EvaluacionFuncional evaluacion);
  Future<void> guardarVarias(String usuario, List<EvaluacionFuncional> evaluaciones);
  Future<void> eliminar(String usuario, String id);
  Future<void> borrarTodo(String usuario);
}

/// Evaluaciones en el almacenamiento del navegador: un JSON por usuario.
class EvaluacionesNavegador implements EvaluacionesServicio {
  final Navegador _nav;
  EvaluacionesNavegador(this._nav);

  static String clave(String usuario) => 'evaluaciones/${normalizarUsuario(usuario)}';

  @override
  Future<List<EvaluacionFuncional>> obtener(String usuario) async {
    try {
      final contenido = await _nav.leerTexto(clave(usuario));
      if (contenido == null || contenido.trim().isEmpty) return [];
      final datos = jsonDecode(contenido);
      if (datos is! List) return [];
      final lista = <EvaluacionFuncional>[];
      for (final e in datos.whereType<Map>()) {
        try {
          lista.add(EvaluacionFuncional.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
      lista.sort((a, b) => b.fecha.compareTo(a.fecha));
      return lista;
    } catch (_) {
      return [];
    }
  }

  final _cola = ColaEscrituras();

  /// Lee la lista, la modifica y la guarda, en orden con las demás escrituras.
  Future<void> _modificar(
    String usuario,
    List<EvaluacionFuncional> Function(List<EvaluacionFuncional> actuales) cambio,
  ) => _cola.enOrden(clave(usuario), () async {
    final nuevas = cambio(await obtener(usuario));
    await _nav.escribirTexto(clave(usuario), jsonEncode([for (final e in nuevas) e.toJson()]));
  });

  @override
  Future<void> guardar(EvaluacionFuncional evaluacion) =>
      _modificar(evaluacion.usuario, (actuales) => [evaluacion, ...actuales.where((e) => e.id != evaluacion.id)]);

  @override
  Future<void> guardarVarias(String usuario, List<EvaluacionFuncional> evaluaciones) {
    final ids = {for (final e in evaluaciones) e.id};
    return _modificar(usuario, (actuales) => [...evaluaciones, ...actuales.where((e) => !ids.contains(e.id))]);
  }

  @override
  Future<void> eliminar(String usuario, String id) =>
      _modificar(usuario, (actuales) => actuales.where((e) => e.id != id).toList());

  @override
  Future<void> borrarTodo(String usuario) => _cola.enOrden(clave(usuario), () => _nav.borrar(clave(usuario)));
}

class EvaluacionesMemoria implements EvaluacionesServicio {
  final Map<String, List<EvaluacionFuncional>> _datos = {};

  EvaluacionesMemoria([List<EvaluacionFuncional> iniciales = const []]) {
    for (final e in iniciales) {
      _datos.putIfAbsent(e.usuario, () => []).add(e);
    }
  }

  @override
  Future<List<EvaluacionFuncional>> obtener(String usuario) async =>
      List.of(_datos[usuario] ?? const <EvaluacionFuncional>[])..sort((a, b) => b.fecha.compareTo(a.fecha));

  @override
  Future<void> guardar(EvaluacionFuncional evaluacion) async {
    final l = _datos.putIfAbsent(evaluacion.usuario, () => []);
    l.removeWhere((e) => e.id == evaluacion.id);
    l.add(evaluacion);
  }

  @override
  Future<void> guardarVarias(String usuario, List<EvaluacionFuncional> evaluaciones) async {
    for (final e in evaluaciones) {
      await guardar(e);
    }
  }

  @override
  Future<void> eliminar(String usuario, String id) async => _datos[usuario]?.removeWhere((e) => e.id == id);

  @override
  Future<void> borrarTodo(String usuario) async => _datos.remove(usuario);
}
