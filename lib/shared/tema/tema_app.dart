import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'colores_semanticos.dart';
import 'colores_tribunal.dart';
import 'diseno_app.dart';

/// Tema único de la App con la identidad del Tribunal: Montserrat y colores de
/// [ColoresTribunal]. Pesos del estándar tipográfico de TEC: 400 texto, 500 énfasis,
/// 700 énfasis fuerte.
abstract final class TemaApp {
  static const String familia = 'Montserrat';

  static ThemeData get claro {
    final esquema = ColorScheme.fromSeed(seedColor: ColoresTribunal.primario)
        .copyWith(
          brightness: Brightness.light,
          primary: ColoresTribunal.primario,
          onPrimary: ColoresTribunal.sobreColor,
          primaryContainer: ColoresTribunal.primario100,
          onPrimaryContainer: ColoresTribunal.primario800,
          secondary: ColoresTribunal.secundario,
          onSecondary: ColoresTribunal.sobreColor,
          error: ColoresTribunal.peligro,
          onError: ColoresTribunal.sobreColor,
          surface: ColoresTribunal.superficie,
          onSurface: ColoresTribunal.texto,
          onSurfaceVariant: ColoresTribunal.textoSecundario,
          outline: ColoresTribunal.textoSecundario,
          outlineVariant: ColoresTribunal.borde,
        );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      fontFamily: familia,
      scaffoldBackgroundColor: ColoresTribunal.fondo,
    );

    // Escala tipográfica única (tamaños lógicos; el sistema los escala según la
    // accesibilidad del dispositivo). Mínimo 13 para texto operativo, sin pesos finos.
    TextStyle? estilo(
      TextStyle? b,
      double tamano,
      FontWeight peso,
      Color color, {
      double? alto,
    }) => b?.copyWith(
      fontSize: tamano,
      fontWeight: peso,
      color: color,
      height: alto,
    );
    final t = base.textTheme;
    final textos = t.copyWith(
      // Portada: splash y cabecera institucional de Inicio (sobre fondo azul se usa en blanco).
      displaySmall: estilo(
        t.displaySmall,
        30,
        FontWeight.w700,
        ColoresTribunal.azulInstitucional,
        alto: 1.15,
      ),
      headlineMedium: estilo(
        t.headlineMedium,
        26,
        FontWeight.w700,
        ColoresTribunal.azulInstitucional,
        alto: 1.2,
      ),
      // Título principal de pantalla.
      headlineSmall: estilo(
        t.headlineSmall,
        24,
        FontWeight.w700,
        ColoresTribunal.azulInstitucional,
        alto: 1.25,
      ),
      // Título de sección / encabezado.
      titleLarge: estilo(
        t.titleLarge,
        20,
        FontWeight.w700,
        ColoresTribunal.textoFuerte,
        alto: 1.3,
      ),
      // Título de tarjeta, nombre en listas.
      titleMedium: estilo(
        t.titleMedium,
        16,
        FontWeight.w500,
        ColoresTribunal.textoFuerte,
        alto: 1.35,
      ),
      // Subtítulo dentro de una tarjeta: mismo tamaño que el cuerpo pero en 700, para que la
      // jerarquía se distinga del texto (antes 15/500, casi igual a bodyMedium 15/400).
      titleSmall: estilo(
        t.titleSmall,
        15,
        FontWeight.w700,
        ColoresTribunal.textoFuerte,
        alto: 1.35,
      ),
      // Cuerpo.
      bodyLarge: estilo(
        t.bodyLarge,
        16,
        FontWeight.w400,
        ColoresTribunal.texto,
        alto: 1.5,
      ),
      bodyMedium: estilo(
        t.bodyMedium,
        15,
        FontWeight.w400,
        ColoresTribunal.texto,
        alto: 1.45,
      ),
      // Secundario: 14 (antes 13). Es el estilo más usado en listas; en 13 resultaba denso.
      bodySmall: estilo(
        t.bodySmall,
        14,
        FontWeight.w400,
        ColoresTribunal.textoSecundario,
        alto: 1.4,
      ),
      // Botones y etiquetas.
      labelLarge: estilo(
        t.labelLarge,
        15,
        FontWeight.w500,
        ColoresTribunal.textoFuerte,
      ),
      labelMedium: estilo(
        t.labelMedium,
        13,
        FontWeight.w500,
        ColoresTribunal.texto,
      ),
      // Etiqueta secundaria (metadatos): 13/400, distinta de labelMedium 13/500 (antes iguales).
      labelSmall: estilo(
        t.labelSmall,
        13,
        FontWeight.w400,
        ColoresTribunal.textoSecundario,
      ),
    );

    return base.copyWith(
      textTheme: textos,
      extensions: [ColoresSemanticos.claro],
      chipTheme: ChipThemeData(
        labelStyle: textos.labelMedium,
        side: const BorderSide(color: ColoresTribunal.borde),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
        ),
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: textos.titleMedium,
        subtitleTextStyle: textos.bodySmall,
        minVerticalPadding: DisenoApp.sm + DisenoApp.xs,
      ),
      dividerTheme: const DividerThemeData(
        color: ColoresTribunal.borde,
        space: 1,
        thickness: 1,
      ),
      // Título de la barra superior dentro de la escala (titleLarge, 20/700) en azul institucional.
      appBarTheme: AppBarTheme(
        backgroundColor: ColoresTribunal.superficie,
        foregroundColor: ColoresTribunal.azulInstitucional,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: textos.titleLarge?.copyWith(
          color: ColoresTribunal.azulInstitucional,
        ),
      ),
      // Transiciones entre pantallas: deslizamiento con desvanecido en Android (estilo actual de
      // Material) y el gesto nativo en iOS. Flutter las desactiva si el sistema pide reducir animaciones.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(
            fontFamily: familia,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(
            fontFamily: familia,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ColoresTribunal.superficie,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
          borderSide: const BorderSide(color: ColoresTribunal.borde),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
          borderSide: const BorderSide(color: ColoresTribunal.borde),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radioCampo),
          borderSide: const BorderSide(
            color: ColoresTribunal.primario,
            width: 1.5,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radio),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: ColoresTribunal.superficie,
        indicatorColor: ColoresTribunal.primario100,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: ColoresTribunal.superficie,
        indicatorColor: ColoresTribunal.primario100,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      cardTheme: CardThemeData(
        color: ColoresTribunal.superficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DisenoApp.radio),
          side: const BorderSide(color: ColoresTribunal.borde),
        ),
      ),
    );
  }
}
