import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/tema/tema.dart';
import 'core/widgets/celebrador_logros.dart';
import 'estado/proveedores.dart';
import 'rutas.dart';
import 'core/utils/adaptable.dart';

class MiApp extends ConsumerWidget {
  const MiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(ajustesProvider.select((a) => a.tema));
    return MaterialApp.router(
      title: AppConfig.nombreCompleto,
      debugShowCheckedModeBanner: false,
      theme: AppTema.claro,
      darkTheme: AppTema.oscuro,
      themeMode: tema,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        final app = CelebradorLogros(child: child ?? const SizedBox.shrink());
        // En pantallas anchas los avisos no cruzan toda la pantalla.
        if (!context.pantallaAmplia) return app;
        final tema = Theme.of(context);
        return Theme(
          data: tema.copyWith(snackBarTheme: tema.snackBarTheme.copyWith(width: 520)),
          child: app,
        );
      },
      locale: const Locale('es', 'CL'),
      supportedLocales: const [Locale('es', 'CL'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
