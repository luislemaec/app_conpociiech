import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../core/api/cliente_api.dart';

/// Desafío anti-robot que emite TEC (protocolo ALTCHA, docs/api-movil.md de TEC).
class DesafioLugar {
  const DesafioLugar({
    required this.challenge,
    required this.salt,
    required this.firma,
    required this.maximo,
  });

  factory DesafioLugar.desdeJson(Map<String, dynamic> json) => DesafioLugar(
    challenge: json['challenge'] as String,
    salt: json['salt'] as String,
    firma: json['firma'] as String,
    maximo: (json['maximo'] as num).toInt(),
  );

  final String challenge;
  final String salt;
  final String firma;
  final int maximo;
}

/// Busca n entre 0 y [maximo] con SHA-256(salt + n) = challenge (hexadecimal). Función de
/// nivel superior para ejecutarla en otro isolate con [compute] sin trabar la interfaz.
int? resolverDesafio((String, String, int) datos) {
  final (salt, challenge, maximo) = datos;
  for (var n = 0; n <= maximo; n++) {
    if (sha256.convert(utf8.encode('$salt$n')).toString() == challenge)
      return n;
  }
  return null;
}

/// Lugar de votación devuelto por TEC: sin cédula completa ni iglesia (nombre enmascarado).
class LugarVotacion {
  const LugarVotacion({
    required this.elector,
    required this.proceso,
    required this.recinto,
    required this.mesa,
    required this.parroquia,
    required this.canton,
    this.fechaSufragio,
  });

  factory LugarVotacion.desdeJson(Map<String, dynamic> json) => LugarVotacion(
    elector: json['elector'] as String? ?? '',
    proceso: json['proceso'] as String? ?? '',
    recinto: json['recinto'] as String? ?? '',
    mesa: json['mesa'] as String? ?? '',
    parroquia: json['parroquia'] as String? ?? '',
    canton: json['canton'] as String? ?? '',
    fechaSufragio: DateTime.tryParse(json['fechaSufragio'] as String? ?? ''),
  );

  final String elector;
  final String proceso;
  final String recinto;
  final String mesa;
  final String parroquia;
  final String canton;
  final DateTime? fechaSufragio;
}

enum EstadoConsultaLugar { encontrado, noEncontrado, sinProceso }

class ResultadoLugar {
  const ResultadoLugar(this.estado, {this.mensaje, this.lugar});

  final EstadoConsultaLugar estado;

  /// Texto de TEC para «no encontrado» o «sin proceso».
  final String? mensaje;
  final LugarVotacion? lugar;
}

/// Cédula sin espacios ni guiones, o null si no son exactamente 10 dígitos (misma regla que TEC).
String? normalizarCedula(String valor) {
  final limpia = valor.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^\d{10}$').hasMatch(limpia) ? limpia : null;
}

/// Hasta cuándo se puede consultar el lugar de votación en la App (lo decide TEC).
class DisponibilidadLugar {
  const DisponibilidadLugar({
    required this.disponible,
    this.hasta,
    required this.mensaje,
  });

  final bool disponible;
  final DateTime? hasta;

  /// Texto para el usuario cuando la consulta ya cerró.
  final String mensaje;
}

/// Consulta pública del lugar de votación (sin sesión). Pide un desafío, lo resuelve en segundo
/// plano y consulta. TEC exige un tiempo mínimo entre emitir el desafío y usarlo (frena robots):
/// si el usuario consulta muy rápido se espera lo que falte. Si el desafío venció o ya se usó,
/// se reintenta una vez con uno nuevo.
class ApiLugarVotacion {
  ApiLugarVotacion(
    this._cliente, {
    this.esperaMinima = const Duration(milliseconds: 1700),
    Future<int?> Function((String, String, int))? resolver,
    DateTime Function()? ahora,
  }) : _resolver = resolver ?? ((datos) => compute(resolverDesafio, datos)),
       _ahora = ahora ?? DateTime.now;

  final ClienteApi _cliente;

  /// Algo más que el mínimo de TEC (1,5 s) para absorber diferencias de reloj y de red.
  final Duration esperaMinima;
  final Future<int?> Function((String, String, int)) _resolver;
  final DateTime Function() _ahora;

  static const String _ruta = '/publico/lugar-votacion';

  /// Texto si TEC no envía el suyo.
  static const String mensajeCerrada =
      'La consulta del lugar de votación en la App estuvo disponible hasta el fin del '
      'sufragio. Para más información, comuníquese con el Tribunal Electoral.';

  DisponibilidadLugar? _disponibilidad;
  DateTime? _consultadaEn;

  /// Disponibilidad según TEC: hasta el fin del sufragio del cronograma (memoria de 60 s, como
  /// la caché de TEC). Sin respuesta de TEC decide con el último fin conocido y el reloj del
  /// teléfono; si nunca lo recibió, deja consultar (TEC rechaza igual después del sufragio).
  Future<DisponibilidadLugar> disponibilidad({bool forzar = false}) async {
    final ahora = _ahora();
    final previa = _disponibilidad;
    if (!forzar &&
        previa != null &&
        _consultadaEn != null &&
        ahora.difference(_consultadaEn!) < const Duration(seconds: 60)) {
      return previa;
    }
    try {
      final json = await _cliente.enviar('GET', '$_ruta/disponibilidad');
      if (json == null) throw const SinConexion();
      _disponibilidad = DisponibilidadLugar(
        disponible: json['disponible'] as bool? ?? true,
        hasta: DateTime.tryParse(json['hasta'] as String? ?? ''),
        mensaje: json['mensaje'] as String? ?? mensajeCerrada,
      );
      _consultadaEn = ahora;
    } catch (_) {
      _disponibilidad = disponibilidadLocal();
      _consultadaEn = null; // se vuelve a preguntar a TEC la próxima vez
    }
    return _disponibilidad!;
  }

  /// Estimación sin TEC con el último fin del sufragio conocido; sin él, abierta.
  DisponibilidadLugar disponibilidadLocal() {
    final previa = _disponibilidad;
    final hasta = previa?.hasta;
    return DisponibilidadLugar(
      disponible: hasta == null
          ? (previa?.disponible ?? true)
          : _ahora().isBefore(hasta),
      hasta: hasta,
      mensaje: previa?.mensaje ?? mensajeCerrada,
    );
  }

  /// [alVerificar] avisa a la pantalla cuando empieza la verificación y la consulta.
  Future<ResultadoLugar> consultar(
    String cedula, {
    void Function(bool verificando)? alVerificar,
  }) async {
    try {
      return await _intentar(cedula, alVerificar);
    } on ErrorApi catch (e) {
      if (e.codigo != 'VERIFICACION_FALLIDA') rethrow;
      return _intentar(cedula, alVerificar);
    }
  }

  Future<ResultadoLugar> _intentar(
    String cedula,
    void Function(bool verificando)? alVerificar,
  ) async {
    alVerificar?.call(true);
    final emitido = DateTime.now();
    final json = await _cliente.enviar('GET', '$_ruta/desafio');
    if (json == null) throw const SinConexion();
    final desafio = DesafioLugar.desdeJson(json);
    final numero = await _resolver((
      desafio.salt,
      desafio.challenge,
      desafio.maximo,
    ));
    if (numero == null) {
      throw const ErrorApi(
        400,
        'VERIFICACION_FALLIDA',
        'No se pudo verificar la consulta. Inténtelo nuevamente.',
      );
    }
    final transcurrido = DateTime.now().difference(emitido);
    if (transcurrido < esperaMinima) {
      await Future<void>.delayed(esperaMinima - transcurrido);
    }
    alVerificar?.call(false);
    final respuesta = await _cliente.enviar(
      'POST',
      _ruta,
      cuerpo: {
        'cedula': cedula,
        'challenge': desafio.challenge,
        'salt': desafio.salt,
        'firma': desafio.firma,
        'numero': '$numero',
      },
    );
    return _resultado(respuesta ?? const {});
  }

  static ResultadoLugar _resultado(Map<String, dynamic> json) {
    final mensaje = json['mensaje'] as String?;
    switch (json['estado']) {
      case 'ENCONTRADO':
        final lugar = json['lugar'];
        if (lugar is Map<String, dynamic>) {
          return ResultadoLugar(
            EstadoConsultaLugar.encontrado,
            lugar: LugarVotacion.desdeJson(lugar),
          );
        }
        return ResultadoLugar(
          EstadoConsultaLugar.noEncontrado,
          mensaje: mensaje,
        );
      case 'SIN_PROCESO':
        return ResultadoLugar(EstadoConsultaLugar.sinProceso, mensaje: mensaje);
      default:
        return ResultadoLugar(
          EstadoConsultaLugar.noEncontrado,
          mensaje: mensaje,
        );
    }
  }
}
