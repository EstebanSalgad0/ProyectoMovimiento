// Cuentas de demostración con historial completo (datos ficticios).
//
// Cada sesión se genera con movimientos sintéticos que pasan por el motor real
// de análisis, por eso todas las pantallas (resultado, revisión del
// movimiento, progreso, logros, reporte PDF) muestran datos coherentes. Los
// datos se crean la primera vez que se entra a la cuenta y se pueden
// restablecer desde Cuenta → Datos y privacidad.

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/esqueleto.dart';
import '../modelos/evaluacion.dart';
import '../modelos/resultado_analisis.dart';
import '../modelos/rutina.dart';
import '../modelos/sesion.dart';
import '../modelos/usuario.dart';
import '../motor/especificacion.dart';
import '../servicios/adjuntos_servicio.dart';
import '../servicios/evaluaciones_servicio.dart';
import '../servicios/historial_servicio.dart';
import 'generador_movimiento.dart';

class CuentaDemo {
  final String usuario;
  final String nombre;
  final String resumen;
  const CuentaDemo(this.usuario, this.nombre, this.resumen);
}

const contrasenaDemo = '1234';

const cuentasDemo = [
  CuentaDemo('maria.demo', 'María González', '69 años · rehabilitación de rodilla'),
  CuentaDemo('carlos.demo', 'Carlos Muñoz', '35 años · fuerza y técnica'),
  CuentaDemo('usuario.prueba', 'Usuario Prueba', '45 años · bienestar general'),
];

bool esCuentaDemo(String usuario) => cuentasDemo.any((c) => c.usuario == usuario);

/// Versión de los datos: al subirla, las cuentas demo se vuelven a generar.
const _versionDatos = 2;
String claveSembrado(String usuario) => 'demo.sembrado.v$_versionDatos.$usuario';
String claveFechaSembrado(String usuario) => 'demo.fecha.$usuario';

/// Las cuentas demo se renuevan si sus datos tienen más de estos días, para
/// que la racha, la semana y el calendario se vean siempre al día.
const diasVigenciaDemo = 3;

/// Si la cuenta demo necesita (re)generar sus datos.
bool demoPendiente(SharedPreferences prefs, String usuario, {DateTime? ahora}) {
  if (!esCuentaDemo(usuario)) return false;
  if (!(prefs.getBool(claveSembrado(usuario)) ?? false)) return true;
  final fecha = DateTime.tryParse(prefs.getString(claveFechaSembrado(usuario)) ?? '');
  return fecha == null || (ahora ?? DateTime.now()).difference(fecha).inDays >= diasVigenciaDemo;
}

// ------------------------------------------------------------------ perfiles
Usuario perfilDemo(Usuario base) {
  final consentimiento = base.consentimientoFecha ?? base.creadoEn;
  return switch (base.usuario) {
    'maria.demo' => base.copyWith(
      nombre: 'María González',
      email: 'maria.gonzalez@movimiento.demo',
      fechaNacimiento: DateTime(1957, 3, 22),
      sexo: Sexo.femenino,
      estaturaCm: 158,
      pesoKg: 64,
      ladoDominante: Lado.derecho,
      nivelActividad: NivelActividad.ligero,
      objetivo: Objetivo.rehabilitacion,
      molestias: const ['rodillas', 'espalda'],
      notasSalud: 'Prótesis de rodilla derecha (marzo 2026). Control con kinesióloga cada 2 semanas.',
      colorAvatar: 3,
      metaSemanal: 3,
      consentimientoFecha: consentimiento,
      consentimientoVersion: versionConsentimiento,
    ),
    'carlos.demo' => base.copyWith(
      nombre: 'Carlos Muñoz',
      email: 'carlos.munoz@movimiento.demo',
      fechaNacimiento: DateTime(1991, 8, 9),
      sexo: Sexo.masculino,
      estaturaCm: 178,
      pesoKg: 79,
      ladoDominante: Lado.derecho,
      nivelActividad: NivelActividad.alto,
      objetivo: Objetivo.fuerza,
      molestias: const ['hombros'],
      notasSalud: 'Tendinopatía leve de hombro izquierdo (2025), sin dolor actual.',
      colorAvatar: 1,
      metaSemanal: 4,
      consentimientoFecha: consentimiento,
      consentimientoVersion: versionConsentimiento,
    ),
    _ => base.copyWith(
      fechaNacimiento: DateTime(1981, 5, 14),
      sexo: Sexo.otro,
      estaturaCm: 168,
      pesoKg: 70,
      ladoDominante: Lado.derecho,
      nivelActividad: NivelActividad.moderado,
      objetivo: Objetivo.bienestar,
      colorAvatar: base.colorAvatar,
      metaSemanal: 3,
      consentimientoFecha: consentimiento,
      consentimientoVersion: versionConsentimiento,
    ),
  };
}

// ---------------------------------------------------------- rutinas propias
const _rodillaPostOperatoria = Rutina(
  id: 'demo_rodilla',
  nombre: 'Rodilla post operatoria',
  descripcion: 'Indicada por mi kinesióloga: 3 veces por semana, sin dolor sobre 4.',
  items: [
    ItemRutina(ejercicioId: 'sentarse_pararse', series: 3, repeticiones: 8, descansoS: 90),
    ItemRutina(ejercicioId: 'sentadilla', series: 2, repeticiones: 6, descansoS: 60),
  ],
);

const _brazosEnCasa = Rutina(
  id: 'demo_brazos',
  nombre: 'Brazos en casa',
  descripcion: 'Con mancuernas de 1 kg, sentada.',
  items: [
    ItemRutina(ejercicioId: 'curl_biceps_sentado', series: 2, repeticiones: 10, descansoS: 60),
    ItemRutina(ejercicioId: 'elevacion_lateral', series: 2, repeticiones: 8, descansoS: 60),
  ],
);

const _piernaCompleta = Rutina(
  id: 'demo_pierna',
  nombre: 'Pierna completa',
  descripcion: 'Martes y sábado. Subir 1 repetición por semana.',
  nivel: 'avanzada',
  items: [
    ItemRutina(ejercicioId: 'sentadilla', series: 3, repeticiones: 12, descansoS: 75),
    ItemRutina(ejercicioId: 'zancada', series: 3, repeticiones: 10, descansoS: 75),
  ],
);

List<Rutina> rutinasDemo(String usuario) => switch (usuario) {
  'maria.demo' => const [_rodillaPostOperatoria, _brazosEnCasa],
  'carlos.demo' => const [_piernaCompleta],
  _ => const [],
};

/// Objetivos personalizados: tras la prótesis, María no debe bajar tanto.
AjustesEjercicios objetivosDemo(String usuario) => switch (usuario) {
  'maria.demo' => const {
    'sentadilla': {'SQ_PROFUNDIDAD': AjusteVerificacion(umbral: 125)},
    'zancada': {'LU_PROFUNDIDAD': AjusteVerificacion(activa: false)},
  },
  _ => const {},
};

Rutina _predefinida(String id) => rutinasPredefinidas.firstWhere((r) => r.id == id);

// --------------------------------------------------------------- el plan
/// Una serie planificada (datos simples para enviarla a otro isolate).
class _Serie {
  final String id;
  final DateTime fecha;
  final String ejercicio;
  final int reps;
  final double calidad;
  final OrigenSesion origen;
  final ContextoRutina? rutina;
  final Sensaciones? sensaciones;
  final bool esqueleto;
  final String? video;

  const _Serie({
    required this.id,
    required this.fecha,
    required this.ejercicio,
    required this.reps,
    required this.calidad,
    this.origen = OrigenSesion.tiempoReal,
    this.rutina,
    this.sensaciones,
    this.esqueleto = false,
    this.video,
  });
}

class _Plan {
  final String usuario;
  final DateTime ahora;
  final Random azar;
  final List<_Serie> series = [];
  final List<EvaluacionFuncional> evaluaciones = [];
  int _n = 0;

  _Plan(this.usuario, this.ahora, this.azar);

  DateTime _momento(int diasAtras, int hora, int minuto) {
    final f = DateTime(ahora.year, ahora.month, ahora.day - diasAtras, hora, minuto);
    // Nada en el futuro: lo de hoy queda poco antes de ahora.
    if (f.isAfter(ahora)) return ahora.subtract(Duration(minutes: 25 + azar.nextInt(30)));
    return f;
  }

  String _id() => 'demo_${usuario}_${_n++}';

  void libre(
    int diasAtras,
    int hora,
    String ejercicio, {
    required double calidad,
    int reps = 10,
    Sensaciones? sensaciones,
    bool esqueleto = false,
    String? video,
  }) {
    series.add(
      _Serie(
        id: _id(),
        fecha: _momento(diasAtras, hora, azar.nextInt(50)),
        ejercicio: ejercicio,
        reps: reps,
        calidad: calidad,
        origen: video != null ? OrigenSesion.video : OrigenSesion.tiempoReal,
        sensaciones: sensaciones,
        esqueleto: esqueleto,
        video: video,
      ),
    );
  }

  void rutina(
    int diasAtras,
    int hora,
    Rutina r, {
    required double calidad,
    Sensaciones? sensaciones,
    bool esqueleto = false,
  }) {
    final ejecucion = 'demo_${usuario}_ej$_n';
    var t = _momento(diasAtras, hora, azar.nextInt(30));
    var serie = 0;
    for (final item in r.items) {
      for (var k = 0; k < item.series; k++) {
        serie++;
        // A veces la última serie queda con una repetición menos.
        final reps = (k == item.series - 1 && azar.nextDouble() < 0.2) ? item.repeticiones - 1 : item.repeticiones;
        series.add(
          _Serie(
            id: _id(),
            fecha: t,
            ejercicio: item.ejercicioId,
            reps: reps,
            calidad: (calidad + (azar.nextDouble() - 0.5) * 0.16).clamp(0.0, 1.0),
            rutina: ContextoRutina(
              rutinaId: r.id,
              rutinaNombre: r.nombre,
              ejecucionId: ejecucion,
              serie: serie,
              totalSeries: r.totalSeries,
            ),
            sensaciones: sensaciones,
            esqueleto: esqueleto && serie == 1,
          ),
        );
        t = t.add(Duration(seconds: (reps * 3.6).round() + item.descansoS + 10));
      }
    }
  }

  void sts(int diasAtras, int reps, int edad, Sexo sexo) => evaluaciones.add(
    EvaluacionFuncional(
      id: 'demo_${usuario}_sts$diasAtras',
      usuario: usuario,
      fecha: _momento(diasAtras, 11, 10),
      tipo: TipoEvaluacion.sentarsePararse30s,
      repeticiones: reps,
      edad: edad,
      sexo: sexo,
      umbralReferencia: ReferenciaSts30.umbral(edad, sexo),
      clasificacion: ReferenciaSts30.clasificar(reps, edad, sexo),
    ),
  );

  void rango(int diasAtras, Articulacion a, Lado lado, double maximo, {String nota = ''}) => evaluaciones.add(
    EvaluacionFuncional(
      id: 'demo_${usuario}_rom$diasAtras${a.name}${lado.name}',
      usuario: usuario,
      fecha: _momento(diasAtras, 11, 30),
      tipo: TipoEvaluacion.rangoArticular,
      articulacion: a,
      lado: lado,
      maximo: maximo,
      nota: nota,
    ),
  );

  /// Días de entrenamiento: [dias] de la semana (1 = lunes) con probabilidad
  /// [p], más los últimos [racha] días seguidos.
  List<int> calendario(int semanas, Set<int> dias, double p, {int racha = 0}) {
    final lista = <int>{};
    for (var d = semanas * 7; d >= 0; d--) {
      final f = DateTime(ahora.year, ahora.month, ahora.day - d);
      if (d < racha || (dias.contains(f.weekday) && azar.nextDouble() < p)) lista.add(d);
    }
    return lista.toList()..sort((a, b) => b.compareTo(a));
  }
}

const _notasMaria = [
  'Me costó más la última serie.',
  'Sin dolor al terminar.',
  'Rodilla algo rígida en la mañana, mejor después.',
  'La kinesióloga dijo que voy muy bien.',
  'Usé la silla del comedor, más firme.',
  '',
  '',
];

_Plan _planMaria(DateTime ahora) {
  final p = _Plan('maria.demo', ahora, Random(11));
  const semanas = 8;
  final dias = p.calendario(semanas, {1, 3, 5}, 0.9, racha: 3);
  var i = 0;
  for (final d in dias) {
    final avance = 1 - d / (semanas * 7);
    final calidad = 0.3 + 0.62 * avance;
    final dolor = (5 - 4.2 * avance + (p.azar.nextDouble() - 0.5) * 1.6).round().clamp(0, 10);
    final s = Sensaciones(
      esfuerzo: (6 - 1.5 * avance + p.azar.nextDouble()).round().clamp(0, 10),
      dolor: dolor,
      zonaDolor: dolor > 0 ? 'rodillas' : null,
      nota: _notasMaria[p.azar.nextInt(_notasMaria.length)],
    );
    final reciente = d <= 9;
    if (i % 3 == 2) {
      p.rutina(d, 10, _predefinida('movilidad_autonomia'), calidad: calidad, sensaciones: s, esqueleto: reciente);
    } else {
      p.rutina(d, 10, _rodillaPostOperatoria, calidad: calidad, sensaciones: s, esqueleto: reciente);
    }
    if (i % 4 == 1) p.rutina(d, 17, _brazosEnCasa, calidad: calidad + 0.1);
    i++;
  }
  // Evolución: prueba de 30 s y rango de la rodilla operada.
  const edad = 69;
  for (final (d, reps) in [(56, 7), (42, 9), (28, 10), (14, 11), (2, 13)]) {
    p.sts(d, reps, edad, Sexo.femenino);
  }
  for (final (d, grados) in [(55, 92.0), (41, 101.0), (27, 109.0), (13, 116.0), (1, 122.0)]) {
    p.rango(d, Articulacion.rodilla, Lado.derecho, grados, nota: d == 1 ? 'Objetivo de la kine: 120°' : '');
  }
  p.rango(41, Articulacion.rodilla, Lado.izquierdo, 128);
  p.rango(13, Articulacion.rodilla, Lado.izquierdo, 131);
  p.rango(27, Articulacion.cadera, Lado.derecho, 98);
  p.rango(1, Articulacion.cadera, Lado.derecho, 106);
  return p;
}

_Plan _planCarlos(DateTime ahora) {
  final p = _Plan('carlos.demo', ahora, Random(23));
  const semanas = 6;
  final dias = p.calendario(semanas, {1, 2, 4, 6}, 0.85, racha: 6);
  var i = 0;
  for (final d in dias) {
    final avance = 1 - d / (semanas * 7);
    final calidad = 0.62 + 0.32 * avance;
    final s = i.isEven
        ? Sensaciones(esfuerzo: 6 + p.azar.nextInt(3), dolor: p.azar.nextDouble() < 0.2 ? 1 : 0, zonaDolor: null)
        : null;
    final reciente = d <= 7;
    switch (i % 4) {
      case 0:
        p.rutina(d, 19, _piernaCompleta, calidad: calidad, sensaciones: s, esqueleto: reciente);
      case 1:
        p.rutina(d, 19, _predefinida('superior_sentado'), calidad: calidad, sensaciones: s, esqueleto: reciente);
      case 2:
        p.rutina(d, 7, _predefinida('fuerza_piernas'), calidad: calidad, sensaciones: s, esqueleto: reciente);
      default:
        final ej = ['sentadilla', 'zancada', 'press_hombros_sentado'][p.azar.nextInt(3)];
        final video = p.azar.nextBool();
        p.libre(
          d,
          20,
          ej,
          calidad: calidad,
          reps: 10,
          sensaciones: s,
          esqueleto: reciente || video,
          video: video
              ? 'VID_${DateTime(ahora.year, ahora.month, ahora.day - d).millisecondsSinceEpoch ~/ 1000}.mp4'
              : null,
        );
    }
    i++;
  }
  for (final (d, g) in [(40, 164.0), (20, 170.0), (3, 174.0)]) {
    p.rango(d, Articulacion.hombro, Lado.izquierdo, g, nota: d == 40 ? 'Hombro de la tendinopatía' : '');
  }
  p.rango(3, Articulacion.hombro, Lado.derecho, 178);
  p.rango(20, Articulacion.cadera, Lado.derecho, 118);
  p.rango(20, Articulacion.rodilla, Lado.derecho, 140);
  return p;
}

_Plan _planPrueba(DateTime ahora) {
  final p = _Plan('usuario.prueba', ahora, Random(5));
  const semanas = 5;
  final dias = p.calendario(semanas, {2, 4, 6}, 0.75, racha: 2);
  const ejercicios = [
    'sentadilla', 'elevacion_lateral', 'curl_biceps_sentado', 'zancada', 'press_hombros_sentado', 'sentarse_pararse', //
  ];
  var i = 0;
  for (final d in dias) {
    final avance = 1 - d / (semanas * 7);
    final calidad = 0.45 + 0.42 * avance;
    if (i % 3 == 0) {
      p.rutina(
        d,
        8,
        _predefinida('activacion_diaria'),
        calidad: calidad,
        sensaciones: Sensaciones(esfuerzo: 4 + p.azar.nextInt(3), dolor: p.azar.nextInt(2)),
        esqueleto: d <= 7,
      );
    } else {
      p.libre(
        d,
        18,
        ejercicios[i % ejercicios.length],
        calidad: calidad,
        reps: 8 + p.azar.nextInt(4),
        sensaciones: i.isEven ? Sensaciones(esfuerzo: 5, dolor: p.azar.nextInt(3), zonaDolor: null) : null,
        esqueleto: d <= 10,
      );
    }
    i++;
  }
  p.sts(30, 14, 45, Sexo.otro);
  p.sts(4, 17, 45, Sexo.otro);
  p.rango(12, Articulacion.codo, Lado.derecho, 145);
  p.rango(12, Articulacion.hombro, Lado.derecho, 168);
  return p;
}

_Plan? _planDe(String usuario, DateTime ahora) => switch (usuario) {
  'maria.demo' => _planMaria(ahora),
  'carlos.demo' => _planCarlos(ahora),
  'usuario.prueba' => _planPrueba(ahora),
  _ => null,
};

// ----------------------------------------------------------- generación
class DatosGenerados {
  final List<Sesion> sesiones;
  final Map<String, EsqueletoGrabado> esqueletos;
  final List<EvaluacionFuncional> evaluaciones;
  const DatosGenerados(this.sesiones, this.esqueletos, this.evaluaciones);
}

/// Genera los datos de una cuenta demo (puro y determinista para una fecha).
DatosGenerados generarDatosDemo(Especificacion spec, String usuario, {DateTime? ahora}) {
  final plan = _planDe(usuario, ahora ?? DateTime.now());
  if (plan == null) return const DatosGenerados([], {}, []);
  final objetivos = objetivosDemo(usuario);
  final sesiones = <Sesion>[];
  final esqueletos = <String, EsqueletoGrabado>{};
  for (final s in plan.series) {
    final serie = generarSerie(
      spec,
      s.ejercicio,
      repeticiones: s.reps,
      calidad: s.calidad,
      azar: Random(s.id.hashCode),
      conEsqueleto: s.esqueleto,
      ajustes: objetivos,
    );
    final tieneEsqueleto = serie.esqueleto != null && !serie.esqueleto!.vacio;
    if (tieneEsqueleto) esqueletos[s.id] = serie.esqueleto!;
    sesiones.add(
      Sesion(
        id: s.id,
        usuario: usuario,
        fecha: s.fecha,
        origen: s.origen,
        resultado: ResultadoAnalisis.fromJson(serie.resultado),
        videoNombre: s.video,
        sensaciones: s.sensaciones,
        rutina: s.rutina,
        tieneEsqueleto: tieneEsqueleto,
      ),
    );
  }
  return DatosGenerados(sesiones, esqueletos, plan.evaluaciones);
}

/// Crea (o vuelve a crear) los datos de una cuenta demo y los guarda.
/// El análisis de cientos de series se hace en otro isolate para no trabar la app.
Future<void> sembrarDatosDemo({
  required String usuario,
  required Especificacion spec,
  required SharedPreferences prefs,
  required HistorialServicio historial,
  required EvaluacionesServicio evaluaciones,
  required AdjuntosServicio adjuntos,
  bool enOtroIsolate = true,
}) async {
  if (!esCuentaDemo(usuario)) return;
  final ahora = DateTime.now();
  DatosGenerados datos;
  try {
    datos = enOtroIsolate
        ? await Isolate.run(() => generarDatosDemo(spec, usuario, ahora: ahora))
        : generarDatosDemo(spec, usuario, ahora: ahora);
  } catch (_) {
    // Si el isolate no está disponible, se genera aquí (tarda un poco más).
    datos = generarDatosDemo(spec, usuario, ahora: ahora);
  }

  for (final s in await historial.obtener(usuario)) {
    await adjuntos.eliminar(s.id, videoRuta: s.videoRuta);
  }
  await historial.borrarTodo(usuario);
  await evaluaciones.borrarTodo(usuario);
  for (final e in datos.esqueletos.entries) {
    await adjuntos.guardarEsqueleto(e.key, e.value);
  }
  await historial.guardarVarias(usuario, datos.sesiones);
  await evaluaciones.guardarVarias(usuario, datos.evaluaciones);

  final rutinas = rutinasDemo(usuario);
  if (rutinas.isNotEmpty) {
    await prefs.setString('rutinas.$usuario', jsonEncode([for (final r in rutinas) r.toJson()]));
  }
  final objetivos = objetivosDemo(usuario);
  if (objetivos.isNotEmpty) await prefs.setString('objetivos.$usuario', jsonEncode(ajustesAJson(objetivos)));
  await prefs.setBool(claveSembrado(usuario), true);
  await prefs.setString(claveFechaSembrado(usuario), ahora.toIso8601String());
}
