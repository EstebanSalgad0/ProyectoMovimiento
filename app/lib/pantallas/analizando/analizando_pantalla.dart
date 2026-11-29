import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/tema/colores.dart';
import '../../core/tema/tema.dart';
import '../../core/utils/formato.dart';
import '../../core/widgets/boton_principal.dart';
import '../../core/widgets/ilustracion_ejercicio.dart';
import '../../core/widgets/tarjeta.dart';
import '../../estado/proveedores.dart';
import '../../modelos/sesion.dart';
import '../../plataforma/navegador.dart';
import '../../rutas.dart';
import '../../servicios/adjuntos_servicio.dart';
import '../../servicios/analisis_video_servicio.dart';

class SolicitudAnalisis {
  final VideoElegido video;
  final String ejercicio;
  const SolicitudAnalisis({required this.video, required this.ejercicio});
}

enum _Etapa { preparando, analizando, error }

/// Analiza el video en el navegador y abre el resultado.
class AnalizandoPantalla extends ConsumerStatefulWidget {
  final SolicitudAnalisis solicitud;

  const AnalizandoPantalla({super.key, required this.solicitud});

  @override
  ConsumerState<AnalizandoPantalla> createState() => _AnalizandoPantallaState();
}

class _AnalizandoPantallaState extends ConsumerState<AnalizandoPantalla> {
  _Etapa _etapa = _Etapa.preparando;
  double _progreso = 0;
  String? _error;
  AnalisisVideoServicio? _servicio;
  bool _cancelado = false;
  final _reloj = Stopwatch();
  Timer? _tic;

  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _analizar();
  }

  @override
  void dispose() {
    _tic?.cancel();
    _cancelado = true;
    _servicio?.cancelar();
    super.dispose();
  }

  Future<void> _analizar() async {
    final servicio = AnalisisVideoServicio(ref.read(navegadorProvider), modelo: ref.read(ajustesProvider).modeloPose);
    _servicio = servicio;
    _cancelado = false;
    setState(() {
      _etapa = _Etapa.preparando;
      _progreso = 0;
      _error = null;
    });
    _reloj
      ..reset()
      ..start();
    try {
      final r = await servicio.analizar(
        widget.solicitud.video,
        widget.solicitud.ejercicio,
        spec: ref.read(especificacionPersonalizadaProvider),
        alProgreso: (v) {
          if (!mounted) return;
          setState(() {
            _etapa = _Etapa.analizando;
            _progreso = v;
          });
        },
      );
      if (r == null || _cancelado || !mounted) return;
      final sesion = await ref
          .read(historialProvider.notifier)
          .registrar(
            r.resultado,
            OrigenSesion.video,
            videoNombre: widget.solicitud.video.nombre,
            esqueleto: r.esqueleto,
            video: ref.read(ajustesProvider).guardarVideos ? widget.solicitud.video : null,
          );
      if (mounted) context.pushReplacement(Rutas.sesion(sesion.id, nueva: true), extra: sesion);
    } catch (e) {
      if (!mounted || _cancelado) return;
      setState(() {
        _etapa = _Etapa.error;
        _error = e is FalloVideo || e is FalloCamara ? '$e' : 'Error inesperado: $e';
      });
    } finally {
      _reloj.stop();
    }
  }

  void _cancelarYVolver() {
    _cancelado = true;
    _servicio?.cancelar();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final e = ref.watch(especificacionProvider).buscar(widget.solicitud.ejercicio);
    final error = _error;

    return PopScope(
      canPop: _etapa == _Etapa.error,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelarYVolver();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(_etapa == _Etapa.error ? 'Análisis' : 'Analizando'),
          actions: [
            IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Cancelar', onPressed: _cancelarYVolver),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Medidas.margen, 8, Medidas.margen, 16),
            child: error != null
                ? _VistaError(mensaje: error, onReintentar: _analizar)
                : Column(
                    children: [
                      const Spacer(),
                      _Pulso(ejercicioId: widget.solicitud.ejercicio),
                      const SizedBox(height: 28),
                      Text(
                        _etapa == _Etapa.preparando ? 'Preparando el detector' : 'Analizando tu técnica',
                        style: context.textos.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        e?.nombre ?? widget.solicitud.ejercicio,
                        style: context.textos.bodyMedium?.copyWith(color: p.textoSecundario),
                      ),
                      const Spacer(),
                      Tarjeta(
                        child: Column(
                          children: [
                            _Paso(
                              titulo: 'Cargar el modelo de detección',
                              detalle: _etapa == _Etapa.preparando ? Formato.cronometro(_reloj.elapsed) : 'Listo',
                              estado: _etapa == _Etapa.preparando ? _EstadoPaso.activo : _EstadoPaso.hecho,
                            ),
                            _Paso(
                              titulo: 'Detectar 33 puntos del cuerpo y evaluar cada repetición',
                              detalle: _etapa == _Etapa.analizando ? '${(_progreso * 100).round()} %' : null,
                              estado: _etapa == _Etapa.analizando ? _EstadoPaso.activo : _EstadoPaso.pendiente,
                              progreso: _etapa == _Etapa.analizando ? _progreso : null,
                            ),
                            const _Paso(titulo: 'Preparar tu reporte', estado: _EstadoPaso.pendiente, ultimo: true),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'El video se analiza en tu dispositivo y no se envía a ningún servidor.',
                        style: context.textos.bodySmall?.copyWith(color: p.textoTerciario),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                      BotonPrincipal(
                        texto: 'Cancelar',
                        variante: VarianteBoton.secundario,
                        onPressed: _cancelarYVolver,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Pulso extends StatefulWidget {
  final String ejercicioId;
  const _Pulso({required this.ejercicioId});

  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return SizedBox(
      width: 220,
      height: 220,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) => CustomPaint(
          painter: _PintorPulso(t: _ctrl.value, color: p.primario),
          child: child,
        ),
        child: Center(
          child: Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              color: p.superficie,
              shape: BoxShape.circle,
              border: Border.all(color: p.primarioSuave, width: 6),
            ),
            padding: const EdgeInsets.all(8),
            child: IlustracionEjercicio(ejercicioId: widget.ejercicioId, animada: true, conFondo: false),
          ),
        ),
      ),
    );
  }
}

class _PintorPulso extends CustomPainter {
  final double t;
  final Color color;
  _PintorPulso({required this.t, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final fase = (t + i / 3) % 1.0;
      final radio = 66 + fase * (size.shortestSide / 2 - 66);
      canvas.drawCircle(
        centro,
        radio,
        Paint()
          ..color = color.withValues(alpha: 0.22 * (1 - fase))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    // Arco giratorio
    canvas.drawArc(
      Rect.fromCircle(center: centro, radius: 76),
      t * 2 * math.pi,
      math.pi / 2,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PintorPulso old) => old.t != t || old.color != color;
}

enum _EstadoPaso { pendiente, activo, hecho }

class _Paso extends StatelessWidget {
  final String titulo;
  final String? detalle;
  final _EstadoPaso estado;
  final double? progreso;
  final bool ultimo;

  const _Paso({required this.titulo, required this.estado, this.detalle, this.progreso, this.ultimo = false});

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final Widget icono = switch (estado) {
      _EstadoPaso.hecho => Icon(Icons.check_circle_rounded, color: p.exito, size: 24),
      _EstadoPaso.activo => SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.6, value: progreso),
      ),
      _EstadoPaso.pendiente => Icon(Icons.radio_button_unchecked_rounded, color: p.borde, size: 24),
    };
    return Padding(
      padding: EdgeInsets.only(bottom: ultimo ? 0 : 14),
      child: Row(
        children: [
          SizedBox(width: 26, child: Center(child: icono)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              titulo,
              style: context.textos.bodyMedium?.copyWith(
                color: estado == _EstadoPaso.pendiente ? p.textoTerciario : p.texto,
                fontWeight: estado == _EstadoPaso.activo ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (detalle != null) Text(detalle!, style: context.textos.labelMedium?.copyWith(color: p.textoSecundario)),
        ],
      ),
    );
  }
}

class _VistaError extends StatelessWidget {
  final String mensaje;
  final VoidCallback onReintentar;

  const _VistaError({required this.mensaje, required this.onReintentar});

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Column(
      children: [
        const Spacer(),
        IconoCaja(icono: Icons.error_outline_rounded, color: p.peligro, fondo: p.peligroSuave, tamano: 84),
        const SizedBox(height: 22),
        Text('No pudimos analizar el video', style: context.textos.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 10),
        Text(
          mensaje,
          style: context.textos.bodyMedium?.copyWith(color: p.textoSecundario),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Tarjeta(
          color: p.infoSuave,
          colorBorde: p.infoSuave,
          child: Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded, color: p.info),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Usa un video corto (hasta 60 s) en MP4 o WebM, con todo el cuerpo a la vista y buena luz.',
                  style: context.textos.bodySmall?.copyWith(color: p.texto),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        BotonPrincipal(texto: 'Reintentar', icono: Icons.refresh_rounded, onPressed: onReintentar),
        const SizedBox(height: 10),
        BotonPrincipal(texto: 'Volver', variante: VarianteBoton.secundario, onPressed: () => context.pop()),
      ],
    );
  }
}
