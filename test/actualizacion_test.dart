import 'dart:convert';

import 'package:app_conpociiech/core/actualizacion/actualizacion_app.dart';
import 'package:app_conpociiech/core/api/cliente_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Google Play simulado.
class TiendaSimulada implements TiendaApp {
  TiendaSimulada({
    this.disponible,
    this.instalada = 2,
    this.descargaExitosa = true,
  });

  DisponibilidadTienda? disponible;
  int instalada;
  bool descargaExitosa;
  int inmediatas = 0;
  int flexibles = 0;
  int instalaciones = 0;

  @override
  Future<DisponibilidadTienda?> consultar() async => disponible;

  @override
  Future<int> versionInstalada() async => instalada;

  @override
  Future<bool> actualizarInmediata() async {
    inmediatas++;
    return false; // la persona cancela: sigue obligatoria
  }

  @override
  Future<bool> descargarFlexible() async {
    flexibles++;
    return descargaExitosa;
  }

  @override
  Future<void> instalarDescargada() async => instalaciones++;
}

ClienteApi _tec({int minima = 0, bool falla = false}) => ClienteApi(
  Uri.parse('https://tribunal.test/api/v1'),
  cliente: MockClient((peticion) async {
    if (falla) return http.Response('', 503);
    expect(peticion.url.path, '/api/v1/publico/app/version');
    return http.Response(
      jsonEncode({
        'versionMinimaAndroid': minima,
        'mensaje': 'Actualice la App.',
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

const _nueva = DisponibilidadTienda(
  inmediataPermitida: true,
  flexiblePermitida: true,
);

void main() {
  test('sin versión nueva en Google Play no avisa ni consulta a TEC', () async {
    final tienda = TiendaSimulada();
    final c = ControladorActualizacion(
      cliente: _tec(falla: true),
      tienda: tienda,
    );
    await c.revisar();
    expect(c.estado, EstadoActualizacion.ninguna);
  });

  test(
    'versión nueva opcional: se ofrece, se descarga y se instala al reiniciar',
    () async {
      final tienda = TiendaSimulada(disponible: _nueva);
      final c = ControladorActualizacion(
        cliente: _tec(minima: 0),
        tienda: tienda,
      );
      await c.revisar();
      expect(c.estado, EstadoActualizacion.disponible);
      await c.actualizar();
      expect(tienda.flexibles, 1);
      expect(c.estado, EstadoActualizacion.lista);
      await c.actualizar();
      expect(tienda.instalaciones, 1);
    },
  );

  test(
    'instalada anterior a la mínima de TEC: obligatoria y abre Google Play',
    () async {
      final tienda = TiendaSimulada(disponible: _nueva, instalada: 2);
      final c = ControladorActualizacion(
        cliente: _tec(minima: 3),
        tienda: tienda,
      );
      await c.revisar();
      expect(c.estado, EstadoActualizacion.obligatoria);
      expect(c.mensaje, 'Actualice la App.');
      expect(tienda.inmediatas, 1);
      // Cancelar no la quita: la pantalla vuelve a ofrecerla.
      await c.actualizar();
      expect(c.estado, EstadoActualizacion.obligatoria);
      expect(tienda.inmediatas, 2);
    },
  );

  test('sin respuesta de TEC no se obliga: queda como opcional', () async {
    final tienda = TiendaSimulada(disponible: _nueva);
    final c = ControladorActualizacion(
      cliente: _tec(falla: true),
      tienda: tienda,
    );
    await c.revisar();
    expect(c.estado, EstadoActualizacion.disponible);
  });

  test('revisa como máximo cada 30 minutos salvo que se fuerce', () async {
    var ahora = DateTime(2026, 12, 10, 8);
    final tienda = TiendaSimulada();
    final c = ControladorActualizacion(
      cliente: _tec(),
      tienda: tienda,
      reloj: () => ahora,
    );
    await c.revisar();
    tienda.disponible = _nueva;
    await c.revisar();
    expect(c.estado, EstadoActualizacion.ninguna);
    ahora = ahora.add(const Duration(minutes: 31));
    await c.revisar();
    expect(c.estado, EstadoActualizacion.disponible);
  });
}
