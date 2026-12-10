import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../shared/tema/colores_tribunal.dart';
import '../../../shared/tema/diseno_app.dart';
import '../../../shared/widgets/componentes_institucionales.dart';
import '../../../shared/widgets/estructura_adaptativa.dart';
import '../api_tribunal.dart';
import '../widgets_tribunal.dart';

/// Mesa asignada al Presidente en el proceso activo (por su designación JRV).
///
/// Jerarquía: qué mesa es y en qué estado está → acción principal (escrutinio) → datos
/// de la jornada en una franja → junta → resultados (solo con la mesa cerrada). Dentro
/// de cada tarjeta el dato principal va en peso 700/500 y el secundario en 400 gris.
/// El padrón no se muestra en la App (datos personales; TEC responde 403): el presidente
/// usa el padrón impreso de la mesa.
class PantallaMiMesa extends StatelessWidget {
  const PantallaMiMesa({super.key});

  @override
  Widget build(BuildContext context) {
    return EstructuraAdaptativa(
      appBar: AppBar(title: const Text('Mi mesa')),
      body: VistaConsulta<MesaPresidente>(
        cargar: context.read<ApiTribunal>().mesaPresidente,
        construir: (context, mesa) => ContenidoConsulta(
          children: [
            _CabeceraMesa(mesa),
            const SizedBox(height: DisenoApp.md),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                onPressed: () => context.go(Rutas.escrutinio),
                icon: const Icon(Icons.how_to_vote_outlined),
                label: const Text('Escrutinio de la mesa'),
              ),
            ),
            separacionBloque,
            SeccionCard(
              icono: Icons.event_note_outlined,
              titulo: 'Jornada',
              children: [
                _Franja([
                  _Cifra('Electores', formatoNumero(mesa.electores)),
                  _Cifra(
                    'Apertura',
                    _hora(mesa.fechaApertura),
                    detalle: _dia(mesa.fechaApertura),
                  ),
                  _Cifra(
                    'Cierre',
                    _hora(mesa.fechaCierre),
                    detalle: _dia(mesa.fechaCierre),
                  ),
                ]),
              ],
            ),
            separacionBloque,
            _TarjetaJunta(mesa.junta),
            if (mesa.resultados case final r?) ...[
              separacionBloque,
              _TarjetaResultados(r),
            ],
          ],
        ),
      ),
    );
  }

  static String _dos(int v) => v.toString().padLeft(2, '0');

  static String _hora(DateTime? f) =>
      f == null ? '—' : '${_dos(f.hour)}:${_dos(f.minute)}';

  static String? _dia(DateTime? f) =>
      f == null ? null : '${_dos(f.day)}/${_dos(f.month)}/${f.year}';
}

/// Identificación de la mesa: nombre y estado (principal), recinto, lugar y proceso.
class _CabeceraMesa extends StatelessWidget {
  const _CabeceraMesa(this.mesa);

  final MesaPresidente mesa;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final secundario = texto.bodyMedium?.copyWith(
      color: ColoresTribunal.textoSecundario,
    );
    final lugar = mesa.ubicacion.lugar;
    final proceso = [
      mesa.proceso.nombre,
      mesa.proceso.faseVigente,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Card(
      margin: EdgeInsets.zero,
      color: ColoresTribunal.primario50,
      child: Padding(
        padding: const EdgeInsets.all(DisenoApp.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Wrap: con texto ampliado o estados largos, la etiqueta pasa debajo
            // en lugar de cortar el nombre de la mesa.
            Wrap(
              spacing: DisenoApp.sm,
              runSpacing: DisenoApp.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    mesa.ubicacion.mesa,
                    style: texto.titleLarge?.copyWith(
                      color: ColoresTribunal.azulInstitucional,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                EtiquetaEstado(mesa.estado),
              ],
            ),
            if (mesa.ubicacion.recinto case final recinto?) ...[
              const SizedBox(height: DisenoApp.xs),
              Text(
                recinto,
                style: texto.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
              ),
            ],
            if (lugar.isNotEmpty) Text(lugar, style: secundario),
            if (proceso.isNotEmpty) ...[
              const SizedBox(height: DisenoApp.sm),
              Text(proceso, style: secundario),
            ],
          ],
        ),
      ),
    );
  }
}

/// Junta: el nombre es lo principal (500); el cargo, secundario. Presidente primero,
/// luego secretario y vocales; las iniciales identifican a cada miembro sin fotos.
class _TarjetaJunta extends StatelessWidget {
  const _TarjetaJunta(this.junta);

  final List<MiembroJunta> junta;

  static int _orden(String? cargo) {
    final c = cargo?.toUpperCase() ?? '';
    if (c.contains('PRESIDENT')) return 0;
    if (c.contains('SECRETARI')) return 1;
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    final miembros = [...junta]
      ..sort((a, b) => _orden(a.cargo).compareTo(_orden(b.cargo)));
    return SeccionCard(
      icono: Icons.groups_2_outlined,
      titulo: 'Junta Receptora del Voto',
      children: [
        if (miembros.isEmpty)
          Text(
            'Aún no hay miembros designados.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: ColoresTribunal.textoSecundario,
            ),
          )
        else
          for (var i = 0; i < miembros.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 52),
            _Miembro(miembros[i], destacado: _orden(miembros[i].cargo) == 0),
          ],
      ],
    );
  }
}

class _Miembro extends StatelessWidget {
  const _Miembro(this.miembro, {required this.destacado});

  final MiembroJunta miembro;
  final bool destacado;

  static String _iniciales(String? nombre) {
    final partes = (nombre ?? '').trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    if (partes.isEmpty) return '?';
    return partes.take(2).map((p) => p[0].toUpperCase()).join();
  }

  static String _cargo(String? cargo) {
    final t = (cargo ?? 'Miembro').trim().toLowerCase();
    return t.isEmpty ? 'Miembro' : t[0].toUpperCase() + t.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DisenoApp.sm + 2),
        child: Row(
          children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 18,
                backgroundColor: destacado
                    ? ColoresTribunal.primario
                    : ColoresTribunal.primario50,
                child: Text(
                  _iniciales(miembro.nombre),
                  style: texto.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: destacado
                        ? ColoresTribunal.sobreColor
                        : ColoresTribunal.primario,
                  ),
                ),
              ),
            ),
            const SizedBox(width: DisenoApp.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    miembro.nombre ?? '—',
                    style: texto.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: ColoresTribunal.textoFuerte,
                    ),
                  ),
                  Text(
                    _cargo(miembro.cargo),
                    style: texto.bodySmall?.copyWith(
                      color: destacado
                          ? ColoresTribunal.primario
                          : ColoresTribunal.textoSecundario,
                      fontWeight: destacado ? FontWeight.w500 : null,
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

/// Resultados: lo principal son los votos por lista (cifra 700 y barra proporcional);
/// lo secundario, los totales en una franja. Nulos y blancos en gris, después de las
/// listas, como en el acta. El porcentaje es sobre los votos registrados.
class _TarjetaResultados extends StatelessWidget {
  const _TarjetaResultados(this.r);

  final ResultadosMesa r;

  @override
  Widget build(BuildContext context) {
    return SeccionCard(
      icono: Icons.bar_chart_outlined,
      titulo: 'Resultados de la mesa',
      children: [
        _Franja([
          _Cifra('Sufragantes', formatoNumero(r.sufragantes)),
          _Cifra('Registrados', formatoNumero(r.votosRegistrados)),
          _Cifra('Válidos', formatoNumero(r.votosValidos)),
        ]),
        const SizedBox(height: DisenoApp.md),
        for (final c in r.categorias)
          _BarraVotos(categoria: c, total: r.votosRegistrados),
      ],
    );
  }
}

class _BarraVotos extends StatelessWidget {
  const _BarraVotos({required this.categoria, required this.total});

  final VotosCategoria categoria;
  final int total;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final proporcion = total <= 0
        ? 0.0
        : (categoria.votos / total).clamp(0.0, 1.0);
    final porcentaje =
        '${(proporcion * 100).toStringAsFixed(1).replaceAll('.', ',')} %';
    final lista = categoria.esLista;
    return Semantics(
      label:
          '${categoria.categoria}: ${formatoNumero(categoria.votos)} votos, $porcentaje',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DisenoApp.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    categoria.categoria,
                    style: texto.bodyMedium?.copyWith(
                      fontWeight: lista ? FontWeight.w500 : null,
                      color: lista
                          ? ColoresTribunal.textoFuerte
                          : ColoresTribunal.textoSecundario,
                    ),
                  ),
                ),
                const SizedBox(width: DisenoApp.sm),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatoNumero(categoria.votos),
                        style: texto.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: lista
                              ? ColoresTribunal.textoFuerte
                              : ColoresTribunal.textoSecundario,
                        ),
                      ),
                      TextSpan(
                        text: '  $porcentaje',
                        style: texto.bodySmall?.copyWith(
                          color: ColoresTribunal.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: DisenoApp.xs + 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: proporcion,
                minHeight: 6,
                backgroundColor: ColoresTribunal.primario50,
                color: lista
                    ? ColoresTribunal.primario
                    : ColoresTribunal.secundario,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Franja de cifras: cada una con su ancho natural y, si no caben en una fila, pasan a
/// la siguiente (nunca se corta una palabra, ni con el texto ampliado).
class _Franja extends StatelessWidget {
  const _Franja(this.cifras);

  final List<_Cifra> cifras;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: DisenoApp.xl,
      runSpacing: DisenoApp.md,
      children: cifras,
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.etiqueta, this.valor, {this.detalle});

  final String etiqueta;
  final String valor;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final gris = texto.bodySmall?.copyWith(
      color: ColoresTribunal.textoSecundario,
    );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: gris),
          const SizedBox(height: 2),
          Text(
            valor,
            style: texto.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: ColoresTribunal.textoFuerte,
            ),
          ),
          if (detalle case final d?) Text(d, style: gris),
        ],
      ),
    );
  }
}
