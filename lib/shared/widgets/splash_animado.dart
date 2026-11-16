import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/organizacion/contenido_institucional.dart';
import '../tema/colores_tribunal.dart';
import 'logo_institucional.dart';

/// Splash animado institucional, sobre la App y justo después del splash nativo.
///
/// Empieza idéntico al nativo (símbolo de 180 dp centrado sobre blanco, ver
/// `flutter_native_splash.yaml`) para que no haya salto. Después:
/// 1. un círculo azul institucional se expande desde el símbolo (revelado circular);
/// 2. el símbolo queda sobre una insignia blanca y sube levemente;
/// 3. aparecen la sigla, la línea institucional y el lema;
/// 4. todo se desvanece y deja ver Inicio.
///
/// Dura ~1,9 s, se omite con un toque y, si el sistema pide reducir animaciones, solo se
/// desvanece. No bloquea la carga: la App ya está construida debajo (sesión, rutas, avisos).
class SplashAnimado extends StatefulWidget {
  const SplashAnimado({super.key, required this.child, this.activo = true});

  final Widget child;

  /// Permite desactivarlo (p. ej. en pruebas que no esperan la animación).
  final bool activo;

  static const Duration duracion = Duration(milliseconds: 1900);

  @override
  State<SplashAnimado> createState() => _SplashAnimadoState();
}

class _SplashAnimadoState extends State<SplashAnimado>
    with SingleTickerProviderStateMixin {
  late final AnimationController _control =
      AnimationController(vsync: this, duration: SplashAnimado.duracion)
        ..addStatusListener((estado) {
          if (estado == AnimationStatus.completed && mounted) {
            setState(() => _visible = false);
          }
        });

  late bool _visible = widget.activo;
  bool _iniciado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado || !_visible) return;
    _iniciado = true;
    final reducir = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // Sin animación de marca si el sistema lo pide: estado final y solo el desvanecido.
    _control.forward(from: reducir ? 0.8 : 0);
  }

  /// Toque: salta al desvanecido final (asignar `value` detendría la animación).
  void _saltar() {
    if (_control.value < 0.8) _control.forward(from: 0.8);
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_visible)
          Semantics(
            label:
                '${ContenidoInstitucional.sigla}. ${ContenidoInstitucional.lema}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _saltar,
              child: AnimatedBuilder(
                animation: _control,
                builder: (context, _) => _Escena(t: _control.value),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fotograma del splash para el progreso [t] (0 a 1).
class _Escena extends StatelessWidget {
  const _Escena({required this.t});

  final double t;

  /// Avance de un tramo [inicio, fin] de la animación, con curva.
  double _tramo(
    double inicio,
    double fin, [
    Curve curva = Curves.easeOutCubic,
  ]) {
    if (t <= inicio) return 0;
    if (t >= fin) return 1;
    return curva.transform((t - inicio) / (fin - inicio));
  }

  @override
  Widget build(BuildContext context) {
    final tamano = MediaQuery.sizeOf(context);
    final texto = Theme.of(context).textTheme;
    final revelado = _tramo(0.08, 0.42, Curves.easeInOutCubic);
    final insignia = _tramo(0.18, 0.40);
    final subida = _tramo(0.30, 0.55);
    final sigla = _tramo(0.42, 0.62);
    final linea = _tramo(0.52, 0.72);
    final lema = _tramo(0.58, 0.78);
    final salida = _tramo(0.82, 1.0, Curves.easeIn);

    // Radio que cubre toda la pantalla desde el centro.
    final radioMaximo =
        math.sqrt(math.pow(tamano.width, 2) + math.pow(tamano.height, 2)) / 2;
    const simbolo = 180.0;

    return Opacity(
      opacity: 1 - salida,
      child: ColoredBox(
        color: ColoresTribunal.superficie,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Revelado circular con el degradado institucional (mismo de la web y documentos).
            ClipPath(
              clipper: _Circulo(radioMaximo * revelado),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      ColoresTribunal.primario,
                      ColoresTribunal.primario800,
                    ],
                  ),
                ),
                child: SizedBox.expand(),
              ),
            ),
            Transform.translate(
              offset: Offset(0, -56 * subida),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Insignia blanca: el símbolo (letras azul oscuro) se lee sobre el azul.
                  Container(
                    width: simbolo + 36 * insignia,
                    height: simbolo + 36 * insignia,
                    decoration: BoxDecoration(
                      color: ColoresTribunal.superficie,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: 0.18 * insignia,
                          ),
                          blurRadius: 24 * insignia,
                          offset: Offset(0, 8 * insignia),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Transform.scale(
                      scale: 1 - 0.18 * insignia,
                      child: const LogoInstitucional(ancho: simbolo),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: tamano.height / 2 + simbolo / 2 - 20,
              child: Column(
                children: [
                  Opacity(
                    opacity: sigla,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - sigla)),
                      child: Text(
                        ContenidoInstitucional.sigla,
                        textAlign: TextAlign.center,
                        style: texto.displaySmall?.copyWith(
                          color: ColoresTribunal.sobreColor,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Línea institucional que se dibuja desde el centro.
                  Container(
                    width: 120 * linea,
                    height: 3,
                    decoration: BoxDecoration(
                      color: ColoresTribunal.primario100,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Opacity(
                    opacity: lema,
                    child: Text(
                      ContenidoInstitucional.lema,
                      textAlign: TextAlign.center,
                      style: texto.titleMedium?.copyWith(
                        color: ColoresTribunal.sobreColor.withValues(
                          alpha: 0.9,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recorte circular centrado de radio [radio].
class _Circulo extends CustomClipper<Path> {
  const _Circulo(this.radio);

  final double radio;

  @override
  Path getClip(Size size) => Path()
    ..addOval(Rect.fromCircle(center: size.center(Offset.zero), radius: radio));

  @override
  bool shouldReclip(_Circulo anterior) => anterior.radio != radio;
}
