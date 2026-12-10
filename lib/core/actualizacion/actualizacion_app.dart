import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/cliente_api.dart';

/// Lo que Google Play informa sobre una versión nueva de la App.
class DisponibilidadTienda {
  const DisponibilidadTienda({
    required this.inmediataPermitida,
    required this.flexiblePermitida,
    this.descargada = false,
  });

  final bool inmediataPermitida;
  final bool flexiblePermitida;

  /// Ya se descargó en segundo plano: falta reiniciar para instalarla.
  final bool descargada;
}

/// Acceso a la tienda; abstracto para probar el controlador sin Google Play.
abstract class TiendaApp {
  /// `versionCode` de la App instalada.
  Future<int> versionInstalada();

  /// Actualización disponible en Google Play; `null` si no hay o no se puede consultar.
  Future<DisponibilidadTienda?> consultar();

  /// Actualización a pantalla completa de Google Play; `true` si terminó.
  Future<bool> actualizarInmediata();

  /// Descarga en segundo plano; `true` si quedó descargada.
  Future<bool> descargarFlexible();

  /// Instala la versión descargada (la App se reinicia).
  Future<void> instalarDescargada();
}

/// Google Play In-App Updates. Solo funciona con la App instalada desde Google Play
/// (no con un APK instalado a mano ni en depuración): en esos casos no hay actualización.
class TiendaGooglePlay implements TiendaApp {
  const TiendaGooglePlay();

  @override
  Future<int> versionInstalada() async =>
      int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;

  @override
  Future<DisponibilidadTienda?> consultar() async {
    final info = await InAppUpdate.checkForUpdate();
    final descargada = info.installStatus == InstallStatus.downloaded;
    if (info.updateAvailability != UpdateAvailability.updateAvailable &&
        info.updateAvailability !=
            UpdateAvailability.developerTriggeredUpdateInProgress &&
        !descargada) {
      return null;
    }
    return DisponibilidadTienda(
      inmediataPermitida: info.immediateUpdateAllowed,
      flexiblePermitida: info.flexibleUpdateAllowed,
      descargada: descargada,
    );
  }

  @override
  Future<bool> actualizarInmediata() async =>
      await InAppUpdate.performImmediateUpdate() == AppUpdateResult.success;

  @override
  Future<bool> descargarFlexible() async =>
      await InAppUpdate.startFlexibleUpdate() == AppUpdateResult.success;

  @override
  Future<void> instalarDescargada() => InAppUpdate.completeFlexibleUpdate();
}

/// Sin tienda: iOS, depuración y pruebas.
class TiendaInactiva implements TiendaApp {
  const TiendaInactiva();

  @override
  Future<int> versionInstalada() async => 0;

  @override
  Future<DisponibilidadTienda?> consultar() async => null;

  @override
  Future<bool> actualizarInmediata() async => false;

  @override
  Future<bool> descargarFlexible() async => false;

  @override
  Future<void> instalarDescargada() async {}
}

/// Tienda de la plataforma: Google Play en Android publicado; inactiva en lo demás.
TiendaApp tiendaDePlataforma() =>
    !kIsWeb && kReleaseMode && defaultTargetPlatform == TargetPlatform.android
    ? const TiendaGooglePlay()
    : const TiendaInactiva();

enum EstadoActualizacion {
  /// Sin versión nueva (o no se pudo consultar).
  ninguna,

  /// Hay versión nueva opcional: se ofrece descargarla.
  disponible,

  /// Descargando en segundo plano.
  descargando,

  /// Descargada: falta reiniciar para instalarla.
  lista,

  /// La App instalada es anterior a la versión mínima de TEC: hay que actualizar para seguir.
  obligatoria,
}

/// Revisa Google Play al abrir y al volver a la App (como máximo cada 30 minutos) y consulta
/// a TEC la versión mínima (`GET /publico/app/version`). Si la instalada es anterior y Google
/// Play ya tiene la nueva, la actualización es obligatoria (pantalla completa de Google Play);
/// si no, se ofrece descargarla sin interrumpir. Nunca bloquea si Google Play aún no ofrece la
/// versión nueva a este teléfono: no habría forma de actualizar.
class ControladorActualizacion extends ChangeNotifier {
  ControladorActualizacion({
    required ClienteApi cliente,
    required TiendaApp tienda,
    DateTime Function()? reloj,
  }) : _cliente = cliente,
       _tienda = tienda,
       _reloj = reloj ?? DateTime.now;

  final ClienteApi _cliente;
  final TiendaApp _tienda;
  final DateTime Function() _reloj;

  static const Duration intervalo = Duration(minutes: 30);

  EstadoActualizacion _estado = EstadoActualizacion.ninguna;
  EstadoActualizacion get estado => _estado;

  /// Texto de TEC para la actualización obligatoria.
  String mensaje =
      'Hay una nueva versión de la App CONPOCIIECH. Actualícela para continuar.';

  DateTime? _ultimaRevision;
  bool _revisando = false;

  void _cambiar(EstadoActualizacion nuevo) {
    if (nuevo == _estado) return;
    _estado = nuevo;
    notifyListeners();
  }

  Future<void> revisar({bool forzar = false}) async {
    final ahora = _reloj();
    if (_revisando ||
        _estado == EstadoActualizacion.descargando ||
        (!forzar &&
            _ultimaRevision != null &&
            ahora.difference(_ultimaRevision!) < intervalo)) {
      return;
    }
    _revisando = true;
    _ultimaRevision = ahora;
    try {
      final disponible = await _tienda.consultar();
      if (disponible == null) {
        _cambiar(EstadoActualizacion.ninguna);
        return;
      }
      if (disponible.descargada) {
        _cambiar(EstadoActualizacion.lista);
        return;
      }
      final instalada = await _tienda.versionInstalada();
      if (instalada > 0 && instalada < await _versionMinima()) {
        _cambiar(EstadoActualizacion.obligatoria);
        if (disponible.inmediataPermitida) await actualizar();
        return;
      }
      _cambiar(
        disponible.flexiblePermitida
            ? EstadoActualizacion.disponible
            : EstadoActualizacion.ninguna,
      );
    } catch (_) {
      // Sin Google Play o sin red: se intenta en la próxima revisión.
    } finally {
      _revisando = false;
    }
  }

  /// Acción del usuario según el estado: actualizar ya, descargar o reiniciar para instalar.
  Future<void> actualizar() async {
    try {
      switch (_estado) {
        case EstadoActualizacion.obligatoria:
          // Si la persona cancela, sigue obligatoria y la pantalla vuelve a ofrecerla.
          await _tienda.actualizarInmediata();
        case EstadoActualizacion.disponible:
          _cambiar(EstadoActualizacion.descargando);
          _cambiar(
            await _tienda.descargarFlexible()
                ? EstadoActualizacion.lista
                : EstadoActualizacion.disponible,
          );
        case EstadoActualizacion.lista:
          await _tienda.instalarDescargada();
        case EstadoActualizacion.ninguna:
        case EstadoActualizacion.descargando:
          break;
      }
    } catch (_) {
      if (_estado == EstadoActualizacion.descargando) {
        _cambiar(EstadoActualizacion.disponible);
      }
    }
  }

  Future<int> _versionMinima() async {
    try {
      final json = await _cliente.enviar('GET', '/publico/app/version');
      final texto = json?['mensaje'];
      if (texto is String && texto.trim().isNotEmpty) mensaje = texto;
      final minima = json?['versionMinimaAndroid'];
      return minima is num ? minima.toInt() : 0;
    } catch (_) {
      // Sin TEC no se obliga: se ofrece como actualización normal.
      return 0;
    }
  }
}

/// Pantalla que cubre la App mientras la actualización es obligatoria.
class PantallaActualizacionObligatoria extends StatelessWidget {
  const PantallaActualizacionObligatoria({
    super.key,
    required this.mensaje,
    required this.actualizar,
  });

  final String mensaje;
  final VoidCallback actualizar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      color: tema.colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.system_update,
                  size: 64,
                  color: tema.colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'Actualización obligatoria',
                  style: tema.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(mensaje, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: actualizar,
                  icon: const Icon(Icons.download),
                  label: const Text('Actualizar ahora'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
