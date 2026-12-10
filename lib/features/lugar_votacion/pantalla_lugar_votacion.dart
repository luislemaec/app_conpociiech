import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api/cliente_api.dart';
import '../../shared/tema/colores_tribunal.dart';
import '../../shared/tema/diseno_app.dart';
import '../../shared/widgets/componentes_institucionales.dart';
import '../../shared/widgets/entrada_animada.dart';
import 'api_lugar_votacion.dart';

/// Consulta pública del lugar de votación por cédula (sin iniciar sesión). Misma consulta y
/// reglas de privacidad que la página web de TEC: solo cédula, proceso vigente, iniciales
/// enmascaradas y sin iglesia. La verificación anti-robot se hace en segundo plano.
class PantallaLugarVotacion extends StatefulWidget {
  const PantallaLugarVotacion({super.key});

  @override
  State<PantallaLugarVotacion> createState() => _PantallaLugarVotacionState();
}

enum _Fase { inicial, verificando, consultando, listo }

class _PantallaLugarVotacionState extends State<PantallaLugarVotacion> {
  final _formulario = GlobalKey<FormState>();
  final _cedula = TextEditingController();
  _Fase _fase = _Fase.inicial;
  ResultadoLugar? _resultado;
  String? _error;

  /// Si ya pasó el fin del sufragio (TEC), el formulario queda deshabilitado con el aviso.
  late DisponibilidadLugar _disponibilidad = context
      .read<ApiLugarVotacion>()
      .disponibilidadLocal();

  @override
  void initState() {
    super.initState();
    context.read<ApiLugarVotacion>().disponibilidad().then((d) {
      if (mounted) setState(() => _disponibilidad = d);
    });
  }

  bool get _ocupado => _fase == _Fase.verificando || _fase == _Fase.consultando;

  /// Ocupado o fuera del plazo de consulta.
  bool get _deshabilitado => _ocupado || !_disponibilidad.disponible;

  @override
  void dispose() {
    _cedula.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    FocusScope.of(context).unfocus();
    if (!(_formulario.currentState?.validate() ?? false)) return;
    final cedula = normalizarCedula(_cedula.text)!;
    setState(() {
      _fase = _Fase.verificando;
      _resultado = null;
      _error = null;
    });
    final api = context.read<ApiLugarVotacion>();
    try {
      final resultado = await api.consultar(
        cedula,
        alVerificar: (verificando) {
          if (mounted) {
            setState(
              () => _fase = verificando ? _Fase.verificando : _Fase.consultando,
            );
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _resultado = resultado;
        _fase = _Fase.listo;
      });
    } on ErrorApi catch (e) {
      if (e.codigo == 'CONSULTA_CERRADA' && mounted) {
        setState(
          () => _disponibilidad = DisponibilidadLugar(
            disponible: false,
            mensaje: e.mensaje,
          ),
        );
      }
      _mostrarError(e.mensaje);
    } on SinConexion {
      _mostrarError(SinConexion.mensaje);
    }
  }

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    setState(() {
      _error = mensaje;
      _fase = _Fase.listo;
    });
  }

  void _nuevaConsulta() {
    setState(() {
      _cedula.clear();
      _resultado = null;
      _error = null;
      _fase = _Fase.inicial;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lugar de votación')),
      body: SafeArea(
        top: false,
        child: ContenidoLimitado(
          child: ListView(
            padding: DisenoApp.margen(MediaQuery.sizeOf(context).width),
            children: [
              const EntradaAnimada(
                child: EncabezadoInstitucional(
                  icono: Icons.where_to_vote_outlined,
                  titulo: 'Consulte su lugar de votación',
                  descripcion:
                      'Ingrese su número de cédula para conocer el recinto y la mesa donde le corresponde votar en el proceso electoral vigente.',
                ),
              ),
              separacionBloque,
              EntradaAnimada(
                retardo: const Duration(milliseconds: 70),
                child: _formularioConsulta(context),
              ),
              const SizedBox(height: DisenoApp.md),
              AnimatedSwitcher(
                duration: DisenoApp.estandar,
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (hijo, animacion) => FadeTransition(
                  opacity: animacion,
                  child: SizeTransition(sizeFactor: animacion, child: hijo),
                ),
                child: _respuesta(context),
              ),
              const SizedBox(height: DisenoApp.lg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formularioConsulta(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(DisenoApp.md),
        child: Form(
          key: _formulario,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _cedula,
                enabled: !_deshabilitado,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.search,
                autofillHints: const <String>[],
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Número de cédula',
                  hintText: '10 dígitos',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (valor) => normalizarCedula(valor ?? '') == null
                    ? 'La cédula debe tener 10 dígitos numéricos.'
                    : null,
                onFieldSubmitted: (_) => _deshabilitado ? null : _consultar(),
              ),
              const SizedBox(height: DisenoApp.sm),
              FilledButton.icon(
                onPressed: _deshabilitado ? null : _consultar,
                icon: _ocupado
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: Text(switch (_fase) {
                  _Fase.verificando => 'Verificando…',
                  _Fase.consultando => 'Consultando…',
                  _ => 'Consultar',
                }),
              ),
              const SizedBox(height: DisenoApp.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: ColoresTribunal.primario,
                  ),
                  const SizedBox(width: DisenoApp.sm),
                  Expanded(
                    child: Text(
                      'Por su privacidad solo se muestran sus iniciales y el lugar de votación. La cédula no se guarda en el teléfono.',
                      style: texto.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _respuesta(BuildContext context) {
    if (!_disponibilidad.disponible && _error == null) {
      return _Aviso(
        key: const ValueKey('cerrada'),
        icono: Icons.event_busy_outlined,
        color: ColoresTribunal.informacion,
        texto: _disponibilidad.mensaje,
      );
    }
    if (_error != null) {
      return _Aviso(
        key: const ValueKey('error'),
        icono: Icons.error_outline,
        color: ColoresTribunal.peligro,
        texto: _error!,
      );
    }
    final resultado = _resultado;
    if (resultado == null) return const SizedBox.shrink(key: ValueKey('vacio'));
    final lugar = resultado.lugar;
    if (resultado.estado == EstadoConsultaLugar.encontrado && lugar != null) {
      return _TarjetaLugar(
        key: const ValueKey('lugar'),
        lugar: lugar,
        alNuevaConsulta: _nuevaConsulta,
      );
    }
    return _Aviso(
      key: const ValueKey('aviso'),
      icono: Icons.info_outline,
      color: ColoresTribunal.informacion,
      texto:
          resultado.mensaje ??
          'La cédula no consta en el padrón del proceso electoral vigente.',
    );
  }
}

/// Resultado destacado: recinto y mesa en grande, ubicación y proceso como datos.
class _TarjetaLugar extends StatelessWidget {
  const _TarjetaLugar({
    super.key,
    required this.lugar,
    required this.alNuevaConsulta,
  });

  final LugarVotacion lugar;
  final VoidCallback alNuevaConsulta;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final fecha = lugar.fechaSufragio;
    return Semantics(
      liveRegion: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Franja institucional con el recinto y la mesa.
            Container(
              padding: const EdgeInsets.all(DisenoApp.md),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    ColoresTribunal.primario,
                    ColoresTribunal.primario800,
                  ],
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.place_outlined,
                    color: ColoresTribunal.sobreColor,
                  ),
                  const SizedBox(width: DisenoApp.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recinto',
                          style: texto.labelMedium?.copyWith(
                            color: ColoresTribunal.primario100,
                          ),
                        ),
                        Text(
                          lugar.recinto,
                          style: texto.titleLarge?.copyWith(
                            color: ColoresTribunal.sobreColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: DisenoApp.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DisenoApp.md,
                      vertical: DisenoApp.sm,
                    ),
                    decoration: BoxDecoration(
                      color: ColoresTribunal.sobreColor,
                      borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
                    ),
                    child: Column(
                      children: [
                        Text('Mesa', style: texto.labelMedium),
                        Text(lugar.mesa, style: texto.headlineSmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(DisenoApp.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Dato(etiqueta: 'Elector', valor: lugar.elector),
                  _Dato(etiqueta: 'Parroquia', valor: lugar.parroquia),
                  _Dato(etiqueta: 'Cantón', valor: lugar.canton),
                  _Dato(
                    etiqueta: 'Proceso electoral',
                    valor: fecha == null
                        ? lugar.proceso
                        : '${lugar.proceso} · ${_fecha(fecha)}',
                  ),
                  const SizedBox(height: DisenoApp.sm),
                  OutlinedButton.icon(
                    onPressed: alNuevaConsulta,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Nueva consulta'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fecha(DateTime f) =>
      '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';
}

class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: DisenoApp.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: texto.bodySmall),
          Text(valor.isEmpty ? '—' : valor, style: texto.titleMedium),
        ],
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    super.key,
    required this.icono,
    required this.color,
    required this.texto,
  });

  final IconData icono;
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(DisenoApp.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(DisenoApp.radio),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: color),
            const SizedBox(width: DisenoApp.sm),
            Expanded(
              child: Text(texto, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}
