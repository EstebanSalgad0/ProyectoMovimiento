import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Marca el momento en que se abrió una pantalla: los [Aparecer] de adentro se
/// escalonan solo al entrar; los que se construyen después (al hacer scroll)
/// aparecen enseguida, sin esperar su turno.
class ZonaAparicion extends StatefulWidget {
  final Widget child;
  const ZonaAparicion({super.key, required this.child});

  @override
  State<ZonaAparicion> createState() => _ZonaAparicionState();
}

class _ZonaAparicionState extends State<ZonaAparicion> {
  final _inicio = DateTime.now();

  @override
  Widget build(BuildContext context) => _MarcaAparicion(inicio: _inicio, child: widget.child);
}

class _MarcaAparicion extends InheritedWidget {
  final DateTime inicio;
  const _MarcaAparicion({required this.inicio, required super.child});

  @override
  bool updateShouldNotify(_MarcaAparicion old) => old.inicio != inicio;
}

/// Entra con un fundido y un leve desplazamiento hacia arriba, con [retraso]
/// para escalonar una lista. Respeta "reducir movimiento" del sistema.
class Aparecer extends StatefulWidget {
  final Widget child;
  final Duration retraso;
  final double desplazamiento;

  const Aparecer({super.key, required this.child, this.retraso = Duration.zero, this.desplazamiento = 18});

  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer> with SingleTickerProviderStateMixin {
  static const _duracion = 460;
  AnimationController? _ctrl;
  Animation<double>? _curva;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl != null) return;
    final marca = context.dependOnInheritedWidgetOfExactType<_MarcaAparicion>();
    final tarde = marca != null && DateTime.now().difference(marca.inicio) > const Duration(milliseconds: 900);
    // El retraso es parte de la misma animación (sin temporizadores sueltos).
    final retraso = tarde ? 0 : widget.retraso.inMilliseconds;
    final total = _duracion + retraso;
    final ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _ctrl = ctrl;
    _curva = CurvedAnimation(
      parent: ctrl,
      curve: Interval(retraso / total, 1, curve: Curves.easeOutCubic),
    );
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      ctrl.value = 1;
    } else {
      ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curva = _curva!;
    return AnimatedBuilder(
      animation: curva,
      child: widget.child,
      builder: (context, hijo) => Opacity(
        opacity: curva.value,
        child: Transform.translate(offset: Offset(0, (1 - curva.value) * widget.desplazamiento), child: hijo),
      ),
    );
  }
}

/// Envuelve cada hijo en un [Aparecer] con retrasos crecientes.
List<Widget> escalonar(List<Widget> hijos, {int pasoMs = 45, int maximoMs = 450}) => [
  for (var i = 0; i < hijos.length; i++)
    Aparecer(
      retraso: Duration(milliseconds: (i * pasoMs).clamp(0, maximoMs)),
      child: hijos[i],
    ),
];

/// Texto con un número que cuenta desde 0 hasta su valor ("92", "2,0 s", "57°",
/// "1.240"). Si el texto no tiene número, se muestra tal cual.
class NumeroAnimado extends StatelessWidget {
  final String texto;
  final TextStyle? estilo;
  final Duration duracion;

  const NumeroAnimado(this.texto, {super.key, this.estilo, this.duracion = const Duration(milliseconds: 900)});

  static final _numero = RegExp(r'(\d{1,3}(?:\.\d{3})+|\d+)(,\d+)?');

  @override
  Widget build(BuildContext context) {
    final m = _numero.firstMatch(texto);
    if (m == null || MediaQuery.maybeDisableAnimationsOf(context) == true) return Text(texto, style: estilo);
    final entero = m.group(1)!;
    final decimales = m.group(2);
    final miles = entero.contains('.');
    final valor = double.parse('${entero.replaceAll('.', '')}.${decimales?.substring(1) ?? '0'}');
    final nDec = decimales == null ? 0 : decimales.length - 1;
    String formato(double v) {
      var s = v.toStringAsFixed(nDec).replaceAll('.', ',');
      if (miles) {
        final partes = s.split(',');
        final e = partes.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
        s = partes.length > 1 ? '$e,${partes[1]}' : e;
      }
      return texto.replaceRange(m.start, m.end, s);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: valor),
      duration: duracion,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(formato(v), style: estilo),
    );
  }
}

/// Se achica levemente mientras se presiona (respuesta táctil).
class Presionable extends StatefulWidget {
  final Widget child;
  final bool activo;
  const Presionable({super.key, required this.child, this.activo = true});

  @override
  State<Presionable> createState() => _PresionableState();
}

class _PresionableState extends State<Presionable> {
  bool _presionado = false;

  void _cambiar(bool v) {
    if (_presionado != v) setState(() => _presionado = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.activo) return widget.child;
    return Listener(
      onPointerDown: (_) => _cambiar(true),
      onPointerUp: (_) => _cambiar(false),
      onPointerCancel: (_) => _cambiar(false),
      child: AnimatedScale(
        scale: _presionado ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Muestra a su hijo de izquierda a derecha al aparecer (gráficos que "se trazan").
class Revelar extends StatelessWidget {
  final Widget child;
  final Duration duracion;
  const Revelar({super.key, required this.child, this.duracion = const Duration(milliseconds: 1000)});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracion,
      curve: Curves.easeInOutCubic,
      child: child,
      builder: (context, v, hijo) => ClipRect(
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: _Recorte(fraccion: v, child: hijo!),
        ),
      ),
    );
  }
}

class _Recorte extends SingleChildRenderObjectWidget {
  final double fraccion;
  const _Recorte({required this.fraccion, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRecorte(fraccion);

  @override
  void updateRenderObject(BuildContext context, _RenderRecorte r) => r.fraccion = fraccion;
}

/// Ocupa todo su espacio pero pinta solo la fracción izquierda.
class _RenderRecorte extends RenderProxyBox {
  _RenderRecorte(this._fraccion);
  double _fraccion;
  set fraccion(double v) {
    if (v == _fraccion) return;
    _fraccion = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_fraccion >= 1) return super.paint(context, offset);
    context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTWH(0, -40, size.width * _fraccion, size.height + 80),
      super.paint,
    );
  }
}
