# Versión 1.0.2 (versionCode 3)

## Cambios

- **Actualización desde Google Play dentro de la App** (`lib/core/actualizacion/`, paquetes
  `in_app_update` y `package_info_plus`): al abrir y al volver a la App (como máximo cada 30
  minutos) consulta Google Play. Si hay versión nueva la ofrece sin interrumpir («Actualizar» →
  descarga en segundo plano → «Reiniciar»). Si TEC indica una versión mínima
  (`GET /publico/app/version`) y la instalada es anterior, la actualización es obligatoria: pantalla
  de Google Play y, si se cancela, una pantalla que cubre la App hasta actualizar. Nunca bloquea si
  Google Play todavía no ofrece la versión nueva a ese teléfono. Solo funciona con la App instalada
  desde Google Play (no en depuración ni con un APK instalado a mano).

## Orden de despliegue (obligatorio)

1. **TEC primero** (endpoint público `GET /publico/app/version`). El escrutinio de la App no cambia:
   si las papeletas no cuadran, el Presidente avanza igual y el Tribunal justifica la diferencia al
   validar en la web.
2. Subir `app-release.aab` (versionCode 3) a **prueba interna**, verificar en un teléfono real
   instalado desde Google Play y promover a **producción**. La revisión de Google puede tardar de
   horas a varios días: enviarla cuanto antes.
3. La 1.0.1 no trae el aviso integrado: sus usuarios la reciben por la actualización automática de
   Google Play o abriendo la ficha en Play Store. A partir de la 1.0.2 el aviso es automático.
4. Solo cuando la 1.0.2 esté publicada en producción, y si se quiere obligar a todos a usarla,
   configurar en TEC (sin redesplegar):
   `/system-property=tec.app.android.version-minima:add(value=3)`.
   No configurarla antes: los teléfonos a los que Google Play aún no ofrece la versión no se
   bloquean, pero la versión mínima no tendría efecto hasta entonces.
