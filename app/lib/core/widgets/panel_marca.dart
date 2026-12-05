import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../tema/colores.dart';
import '../tema/tipografia.dart';
import 'ilustracion_ejercicio.dart';
import 'logo.dart';

/// Panel con la marca y lo que hace la app, sobre el degradado. Se muestra al
/// costado del inicio de sesión en pantallas anchas (computador o tablet
/// horizontal).
class PanelMarca extends StatelessWidget {
  const PanelMarca({super.key});

  @override
  Widget build(BuildContext context) {
    const blanco = AppColores.blanco;
    TextStyle estilo(double t, FontWeight p, [double alfa = 1]) => TextStyle(
      fontFamily: AppTipo.familia,
      fontSize: t,
      fontWeight: p,
      color: blanco.withValues(alpha: alfa),
      height: 1.25,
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

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: context.paleta.gradiente,
        borderRadius: const BorderRadius.only(topRight: Radius.circular(40), bottomRight: Radius.circular(40)),
      ),
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, r) {
            // La animación solo si queda espacio al lado del texto.
            final conIlustracion = r.maxWidth >= 680 && r.maxHeight >= 520;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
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
                          punto(
                            Icons.videocam_rounded,
                            'Correcciones en vivo con la cámara del computador o del teléfono',
                          ),
                          punto(Icons.repeat_rounded, 'Cuenta repeticiones y evalúa cada una'),
                          punto(
                            Icons.shield_outlined,
                            'Las imágenes se analizan en tu dispositivo: no se envían a ningún servidor',
                          ),
                          punto(Icons.install_mobile_rounded, 'Instálala desde el navegador para usarla como app'),
                          const SizedBox(height: 18),
                          Text(AppConfig.avisoMedico, style: estilo(12, FontWeight.w400, 0.65)),
                        ],
                      ),
                    ),
                    if (conIlustracion) ...[
                      const SizedBox(width: 40),
                      const SizedBox(
                        width: 220,
                        height: 300,
                        child: HaloClaro(
                          child: IlustracionEjercicio(ejercicioId: 'sentadilla', animada: true, conFondo: false),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
