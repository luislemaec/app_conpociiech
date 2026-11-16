import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/sesion/sesion_controller.dart';
import '../../shared/tema/colores_tribunal.dart';
import '../../shared/tema/diseno_app.dart';
import '../../shared/widgets/componentes_institucionales.dart';
import '../../shared/widgets/entrada_animada.dart';
import '../../shared/widgets/logo_institucional.dart';
import '../organizacion/contenido_institucional.dart';

/// Inicio público: identidad oficial, acceso a la cuenta y accesos a Organización y
/// Servicios. Solo contenido publicado por la organización (ver [ContenidoInstitucional]).
class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key});

  @override
  Widget build(BuildContext context) {
    final sesion = context.watch<SesionController>();
    var orden = 0;
    Widget bloque(Widget hijo) => EntradaAnimada(
      retardo: Duration(milliseconds: 70 * orden++),
      child: hijo,
    );

    return ContenidoLimitado(
      child: ListView(
        padding: DisenoApp.margen(MediaQuery.sizeOf(context).width),
        children: [
          bloque(const _Identidad()),
          separacionBloque,
          // Servicio público más usado en periodo electoral: a un toque desde Inicio.
          bloque(
            TarjetaServicio(
              icono: Icons.where_to_vote_outlined,
              titulo: 'Consulte su lugar de votación',
              descripcion:
                  'Recinto y mesa donde le corresponde votar, con su número de cédula.',
              destacada: true,
              alTocar: () => context.push(Rutas.lugarVotacion),
            ),
          ),
          separacionBloque,
          bloque(_Cuenta(sesion: sesion)),
          separacionBloque,
          bloque(
            SeccionCard(
              icono: Icons.how_to_vote_outlined,
              titulo: 'Proceso electoral 2026',
              children: [
                const Text(ContenidoInstitucional.procesoElectoral),
                const SizedBox(height: DisenoApp.md),
                OutlinedButton.icon(
                  onPressed: () => context.go(Rutas.servicios),
                  icon: const Icon(Icons.apps_outlined),
                  label: const Text('Ver servicios electorales'),
                ),
              ],
            ),
          ),
          separacionBloque,
          bloque(
            TarjetaServicio(
              icono: Icons.account_balance_outlined,
              titulo: 'Organización',
              descripcion:
                  'Quiénes somos, nuestras instituciones y departamentos.',
              alTocar: () => context.go(Rutas.organizacion),
            ),
          ),
          const SizedBox(height: DisenoApp.sm),
          bloque(
            TarjetaServicio(
              icono: Icons.apps_outlined,
              titulo: 'Servicios',
              descripcion: 'Servicios electorales y gestión de su cuenta.',
              alTocar: () => context.go(Rutas.servicios),
            ),
          ),
          const SizedBox(height: DisenoApp.lg),
        ],
      ),
    );
  }
}

/// Cabecera institucional: el degradado azul de la web y los documentos de TEC, el logo
/// oficial sobre una insignia blanca (sus letras son azul oscuro), la sigla, el nombre y el
/// lema. Continúa visualmente el splash animado.
class _Identidad extends StatelessWidget {
  const _Identidad();

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(DisenoApp.radio),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [ColoresTribunal.primario, ColoresTribunal.primario800],
          ),
        ),
        child: Stack(
          children: [
            // Círculos decorativos de baja opacidad: profundidad sin recargar.
            const Positioned(
              right: -40,
              top: -40,
              child: _Circulo(diametro: 160),
            ),
            const Positioned(
              left: -30,
              bottom: -50,
              child: _Circulo(diametro: 120),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DisenoApp.lg,
                DisenoApp.lg,
                DisenoApp.lg,
                DisenoApp.lg,
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(DisenoApp.sm),
                    decoration: const BoxDecoration(
                      color: ColoresTribunal.superficie,
                      shape: BoxShape.circle,
                    ),
                    child: const LogoInstitucional(ancho: 104),
                  ),
                  const SizedBox(height: DisenoApp.md),
                  Semantics(
                    header: true,
                    child: Text(
                      ContenidoInstitucional.sigla,
                      textAlign: TextAlign.center,
                      style: texto.headlineMedium?.copyWith(
                        color: ColoresTribunal.sobreColor,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: DisenoApp.xs),
                  Text(
                    ContenidoInstitucional.subtitulo,
                    textAlign: TextAlign.center,
                    style: texto.titleMedium?.copyWith(
                      color: ColoresTribunal.sobreColor,
                    ),
                  ),
                  const SizedBox(height: DisenoApp.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DisenoApp.md,
                      vertical: DisenoApp.xs + 2,
                    ),
                    decoration: BoxDecoration(
                      color: ColoresTribunal.sobreColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(DisenoApp.lg),
                    ),
                    child: Text(
                      ContenidoInstitucional.lema,
                      textAlign: TextAlign.center,
                      style: texto.labelLarge?.copyWith(
                        color: ColoresTribunal.sobreColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Circulo extends StatelessWidget {
  const _Circulo({required this.diametro});

  final double diametro;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: diametro,
      height: diametro,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ColoresTribunal.sobreColor.withValues(alpha: 0.07),
      ),
    ),
  );
}

/// Estado de la cuenta: iniciar sesión, entrar al Tribunal o cerrar sesión.
class _Cuenta extends StatelessWidget {
  const _Cuenta({required this.sesion});

  final SesionController sesion;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return SeccionCard(
      icono: Icons.person_outline,
      titulo: 'Mi cuenta',
      children: [
        if (!sesion.autenticado) ...[
          Text(
            'Presidentes de mesa, administradores de iglesia y Tribunal pueden ingresar con su usuario TEC.',
            style: texto.bodyMedium,
          ),
          const SizedBox(height: DisenoApp.md),
          FilledButton.icon(
            onPressed: () => context.go(Rutas.iniciarSesion),
            icon: const Icon(Icons.login),
            label: const Text('Iniciar sesión'),
          ),
        ] else ...[
          if (sesion.nombreUsuario != null) ...[
            Text(sesion.nombreUsuario!, style: texto.titleMedium),
            const SizedBox(height: DisenoApp.md),
          ],
          if (sesion.puedeAccederTribunal) ...[
            FilledButton.icon(
              onPressed: () => context.go(Rutas.tribunal),
              icon: const Icon(Icons.how_to_vote_outlined),
              label: const Text('Tribunal Electoral'),
            ),
            const SizedBox(height: DisenoApp.sm),
          ],
          OutlinedButton.icon(
            onPressed: sesion.cerrar,
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ],
    );
  }
}
