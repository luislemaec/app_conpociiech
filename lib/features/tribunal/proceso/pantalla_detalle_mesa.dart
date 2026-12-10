import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/cliente_api.dart';
import '../../../shared/tema/colores_semanticos.dart';
import '../../../shared/tema/colores_tribunal.dart';
import '../../../shared/tema/diseno_app.dart';
import '../../../shared/widgets/estados_app.dart';
import '../../../shared/widgets/estructura_adaptativa.dart';
import '../../../shared/widgets/etiquetas.dart';
import '../api_tribunal.dart';
import '../widgets_tribunal.dart';

/// Detalle de una mesa para Administrador y Tribunal. El trabajo principal está a la vista:
/// el acta física y el conteo registrado; la jornada y la junta van plegadas. El Tribunal
/// compara la foto con el conteo en el visor («Revisar acta») y decide desde la barra fija:
/// validar como dato oficial (con la justificación de papeletas si TEC la exige) o devolver
/// al Presidente (observar o rechazar con motivo).
class PantallaDetalleMesa extends StatefulWidget {
  const PantallaDetalleMesa({super.key, required this.mesaId});

  final int mesaId;

  @override
  State<PantallaDetalleMesa> createState() => _PantallaDetalleMesaState();
}

/// Justificación del cuadre de papeletas elegida al validar.
typedef _Justificacion = ({String? motivo, String? detalle});

class _PantallaDetalleMesaState extends State<PantallaDetalleMesa> {
  DetalleMesa? _mesa;
  String? _error;
  bool _procesando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final mesa = await context.read<ApiTribunal>().detalleMesa(widget.mesaId);
      if (mounted) setState(() => _mesa = mesa);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  /// Ejecuta la revisión en TEC; devuelve true si TEC la aceptó.
  Future<bool> _revisar(
    Future<DetalleMesa> Function(ApiTribunal api) accion,
    String exito,
  ) async {
    final api = context.read<ApiTribunal>();
    final mensajes = ScaffoldMessenger.of(context);
    setState(() => _procesando = true);
    var aviso = exito;
    var aceptada = false;
    try {
      final mesa = await accion(api);
      aceptada = true;
      if (mounted) setState(() => _mesa = mesa);
    } on ErrorApi catch (e) {
      aviso = e.mensaje;
      await _cargar();
    } catch (e) {
      aviso = mensajeDeError(e);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
    mensajes
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(aviso)));
    return aceptada;
  }

  /// Validar exige marcar el cotejo, igual que «Marcar como datos oficiales» en la web, y,
  /// si las papeletas no cuadran con el padrón, el motivo de la diferencia.
  Future<bool> _validar() async {
    final mesa = _mesa;
    if (mesa == null) return false;
    final justificacion = await showDialog<_Justificacion>(
      context: context,
      builder: (_) => _DialogoValidar(mesa: mesa),
    );
    if (justificacion == null) return false;
    return _revisar(
      (api) => api.validarActa(
        widget.mesaId,
        motivoCuadre: justificacion.motivo,
        detalleCuadre: justificacion.detalle,
      ),
      'Acta validada: los datos de la mesa son oficiales.',
    );
  }

  /// Observar o rechazar exige un motivo; la mesa vuelve al Presidente para corregir.
  Future<bool> _devolver({required bool rechazar}) async {
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoMotivo(rechazar: rechazar),
    );
    if (texto == null) return false;
    return _revisar(
      (api) =>
          api.devolverActa(widget.mesaId, rechazar: rechazar, motivo: texto),
      rechazar
          ? 'Acta rechazada. La mesa volvió al Presidente.'
          : 'Acta observada. La mesa volvió al Presidente.',
    );
  }

  /// Foto a pantalla completa con el conteo en una hoja deslizable; el Tribunal decide ahí
  /// mismo y, si TEC acepta, el visor se cierra.
  void _verActa() {
    final mesa = _mesa;
    if (mesa == null) return;
    final api = context.read<ApiTribunal>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _VisorActa(
          cargar: () => api.fotoActa(widget.mesaId),
          mesa: mesa,
          alValidar: mesa.puedeRevisarActa ? _validar : null,
          alDevolver: mesa.puedeRevisarActa ? _devolver : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mesa = _mesa;
    return EstructuraAdaptativa(
      appBar: AppBar(title: Text(mesa?.ubicacion.mesa ?? 'Mesa')),
      body: mesa == null
          ? (_error == null
                ? const EstadoCarga()
                : EstadoError(mensaje: _error!, reintentar: _cargar))
          : AbsorbPointer(
              absorbing: _procesando,
              child: Column(
                children: [
                  if (_procesando) const LinearProgressIndicator(),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _cargar,
                      child: ContenidoConsulta(
                        children: [
                          if (_error != null)
                            EstadoError(mensaje: _error!, reintentar: _cargar),
                          _Cabecera(mesa),
                          const SizedBox(height: DisenoApp.md),
                          _TarjetaActa(mesa: mesa, alVer: _verActa),
                          const SizedBox(height: DisenoApp.md),
                          _TarjetaConteo(mesa),
                          const SizedBox(height: DisenoApp.md),
                          _Plegable(
                            icono: Icons.schedule_outlined,
                            titulo: 'Jornada',
                            children: [
                              Dato('Electores', formatoNumero(mesa.electores)),
                              if (mesa.fechaApertura != null)
                                Dato(
                                  'Apertura',
                                  formatoFecha(mesa.fechaApertura),
                                ),
                              if (mesa.fechaCierre != null)
                                Dato('Cierre', formatoFecha(mesa.fechaCierre)),
                            ],
                          ),
                          const SizedBox(height: DisenoApp.sm),
                          _Plegable(
                            icono: Icons.groups_outlined,
                            titulo: 'Junta Receptora del Voto',
                            children: [
                              if (mesa.junta.isEmpty)
                                const Text('Sin miembros designados.'),
                              for (final m in mesa.junta)
                                Dato(m.cargo ?? 'Miembro', m.nombre),
                            ],
                          ),
                          const SizedBox(height: DisenoApp.lg),
                        ],
                      ),
                    ),
                  ),
                  if (mesa.puedeRevisarActa)
                    _BarraRevision(alValidar: _validar, alDevolver: _devolver),
                ],
              ),
            ),
    );
  }
}

/// Mesa, estado y fase de TEC, recinto y lugar.
class _Cabecera extends StatelessWidget {
  const _Cabecera(this.mesa);

  final DetalleMesa mesa;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final lugar = mesa.ubicacion.lugar;
    return Container(
      padding: const EdgeInsets.all(DisenoApp.md),
      decoration: BoxDecoration(
        color: ColoresTribunal.primario50,
        borderRadius: BorderRadius.circular(DisenoApp.radio),
        border: Border.all(color: ColoresTribunal.primario100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: DisenoApp.sm,
            runSpacing: DisenoApp.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                mesa.ubicacion.mesa,
                style: texto.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: ColoresTribunal.primario800,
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
          if (lugar.isNotEmpty)
            Text(
              lugar,
              style: texto.bodySmall?.copyWith(
                color: ColoresTribunal.textoSecundario,
              ),
            ),
          if (mesa.fase != null) ...[
            const SizedBox(height: DisenoApp.sm),
            EtiquetaFase(mesa.fase!),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta con encabezado de ícono y título, para el trabajo principal.
class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    required this.icono,
    required this.titulo,
    required this.children,
    this.etiqueta,
  });

  final IconData icono;
  final String titulo;
  final Widget? etiqueta;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(DisenoApp.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: DisenoApp.sm,
              runSpacing: DisenoApp.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        icono,
                        size: 20,
                        color: ColoresTribunal.primario,
                      ),
                    ),
                    const SizedBox(width: DisenoApp.sm),
                    Text(
                      titulo,
                      style: texto.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                ?etiqueta,
              ],
            ),
            const SizedBox(height: DisenoApp.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Acta física vigente: estado, versión, observación y acceso a la foto.
class _TarjetaActa extends StatelessWidget {
  const _TarjetaActa({required this.mesa, required this.alVer});

  final DetalleMesa mesa;
  final VoidCallback alVer;

  static TonoSemantico _tono(String estado) => switch (estado) {
    'VALIDADA' => TonoSemantico.exito,
    'OBSERVADA' => TonoSemantico.advertencia,
    'RECHAZADA' => TonoSemantico.peligro,
    _ => TonoSemantico.informacion,
  };

  @override
  Widget build(BuildContext context) {
    final acta = mesa.actaFisica;
    final secundario = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: ColoresTribunal.textoSecundario);
    return _Tarjeta(
      icono: Icons.description_outlined,
      titulo: 'Acta física',
      etiqueta: acta?.version == null
          ? null
          : Text('Versión ${acta!.version}', style: secundario),
      children: [
        if (acta == null)
          const Text('El Presidente aún no ha enviado la foto del acta.')
        else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: EtiquetaSemantica(
              texto: acta.etiqueta,
              tono: _tono(acta.estadoRevision),
            ),
          ),
          if (acta.observacion case final obs? when obs.isNotEmpty) ...[
            const SizedBox(height: DisenoApp.sm),
            AvisoSemantico(obs, tono: _tono(acta.estadoRevision)),
          ],
          const SizedBox(height: DisenoApp.md),
          if (mesa.puedeRevisarActa) ...[
            FilledButton.tonalIcon(
              onPressed: alVer,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Revisar acta'),
            ),
            const SizedBox(height: DisenoApp.xs),
            Text(
              'Compare la foto con el conteo registrado antes de decidir.',
              style: secundario,
            ),
          ] else
            OutlinedButton.icon(
              onPressed: alVer,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Ver foto del acta'),
            ),
        ],
      ],
    );
  }
}

/// Conteo registrado por el Presidente, en el orden del acta impresa.
class _TarjetaConteo extends StatelessWidget {
  const _TarjetaConteo(this.mesa);

  final DetalleMesa mesa;

  @override
  Widget build(BuildContext context) {
    return _Tarjeta(
      icono: Icons.how_to_vote_outlined,
      titulo: 'Conteo registrado',
      etiqueta: mesa.cuadre == null ? null : _EtiquetaCuadre(mesa.cuadre!),
      children: [_TablaConteo(mesa)],
    );
  }
}

/// Cuadre de papeletas con el padrón: «0 (cuadrado)» o «N (no cuadra)».
class _EtiquetaCuadre extends StatelessWidget {
  const _EtiquetaCuadre(this.cuadre);

  final int cuadre;

  @override
  Widget build(BuildContext context) => EtiquetaSemantica(
    texto: cuadre == 0 ? '0 (cuadrado)' : '$cuadre (no cuadra)',
    tono: cuadre == 0 ? TonoSemantico.exito : TonoSemantico.advertencia,
    icono: cuadre == 0 ? Icons.check_circle_outline : Icons.warning_amber,
  );
}

/// Filas categoría → votos (listas en primer plano; nulos, blancos y papeletas como dato
/// secundario), total y observación del conteo. La comparten la tarjeta y el visor.
class _TablaConteo extends StatelessWidget {
  const _TablaConteo(this.mesa);

  final DetalleMesa mesa;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    if (mesa.conteo.isEmpty) {
      return const Text('Aún no hay conteo registrado.');
    }
    Widget fila(String etiqueta, String valor, {bool fuerte = false}) {
      final estilo = fuerte
          ? texto.bodyLarge?.copyWith(fontWeight: FontWeight.w500)
          : texto.bodyMedium?.copyWith(color: ColoresTribunal.textoSecundario);
      return MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(etiqueta, style: estilo)),
              const SizedBox(width: DisenoApp.md),
              Text(
                valor,
                style: estilo?.copyWith(
                  fontWeight: fuerte ? FontWeight.w700 : FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in mesa.conteo)
          fila(c.categoria, formatoNumero(c.votos), fuerte: c.esLista),
        if (mesa.votosRegistrados != null) ...[
          const Divider(height: DisenoApp.md),
          fila(
            'Votos registrados',
            formatoNumero(mesa.votosRegistrados!),
            fuerte: true,
          ),
        ],
        if (mesa.observacionConteo case final obs? when obs.isNotEmpty) ...[
          const SizedBox(height: DisenoApp.sm),
          AvisoSemantico(obs, tono: TonoSemantico.advertencia),
        ],
      ],
    );
  }
}

/// Sección secundaria plegada por defecto.
class _Plegable extends StatelessWidget {
  const _Plegable({
    required this.icono,
    required this.titulo,
    required this.children,
  });

  final IconData icono;
  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(icono, color: ColoresTribunal.primario),
        title: Text(
          titulo,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Barra fija de decisión del Tribunal: «Devolver» (Observar / Rechazar) y la acción
/// principal «Validar como dato oficial».
class _BarraRevision extends StatelessWidget {
  const _BarraRevision({
    required this.alValidar,
    required this.alDevolver,
    this.cerrarAlDecidir = false,
  });

  final Future<bool> Function() alValidar;
  final Future<bool> Function({required bool rechazar}) alDevolver;

  /// En el visor: una decisión aceptada por TEC cierra el visor.
  final bool cerrarAlDecidir;

  Future<void> _decidir(
    BuildContext context,
    Future<bool> Function() decision,
  ) async {
    final navegador = Navigator.of(context);
    final aceptada = await decision();
    if (cerrarAlDecidir && aceptada && navegador.mounted) navegador.pop();
  }

  @override
  Widget build(BuildContext context) {
    final devolver = MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.rate_review_outlined),
          onPressed: () => _decidir(context, () => alDevolver(rechazar: false)),
          child: const Text('Observar'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.block_outlined),
          onPressed: () => _decidir(context, () => alDevolver(rechazar: true)),
          child: const Text('Rechazar'),
        ),
      ],
      builder: (context, menu, _) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.undo),
        label: const Text('Devolver'),
      ),
    );
    final validar = FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
      onPressed: () => _decidir(context, alValidar),
      icon: const Icon(Icons.verified_outlined),
      label: const Text(
        'Validar como dato oficial',
        textAlign: TextAlign.center,
      ),
    );
    // Con texto grande o pantalla angosta, apilados: Validar (principal) arriba.
    final apilar =
        MediaQuery.textScalerOf(context).scale(16) > 19 ||
        MediaQuery.sizeOf(context).width < 340;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: ColoresTribunal.superficie,
        border: Border(top: BorderSide(color: ColoresTribunal.borde)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: apilar
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [validar, const SizedBox(height: 8), devolver],
                )
              : Row(
                  children: [
                    devolver,
                    const SizedBox(width: 12),
                    Expanded(child: validar),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Confirma el cotejo y, si las papeletas no cuadran, pide el motivo de TEC (y detalle con
/// «Otro»). Devuelve la justificación o `null` si se cancela.
class _DialogoValidar extends StatefulWidget {
  const _DialogoValidar({required this.mesa});

  final DetalleMesa mesa;

  @override
  State<_DialogoValidar> createState() => _DialogoValidarState();
}

class _DialogoValidarState extends State<_DialogoValidar> {
  final _detalle = TextEditingController();
  bool _cotejo = false;
  String? _motivo;

  @override
  void dispose() {
    _detalle.dispose();
    super.dispose();
  }

  bool get _pideDetalle =>
      _motivo != null && _motivo == widget.mesa.motivoCuadreConDetalle;

  bool get _completo {
    if (!_cotejo) return false;
    if (!widget.mesa.requiereJustificarCuadre) return true;
    if (_motivo == null) return false;
    return !_pideDetalle || _detalle.text.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final mesa = widget.mesa;
    final cuadre = mesa.cuadre ?? 0;
    return AlertDialog(
      title: const Text('Validar el acta física'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Los votos registrados por el Presidente pasarán a ser el dato oficial de la mesa.',
            ),
            if (mesa.requiereJustificarCuadre) ...[
              const SizedBox(height: 12),
              AvisoSemantico(
                'Las papeletas no cuadran con el padrón: '
                '${cuadre > 0 ? 'faltan' : 'sobran'} ${cuadre.abs()}. '
                'Indique el motivo de la diferencia.',
                tono: TonoSemantico.advertencia,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _motivo,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Motivo'),
                items: [
                  for (final m in mesa.motivosCuadre)
                    DropdownMenuItem(value: m, child: Text(m)),
                ],
                onChanged: (v) => setState(() => _motivo = v),
              ),
              if (_pideDetalle) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _detalle,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Detalle (obligatorio)',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ],
            const SizedBox(height: 4),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _cotejo,
              onChanged: (v) => setState(() => _cotejo = v ?? false),
              title: const Text(
                'Confirmo que el acta física coincide con lo registrado.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _completo
              ? () => Navigator.pop<_Justificacion>(context, (
                  motivo: mesa.requiereJustificarCuadre ? _motivo : null,
                  detalle: _pideDetalle ? _detalle.text.trim() : null,
                ))
              : null,
          child: const Text('Validar'),
        ),
      ],
    );
  }
}

/// Pide el motivo (obligatorio) para observar o rechazar; devuelve el texto o `null`.
/// Es dueño de su controlador: lo libera al desmontarse, después de la animación de cierre.
class _DialogoMotivo extends StatefulWidget {
  const _DialogoMotivo({required this.rechazar});

  final bool rechazar;

  @override
  State<_DialogoMotivo> createState() => _DialogoMotivoState();
}

class _DialogoMotivoState extends State<_DialogoMotivo> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texto = _motivo.text.trim();
    return AlertDialog(
      title: Text(widget.rechazar ? 'Rechazar el acta' : 'Observar el acta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'La mesa volverá al Presidente para que corrija el conteo y envíe una nueva foto.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _motivo,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Motivo (obligatorio)',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: texto.isEmpty ? null : () => Navigator.pop(context, texto),
          child: Text(widget.rechazar ? 'Rechazar' : 'Observar'),
        ),
      ],
    );
  }
}

/// Foto del acta a pantalla completa con zoom y, abajo, el conteo registrado en una hoja
/// deslizable para cotejar sin salir del visor. Si el usuario puede revisar, la barra de
/// decisión queda fija al pie.
class _VisorActa extends StatelessWidget {
  const _VisorActa({
    required this.cargar,
    required this.mesa,
    this.alValidar,
    this.alDevolver,
  });

  final Future<List<int>> Function() cargar;
  final DetalleMesa mesa;
  final Future<bool> Function()? alValidar;
  final Future<bool> Function({required bool rechazar})? alDevolver;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final validar = alValidar;
    final devolver = alDevolver;
    return Scaffold(
      appBar: AppBar(title: Text('Acta · ${mesa.ubicacion.mesa}')),
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: VistaConsulta<List<int>>(
              cargar: cargar,
              construir: (context, bytes) => InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Image.memory(
                    Uint8List.fromList(bytes),
                    semanticLabel: 'Foto del acta física',
                    errorBuilder: (_, _, _) => const Text(
                      'No se pudo mostrar la imagen.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.32,
            minChildSize: 0.1,
            maxChildSize: 0.8,
            snap: true,
            builder: (context, desplazamiento) => Material(
              color: ColoresTribunal.superficie,
              elevation: 8,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(DisenoApp.radio + 8),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                controller: desplazamiento,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: ColoresTribunal.borde,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: DisenoApp.sm,
                    runSpacing: DisenoApp.xs,
                    children: [
                      Text(
                        'Conteo registrado',
                        style: texto.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (mesa.cuadre != null) _EtiquetaCuadre(mesa.cuadre!),
                    ],
                  ),
                  const SizedBox(height: DisenoApp.sm),
                  _TablaConteo(mesa),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: validar != null && devolver != null
          ? _BarraRevision(
              alValidar: validar,
              alDevolver: devolver,
              cerrarAlDecidir: true,
            )
          : null,
    );
  }
}
