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

/// Consulta pública del lugar de votación (sin sesión). Pide un desafío, lo resuelve en segundo
/// plano y consulta. TEC exige un tiempo mínimo entre emitir el desafío y usarlo (frena robots):
/// si el usuario consulta muy rápido se espera lo que falte. Si el desafío venció o ya se usó,
/// se reintenta una vez con uno nuevo.
class ApiLugarVotacion {
  ApiLugarVotacion(
    this._cliente, {
    this.esperaMinima = const Duration(milliseconds: 1700),
    Future<int?> Function((String, String, int))? resolver,
  }) : _resolver = resolver ?? ((datos) => compute(resolverDesafio, datos));

  final ClienteApi _cliente;

  /// Algo más que el mínimo de TEC (1,5 s) para absorber diferencias de reloj y de red.
  final Duration esperaMinima;
  final Future<int?> Function((String, String, int)) _resolver;

  static const String _ruta = '/publico/lugar-votacion';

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
