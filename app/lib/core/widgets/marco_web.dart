import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../tema/colores.dart';
import '../tema/tipografia.dart';
import 'logo.dart';

/// En pantallas anchas (computador, tablet horizontal) la app se muestra con
/// el ancho de un teléfono, centrada sobre un fondo de la marca, porque toda la
/// interfaz está pensada para una mano. En teléfonos ocupa toda la pantalla.
class MarcoWeb extends StatefulWidget {
  final Widget child;

  /// Ancho a partir del cual se muestra el marco.
  static const anchoMinimo = 700.0;
  static const anchoApp = 430.0;
  static const altoMaximo = 932.0;

  const MarcoWeb({super.key, required this.child});

  @override
  State<MarcoWeb> createState() => _MarcoWebState();
}

class _MarcoWebState extends State<MarcoWeb> {
  /// Conserva la navegación y el estado al entrar o salir del marco (p. ej. al
  /// cambiar el tamaño de la ventana).
  final _llave = GlobalKey(debugLabel: 'app');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, restricciones) {
      final app = KeyedSubtree(key: _llave, child: widget.child);
      return restricciones.maxWidth < MarcoWeb.anchoMinimo || !restricciones.hasBoundedHeight
          ? app
          : _enMarco(context, restricciones.biggest, app);
    },
  );

  Widget _enMarco(BuildContext context, Size tamano, Widget child) {
    const anchoApp = MarcoWeb.anchoApp;
    final mq = MediaQuery.of(context);

    final alto = (tamano.height - 48).clamp(560.0, MarcoWeb.altoMaximo);
    final conTexto = tamano.width >= 1080;
    final app = Container(
      width: anchoApp,
      height: alto,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 48, offset: Offset(0, 18))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: MediaQuery(
          data: mq.copyWith(size: Size(anchoApp, alto), padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
          child: child,
        ),
      ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColores.marino, AppColores.azul, AppColores.turquesa],
          stops: [0, 0.6, 1],
        ),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cada parte en su propio grupo de accesibilidad: las pantallas de la
            // app bloquean (BlockSemantics) lo que se dibujó antes en su mismo
            // grupo, y el lector de pantalla no leería el panel de presentación.
            if (conTexto) ...[Semantics(container: true, child: const _Presentacion()), const SizedBox(width: 72)],
            Semantics(container: true, explicitChildNodes: true, child: app),
          ],
        ),
      ),
    );
  }
}

class _Presentacion extends StatelessWidget {
  const _Presentacion();

  @override
  Widget build(BuildContext context) {
    const blanco = AppColores.blanco;
    TextStyle estilo(double t, FontWeight p, [double alfa = 1]) => TextStyle(
      fontFamily: AppTipo.familia,
      fontSize: t,
      fontWeight: p,
      color: blanco.withValues(alpha: alfa),
      height: 1.25,
      decoration: TextDecoration.none,
    );
    Widget punto(IconData icono, String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: blanco.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
            child: Icon(icono, color: blanco, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(texto, style: estilo(15, FontWeight.w500, 0.92))),
        ],
      ),
    );
    return SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LogoMovimiento(tamano: 72),
          const SizedBox(height: 22),
          Text(AppConfig.nombreApp, style: estilo(40, FontWeight.w800)),
          const SizedBox(height: 6),
          Text(AppConfig.lema, style: estilo(18, FontWeight.w500, 0.85)),
          const SizedBox(height: 32),
          punto(Icons.videocam_rounded, 'Correcciones en vivo con la cámara del computador o del teléfono'),
          punto(Icons.repeat_rounded, 'Cuenta repeticiones y evalúa cada una'),
          punto(Icons.shield_outlined, 'Las imágenes se analizan en tu dispositivo: no se envían a ningún servidor'),
          punto(Icons.install_mobile_rounded, 'Instálala desde el navegador para usarla como app'),
          const SizedBox(height: 18),
          Text(AppConfig.avisoMedico, style: estilo(12, FontWeight.w400, 0.65)),
        ],
      ),
    );
  }
}
