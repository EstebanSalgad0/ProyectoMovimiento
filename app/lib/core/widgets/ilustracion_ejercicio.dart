import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/proveedores.dart';
import '../../modelos/usuario.dart';
import '../animacion/coreografias.dart';
import '../animacion/personaje.dart';
import '../tema/colores.dart';

/// Ruta de la animación renderizada en 3D (ver tool/animaciones/).
String rutaAnimacion(String ejercicioId, Apariencia a, {bool portada = false}) =>
    'assets/animaciones/${coreografias.containsKey(ejercicioId) ? ejercicioId : 'sentadilla'}_${a.name}'
    '${portada ? '_portada' : ''}.webp';

/// Animación de un ejercicio: un personaje 3D (renderizado en Blender) que
/// repite el movimiento con el ritmo de una repetición real. Las miniaturas
/// usan una imagen fija. El personaje coincide con el sexo del perfil.
class IlustracionEjercicio extends ConsumerStatefulWidget {
  final String ejercicioId;
  final bool animada;
  final bool conFondo;
  final Apariencia? apariencia;

  /// Muestra la fase actual y controles de pausa y cámara lenta. [fases] son
  /// los nombres de la ida y la vuelta de la especificación ("Bajando"…).
  final bool controles;
  final Map<String, String> fases;

  const IlustracionEjercicio({
    super.key,
    required this.ejercicioId,
    this.animada = false,
    this.conFondo = true,
    this.apariencia,
    this.controles = false,
    this.fases = const {},
  });

  @override
  ConsumerState<IlustracionEjercicio> createState() => _IlustracionEjercicioState();
}

class _IlustracionEjercicioState extends ConsumerState<IlustracionEjercicio> {
  final _reproductor = _Reproductor();
  String? _ruta;

  @override
  void dispose() {
    _reproductor.dispose();
    super.dispose();
  }

  void _cargar(String ruta) {
    if (_ruta == ruta) return;
    _ruta = ruta;
    _reproductor.cargar(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final apariencia =
        widget.apariencia ??
        (ref.watch(authProvider.select((u) => u?.sexo)) == Sexo.masculino ? Apariencia.hombre : Apariencia.mujer);

    Widget contenido;
    if (widget.animada && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _cargar(rutaAnimacion(widget.ejercicioId, apariencia));
      final portada = Image.asset(
        rutaAnimacion(widget.ejercicioId, apariencia, portada: true),
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
      contenido = ListenableBuilder(
        listenable: _reproductor,
        builder: (context, _) {
          final cuadro = _reproductor.cuadro;
          // Mientras se decodifica el primer cuadro se ve la portada.
          if (cuadro == null) return portada;
          return RawImage(image: cuadro, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
        },
      );
      if (widget.controles) {
        contenido = Stack(
          children: [
            Positioned.fill(child: contenido),
            _controles(p),
          ],
        );
      }
    } else {
      contenido = Image.asset(
        rutaAnimacion(widget.ejercicioId, apariencia, portada: true),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }

    if (!widget.conFondo) return contenido;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [p.primarioSuave, p.acentoSuave],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: contenido,
    );
  }

  Widget _controles(PaletaApp p) {
    final coreo = coreografiaDe(widget.ejercicioId);
    return Positioned(
      left: 16,
      right: 16,
      bottom: 14,
      child: Row(
        children: [
          ListenableBuilder(
            listenable: _reproductor,
            builder: (context, _) {
              final fase = coreo.faseEn(_reproductor.segundo);
              final (texto, icono) = switch (fase) {
                FaseAnimacion.inicio => ('Posición inicial', Icons.accessibility_new_rounded),
                FaseAnimacion.ida => (widget.fases['ida'] ?? 'Ida', Icons.south_rounded),
                FaseAnimacion.sosten => ('Mantén', Icons.pause_rounded),
                FaseAnimacion.vuelta => (widget.fases['vuelta'] ?? 'Vuelta', Icons.north_rounded),
              };
              return _Pastilla(
                fondo: p.superficie.withValues(alpha: 0.92),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Row(
                    key: ValueKey(fase),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icono, size: 16, color: p.primario),
                      const SizedBox(width: 6),
                      Text(
                        texto,
                        style: TextStyle(color: p.texto, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Spacer(),
          ListenableBuilder(
            listenable: _reproductor,
            builder: (context, _) => _Pastilla(
              fondo: p.superficie.withValues(alpha: 0.92),
              relleno: EdgeInsets.zero,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _reproductor.velocidad == 1 ? 'Cámara lenta' : 'Velocidad normal',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _reproductor.velocidad = _reproductor.velocidad == 1 ? 0.5 : 1,
                    icon: Text(
                      _reproductor.velocidad == 1 ? '1×' : '½×',
                      style: TextStyle(color: p.primario, fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                  IconButton(
                    tooltip: _reproductor.pausado ? 'Reproducir' : 'Pausar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _reproductor.pausado = !_reproductor.pausado,
                    icon: Icon(
                      _reproductor.pausado ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      color: p.primario,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reproduce un WebP animado cuadro a cuadro con pausa y velocidad.
class _Reproductor extends ChangeNotifier {
  static final _bytes = <String, Future<Uint8List>>{};

  ui.Codec? _codec;
  ui.Image? cuadro;
  Timer? _timer;
  int _indice = 0;
  Duration _duracionCuadro = const Duration(milliseconds: 42);
  bool _pausado = false;
  double _velocidad = 1;
  bool _descartado = false;
  int _generacion = 0;

  bool get pausado => _pausado;
  double get velocidad => _velocidad;

  /// Segundo del ciclo que se está mostrando (para la fase).
  double get segundo => _indice * _duracionCuadro.inMicroseconds / 1e6;

  set pausado(bool v) {
    _pausado = v;
    _timer?.cancel();
    if (!v) _siguiente();
    notifyListeners();
  }

  set velocidad(double v) {
    _velocidad = v;
    notifyListeners();
  }

  Future<void> cargar(String ruta) async {
    final gen = ++_generacion;
    _timer?.cancel();
    try {
      final bytes = await _bytes.putIfAbsent(ruta, () async {
        final d = await rootBundle.load(ruta);
        return d.buffer.asUint8List();
      });
      final codec = await ui.instantiateImageCodec(bytes);
      if (_descartado || gen != _generacion) {
        codec.dispose();
        return;
      }
      _codec?.dispose();
      _codec = codec;
      _indice = -1;
      await _siguiente();
    } catch (_) {
      // Sin animación se sigue viendo la portada.
    }
  }

  Future<void> _siguiente() async {
    final codec = _codec;
    if (codec == null || _descartado || _pausado) return;
    final gen = _generacion;
    final ui.FrameInfo frame;
    try {
      frame = await codec.getNextFrame();
    } catch (_) {
      // El códec se cerró mientras decodificaba (se salió de la pantalla): en
      // el navegador llega como "AbortError" y no debe quedar sin capturar.
      return;
    }
    if (_descartado || gen != _generacion) {
      frame.image.dispose();
      return;
    }
    cuadro?.dispose();
    cuadro = frame.image;
    if (frame.duration > Duration.zero) _duracionCuadro = frame.duration;
    _indice = (_indice + 1) % codec.frameCount;
    notifyListeners();
    if (codec.frameCount > 1 && !_pausado) {
      _timer = Timer(_duracionCuadro * (1 / _velocidad), _siguiente);
    }
  }

  @override
  void dispose() {
    _descartado = true;
    _timer?.cancel();
    _codec?.dispose();
    cuadro?.dispose();
    super.dispose();
  }
}

class _Pastilla extends StatelessWidget {
  final Widget child;
  final Color fondo;
  final EdgeInsets relleno;
  const _Pastilla({
    required this.child,
    required this.fondo,
    this.relleno = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: relleno,
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(40),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3))],
    ),
    child: child,
  );
}

/// Halo claro detrás de una animación puesta sobre un fondo de color (encabezados con degradado).
class HaloClaro extends StatelessWidget {
  final Widget child;
  final double intensidad;
  const HaloClaro({super.key, required this.child, this.intensidad = 0.34});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [
          Colors.white.withValues(alpha: intensidad),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0.35, 1],
      ),
    ),
    child: child,
  );
}
