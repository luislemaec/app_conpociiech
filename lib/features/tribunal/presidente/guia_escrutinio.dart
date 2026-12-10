import 'package:flutter/material.dart';

import '../../../shared/tema/colores_tribunal.dart';
import '../../../shared/tema/diseno_app.dart';
import '../api_tribunal.dart';
import '../widgets_tribunal.dart';

/// Nombres de los 5 pasos oficiales del escrutinio, en orden.
const List<String> pasosEscrutinio = [
  'Apertura',
  'Conteo',
  'Acta física',
  'Cierre',
  'Validación',
];

/// Franja fija del escrutinio: la línea de los 5 pasos (se toca para ir a un paso ya
/// alcanzado). La App no recalcula la fase: [ActaPresidente.fase] marca el avance;
/// [paso] es solo lo que se está viendo.
class EncabezadoEscrutinio extends StatelessWidget {
  const EncabezadoEscrutinio({
    super.key,
    required this.acta,
    required this.paso,
    required this.maximo,
    required this.alElegir,
  });

  final ActaPresidente acta;

  /// Paso visible (0..4).
  final int paso;

  /// Último paso al que se puede ir (0..4); los siguientes quedan bloqueados.
  final int maximo;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) {
    final fase = acta.fase;
    return Material(
      color: ColoresTribunal.primario50,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DisenoApp.md,
          vertical: DisenoApp.xs,
        ),
        child: _LineaPasos(
          actual: fase?.numero ?? (maximo + 1),
          terminado: fase?.oficial ?? false,
          visible: paso,
          maximo: maximo,
          alElegir: alElegir,
        ),
      ),
    );
  }
}

/// Datos de la mesa al inicio de cada paso (se desplazan con el contenido para dejar
/// la pantalla al paso): mesa y estado, recinto y sufragantes, y la fase de TEC.
class ResumenMesaEscrutinio extends StatelessWidget {
  const ResumenMesaEscrutinio({super.key, required this.acta});

  final ActaPresidente acta;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final detalle = [
      acta.ubicacion.recinto,
      '${formatoNumero(acta.sufragantes)} sufragantes',
    ].whereType<String>().join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: DisenoApp.sm,
          runSpacing: DisenoApp.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                acta.ubicacion.mesa,
                style: texto.titleMedium?.copyWith(
                  color: ColoresTribunal.azulInstitucional,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            EtiquetaEstado(acta.estado),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          detalle,
          style: texto.bodySmall?.copyWith(
            color: ColoresTribunal.textoSecundario,
          ),
        ),
        if (acta.fase case final fase?) ...[
          const SizedBox(height: DisenoApp.sm),
          EtiquetaFase(fase),
        ],
      ],
    );
  }
}

/// Cinco círculos numerados unidos por una línea: hecho (visto), actual de TEC (relleno),
/// pendiente (gris). El paso que se está viendo lleva un anillo. Solo números e íconos,
/// de tamaño fijo: no se cortan con el texto ampliado.
class _LineaPasos extends StatelessWidget {
  const _LineaPasos({
    required this.actual,
    required this.terminado,
    required this.visible,
    required this.maximo,
    required this.alElegir,
  });

  /// Paso de TEC (1..5).
  final int actual;
  final bool terminado;

  /// Paso visible (0..4).
  final int visible;
  final int maximo;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) {
    final total = pasosEscrutinio.length;
    bool hecho(int n) => terminado || n < actual;
    return Row(
      children: [
        for (var n = 1; n <= total; n++) ...[
          if (n > 1)
            Expanded(
              child: Container(
                height: 2,
                color: hecho(n - 1)
                    ? ColoresTribunal.primario
                    : ColoresTribunal.borde,
              ),
            ),
          _Paso(
            numero: n,
            hecho: hecho(n),
            actual: !terminado && n == actual,
            visible: n - 1 == visible,
            habilitado: n - 1 <= maximo,
            alTocar: () => alElegir(n - 1),
          ),
        ],
      ],
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({
    required this.numero,
    required this.hecho,
    required this.actual,
    required this.visible,
    required this.habilitado,
    required this.alTocar,
  });

  final int numero;
  final bool hecho;
  final bool actual;
  final bool visible;
  final bool habilitado;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final relleno = hecho || actual;
    final nombre = pasosEscrutinio[numero - 1];
    final estado = hecho
        ? 'registrado'
        : actual
        ? 'en curso'
        : habilitado
        ? 'disponible'
        : 'bloqueado';
    return Semantics(
      button: true,
      enabled: habilitado,
      selected: visible,
      label: 'Paso $numero: $nombre, $estado',
      excludeSemantics: true,
      child: Tooltip(
        message: nombre,
        child: InkResponse(
          onTap: habilitado ? alTocar : null,
          radius: 24,
          child: SizedBox.square(
            dimension: DisenoApp.minimoTactil - 8,
            child: Center(
              child: AnimatedContainer(
                duration: DisenoApp.rapida,
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: relleno
                      ? ColoresTribunal.primario
                      : ColoresTribunal.superficie,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: relleno
                        ? ColoresTribunal.primario
                        : ColoresTribunal.borde,
                    width: 2,
                  ),
                  boxShadow: visible
                      ? const [
                          BoxShadow(
                            color: ColoresTribunal.primario100,
                            spreadRadius: 4,
                          ),
                        ]
                      : null,
                ),
                child: hecho
                    ? const Icon(
                        Icons.check,
                        size: 16,
                        color: ColoresTribunal.sobreColor,
                      )
                    : Text(
                        '$numero',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: actual
                              ? ColoresTribunal.sobreColor
                              : habilitado
                              ? ColoresTribunal.primario
                              : ColoresTribunal.textoSecundario,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
