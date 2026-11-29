import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/modelos/evaluacion.dart';
import 'package:medicina_app/plataforma/navegador_memoria.dart';
import 'package:medicina_app/servicios/evaluaciones_servicio.dart';
import 'package:medicina_app/servicios/historial_servicio.dart';

import '../ayudantes.dart';

/// Almacenamiento lento, como IndexedDB: leer y escribir toman tiempo, así que
/// dos guardados simultáneos se cruzarían si no se ordenaran.
class _NavegadorLento extends NavegadorMemoria {
  @override
  Future<String?> leerTexto(String clave) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.leerTexto(clave);
  }

  @override
  Future<void> escribirTexto(String clave, String valor) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.escribirTexto(clave, valor);
  }
}

EvaluacionFuncional _eval(String id) => EvaluacionFuncional(
  id: id,
  usuario: 'usuario.prueba',
  fecha: DateTime(2026, 11, 28),
  tipo: TipoEvaluacion.sentarsePararse30s,
  repeticiones: 10,
);

void main() {
  test('evaluaciones guardadas a la vez no se pierden', () async {
    final servicio = EvaluacionesNavegador(_NavegadorLento());
    await Future.wait([for (var i = 0; i < 5; i++) servicio.guardar(_eval('e$i'))]);
    final guardadas = await servicio.obtener('usuario.prueba');
    expect(guardadas.map((e) => e.id).toSet(), {'e0', 'e1', 'e2', 'e3', 'e4'});
  });

  test('historial: guardar y eliminar a la vez respetan el orden', () async {
    final servicio = HistorialNavegador(_NavegadorLento());
    final r = resultadoDeFixture(cargarEspecificacion(), 'sentadilla_lateral_correcta');
    final ahora = DateTime(2026, 11, 28);
    await Future.wait([
      servicio.guardar(sesionDePrueba(r, fecha: ahora, id: 'a')),
      servicio.guardar(sesionDePrueba(r, fecha: ahora, id: 'b')),
      servicio.eliminar('usuario.prueba', 'a'),
      servicio.guardar(sesionDePrueba(r, fecha: ahora, id: 'c')),
    ]);
    final ids = (await servicio.obtener('usuario.prueba')).map((s) => s.id).toSet();
    expect(ids, {'b', 'c'});
  });

  test('un error en una escritura no bloquea las siguientes', () async {
    final cola = ColaEscrituras();
    final fallida = cola.enOrden('k', () async => throw StateError('falla'));
    final siguiente = cola.enOrden('k', () async => 42);
    await expectLater(fallida, throwsStateError);
    expect(await siguiente, 42);
  });
}
