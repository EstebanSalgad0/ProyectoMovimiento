import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/tema/colores.dart';
import '../../core/utils/adaptable.dart';
import '../../core/widgets/logo.dart';

/// Estructura de las 4 secciones principales. En el teléfono, con la barra de
/// navegación abajo; en tablet y computador, con una barra lateral (con los
/// nombres de las secciones si hay espacio).
class ShellPantalla extends StatelessWidget {
  final StatefulNavigationShell shell;

  const ShellPantalla({super.key, required this.shell});

  static const _secciones = [
    (Icons.home_outlined, Icons.home_rounded, 'Inicio'),
    (Icons.fitness_center_outlined, Icons.fitness_center_rounded, 'Entrenar'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Progreso'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Cuenta'),
  ];

  void _ir(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final tipo = context.tipoPantalla;
    if (tipo == TipoPantalla.telefono) return _conBarraInferior(context);

    final p = context.paleta;
    final extendida = tipo == TipoPantalla.escritorio;
    final mq = MediaQuery.of(context);
    return Scaffold(
      body: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.superficie,
              border: Border(right: BorderSide(color: p.borde)),
            ),
            child: SafeArea(
              right: false,
              child: NavigationRail(
                extended: extendida,
                minExtendedWidth: 232,
                selectedIndex: shell.currentIndex,
                onDestinationSelected: _ir,
                labelType: extendida ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                groupAlignment: -0.85,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 20),
                  child: extendida ? const _Marca() : const LogoMovimiento(tamano: 44),
                ),
                destinations: [
                  for (final (icono, seleccionado, nombre) in _secciones)
                    NavigationRailDestination(
                      icon: Icon(icono),
                      selectedIcon: Icon(seleccionado),
                      label: Text(nombre),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                    ),
                ],
              ),
            ),
          ),
          // Las pantallas miden su ancho con MediaQuery: se les da el del área
          // de contenido, sin la barra lateral.
          Expanded(
            child: LayoutBuilder(
              builder: (context, r) => MediaQuery(
                data: mq.copyWith(
                  size: Size(r.maxWidth, mq.size.height),
                  padding: mq.padding.copyWith(left: 0),
                  viewPadding: mq.viewPadding.copyWith(left: 0),
                ),
                child: shell,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _conBarraInferior(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.paleta.borde)),
      ),
      child: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: _ir,
        destinations: [
          for (final (icono, seleccionado, nombre) in _secciones)
            NavigationDestination(icon: Icon(icono), selectedIcon: Icon(seleccionado), label: nombre),
        ],
      ),
    ),
  );
}

/// Logo y nombre de la app en la barra lateral extendida.
class _Marca extends StatelessWidget {
  const _Marca();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: Row(
      children: [
        const LogoMovimiento(tamano: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppConfig.nombreApp, style: context.textos.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text(
                AppConfig.lema,
                style: context.textos.labelSmall?.copyWith(color: context.paleta.textoSecundario),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
