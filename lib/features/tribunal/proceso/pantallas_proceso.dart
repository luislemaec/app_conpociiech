import 'package:flutter/material.dart';
import '../../../shared/widgets/estructura_adaptativa.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../shared/tema/colores_tribunal.dart';
import '../../../shared/tema/diseno_app.dart';
import '../api_tribunal.dart';
import '../widgets_tribunal.dart';
import '../../../shared/widgets/estados_app.dart';

/// Resumen del proceso activo para Tribunal y Administrador.
class PantallaProceso extends StatelessWidget {
  const PantallaProceso({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiTribunal>();
    return EstructuraAdaptativa(
      appBar: AppBar(title: const Text('Proceso electoral')),
      body: VistaConsulta<ResumenProceso>(
        cargar: api.resumenProceso,
        construir: (context, r) => ContenidoConsulta(
          children: [
            if (r.alertas.isNotEmpty) _Alertas(r.alertas),
            Seccion(
              titulo: r.proceso.nombre,
              children: [
                Dato('Fase vigente', r.proceso.faseVigente),
                const SizedBox(height: 8),
                Indicadores({
                  'Iglesias': formatoNumero(r.iglesias),
                  'Recintos': formatoNumero(r.recintos),
                  'Mesas': formatoNumero(r.mesas),
                  'Electores': formatoNumero(r.electores),
                  'Juntas completas':
                      '${formatoNumero(r.mesasConJuntaCompleta)} / ${formatoNumero(r.mesas)}',
                  'Mesas cerradas':
                      '${formatoNumero(r.mesasCerradas)} (${r.porcentajeEscrutinio} %)',
                }),
              ],
            ),
            if (r.mesasPorEstado.isNotEmpty)
              Seccion(
                titulo: 'Mesas por estado',
                children: [
                  for (final e in r.mesasPorEstado.entries)
                    Dato(EstadoMesa.etiqueta(e.key), formatoNumero(e.value)),
                ],
              ),
            FilledButton.icon(
              onPressed: () => context.go(Rutas.avanceMesas),
              icon: const Icon(Icons.table_rows_outlined),
              label: const Text('Avance de mesas'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.go(Rutas.resultados),
              icon: const Icon(Icons.bar_chart),
              label: const Text('Resultados consolidados'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pendientes del proceso (las alertas del dashboard web). Tocar una abre el avance de mesas.
class _Alertas extends StatelessWidget {
  const _Alertas(this.alertas);

  final List<AlertaProceso> alertas;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Seccion(
      titulo: 'Alertas',
      children: [
        for (final a in alertas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              a.critica ? Icons.error_outline : Icons.warning_amber_outlined,
              color: a.critica ? esquema.error : esquema.tertiary,
              semanticLabel: a.critica ? 'Crítica' : 'Advertencia',
            ),
            title: Text(a.texto),
            trailing: a.cantidad > 0
                ? Text(
                    formatoNumero(a.cantidad),
                    style: Theme.of(context).textTheme.titleMedium,
                  )
                : null,
            onTap: () => context.go(Rutas.avanceMesas),
          ),
      ],
    );
  }
}

/// Fase de cada mesa (calculada por TEC, igual que la columna Situación de actaE). La lista es
/// el espacio de trabajo: arriba solo una línea de avance, los filtros activos como chips y la
/// franja de fases; cantón y recinto se eligen en una hoja inferior que se cierra al aplicar.
/// Todo se filtra y cuenta en el dispositivo sobre una sola consulta; la App no deduce la fase
/// de otros datos.
class PantallaAvanceMesas extends StatefulWidget {
  const PantallaAvanceMesas({super.key});

  @override
  State<PantallaAvanceMesas> createState() => _PantallaAvanceMesasState();
}

/// Cantón y recinto elegidos (null = todos).
typedef _Ubicacion = ({String? canton, String? recinto});

class _PantallaAvanceMesasState extends State<PantallaAvanceMesas> {
  String? _canton;
  String? _recinto;

  /// Código de fase de TEC; null = todas. Filtro exacto, como en actaE.
  String? _fase;

  /// Última lista recibida de TEC: la hoja de filtros arma sus opciones con ella.
  List<AvanceMesa>? _mesas;

  int get _filtrosActivos =>
      (_canton == null ? 0 : 1) + (_recinto == null ? 0 : 1);

  static bool _enUbicacion(AvanceMesa m, _Ubicacion u) =>
      (u.canton == null || m.ubicacion.canton == u.canton) &&
      (u.recinto == null || m.ubicacion.recinto == u.recinto);

  Future<void> _abrirFiltros() async {
    final mesas = _mesas;
    if (mesas == null) return;
    final elegido = await showModalBottomSheet<_Ubicacion>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _HojaFiltros(
        mesas: mesas,
        inicial: (canton: _canton, recinto: _recinto),
        contar: (u) => mesas
            .where(
              (m) =>
                  _enUbicacion(m, u) &&
                  (_fase == null || m.fase?.fase == _fase),
            )
            .length,
      ),
    );
    if (elegido == null || !mounted) return;
    setState(() {
      _canton = elegido.canton;
      _recinto = elegido.recinto;
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiTribunal>();
    final activos = _filtrosActivos;
    return EstructuraAdaptativa(
      appBar: AppBar(
        title: const Text('Avance de mesas'),
        actions: [
          IconButton(
            tooltip: activos == 0
                ? 'Filtros'
                : 'Filtros, $activos ${activos == 1 ? 'activo' : 'activos'}',
            onPressed: _abrirFiltros,
            icon: Badge(
              isLabelVisible: activos > 0,
              label: Text('$activos'),
              child: const Icon(Icons.tune),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: VistaConsulta<List<AvanceMesa>>(
        cargar: api.avanceMesas,
        construir: (context, mesas) {
          _mesas = mesas;
          final ubicacion = (canton: _canton, recinto: _recinto);
          // Mesas del cantón y recinto elegidos: base de los contadores por fase.
          final enAlcance = mesas
              .where((m) => _enUbicacion(m, ubicacion))
              .toList();
          final porFase = <String, int>{};
          var validadas = 0;
          for (final m in enAlcance) {
            if (m.fase case final f?) {
              porFase[f.fase] = (porFase[f.fase] ?? 0) + 1;
              if (f.oficial) validadas++;
            }
          }
          // Textos de TEC cuando llegan; el catálogo solo completa fases sin mesas.
          final etiquetas = {
            ...FaseEscrutinio.catalogo,
            for (final m in mesas)
              if (m.fase case final f?) f.fase: f.etiqueta,
          };
          final visibles = _fase == null
              ? enAlcance
              : enAlcance.where((m) => m.fase?.fase == _fase).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ResumenAvance(
                visibles: visibles.length,
                total: mesas.length,
                validadas: validadas,
                enAlcance: enAlcance.length,
              ),
              if (activos > 0)
                _FiltrosActivos(
                  canton: _canton,
                  recinto: _recinto,
                  quitarCanton: () => setState(() {
                    _canton = null;
                    _recinto = null;
                  }),
                  quitarRecinto: () => setState(() => _recinto = null),
                ),
              _FiltroFase(
                seleccion: _fase,
                total: enAlcance.length,
                etiquetas: etiquetas,
                cantidades: porFase,
                cambiar: (v) => setState(() => _fase = v),
              ),
              const Divider(height: 1),
              Expanded(
                child: visibles.isEmpty
                    ? const EstadoVacio(
                        mensaje:
                            'No hay resultados para los filtros seleccionados.',
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: visibles.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 16, endIndent: 16),
                        itemBuilder: (context, i) => _FilaMesa(visibles[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Una línea de contexto: mesas mostradas y avance a dato oficial del alcance filtrado.
class _ResumenAvance extends StatelessWidget {
  const _ResumenAvance({
    required this.visibles,
    required this.total,
    required this.validadas,
    required this.enAlcance,
  });

  final int visibles;
  final int total;
  final int validadas;
  final int enAlcance;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final avance = enAlcance == 0 ? 0.0 : validadas / enAlcance;
    final porcentaje = (avance * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: DisenoApp.sm,
            children: [
              Text(
                '${formatoNumero(visibles)} de ${formatoNumero(total)} mesas',
                style: texto.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                '${formatoNumero(validadas)} validadas · $porcentaje %',
                style: texto.bodySmall?.copyWith(
                  color: ColoresTribunal.textoSecundario,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Avance a dato oficial',
            value: '$porcentaje %',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: avance,
                minHeight: 6,
                backgroundColor: ColoresTribunal.primario100,
                color: ColoresTribunal.exito,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cantón y recinto aplicados, como chips que se quitan con un toque.
class _FiltrosActivos extends StatelessWidget {
  const _FiltrosActivos({
    required this.canton,
    required this.recinto,
    required this.quitarCanton,
    required this.quitarRecinto,
  });

  final String? canton;
  final String? recinto;
  final VoidCallback quitarCanton;
  final VoidCallback quitarRecinto;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icono, String texto, VoidCallback quitar) => InputChip(
      avatar: Icon(icono, size: 18),
      label: Text(texto, overflow: TextOverflow.ellipsis),
      onDeleted: quitar,
      deleteButtonTooltipMessage: 'Quitar filtro',
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (canton != null) chip(Icons.map_outlined, canton!, quitarCanton),
          if (recinto != null)
            chip(Icons.apartment_outlined, recinto!, quitarRecinto),
        ],
      ),
    );
  }
}

/// Hoja inferior con Cantón y Recinto. Cambia una copia local: «Ver N mesas» la aplica y
/// cierra; deslizar hacia abajo o tocar fuera la descarta.
class _HojaFiltros extends StatefulWidget {
  const _HojaFiltros({
    required this.mesas,
    required this.inicial,
    required this.contar,
  });

  final List<AvanceMesa> mesas;
  final _Ubicacion inicial;
  final int Function(_Ubicacion ubicacion) contar;

  @override
  State<_HojaFiltros> createState() => _HojaFiltrosState();
}

class _HojaFiltrosState extends State<_HojaFiltros> {
  late String? _canton = widget.inicial.canton;
  late String? _recinto = widget.inicial.recinto;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final cantones = {
      for (final m in widget.mesas) ?m.ubicacion.canton,
    }.toList()..sort();
    final recintos = {
      for (final m in widget.mesas)
        if (_canton == null || m.ubicacion.canton == _canton)
          ?m.ubicacion.recinto,
    }.toList()..sort();
    final ubicacion = (
      canton: _canton,
      recinto: recintos.contains(_recinto) ? _recinto : null,
    );
    final cantidad = widget.contar(ubicacion);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Filtros',
            style: texto.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Elija dónde revisar el avance. La fase se elige en la franja de la lista.',
            style: texto.bodySmall?.copyWith(
              color: ColoresTribunal.textoSecundario,
            ),
          ),
          const SizedBox(height: 16),
          _Filtro(
            etiqueta: 'Cantón',
            icono: Icons.map_outlined,
            valor: _canton,
            opciones: cantones,
            cambiar: (v) => setState(() {
              _canton = v;
              _recinto = null;
            }),
          ),
          const SizedBox(height: 12),
          _Filtro(
            etiqueta: 'Recinto',
            icono: Icons.apartment_outlined,
            valor: ubicacion.recinto,
            opciones: recintos,
            cambiar: (v) => setState(() => _recinto = v),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ubicacion),
            child: Text(
              'Ver ${formatoNumero(cantidad)} ${cantidad == 1 ? 'mesa' : 'mesas'}',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _canton == null && _recinto == null
                ? null
                : () => setState(() {
                    _canton = null;
                    _recinto = null;
                  }),
            child: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }
}

class _Filtro extends StatelessWidget {
  const _Filtro({
    required this.etiqueta,
    required this.icono,
    required this.valor,
    required this.opciones,
    required this.cambiar,
  });

  final String etiqueta;
  final IconData icono;
  final String? valor;
  final List<String> opciones;
  final ValueChanged<String?> cambiar;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      key: ValueKey('$etiqueta-$valor-${opciones.length}'),
      initialValue: valor,
      isExpanded: true,
      decoration: InputDecoration(labelText: etiqueta, prefixIcon: Icon(icono)),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
        for (final o in opciones)
          DropdownMenuItem<String?>(
            value: o,
            child: Text(o, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: cambiar,
    );
  }
}

/// Franja deslizable de fases con el número de mesas de cada una (Todas + las cinco fases de
/// TEC en orden oficial). Los contadores salen de la misma lista que se muestra.
class _FiltroFase extends StatelessWidget {
  const _FiltroFase({
    required this.seleccion,
    required this.total,
    required this.etiquetas,
    required this.cantidades,
    required this.cambiar,
  });

  final String? seleccion;
  final int total;
  final Map<String, String> etiquetas;
  final Map<String, int> cantidades;
  final ValueChanged<String?> cambiar;

  @override
  Widget build(BuildContext context) {
    Widget opcion(String? codigo, String texto, int cantidad) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$texto (${formatoNumero(cantidad)})'),
        avatar: codigo == null
            ? null
            : Icon(EtiquetaFase.icono(codigo), size: 18),
        showCheckmark: false,
        selected: seleccion == codigo,
        onSelected: (_) => cambiar(codigo),
      ),
    );
    return Semantics(
      container: true,
      label: 'Filtrar por fase',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            opcion(null, 'Todas', total),
            for (final f in FaseEscrutinio.catalogo.keys)
              opcion(f, etiquetas[f]!, cantidades[f] ?? 0),
          ],
        ),
      ),
    );
  }
}

/// Mesa: nombre y fase a la vista; recinto, lugar y junta como dato secundario.
class _FilaMesa extends StatelessWidget {
  const _FilaMesa(this.mesa);

  final AvanceMesa mesa;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final m = mesa;
    final secundario = texto.bodySmall?.copyWith(
      color: ColoresTribunal.textoSecundario,
    );
    return InkWell(
      onTap: m.ubicacion.mesaId == null
          ? null
          : () => context.go(Rutas.detalleMesa(m.ubicacion.mesaId!)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        m.ubicacion.mesa,
                        style: texto.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      // Fase calculada por TEC (misma que la columna Situación de actaE).
                      if (m.fase != null) EtiquetaFase(m.fase!, compacta: true),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [m.ubicacion.recinto, m.ubicacion.lugar]
                        .whereType<String>()
                        .where((t) => t.isNotEmpty)
                        .join(' · '),
                    style: texto.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          m.juntaRegistrada
                              ? Icons.groups_outlined
                              : Icons.group_off_outlined,
                          size: 16,
                          color: m.juntaRegistrada
                              ? ColoresTribunal.textoSecundario
                              : ColoresTribunal.textoAdvertencia,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          m.juntaRegistrada
                              ? 'Junta completa'
                              : 'Junta incompleta',
                          style: m.juntaRegistrada
                              ? secundario
                              : secundario?.copyWith(
                                  color: ColoresTribunal.textoAdvertencia,
                                  fontWeight: FontWeight.w500,
                                ),
                        ),
                      ),
                    ],
                  ),
                  if (m.fase != null) ...[
                    const SizedBox(height: 4),
                    DetalleFase(m.fase!),
                  ],
                ],
              ),
            ),
            if (m.ubicacion.mesaId != null)
              const ExcludeSemantics(
                child: Padding(
                  padding: EdgeInsets.only(top: 4, left: 4),
                  child: Icon(
                    Icons.chevron_right,
                    color: ColoresTribunal.textoSecundario,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Resultados consolidados de las mesas cerradas.
class PantallaResultados extends StatelessWidget {
  const PantallaResultados({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiTribunal>();
    return EstructuraAdaptativa(
      appBar: AppBar(title: const Text('Resultados')),
      body: VistaConsulta<ResultadosProceso>(
        cargar: api.resultadosProceso,
        construir: (context, r) {
          final tema = Theme.of(context);
          return ContenidoConsulta(
            children: [
              Seccion(
                titulo: r.proceso,
                children: [
                  Indicadores({
                    'Mesas cerradas':
                        '${formatoNumero(r.mesasCerradas)} / ${formatoNumero(r.mesas)}',
                    'Avance': '${r.porcentajeMesasCerradas} %',
                    'Votos registrados': formatoNumero(r.votosRegistrados),
                    'Blancos': formatoNumero(r.votosBlancos),
                    'Nulos': formatoNumero(r.votosNulos),
                  }),
                  const SizedBox(height: 8),
                  Text(
                    'Actualizado: ${formatoFecha(r.actualizado)}',
                    style: tema.textTheme.bodySmall,
                  ),
                ],
              ),
              Seccion(
                titulo: 'Votos por lista',
                children: [
                  if (r.categorias.isEmpty)
                    const Text('Aún no hay mesas cerradas.'),
                  for (final c in r.categorias) ...[
                    Row(
                      children: [
                        Expanded(child: Text(c.nombre)),
                        Text(
                          '${formatoNumero(c.votos)} · ${c.porcentaje.toStringAsFixed(2)} %',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: (c.porcentaje / 100).clamp(0, 1),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
