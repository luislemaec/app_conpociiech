import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/actualizacion/actualizacion_app.dart';
import 'core/api/cliente_api.dart';
import 'core/api/cliente_http.dart';
import 'core/config/entorno.dart';
import 'core/push/controlador_push.dart';
import 'core/push/proveedor_push.dart';
import 'core/router/app_router.dart';
import 'core/sesion/almacen_tokens.dart';
import 'core/sesion/api_autenticacion.dart';
import 'core/sesion/sesion_controller.dart';
import 'features/lugar_votacion/api_lugar_votacion.dart';
import 'features/tribunal/api_tribunal.dart';
import 'shared/tema/tema_app.dart';
import 'shared/widgets/splash_animado.dart';

/// Raíz de la App: entorno, sesión con TEC, notificaciones y navegación con guardas.
class AppConpociiech extends StatefulWidget {
  const AppConpociiech({
    super.key,
    required this.entorno,
    this.sesion,
    this.cliente,
    this.proveedorPush = const ProveedorPushInactivo(),
    this.splashAnimado = true,
    this.tienda,
  });

  /// Google Play para actualizar la App; por defecto según la plataforma (inactiva en pruebas).
  final TiendaApp? tienda;

  final Entorno entorno;

  /// Splash animado institucional al abrir la App ([SplashAnimado]).
  final bool splashAnimado;

  /// Permiten inyectar la sesión y el cliente HTTP en pruebas.
  final SesionController? sesion;
  final ClienteApi? cliente;

  /// Firebase si está configurado; inactivo (sin avisos) en caso contrario y en pruebas.
  final ProveedorPush proveedorPush;

  @override
  State<AppConpociiech> createState() => _AppConpociiechState();
}

class _AppConpociiechState extends State<AppConpociiech> {
  late final ClienteApi _cliente =
      widget.cliente ??
      ClienteApi(
        widget.entorno.apiBaseUrl,
        cliente: crearClienteHttp(caDesarrollo: widget.entorno.caDesarrollo),
      );
  late final SesionController _sesion =
      widget.sesion ??
      (SesionController(
        api: ApiAutenticacion(_cliente),
        almacen: AlmacenTokensSeguro(),
        dispositivo: 'App CONPOCIIECH (${defaultTargetPlatform.name})',
      )..restaurar());
  late final ApiTribunal _apiTribunal = ApiTribunal(_cliente, _sesion);
  late final ApiLugarVotacion _apiLugar = ApiLugarVotacion(_cliente);
  late final GoRouter _router = crearRouter(_sesion);
  late final ControladorActualizacion _actualizacion = ControladorActualizacion(
    cliente: _cliente,
    tienda: widget.tienda ?? tiendaDePlataforma(),
  );
  EstadoActualizacion _estadoAvisado = EstadoActualizacion.ninguna;
  late final AppLifecycleListener _ciclo;
  late final ControladorPush _push;
  final _mensajes = GlobalKey<ScaffoldMessengerState>();
  final List<StreamSubscription<AvisoPush>> _avisos = [];

  @override
  void initState() {
    super.initState();
    // Al volver a la App se comprueba la inactividad (15 minutos, como la web).
    _ciclo = AppLifecycleListener(
      onResume: () {
        _sesion.registrarActividad();
        _actualizacion.revisar();
      },
    );
    // Versión nueva en Google Play: se avisa sin interrumpir u obliga si TEC lo indica.
    _actualizacion.addListener(_avisarActualizacion);
    _actualizacion.revisar();
    _push = ControladorPush(
      proveedor: widget.proveedorPush,
      sesion: _sesion,
      cliente: _cliente,
    );
    _avisos
      ..add(_push.avisoRecibido.listen(_mostrarAviso))
      ..add(_push.avisoAbierto.listen((aviso) => _abrir(aviso.ruta)));
  }

  /// Aviso con la App abierta: se muestra sin interrumpir; «Ver» abre la pantalla.
  void _mostrarAviso(AvisoPush aviso) {
    final texto = [aviso.titulo, aviso.cuerpo].whereType<String>().join(': ');
    if (texto.isEmpty) return;
    _mensajes.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          duration: const Duration(seconds: 6),
          action: aviso.ruta == null
              ? null
              : SnackBarAction(
                  label: 'Ver',
                  onPressed: () => _abrir(aviso.ruta),
                ),
        ),
      );
  }

  /// Aviso no bloqueante de la actualización opcional: descargar y, al terminar, reiniciar.
  void _avisarActualizacion() {
    final estado = _actualizacion.estado;
    if (estado == _estadoAvisado) return;
    _estadoAvisado = estado;
    final (texto, accion) = switch (estado) {
      EstadoActualizacion.disponible => (
        'Hay una nueva versión de la App.',
        'Actualizar',
      ),
      EstadoActualizacion.lista => (
        'Actualización descargada. Reinicie la App para instalarla.',
        'Reiniciar',
      ),
      _ => (null, null),
    };
    if (texto == null) return;
    _mensajes.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: accion!,
            onPressed: _actualizacion.actualizar,
          ),
        ),
      );
  }

  /// Solo rutas internas conocidas; la guarda exige sesión y rol como en cualquier navegación.
  void _abrir(String? ruta) {
    if (ruta != null) _router.go(destinoSeguro(ruta, _sesion));
  }

  @override
  void dispose() {
    for (final s in _avisos) {
      s.cancel();
    }
    _push.dispose();
    _actualizacion
      ..removeListener(_avisarActualizacion)
      ..dispose();
    _ciclo.dispose();
    _router.dispose();
    if (widget.sesion == null) _sesion.dispose();
    if (widget.cliente == null) _cliente.cerrar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<Entorno>.value(value: widget.entorno),
        ChangeNotifierProvider<SesionController>.value(value: _sesion),
        Provider<ApiTribunal>.value(value: _apiTribunal),
        Provider<ApiLugarVotacion>.value(value: _apiLugar),
      ],
      child: MaterialApp.router(
        title: 'CONPOCIIECH',
        debugShowCheckedModeBanner: false,
        theme: TemaApp.claro,
        routerConfig: _router,
        scaffoldMessengerKey: _mensajes,
        // Cualquier toque cuenta como actividad del usuario.
        builder: (context, hijo) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _sesion.registrarActividad(),
          // El splash animado se superpone a la App ya construida: no retrasa la carga.
          child: SplashAnimado(
            activo: widget.splashAnimado,
            // Actualización obligatoria (versión mínima de TEC): cubre la App hasta actualizar.
            child: ListenableBuilder(
              listenable: _actualizacion,
              builder: (context, _) => Stack(
                children: [
                  hijo ?? const SizedBox.shrink(),
                  if (_actualizacion.estado == EstadoActualizacion.obligatoria)
                    Positioned.fill(
                      child: PantallaActualizacionObligatoria(
                        mensaje: _actualizacion.mensaje,
                        actualizar: _actualizacion.actualizar,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
