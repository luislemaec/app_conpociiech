import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'api_lugar_votacion.dart';

/// Construye el acceso a «Consultar lugar de votación» según la disponibilidad que publica TEC
/// (Inicio y Servicios). Empieza con la estimación local (sin parpadeo del botón) y se
/// actualiza con la respuesta de TEC. Ocultar o deshabilitar el botón no es el control real:
/// TEC rechaza la consulta después del fin del sufragio.
class AccesoLugarVotacion extends StatefulWidget {
  const AccesoLugarVotacion({super.key, required this.construir});

  final Widget Function(
    BuildContext context,
    DisponibilidadLugar disponibilidad,
  )
  construir;

  @override
  State<AccesoLugarVotacion> createState() => _AccesoLugarVotacionState();
}

class _AccesoLugarVotacionState extends State<AccesoLugarVotacion> {
  late final ApiLugarVotacion _api = context.read<ApiLugarVotacion>();
  late DisponibilidadLugar _disponibilidad = _api.disponibilidadLocal();

  @override
  void initState() {
    super.initState();
    _api.disponibilidad().then((d) {
      if (mounted) setState(() => _disponibilidad = d);
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.construir(context, _disponibilidad);
}
