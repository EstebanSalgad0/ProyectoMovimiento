import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicina_app/pantallas/tiempo_real/camara_pose.dart';
import 'package:medicina_app/plataforma/navegador.dart';
import 'package:medicina_app/plataforma/navegador_memoria.dart';

/// Cámara simulada: la prueba entrega los cuadros a mano.
class _CamaraFalsa implements CamaraNavegador {
  void Function(CuadroDetectado? cuadro, double? luz)? alCuadro;

  @override
  int get ancho => 640;
  @override
  int get alto => 480;
  @override
  bool get espejo => true;
  @override
  Widget vista() => const SizedBox();
  @override
  void mostrarCompleta(bool completa) {}
  @override
  void iniciar(void Function(CuadroDetectado? cuadro, double? luz) alCuadro) => this.alCuadro = alCuadro;
  @override
  void cerrar() {}
}

class _NavegadorConCamara extends NavegadorMemoria {
  final camara = _CamaraFalsa();
  final List<ModeloPose> modelosCargados = [];

  @override
  bool get soportaCamara => true;

  @override
  Future<String> prepararModelo(ModeloPose modelo) async {
    modelosCargados.add(modelo);
    return 'GPU';
  }

  @override
  Future<CamaraNavegador> abrirCamara({required bool frontal}) async => camara;
}

void main() {
  setUp(CamaraPose.reiniciarMedicion);

  /// Entrega [segundos] de cuadros vacíos a [fps] cuadros por segundo.
  Future<void> simular(
    CamaraPose c,
    _NavegadorConCamara nav,
    void Function(int) fijarReloj,
    double fps,
    int segundos,
  ) async {
    final paso = (1000 / fps).round();
    for (var t = 0; t <= segundos * 1000; t += paso) {
      fijarReloj(t);
      nav.camara.alCuadro!(null, null);
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<(CamaraPose, _NavegadorConCamara, void Function(int))> crear(ModeloPose modelo) async {
    final nav = _NavegadorConCamara();
    var ahora = 0;
    final c = CamaraPose(preferirFrontal: true, modelo: modelo, fuente: nav, relojMs: () => ahora);
    await c.iniciar();
    return (c, nav, (int t) => ahora = t);
  }

  test('automático: con un equipo lento pasa al modelo rápido', () async {
    final (c, nav, reloj) = await crear(ModeloPose.automatico);
    expect(c.modeloActivo, ModeloPose.preciso);
    await simular(c, nav, reloj, 5, 6);
    expect(c.modeloActivo, ModeloPose.liviano);
    expect(c.cambioAModeloRapido, isTrue);
    expect(nav.modelosCargados, [ModeloPose.preciso, ModeloPose.liviano]);

    // La siguiente cámara de la misma visita parte con el rápido.
    final (c2, nav2, _) = await crear(ModeloPose.automatico);
    expect(c2.modeloActivo, ModeloPose.liviano);
    expect(nav2.modelosCargados, [ModeloPose.liviano]);
    c.dispose();
    c2.dispose();
  });

  test('automático: con un equipo rápido se queda con el preciso', () async {
    final (c, nav, reloj) = await crear(ModeloPose.automatico);
    await simular(c, nav, reloj, 20, 10);
    expect(c.modeloActivo, ModeloPose.preciso);
    expect(nav.modelosCargados, [ModeloPose.preciso]);
    c.dispose();
  });

  test('una medición de brillo fallida deja el brillo como desconocido', () async {
    final (c, nav, _) = await crear(ModeloPose.preciso);
    nav.camara.alCuadro!(null, 0.1);
    expect(c.luz, 0.1);
    nav.camara.alCuadro!(null, null);
    expect(c.luz, isNull, reason: 'no se conserva un "oscuro" que ya no vale');
    c.dispose();
  });

  test('si el usuario eligió "Preciso", no cambia aunque el equipo sea lento', () async {
    final (c, nav, reloj) = await crear(ModeloPose.preciso);
    await simular(c, nav, reloj, 4, 8);
    expect(c.modeloActivo, ModeloPose.preciso);
    expect(nav.modelosCargados, [ModeloPose.preciso]);
    c.dispose();
  });
}
