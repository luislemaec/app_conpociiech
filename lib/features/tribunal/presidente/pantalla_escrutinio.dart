import 'package:flutter/material.dart';
import '../../../shared/widgets/estructura_adaptativa.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/api/cliente_api.dart';
import '../api_tribunal.dart';
import 'guia_escrutinio.dart';
import '../../../shared/widgets/estados_app.dart';
import '../widgets_tribunal.dart';
import '../../../shared/tema/colores_semanticos.dart';
import '../../../shared/tema/colores_tribunal.dart';
import '../../../shared/tema/diseno_app.dart';
import '../../../shared/widgets/componentes_institucionales.dart';
import '../../../shared/widgets/etiquetas.dart';

/// Obtiene la foto del acta (JPEG) desde la cámara o la galería; `null` si se cancela.
typedef SelectorFoto = Future<List<int>?> Function(ImageSource origen);

/// Selector real: re-codifica a JPEG (calidad 85, máx. 2400 px) para cumplir el límite de TEC.
Future<List<int>?> seleccionarFotoActa(ImageSource origen) async {
  final foto = await ImagePicker().pickImage(
    source: origen,
    imageQuality: 85,
    maxWidth: 2400,
    maxHeight: 2400,
  );
  return foto == null ? null : await foto.readAsBytes();
}

/// Escrutinio de la mesa del Presidente: apertura, conteo, foto del acta física y cierre.
/// Solo en línea: cada paso se guarda en TEC, que valida de nuevo todas las reglas.
class PantallaEscrutinio extends StatefulWidget {
  const PantallaEscrutinio({
    super.key,
    this.selectorFoto = seleccionarFotoActa,
  });

  final SelectorFoto selectorFoto;

  @override
  State<PantallaEscrutinio> createState() => _PantallaEscrutinioState();
}

class _PantallaEscrutinioState extends State<PantallaEscrutinio> {
  static const int _tamanoMaximo = 10 * 1024 * 1024;

  ActaPresidente? _acta;
  String? _error;
  bool _procesando = false;
  bool _modificado = false;
  final Map<int, TextEditingController> _campos = {};
  final _observacion = TextEditingController();

  /// Un paso a la vez (Apertura · Conteo · Acta física · Cierre · Validación).
  PageController? _paginas;
  int _paso = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in _campos.values) {
      c.dispose();
    }
    _observacion.dispose();
    _paginas?.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      _aplicar(await context.read<ApiTribunal>().acta());
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  void _aplicar(ActaPresidente acta) {
    if (!mounted) return;
    setState(() {
      _acta = acta;
      _modificado = false;
      for (final c in acta.categorias) {
        (_campos[c.categoriaId] ??= TextEditingController()).text =
            '${c.votos}';
      }
      final maximo = _maximo(acta);
      if (_paginas == null) {
        // Al entrar se muestra el paso que informa TEC.
        _paso = ((acta.fase?.numero ?? 1) - 1).clamp(0, maximo);
        _paginas = PageController(initialPage: _paso);
      } else if (_paso > maximo) {
        _irPagina(maximo);
      }
    });
  }

  /// Último paso al que se puede ir: el de TEC y los que TEC ya habilita (subir el acta,
  /// cerrar). Con la mesa por abrir solo la apertura. Nunca deshace nada en TEC.
  static int _maximo(ActaPresidente acta) {
    if (acta.estado == 'PENDIENTE') return 0;
    var maximo = (acta.fase?.numero ?? 2) - 1;
    if (acta.puedeSubirActaFisica || acta.actaFisica != null) {
      maximo = maximo < 2 ? 2 : maximo;
    }
    if (acta.puedeCerrar) maximo = maximo < 3 ? 3 : maximo;
    return maximo.clamp(0, pasosEscrutinio.length - 1);
  }

  /// Mueve el visor al paso (tras construir, por si el paso recién se habilitó).
  void _irPagina(int destino) {
    _paso = destino;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final paginas = _paginas;
      if (!mounted || paginas == null || !paginas.hasClients) return;
      paginas.animateToPage(
        destino,
        duration: DisenoApp.estandar,
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Navegación por botones y círculos. Si se sale del conteo con cambios sin guardar,
  /// pregunta Guardar o Descartar antes de cambiar de paso.
  Future<void> _irA(int destino) async {
    final acta = _acta;
    if (acta == null || destino == _paso) return;
    if (destino < 0 || destino > _maximo(acta)) return;
    if (_paso == 1 && _modificado) {
      final eleccion = await _confirmarSalidaConteo();
      if (eleccion == null || !mounted) return;
      if (eleccion) {
        if (!await _guardar(avanzar: false)) return;
      } else {
        _aplicar(_acta!);
      }
      if (!mounted || destino > _maximo(_acta!)) return;
    }
    setState(() => _irPagina(destino));
  }

  /// `true` guardar, `false` descartar, `null` quedarse.
  Future<bool?> _confirmarSalidaConteo() => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cambios sin guardar'),
      content: const Text(
        'El conteo tiene cambios que todavía no se guardaron en TEC.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Descartar'),
        ),
        FilledButton(
          onPressed: _votos == null ? null : () => Navigator.pop(context, true),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );

  /// Votos escritos en pantalla; `null` si alguno está vacío o no es un número válido.
  Map<int, int>? get _votos {
    final votos = <int, int>{};
    for (final c in _acta?.categorias ?? const <CategoriaConteo>[]) {
      final valor = int.tryParse(_campos[c.categoriaId]?.text.trim() ?? '');
      if (valor == null || valor < 0 || valor > 100000) return null;
      votos[c.categoriaId] = valor;
    }
    return votos;
  }

  ({int emitidos, int papeletas, int cuadre})? get _totales {
    final votos = _votos;
    final acta = _acta;
    if (votos == null || acta == null) return null;
    var emitidos = 0;
    var papeletas = 0;
    for (final c in acta.categorias) {
      if (c.papeletas) {
        papeletas += votos[c.categoriaId]!;
      } else {
        emitidos += votos[c.categoriaId]!;
      }
    }
    return (
      emitidos: emitidos,
      papeletas: papeletas,
      cuadre: acta.sufragantes - emitidos - papeletas,
    );
  }

  /// Ejecuta un paso en TEC, muestra el resultado y refresca el acta. Si TEC lo registra
  /// y [avanzar], pasa solo al paso siguiente. Devuelve si TEC lo registró.
  Future<bool> _ejecutar(
    Future<ActaPresidente> Function(ApiTribunal api) paso,
    String exito, {
    bool avanzar = true,
  }) async {
    final api = context.read<ApiTribunal>();
    final mensajes = ScaffoldMessenger.of(context);
    setState(() => _procesando = true);
    String aviso = exito;
    var registrado = false;
    try {
      final acta = await paso(api);
      registrado = true;
      _aplicar(acta);
      if (avanzar && mounted) {
        final siguiente = (_paso + 1).clamp(0, _maximo(acta));
        if (siguiente != _paso) setState(() => _irPagina(siguiente));
      }
    } on ErrorApi catch (e) {
      aviso = e.mensaje;
      await _cargar();
    } catch (e) {
      aviso = mensajeDeError(e);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
    _avisar(mensajes, aviso);
    return registrado;
  }

  /// Reemplaza el aviso visible en lugar de encolarlo detrás del anterior.
  static void _avisar(ScaffoldMessengerState mensajes, String texto) => mensajes
    ..hideCurrentSnackBar()
    // Flotante y sobre la barra de pasos: el aviso nunca tapa «Anterior / Siguiente».
    ..showSnackBar(
      SnackBar(
        content: Text(texto),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(
          DisenoApp.md,
          0,
          DisenoApp.md,
          DisenoApp.xxl + DisenoApp.xl,
        ),
      ),
    );

  Future<bool> _confirmar(String titulo, String texto, String accion) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(titulo),
          content: Text(texto),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(accion),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _abrir() async {
    if (!await _confirmar(
      'Registrar apertura',
      '¿Registrar la apertura de la mesa ahora?',
      'Registrar apertura',
    )) {
      return;
    }
    await _ejecutar(
      (api) => api.abrirMesa(_observacion.text),
      'Apertura de la mesa registrada.',
    );
  }

  Future<bool> _guardar({bool avanzar = true}) async {
    final votos = _votos;
    if (votos == null) return false;
    return _ejecutar(
      (api) => api.guardarConteo(votos),
      'Conteo guardado.',
      avanzar: avanzar,
    );
  }

  Future<void> _cerrar() async {
    final votos = _votos;
    final totales = _totales;
    if (votos == null || totales == null) return;
    final aviso = totales.cuadre == 0
        ? 'Las papeletas cuadran con los sufragantes.'
        : 'Atención: el cuadre de papeletas es ${totales.cuadre} (debería ser 0).';
    if (!await _confirmar(
      'Cerrar la mesa',
      'Votos emitidos: ${totales.emitidos}. Papeletas no utilizadas: ${totales.papeletas}. $aviso\n\n'
          'Después de cerrar, el conteo ya no se puede modificar.',
      'Cerrar mesa',
    )) {
      return;
    }
    await _ejecutar(
      (api) => api.cerrarMesa(votos),
      'Mesa cerrada. El acta física queda en revisión del Tribunal.',
    );
  }

  Future<void> _subirFoto(ImageSource origen) async {
    final mensajes = ScaffoldMessenger.of(context);
    final List<int>? foto;
    try {
      foto = await widget.selectorFoto(origen);
    } catch (_) {
      _avisar(
        mensajes,
        'No se pudo obtener la foto. Revise los permisos de la cámara.',
      );
      return;
    }
    if (foto == null || !mounted) return;
    if (foto.length < 3 ||
        foto[0] != 0xFF ||
        foto[1] != 0xD8 ||
        foto[2] != 0xFF) {
      _avisar(mensajes, 'La foto debe estar en formato JPEG.');
      return;
    }
    if (foto.length > _tamanoMaximo) {
      _avisar(
        mensajes,
        'La foto supera los 10 MB. Tómela con menos resolución.',
      );
      return;
    }
    await _ejecutar(
      (api) => api.subirActaFisica(foto!),
      'Foto del acta enviada para revisión del Tribunal.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final acta = _acta;
    final paginas = _paginas;
    return EstructuraAdaptativa(
      appBar: AppBar(title: const Text('Escrutinio de la mesa')),
      body: acta == null || paginas == null
          ? (_error == null
                ? const EstadoCarga()
                : EstadoError(mensaje: _error!, reintentar: _cargar))
          : AbsorbPointer(absorbing: _procesando, child: _visor(acta, paginas)),
    );
  }

  Widget _visor(ActaPresidente acta, PageController paginas) {
    final maximo = _maximo(acta);
    // Sin deslizar mientras se digitan votos o con el conteo sin guardar: se evita
    // cambiar de paso por accidente (los botones preguntan Guardar o Descartar).
    final bloqueado =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        (_paso == 1 && _modificado);
    return Column(
      children: [
        _limitado(
          EncabezadoEscrutinio(
            acta: acta,
            paso: _paso,
            maximo: maximo,
            alElegir: _irA,
          ),
        ),
        if (_procesando)
          const LinearProgressIndicator(minHeight: 2)
        else
          const Divider(height: 2, thickness: 1, color: ColoresTribunal.borde),
        Expanded(
          child: PageView.builder(
            controller: paginas,
            itemCount: maximo + 1,
            physics: bloqueado
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            onPageChanged: (i) => setState(() => _paso = i),
            itemBuilder: (context, i) => RefreshIndicator(
              onRefresh: _cargar,
              child: ContenidoConsulta(
                children: [
                  if (_error != null) ...[
                    EstadoError(mensaje: _error!, reintentar: _cargar),
                    separacionBloque,
                  ],
                  ResumenMesaEscrutinio(acta: acta),
                  const SizedBox(height: DisenoApp.md),
                  _pagina(acta, i),
                ],
              ),
            ),
          ),
        ),
        _BarraPasos(
          paso: _paso,
          maximo: maximo,
          alAnterior: () => _irA(_paso - 1),
          alSiguiente: () => _irA(_paso + 1),
        ),
      ],
    );
  }

  static Widget _limitado(Widget hijo) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: DisenoApp.anchoContenido),
      child: hijo,
    ),
  );

  /// Tarjeta de cada paso. Al volver a un paso ya registrado solo se ve o se edita lo
  /// que TEC permite (`puede*`); la App no deshace pasos.
  Widget _pagina(ActaPresidente acta, int paso) => switch (paso) {
    0 =>
      acta.estado == 'PENDIENTE'
          ? _apertura(acta)
          : const SeccionCard(
              icono: Icons.lock_open_outlined,
              titulo: 'Apertura',
              children: [
                AvisoSemantico(
                  'Apertura de la mesa registrada en TEC.',
                  tono: TonoSemantico.exito,
                ),
              ],
            ),
    1 => _conteo(acta),
    2 => _actaFisica(acta),
    3 =>
      acta.puedeEditarConteo
          ? _cierre(acta)
          : SeccionCard(
              icono: Icons.lock_outline,
              titulo: 'Cierre',
              children: [
                AvisoSemantico(
                  acta.cerrada
                      ? 'La mesa está cerrada. El conteo ya no se puede modificar.'
                      : 'El cierre no está disponible en el estado actual de la mesa.',
                  tono: acta.cerrada
                      ? TonoSemantico.exito
                      : TonoSemantico.informacion,
                ),
              ],
            ),
    _ => _validacion(acta),
  };

  /// Paso 5: lo hace el Tribunal; el presidente solo ve en qué va.
  Widget _validacion(ActaPresidente acta) {
    final oficial = acta.fase?.oficial ?? false;
    return SeccionCard(
      icono: Icons.verified_outlined,
      titulo: 'Validación',
      children: [
        AvisoSemantico(
          oficial
              ? 'El Tribunal validó el acta física: los resultados de la mesa son oficiales.'
              : 'El Tribunal revisa el acta física. Cuando la valide, los resultados de la mesa serán oficiales.',
          tono: oficial ? TonoSemantico.exito : TonoSemantico.informacion,
        ),
        if (acta.actaFisica case final a?) ...[
          const SizedBox(height: DisenoApp.md),
          _estadoActa(a),
        ],
      ],
    );
  }

  Widget _estadoActa(ActaFisicaInfo a) => Wrap(
    spacing: DisenoApp.sm,
    runSpacing: DisenoApp.xs,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      EtiquetaSemantica(
        texto: a.etiqueta,
        tono: _tonoActa(a.estadoRevision),
        icono: _iconoActa(a.estadoRevision),
      ),
      if (a.version != null)
        Text(
          'Versión ${a.version}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: ColoresTribunal.textoSecundario,
          ),
        ),
    ],
  );

  Widget _apertura(ActaPresidente acta) => SeccionCard(
    icono: Icons.lock_open_outlined,
    titulo: 'Apertura',
    children: [
      if (acta.puedeAbrir) ...[
        TextField(
          controller: _observacion,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Observación (opcional)',
          ),
        ),
        const SizedBox(height: DisenoApp.sm),
        _BotonPrincipal(
          onPressed: _abrir,
          icono: Icons.lock_open,
          texto: 'Registrar apertura',
        ),
      ] else
        AvisoSemantico(
          acta.motivoBloqueoApertura ?? 'La mesa todavía no se puede abrir.',
          tono: TonoSemantico.advertencia,
        ),
    ],
  );

  /// Conteo: cada categoría en una fila (nombre a la izquierda, número a la derecha,
  /// como en el acta impresa); las papeletas no utilizadas, separadas porque no son votos.
  Widget _conteo(ActaPresidente acta) {
    final totales = _totales;
    final editable = acta.puedeEditarConteo;
    final votos = acta.categorias.where((c) => !c.papeletas).toList();
    final papeletas = acta.categorias.where((c) => c.papeletas).toList();
    return SeccionCard(
      icono: Icons.how_to_vote_outlined,
      titulo: 'Conteo de votos',
      children: [
        for (final c in votos) _filaConteo(c, editable),
        if (papeletas.isNotEmpty) ...[
          const Divider(height: DisenoApp.lg),
          for (final c in papeletas) _filaConteo(c, editable),
        ],
        const SizedBox(height: DisenoApp.sm),
        if (totales == null)
          const AvisoSemantico(
            'Ingrese un número en cada categoría.',
            tono: TonoSemantico.peligro,
          )
        else
          _ResumenCuadre(totales),
        if (acta.observacionConteo != null &&
            acta.observacionConteo!.isNotEmpty) ...[
          const SizedBox(height: DisenoApp.sm),
          AvisoSemantico(acta.observacionConteo!),
        ],
        if (editable) ...[
          const SizedBox(height: DisenoApp.md),
          _BotonPrincipal(
            onPressed: _modificado && totales != null ? _guardar : null,
            icono: Icons.save_outlined,
            texto: 'Guardar conteo',
          ),
          if (_modificado) ...[
            const SizedBox(height: DisenoApp.sm),
            const AvisoSemantico(
              'Guarde el conteo antes de continuar con el acta física y el cierre.',
              tono: TonoSemantico.advertencia,
            ),
          ],
        ],
      ],
    );
  }

  Widget _filaConteo(CategoriaConteo c, bool editable) {
    final texto = Theme.of(context).textTheme;
    // El lector de pantalla anuncia el campo junto con el nombre de la categoría.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DisenoApp.xs),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.nombre,
                    style: texto.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: ColoresTribunal.textoFuerte,
                    ),
                  ),
                  if (c.papeletas)
                    Text(
                      'No cuenta como voto',
                      style: texto.bodySmall?.copyWith(
                        color: ColoresTribunal.textoSecundario,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: DisenoApp.md),
            SizedBox(
              width: 96,
              child: TextField(
                key: ValueKey('categoria-${c.categoriaId}'),
                controller: _campos[c.categoriaId],
                enabled: editable,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
                style: texto.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '0',
                  counterText: '',
                ),
                onChanged: (_) => setState(() => _modificado = true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Paso 3. TEC habilita la carga con el conteo guardado (y en mesas cerradas sin acta
  /// validada); la App solo refleja `puedeSubirActaFisica`.
  Widget _actaFisica(ActaPresidente acta) {
    // Subir la foto refresca el acta desde TEC y descartaría cambios sin guardar.
    final habilitado = !_modificado;
    final texto = Theme.of(context).textTheme;
    return SeccionCard(
      icono: Icons.document_scanner_outlined,
      titulo: 'Acta física',
      children: [
        if (acta.actaFisica case final a?) ...[
          _estadoActa(a),
          if (a.observacion != null && a.observacion!.isNotEmpty) ...[
            const SizedBox(height: DisenoApp.sm),
            AvisoSemantico(a.observacion!, tono: _tonoActa(a.estadoRevision)),
          ],
          if (acta.puedeSubirActaFisica &&
              const {'OBSERVADA', 'RECHAZADA'}.contains(a.estadoRevision)) ...[
            const SizedBox(height: DisenoApp.sm),
            const AvisoSemantico(
              'El Tribunal devolvió el acta física: envíe una nueva versión para cerrar.',
              tono: TonoSemantico.peligro,
            ),
          ],
        ] else
          Text(
            acta.puedeSubirActaFisica
                ? 'Suba la foto del acta física firmada antes de cerrar la mesa.'
                : 'Disponible cuando el conteo esté guardado.',
            style: texto.bodyMedium?.copyWith(
              color: ColoresTribunal.textoSecundario,
            ),
          ),
        if (acta.puedeSubirActaFisica) ...[
          const SizedBox(height: DisenoApp.md),
          _BotonPrincipal(
            onPressed: habilitado ? () => _subirFoto(ImageSource.camera) : null,
            icono: Icons.photo_camera_outlined,
            texto: acta.actaFisica == null
                ? 'Tomar foto del acta'
                : 'Enviar otra foto',
          ),
          const SizedBox(height: DisenoApp.sm),
          OutlinedButton.icon(
            onPressed: habilitado
                ? () => _subirFoto(ImageSource.gallery)
                : null,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Elegir de la galería'),
          ),
        ],
      ],
    );
  }

  static TonoSemantico _tonoActa(String estado) => switch (estado) {
    'VALIDADA' => TonoSemantico.exito,
    'OBSERVADA' => TonoSemantico.advertencia,
    'RECHAZADA' => TonoSemantico.peligro,
    _ => TonoSemantico.informacion,
  };

  static IconData _iconoActa(String estado) => switch (estado) {
    'VALIDADA' => Icons.verified_outlined,
    'OBSERVADA' || 'RECHAZADA' => Icons.error_outline,
    _ => Icons.schedule_outlined,
  };

  /// Paso 4. TEC exige conteo guardado y acta física vigente no devuelta (`puedeCerrar`).
  Widget _cierre(ActaPresidente acta) {
    final totales = _totales;
    final devuelta = const {
      'OBSERVADA',
      'RECHAZADA',
    }.contains(acta.actaFisica?.estadoRevision);
    final (mensaje, tono) = _modificado
        ? (
            'Guarde el conteo antes de cerrar la mesa.',
            TonoSemantico.advertencia,
          )
        : acta.puedeCerrar
        ? (
            'Conteo guardado y acta física cargada: ya puede cerrar la mesa.',
            TonoSemantico.exito,
          )
        : devuelta
        ? (
            'El Tribunal devolvió el acta física: envíe una nueva versión para cerrar.',
            TonoSemantico.peligro,
          )
        : (
            'Para cerrar la mesa, guarde el conteo y suba la foto del acta física.',
            TonoSemantico.informacion,
          );
    return SeccionCard(
      icono: Icons.lock_outline,
      titulo: 'Cierre',
      children: [
        AvisoSemantico(mensaje, tono: tono),
        const SizedBox(height: DisenoApp.md),
        _BotonPrincipal(
          onPressed: acta.puedeCerrar && !_modificado && totales != null
              ? _cerrar
              : null,
          icono: Icons.lock_outline,
          texto: 'Cerrar mesa',
        ),
      ],
    );
  }
}

/// Totales del conteo en filas «etiqueta · cifra» (cifra a la derecha, alineada con los
/// campos); el cuadre como etiqueta de color con texto (verde si es 0, ámbar si no).
class _ResumenCuadre extends StatelessWidget {
  const _ResumenCuadre(this.totales);

  final ({int emitidos, int papeletas, int cuadre}) totales;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final gris = texto.bodyMedium?.copyWith(
      color: ColoresTribunal.textoSecundario,
    );
    final valor = texto.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: ColoresTribunal.textoFuerte,
    );
    Widget fila(String etiqueta, Widget contenido) => MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DisenoApp.xs),
        child: Row(
          children: [
            Expanded(child: Text(etiqueta, style: gris)),
            const SizedBox(width: DisenoApp.sm),
            contenido,
          ],
        ),
      ),
    );
    final cuadra = totales.cuadre == 0;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DisenoApp.sm + DisenoApp.xs,
        vertical: DisenoApp.sm,
      ),
      decoration: BoxDecoration(
        color: ColoresTribunal.superficie100,
        borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
      ),
      child: Column(
        children: [
          fila(
            'Votos emitidos',
            Text(formatoNumero(totales.emitidos), style: valor),
          ),
          fila(
            'Papeletas no utilizadas',
            Text(formatoNumero(totales.papeletas), style: valor),
          ),
          fila(
            'Cuadre',
            EtiquetaSemantica(
              texto: cuadra ? '0 (cuadrado)' : '${totales.cuadre} (no cuadra)',
              tono: cuadra ? TonoSemantico.exito : TonoSemantico.advertencia,
              icono: cuadra ? Icons.check_circle_outline : Icons.info_outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// Acción principal de un paso: ancho completo y alto cómodo para el pulgar.
class _BotonPrincipal extends StatelessWidget {
  const _BotonPrincipal({
    required this.onPressed,
    required this.icono,
    required this.texto,
  });

  final VoidCallback? onPressed;
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 52),
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icono),
      label: Text(texto, textAlign: TextAlign.center),
    ),
  );
}

/// Barra fija de navegación entre pasos, como un slider: flecha anterior ·
/// «Paso N de 5 · nombre» · flecha siguiente. «Siguiente» solo lleva a pasos ya
/// alcanzados; los demás quedan bloqueados.
class _BarraPasos extends StatelessWidget {
  const _BarraPasos({
    required this.paso,
    required this.maximo,
    required this.alAnterior,
    required this.alSiguiente,
  });

  final int paso;
  final int maximo;
  final VoidCallback alAnterior;
  final VoidCallback alSiguiente;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final total = pasosEscrutinio.length;
    return Material(
      color: ColoresTribunal.superficie,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: ColoresTribunal.borde)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DisenoApp.sm,
              vertical: DisenoApp.xs,
            ),
            child: Row(
              children: [
                IconButton.outlined(
                  tooltip: 'Anterior',
                  onPressed: paso > 0 ? alAnterior : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Paso ${paso + 1} de $total',
                            style: texto.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: ColoresTribunal.textoFuerte,
                            ),
                          ),
                          TextSpan(
                            text: '\n${pasosEscrutinio[paso]}',
                            style: texto.bodySmall?.copyWith(
                              color: ColoresTribunal.textoSecundario,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Siguiente',
                  onPressed: paso < maximo ? alSiguiente : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
