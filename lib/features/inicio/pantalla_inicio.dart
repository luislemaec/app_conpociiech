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
import '../../shared/widgets/etiquetas.dart';
import '../lugar_votacion/acceso_lugar_votacion.dart';
import '../organizacion/contenido_institucional.dart';

/// Inicio público: identidad oficial, el proceso electoral (lugar de votación, cuenta y
/// servicios) y accesos a Organización y Servicios. Solo contenido publicado por la organización (ver [ContenidoInstitucional]).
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
          // Todo lo del proceso electoral en una sola tarjeta, en orden de uso.
          bloque(_ProcesoElectoral(sesion: sesion)),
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

/// Proceso electoral 2026: 1) consultar el lugar de votación (hasta el fin del sufragio que
/// publica TEC), 2) iniciar sesión —o, con sesión, entrar al Tribunal Electoral— y
/// 3) ver los servicios electorales. Con sesión iniciada, el usuario y «Cerrar sesión» al pie.
class _ProcesoElectoral extends StatelessWidget {
  const _ProcesoElectoral({required this.sesion});

  final SesionController sesion;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final secundario = texto.bodySmall?.copyWith(
      color: ColoresTribunal.textoSecundario,
    );
    return SeccionCard(
      icono: Icons.how_to_vote_outlined,
      titulo: 'Proceso electoral 2026',
      children: [
        const Text(ContenidoInstitucional.procesoElectoral),
        const SizedBox(height: DisenoApp.md),
        // 1. Consulta pública del lugar de votación.
        AccesoLugarVotacion(
          construir: (context, disponibilidad) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: disponibilidad.disponible
                    ? () => context.push(Rutas.lugarVotacion)
                    : null,
                icon: const Icon(Icons.where_to_vote_outlined),
                label: const Text('Consultar lugar de votación'),
              ),
              if (!disponibilidad.disponible) ...[
                const SizedBox(height: DisenoApp.sm),
                AvisoSemantico(disponibilidad.mensaje),
              ],
            ],
          ),
        ),
        const SizedBox(height: DisenoApp.sm),
        // 2. Cuenta: iniciar sesión o, con sesión, entrar al Tribunal Electoral.
        if (!sesion.autenticado) ...[
          FilledButton.icon(
            onPressed: () => context.go(Rutas.iniciarSesion),
            icon: const Icon(Icons.login),
            label: const Text('Iniciar sesión'),
          ),
          const SizedBox(height: DisenoApp.xs),
          Text(
            'Para presidentes de mesa, administradores de iglesia y Tribunal, con su usuario TEC.',
            style: secundario,
          ),
          const SizedBox(height: DisenoApp.sm),
        ] else if (sesion.puedeAccederTribunal) ...[
          FilledButton.icon(
            onPressed: () => context.go(Rutas.tribunal),
            icon: const Icon(Icons.how_to_vote_outlined),
            label: const Text('Tribunal Electoral'),
          ),
          const SizedBox(height: DisenoApp.sm),
        ],
        // 3. Servicios electorales.
        OutlinedButton.icon(
          onPressed: () => context.go(Rutas.servicios),
          icon: const Icon(Icons.apps_outlined),
          label: const Text('Ver servicios electorales'),
        ),
        if (sesion.autenticado) ...[
          const Divider(height: DisenoApp.lg),
          // Wrap: con texto grande «Cerrar sesión» baja a la línea siguiente.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DisenoApp.sm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.person_outline,
                      size: 20,
                      color: ColoresTribunal.textoSecundario,
                    ),
                  ),
                  const SizedBox(width: DisenoApp.sm),
                  Flexible(
                    child: Text(
                      sesion.nombreUsuario ?? 'Sesión iniciada',
                      style: texto.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: sesion.cerrar,
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
