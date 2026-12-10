import 'dart:convert';

import 'package:app_conpociiech/core/api/cliente_api.dart';
import 'package:app_conpociiech/features/lugar_votacion/api_lugar_votacion.dart';
import 'package:app_conpociiech/features/lugar_votacion/pantalla_lugar_votacion.dart';
import 'package:app_conpociiech/shared/tema/tema_app.dart';
import 'package:app_conpociiech/shared/widgets/splash_animado.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

/// TEC simulado para la consulta pública: emite un desafío con número 42 y responde la consulta.
class _TecLugar {
  _TecLugar({this.fallarVerificacionUnaVez = false, this.disponible});

  final bool fallarVerificacionUnaVez;

  /// null: TEC sin el endpoint de disponibilidad (versión anterior o sin conexión).
  final bool? disponible;
  int desafios = 0;
  int consultas = 0;
  Map<String, dynamic>? ultimoCuerpo;

  static const String salt = 'a1b2c3?expires=9999999999&t=1';
  static final String challenge = sha256
      .convert(utf8.encode('${salt}42'))
      .toString();

  ClienteApi get api => ClienteApi(
    Uri.parse('https://tribunal.test/api/v1'),
    cliente: MockClient((peticion) async {
      final ruta = peticion.url.path;
      const cerrada =
          'La consulta del lugar de votación en la App estuvo disponible hasta el 13 de diciembre a las 16H00.';
      if (ruta.endsWith('/publico/lugar-votacion/disponibilidad') &&
          disponible != null) {
        return http.Response(
          jsonEncode({
            'disponible': disponible,
            'hasta': '2026-12-13T16:00-05:00',
            'mensaje': cerrada,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (disponible == false &&
          (ruta.endsWith('/desafio') || ruta.endsWith('/lugar-votacion'))) {
        return http.Response(
          jsonEncode({'codigo': 'CONSULTA_CERRADA', 'mensaje': cerrada}),
          403,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (ruta.endsWith('/publico/lugar-votacion/desafio')) {
        desafios++;
        return http.Response(
          jsonEncode({
            'algoritmo': 'SHA-256',
            'challenge': challenge,
            'salt': salt,
            'firma': 'firma',
            'maximo': 100,
          }),
          200,
        );
      }
      if (ruta.endsWith('/publico/lugar-votacion')) {
        consultas++;
        ultimoCuerpo = jsonDecode(peticion.body) as Map<String, dynamic>;
        if (fallarVerificacionUnaVez && consultas == 1) {
          return http.Response(
            jsonEncode({
              'codigo': 'VERIFICACION_FALLIDA',
              'mensaje': 'Reintente.',
            }),
            400,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (ultimoCuerpo!['cedula'] == '0600000000') {
          return http.Response(
            jsonEncode({
              'estado': 'NO_ENCONTRADO',
              'mensaje': 'La cédula no consta en el padrón.',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({
            'estado': 'ENCONTRADO',
            'lugar': {
              'elector': 'J*** P****',
              'proceso': 'Elecciones 2026',
              'fechaSufragio': '2026-12-06',
              'recinto': 'UNIDAD EDUCATIVA ÑUKANCHIK',
              'mesa': 'MESA 1',
              'parroquia': 'CEBADAS',
              'canton': 'GUAMOTE',
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('', 404);
    }),
  );
}

/// Reloj fijo antes del fin del sufragio: las pruebas no dependen de la fecha real.
ApiLugarVotacion _api(_TecLugar tec, {DateTime? ahora}) => ApiLugarVotacion(
  tec.api,
  esperaMinima: Duration.zero,
  resolver: (datos) async => resolverDesafio(datos),
  ahora: () => ahora ?? DateTime.utc(2026, 12, 10, 12),
);

Future<void> _montarPantalla(WidgetTester tester, ApiLugarVotacion api) async {
  await tester.pumpWidget(
    Provider<ApiLugarVotacion>.value(
      value: api,
      child: MaterialApp(
        theme: TemaApp.claro,
        home: const PantallaLugarVotacion(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('la cédula debe tener exactamente 10 dígitos', () {
    expect(normalizarCedula(' 060272096-3 '), '0602720963');
    expect(normalizarCedula('060272096'), isNull);
    expect(normalizarCedula('06027209631'), isNull);
    expect(normalizarCedula('JUAN PEREZ'), isNull);
  });

  test('resuelve el desafío anti-robot de TEC', () {
    expect(resolverDesafio((_TecLugar.salt, _TecLugar.challenge, 100)), 42);
    expect(resolverDesafio((_TecLugar.salt, 'otro', 100)), isNull);
  });

  test('consulta con el desafío resuelto y devuelve el lugar', () async {
    final tec = _TecLugar();
    final resultado = await _api(tec).consultar('0602720963');
    expect(resultado.estado, EstadoConsultaLugar.encontrado);
    expect(resultado.lugar!.mesa, 'MESA 1');
    expect(resultado.lugar!.fechaSufragio, DateTime(2026, 12, 6));
    expect(tec.ultimoCuerpo!['numero'], '42');
    expect(tec.ultimoCuerpo!['firma'], 'firma');
  });

  test(
    'si TEC rechaza la verificación, reintenta una vez con un desafío nuevo',
    () async {
      final tec = _TecLugar(fallarVerificacionUnaVez: true);
      final resultado = await _api(tec).consultar('0602720963');
      expect(resultado.estado, EstadoConsultaLugar.encontrado);
      expect(tec.desafios, 2);
      expect(tec.consultas, 2);
    },
  );

  testWidgets('pantalla: valida la cédula, consulta y muestra recinto y mesa', (
    tester,
  ) async {
    final tec = _TecLugar();
    await tester.pumpWidget(
      Provider<ApiLugarVotacion>.value(
        value: _api(tec),
        child: MaterialApp(
          theme: TemaApp.claro,
          home: const PantallaLugarVotacion(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '12345');
    await tester.tap(find.widgetWithText(FilledButton, 'Consultar'));
    await tester.pumpAndSettle();
    expect(
      find.text('La cédula debe tener 10 dígitos numéricos.'),
      findsOneWidget,
    );
    expect(tec.consultas, 0);

    await tester.enterText(find.byType(TextFormField), '0602720963');
    await tester.tap(find.widgetWithText(FilledButton, 'Consultar'));
    await tester.pumpAndSettle();
    expect(find.text('UNIDAD EDUCATIVA ÑUKANCHIK'), findsOneWidget);
    expect(find.text('MESA 1'), findsOneWidget);
    expect(find.text('J*** P****'), findsOneWidget);

    await tester.ensureVisible(find.text('Nueva consulta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva consulta'));
    await tester.pumpAndSettle();
    expect(find.text('MESA 1'), findsNothing);
  });

  testWidgets('pantalla: cédula que no consta en el padrón', (tester) async {
    final tec = _TecLugar();
    await tester.pumpWidget(
      Provider<ApiLugarVotacion>.value(
        value: _api(tec),
        child: MaterialApp(
          theme: TemaApp.claro,
          home: const PantallaLugarVotacion(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '0600000000');
    await tester.tap(find.widgetWithText(FilledButton, 'Consultar'));
    await tester.pumpAndSettle();
    expect(find.text('La cédula no consta en el padrón.'), findsOneWidget);
  });

  group('consulta en la App hasta el fin del sufragio', () {
    test('TEC decide la disponibilidad', () async {
      final abierta = await _api(_TecLugar(disponible: true)).disponibilidad();
      expect(abierta.disponible, isTrue);
      final cerrada = await _api(_TecLugar(disponible: false)).disponibilidad();
      expect(cerrada.disponible, isFalse);
      expect(cerrada.mensaje, contains('13 de diciembre a las 16H00'));
    });

    test('sin respuesta de TEC usa el último fin del sufragio conocido', () async {
      // Sin haber recibido nunca la fecha: deja consultar (TEC decide al consultar).
      expect((await _api(_TecLugar()).disponibilidad()).disponible, isTrue);

      // Recibió el fin (abierta) y luego se queda sin conexión pasado ese momento.
      var ahora = DateTime.utc(2026, 12, 13, 20, 59);
      var conectado = true;
      final api = ApiLugarVotacion(
        ClienteApi(
          Uri.parse('https://tribunal.test/api/v1'),
          cliente: MockClient((_) async {
            if (!conectado) throw http.ClientException('sin red');
            return http.Response(
              jsonEncode({
                'disponible': true,
                'hasta': '2026-12-13T16:00:00-05:00',
                'mensaje': 'Cerrada.',
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
        ahora: () => ahora,
      );
      expect((await api.disponibilidad()).disponible, isTrue);
      conectado = false;
      ahora = DateTime.utc(2026, 12, 13, 21);
      final sinRed = await api.disponibilidad(forzar: true);
      expect(
        sinRed.disponible,
        isFalse,
        reason: '16H00 de Ecuador = 21:00 UTC',
      );
      expect(sinRed.mensaje, 'Cerrada.');
    });

    testWidgets('pantalla: cerrada, no permite consultar y lo explica', (
      tester,
    ) async {
      final tec = _TecLugar(disponible: false);
      await _montarPantalla(tester, _api(tec));
      expect(find.textContaining('estuvo disponible hasta'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Consultar'),
            )
            .onPressed,
        isNull,
      );
      expect(tec.desafios, 0);
    });

    testWidgets('pantalla: si TEC ya cerró al consultar, muestra su aviso', (
      tester,
    ) async {
      // El teléfono cree que sigue abierta (sin endpoint), pero TEC rechaza la consulta.
      final tec = _TecLugarCerradaEnConsulta();
      await _montarPantalla(tester, _api(tec));
      await tester.enterText(find.byType(TextFormField), '0602720963');
      await tester.tap(find.widgetWithText(FilledButton, 'Consultar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('estuvo disponible hasta'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Consultar'),
            )
            .onPressed,
        isNull,
      );
    });
  });

  testWidgets(
    'splash animado: se muestra, se omite con un toque y desaparece',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaApp.claro,
          home: const SplashAnimado(child: Text('contenido')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('CONPOCIIECH'), findsOneWidget);
      await tester.tap(find.text('CONPOCIIECH'));
      await tester.pumpAndSettle();
      expect(find.text('CONPOCIIECH'), findsNothing);
      expect(find.text('contenido'), findsOneWidget);
    },
  );
}

/// TEC sin endpoint de disponibilidad que ya rechaza la consulta (403 CONSULTA_CERRADA).
class _TecLugarCerradaEnConsulta extends _TecLugar {
  @override
  ClienteApi get api => ClienteApi(
    Uri.parse('https://tribunal.test/api/v1'),
    cliente: MockClient((peticion) async {
      if (peticion.url.path.endsWith('/desafio')) {
        return http.Response(
          jsonEncode({
            'codigo': 'CONSULTA_CERRADA',
            'mensaje':
                'La consulta del lugar de votación en la App estuvo disponible hasta el 13 de diciembre a las 16H00.',
          }),
          403,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('', 404);
    }),
  );
}
