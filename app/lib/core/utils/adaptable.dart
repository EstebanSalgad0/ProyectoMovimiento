import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Tipo de pantalla según el ancho disponible.
enum TipoPantalla {
  /// Teléfono (menos de 600 px): una columna y barra de navegación abajo.
  telefono,

  /// Tablet o ventana mediana (600–1023 px): navegación lateral compacta.
  tablet,

  /// Computador (1024 px o más): navegación lateral con nombres.
  escritorio,
}

/// Anchos de referencia del diseño adaptable.
class Anchos {
  static const tablet = 600.0;
  static const escritorio = 1024.0;

  /// Columna de lectura: listas, formularios y detalles.
  static const lectura = 760.0;

  /// Contenido en dos columnas o grillas.
  static const contenido = 1180.0;

  /// Desde aquí una pantalla puede repartir su contenido en dos columnas.
  static const dosColumnas = 900.0;
}

extension PantallaAdaptable on BuildContext {
  /// Ancho del área donde se dibuja la pantalla (sin la navegación lateral).
  double get anchoVista => MediaQuery.sizeOf(this).width;

  TipoPantalla get tipoPantalla => tipoPara(anchoVista);

  /// Tablet o computador.
  bool get pantallaAmplia => anchoVista >= Anchos.tablet;

  /// Relleno [base] con márgenes laterales que centran el contenido en un
  /// ancho de [maximo]. Se usa en el `padding` de las listas: así la zona que
  /// responde a la rueda del mouse sigue ocupando todo el ancho.
  EdgeInsets centrado(EdgeInsets base, {double maximo = Anchos.lectura}) {
    final lateral = (anchoVista - maximo) / 2;
    return base.copyWith(left: math.max(base.left, lateral), right: math.max(base.right, lateral));
  }
}

TipoPantalla tipoPara(double ancho) => ancho >= Anchos.escritorio
    ? TipoPantalla.escritorio
    : ancho >= Anchos.tablet
    ? TipoPantalla.tablet
    : TipoPantalla.telefono;

/// Limita [child] a [maximo] de ancho y lo centra (para lo que no es una lista).
class AnchoMaximo extends StatelessWidget {
  final double maximo;
  final Widget child;
  final AlignmentGeometry alineacion;

  const AnchoMaximo({
    super.key,
    this.maximo = Anchos.lectura,
    this.alineacion = Alignment.topCenter,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Align(
    alignment: alineacion,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maximo),
      child: child,
    ),
  );
}

/// Muestra [primera] y [segunda] lado a lado si hay espacio (al menos
/// [Anchos.dosColumnas]) y una debajo de la otra si no.
class DosColumnas extends StatelessWidget {
  final Widget primera;
  final Widget segunda;
  final double espacio;

  /// Proporción de la primera columna (la segunda ocupa el resto).
  final int flexPrimera;
  final int flexSegunda;

  const DosColumnas({
    super.key,
    required this.primera,
    required this.segunda,
    this.espacio = 24,
    this.flexPrimera = 1,
    this.flexSegunda = 1,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, r) => r.maxWidth >= Anchos.dosColumnas - 80
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: flexPrimera, child: primera),
              SizedBox(width: espacio),
              Expanded(flex: flexSegunda, child: segunda),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primera,
              SizedBox(height: espacio * 0.6),
              segunda,
            ],
          ),
  );
}
