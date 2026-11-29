import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/tema.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/boton_principal.dart';
import '../../core/widgets/logo.dart';
import '../../core/widgets/ilustracion_ejercicio.dart';
import '../../core/widgets/tarjeta.dart';
import '../../demo/datos_demo.dart';
import '../../estado/proveedores.dart';
import '../../servicios/auth_servicio.dart';
import '../../rutas.dart';

class LoginPantalla extends ConsumerStatefulWidget {
  const LoginPantalla({super.key});

  @override
  ConsumerState<LoginPantalla> createState() => _LoginPantallaState();
}

class _LoginPantallaState extends ConsumerState<LoginPantalla> {
  final _formulario = GlobalKey<FormState>();
  final _usuarioCtrl = TextEditingController();
  final _contrasenaCtrl = TextEditingController();
  bool _verContrasena = false;
  bool _cargando = false;
  bool _preparandoDemo = false;
  String? _error;

  @override
  void dispose() {
    _usuarioCtrl.dispose();
    _contrasenaCtrl.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    FocusScope.of(context).unfocus();
    if (!_formulario.currentState!.validate()) return;
    final usuario = AuthLocal.normalizar(_usuarioCtrl.text);
    setState(() {
      _cargando = true;
      _preparandoDemo = ref.read(sembradorDemoProvider).pendiente(usuario);
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).iniciarSesion(_usuarioCtrl.text, _contrasenaCtrl.text);
      // El router redirige a inicio al detectar la sesión.
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _preparandoDemo = false;
        });
      }
    }
  }

  void _entrarComo(CuentaDemo cuenta) {
    if (_cargando) return;
    _usuarioCtrl.text = cuenta.usuario;
    _contrasenaCtrl.text = contrasenaDemo;
    _ingresar();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Encabezado con degradado e ilustración
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: p.gradiente,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 12, 56),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppColores.blanco.withValues(alpha: 0.35), width: 1.5),
                              ),
                              child: const LogoMovimiento(tamano: 60),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              AppConfig.nombreApp,
                              style: context.textos.headlineMedium?.copyWith(color: AppColores.blanco),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              AppConfig.lema,
                              style: context.textos.bodyMedium?.copyWith(
                                color: AppColores.blanco.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(
                        width: 130,
                        height: 150,
                        child: HaloClaro(
                          child: IlustracionEjercicio(ejercicioId: 'zancada', animada: true, conFondo: false),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -32),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Medidas.margen),
                child: Column(
                  children: [
                    Tarjeta(
                      padding: const EdgeInsets.all(22),
                      child: Form(
                        key: _formulario,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Iniciar sesión', style: context.textos.titleLarge),
                              const SizedBox(height: 4),
                              Text('Ingresa para continuar con tus sesiones.', style: context.textos.bodySmall),
                              const SizedBox(height: 22),
                              TextFormField(
                                controller: _usuarioCtrl,
                                autofillHints: const [AutofillHints.username],
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Usuario',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresa tu usuario' : null,
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _contrasenaCtrl,
                                obscureText: !_verContrasena,
                                autofillHints: const [AutofillHints.password],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _ingresar(),
                                decoration: InputDecoration(
                                  labelText: 'Contraseña',
                                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                                  suffixIcon: IconButton(
                                    tooltip: _verContrasena ? 'Ocultar contraseña' : 'Mostrar contraseña',
                                    icon: Icon(
                                      _verContrasena ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                    ),
                                    onPressed: () => setState(() => _verContrasena = !_verContrasena),
                                  ),
                                ),
                                validator: (v) => (v == null || v.isEmpty) ? 'Ingresa tu contraseña' : null,
                              ),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 200),
                                child: _error == null
                                    ? const SizedBox(height: 22)
                                    : Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        child: Row(
                                          children: [
                                            Icon(Icons.error_outline_rounded, color: p.peligro, size: 18),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _error!,
                                                style: context.textos.bodySmall?.copyWith(color: p.peligro),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                              ),
                              BotonPrincipal(texto: 'Ingresar', cargando: _cargando, onPressed: _ingresar),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 200),
                                child: _preparandoDemo
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 10),
                                        child: Text(
                                          'Preparando los datos de demostración…',
                                          textAlign: TextAlign.center,
                                          style: context.textos.bodySmall?.copyWith(color: p.primario),
                                        ),
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                              const SizedBox(height: 6),
                              Center(
                                child: TextButton(
                                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'La recuperación de contraseña llegará con el backend de usuarios.',
                                      ),
                                    ),
                                  ),
                                  child: const Text('¿Olvidaste tu contraseña?'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _CuentasDemo(onElegir: _entrarComo),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('¿No tienes cuenta?', style: context.textos.bodyMedium),
                        TextButton(onPressed: () => context.push(Rutas.registro), child: const Text('Crear cuenta')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Acceso directo a las cuentas de demostración (datos ficticios).
class _CuentasDemo extends StatelessWidget {
  final void Function(CuentaDemo) onElegir;
  const _CuentasDemo({required this.onElegir});

  static const _colores = {'maria.demo': 3, 'carlos.demo': 1};

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Tarjeta(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: p.primarioSuave, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.science_outlined, color: p.primario, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cuentas de demostración', style: context.textos.titleSmall),
                    Text('Historial ficticio · clave $contrasenaDemo', style: context.textos.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final c in cuentasDemo)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onElegir(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: gradienteAvatar(_colores[c.usuario] ?? 0),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        c.nombre.split(' ').take(2).map((x) => x[0]).join(),
                        style: const TextStyle(color: AppColores.blanco, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.nombre, style: context.textos.titleSmall),
                          Text(c.resumen, style: context.textos.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded, color: p.primario, size: 20),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
