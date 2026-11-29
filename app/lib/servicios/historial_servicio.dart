import 'dart:convert';

import '../modelos/sesion.dart';
import '../plataforma/navegador.dart';

/// Contrato del historial de sesiones. Hoy se guarda en el navegador; en la fase
/// de backend se agrega sincronización con el servidor (ver plan).
abstract class HistorialServicio {
  Future<List<Sesion>> obtener(String usuario);

  /// Crea o reemplaza (por id) una sesión.
  Future<void> guardar(Sesion sesion);

  /// Guarda varias sesiones de una vez (p. ej. los datos de demostración).
  Future<void> guardarVarias(String usuario, List<Sesion> sesiones);
  Future<void> eliminar(String usuario, String id);
  Future<void> borrarTodo(String usuario);
}

/// Ejecuta en orden las operaciones de lectura y escritura sobre una misma
/// clave: guardar = leer la lista + escribirla, y sin orden dos guardados
/// simultáneos (p. ej. dos evaluaciones seguidas) se pisarían y uno se perdería.
class ColaEscrituras {
  final Map<String, Future<void>> _ultima = {};

  Future<T> enOrden<T>(String clave, Future<T> Function() operacion) {
    final anterior = _ultima[clave] ?? Future<void>.value();
    final resultado = anterior.then((_) => operacion());
    final fin = resultado.then<void>((_) {}, onError: (_) {});
    _ultima[clave] = fin;
    fin.whenComplete(() {
      if (identical(_ultima[clave], fin)) _ultima.remove(clave);
    });
    return resultado;
  }
}

String normalizarUsuario(String usuario) {
  final limpio = usuario.trim().toLowerCase();
  return limpio.isEmpty ? 'anonimo' : limpio.replaceAll(RegExp(r'[^a-z0-9._-]+'), '_');
}

/// Historial en el almacenamiento del navegador (IndexedDB): un JSON por usuario.
class HistorialNavegador implements HistorialServicio {
  final Navegador _nav;
  HistorialNavegador(this._nav);

  static String clave(String usuario) => 'historial/${normalizarUsuario(usuario)}';

  @override
  Future<List<Sesion>> obtener(String usuario) async {
    try {
      final contenido = await _nav.leerTexto(clave(usuario));
      if (contenido == null || contenido.trim().isEmpty) return [];
      final datos = jsonDecode(contenido);
      if (datos is! List) return [];
      final sesiones = <Sesion>[];
      for (final item in datos.whereType<Map>()) {
        try {
          sesiones.add(Sesion.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Una sesión dañada no debe impedir leer el resto.
        }
      }
      sesiones.sort((a, b) => b.fecha.compareTo(a.fecha));
      return sesiones;
    } catch (_) {
      return [];
    }
  }

  // IndexedDB escribe cada valor de forma atómica (transacción).
  final _cola = ColaEscrituras();

  /// Lee la lista, la modifica y la guarda, en orden con las demás escrituras.
  Future<void> _modificar(String usuario, List<Sesion> Function(List<Sesion> actuales) cambio) =>
      _cola.enOrden(clave(usuario), () async {
        final nuevas = cambio(await obtener(usuario));
        await _nav.escribirTexto(clave(usuario), jsonEncode([for (final s in nuevas) s.toJson()]));
      });

  @override
  Future<void> guardar(Sesion sesion) =>
      _modificar(sesion.usuario, (actuales) => [sesion, ...actuales.where((s) => s.id != sesion.id)]);

  @override
  Future<void> guardarVarias(String usuario, List<Sesion> sesiones) {
    final ids = {for (final s in sesiones) s.id};
    return _modificar(usuario, (actuales) => [...sesiones, ...actuales.where((s) => !ids.contains(s.id))]);
  }

  @override
  Future<void> eliminar(String usuario, String id) =>
      _modificar(usuario, (actuales) => actuales.where((s) => s.id != id).toList());

  @override
  Future<void> borrarTodo(String usuario) => _cola.enOrden(clave(usuario), () => _nav.borrar(clave(usuario)));
}

/// Implementación en memoria (tests y modo demostración).
class HistorialMemoria implements HistorialServicio {
  final Map<String, List<Sesion>> _datos = {};

  HistorialMemoria([List<Sesion> iniciales = const []]) {
    for (final s in iniciales) {
      _datos.putIfAbsent(s.usuario, () => []).add(s);
    }
  }

  @override
  Future<List<Sesion>> obtener(String usuario) async =>
      List.of(_datos[usuario] ?? const <Sesion>[])..sort((a, b) => b.fecha.compareTo(a.fecha));

  @override
  Future<void> guardar(Sesion sesion) async {
    final lista = _datos.putIfAbsent(sesion.usuario, () => []);
    lista.removeWhere((s) => s.id == sesion.id);
    lista.add(sesion);
  }

  @override
  Future<void> guardarVarias(String usuario, List<Sesion> sesiones) async {
    for (final s in sesiones) {
      await guardar(s);
    }
  }

  @override
  Future<void> eliminar(String usuario, String id) async => _datos[usuario]?.removeWhere((s) => s.id == id);

  @override
  Future<void> borrarTodo(String usuario) async => _datos.remove(usuario);
}
