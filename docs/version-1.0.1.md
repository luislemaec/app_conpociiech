# Versión 1.0.1 (versionCode 2)

## Cambios

- **Splash animado institucional** (`lib/shared/widgets/splash_animado.dart`): continúa sin salto
  desde el splash nativo (símbolo de 180 dp sobre blanco), revela el degradado azul institucional
  en círculo, muestra la sigla, una línea y el lema, y se desvanece hacia Inicio (~1,9 s). Se omite
  con un toque y respeta «reducir animaciones». Se superpone a la App ya construida: no retrasa la
  restauración de la sesión ni los avisos push. Sin dependencias nuevas.
- **Aspecto institucional**: Inicio con cabecera en el degradado azul de TEC (#034EA2 → #022D5E),
  logo sobre insignia blanca y lema destacado; transiciones entre pantallas
  `FadeForwardsPageTransitionsBuilder` (Android) y Cupertino (iOS).
- **Tipografía** (`tema_app.dart`): texto secundario `bodySmall` 13 → 14; `titleSmall` 15/700
  (se distingue de `bodyMedium` 15/400); `labelSmall` 13/400 (distinto de `labelMedium` 13/500);
  estilos de portada `displaySmall` 30/700 y `headlineMedium` 26/700; título de la barra superior
  dentro de la escala (`titleLarge`). Se mantienen Montserrat, pesos 400/500/700 y mínimo 13.
- **Consulta del lugar de votación** (pública, sin sesión): `lib/features/lugar_votacion/`.
  Accesos en Inicio y en Servicios; ruta `/lugar-votacion`. Usa la API pública de TEC
  `GET /publico/lugar-votacion/desafio` y `POST /publico/lugar-votacion` (docs/api-movil.md de
  TEC). La App resuelve el desafío anti-robot (SHA-256, paquete oficial `crypto`) en otro isolate,
  respeta el tiempo mínimo que exige TEC y reintenta una vez si el desafío venció. Muestra
  iniciales enmascaradas, recinto, mesa, parroquia, cantón y proceso; nunca la cédula completa ni
  la iglesia. La cédula no se guarda en el teléfono.

## Orden de despliegue (obligatorio)

1. **TEC primero**, con el endpoint público, la migración `V13__indice_cedula_consulta.sql` y los
   cambios de `docs/deployment/tribunal.nginx.conf` (mapa `tec_consulta` y `limit_req` en
   `location /api/`). Si la App sale antes, la consulta respondería con error.
2. Comprobar desde un teléfono con la App en modo desarrollo contra `tribunal.local` o el servidor
   de pruebas: cédula empadronada, cédula sin padrón y cédula inválida.
3. Subir `app-release.aab` a la **pista de prueba interna** de Google Play, verificar en
   dispositivos reales y luego promover a producción.

## Google Play: Seguridad de los datos (actualizar antes de publicar)

La consulta envía la cédula al servidor de TEC. En *Contenido de la app → Seguridad de los datos*:

- Tipo de dato: **Información personal → Otra información (número de cédula)**.
- Se **recopila** (se envía al servidor) para la **funcionalidad de la app**; no se comparte con
  terceros; es **opcional** (solo si la persona consulta); viaja **cifrado** (HTTPS).
- No se almacena en el teléfono.

Revisar también la ficha de la tienda: puede añadirse «Consulte su lugar de votación» a la
descripción y una captura nueva en `play_store/capturas/`.

## Validación

- `flutter analyze`: sin errores ni advertencias en el código de la App (quedan avisos de estilo
  `curly_braces_in_flow_control_structures` en pruebas existentes, no tocadas).
- `flutter test`: pruebas nuevas en `test/lugar_votacion_test.dart` (cédula, desafío, consulta,
  reintento, pantalla y splash); `test/app_test.dart` ajustado al nuevo orden de Inicio.
- Pendiente: revisión visual en dispositivos Android reales (splash, animaciones y TalkBack) y
  prueba integrada contra TEC.
