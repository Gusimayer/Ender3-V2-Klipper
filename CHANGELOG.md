# Changelog

## 2026-12-20 — Corrección del cierre DFU y recuperación segura de fase

- Corregido el alcance del indicador de Klipper detenido: ahora es global y permanece disponible para el manejador EXIT después de que termine la función de flasheo.
- Añadido `--recover-manta-dfu <log>` para reconciliar una fase `MANTA_DFU_FLASHING` cuando el registro acredita descarga completa a `0x08002000` y la Manta vuelve a comunicar con Klipper READY.
- La recuperación comprueba plataforma, servicios, estado inactivo, artefacto y preflight DFU; requiere confirmación exacta y nunca vuelve a escribir firmware.
- Añadida prueba simulada de recuperación de fase y actualizada la documentación operativa.
- El error observado tras la escritura del 20 de diciembre fue un fallo de alcance de variable en el manejador EXIT; la transferencia DFU y la vuelta a READY quedaron registradas antes de ese error.


## 2026-12-20 — Flasheo Manta E3EZ por USB DFU

- Sustituido el paso obligatorio de microSD del actualizador por flasheo directo desde el CB1 usando `make flash FLASH_DEVICE=/dev/serial/by-id/...`.
- Añadido `scripts/flash_manta_dfu.sh` para validar manifiesto, SHA256, configuración, commit, artefacto del worktree, puerto USB y dependencias DFU antes de detener Klipper.
- El flasher detiene temporalmente Klipper, ejecuta DFU, inicia Klipper y exige reenumeración de la MCU, Moonraker READY y estado de impresión inactivo.
- Añadido tratamiento restringido del `get_status` documentado por BIGTREETECH: solo se tolera cuando el log contiene tanto `File downloaded successfully` como el error posterior esperado, y la verificación de reconexión también debe pasar.
- La fase persistente distingue `MANTA_DFU_PENDING`, `MANTA_DFU_FLASHING` y `MANTA_VERIFIED`; las interrupciones durante DFU se bloquean para revisión y no se repiten automáticamente.
- La rama acepta `MANTA_WAITING_FOR_MANUAL_FLASH` como fase heredada pendiente para que el artefacto ya compilado pueda pasar al procedimiento DFU sin recompilar.
- Se añade una pausa tras el DFU antes de instalar la MCU Linux del CB1.
- Actualizadas las pruebas simuladas y la documentación del flujo DFU. CI no sustituye la comprobación real en el hardware.


## 2026-12-20 — Endurecimiento del actualizador CB1/MCU

- Corregido el orquestador: ahora eleva privilegios con `sudo` al invocar el instalador de la MCU Linux CB1, sin exigir ejecutar todo `update_system.sh` como root.
- Añadida una comprobación previa real de `SCHED_FIFO` al comienzo del ciclo `--update`, antes del backup, APT o firmware, y repetida por el instalador CB1 justo antes de cambiar el ejecutable. La prueba restaura la política original y cancela sin tocar servicios ni binarios si falla.
- Añadida comprobación de salud de Klipper, las MCU y el estado de impresión después de APT y antes de cada etapa de compilación MCU. Si APT deja la impresora fuera de `ready`, el ciclo se detiene antes de preparar o instalar firmware.
- Añadida una comprobación posterior de `print_stats.state`; el instalador solo declara éxito si la impresora sigue inactiva y Klipper devuelve `ready`.
- Ampliadas las pruebas simuladas para cubrir el rechazo de `SCHED_FIFO` y verificar que el orquestador invoca el instalador con `sudo`.
- Actualizada la documentación de ejecución, privilegios y validación.


## 2026-12-19 — Validación inicial de la impresora

- Comprobadas correctamente las temperaturas en Mainsail.
- Comprobado correctamente el BLTouch.
- Ejecutado el homing general `G28`; finalizó correctamente.
- Se mantiene pendiente la impresión supervisada y el resto de validaciones funcionales.

## 2026-12-19 — Actualización controlada de Klipper y servicios

### Klipper host
- Actualizado a `v0.14.0-17-g9ef7a5b0`.
- Moonraker confirmó Klipper en estado `ready`.
- Se verificó comunicación activa con la Manta STM32G0B1 y la MCU Linux del CB1.
- Ambas MCU conservaron sus firmware v0.13; no se realizó ningún flasheo.
- En las estadísticas revisadas, ambas MCU informaron cero bytes inválidos; Manta registró 9 retransmisiones y CB1 ninguna.

### Servicios
- Moonraker actualizado a `v0.11.0-11-g73e8d797`; servicio activo, Klippy conectado y sin componentes fallidos ni avisos en la consulta revisada.
- KlipperScreen actualizado a `v0.4.8-60-gc198419f`; servicio activo y pantalla comprobada visualmente.
- Crowsnest actualizado a `v5.0.12-3-g13d772b1`; servicio activo.
- Mainsail 2.19.0: ZIP descargado y comprobado sin errores; despliegue pendiente de confirmación en el equipo.

### No actualizado
- No se ejecutó actualización general APT.
- No se modificaron kernel, DTB ni U-Boot; se mantiene `7.0.2-vendor-sunxi64`.
- No se actualizaron firmware Manta ni MCU Linux CB1.
- No se modificaron calibraciones, pines ni configuración de movimiento.

### Próximas validaciones
- Confirmar despliegue de Mainsail 2.19.0.
- Completar pruebas de desplazamiento manual de X/Y/Z.
- Confirmar ADXL345 y cámara.
- Revisar macros heredadas.
- Ejecutar una impresión supervisada antes de dar por cerrada la validación funcional.

## 2026-12-17 — Inspección V4L2 de la cámara
- Registrado el controlador V4L2 `ov534` y la identificación `USB Camera-B4.09.24.1`.
- Confirmado formato activo YUYV 640×480.
- Aclarado que el valor 255 FPS de Streaming Parameters no se toma como tasa real de captura; se mantiene Crowsnest a 15 FPS hasta verificar el stream efectivo.

## 2026-12-17 — Inicio de la documentación de migración

### Proyecto
- Creada la estructura inicial del repositorio para Ender 3 V2 con BIGTREETECH Manta E3EZ y CB1.
- Se adopta una organización por hardware, instalación, migración, configuración, periféricos, mantenimiento y recuperación.

### Migración Bookworm → Debian 13 Trixie
- Documentado el uso de la imagen oficial BIGTREETECH CB1 Debian 13 Klipper V3.1.0.
- Documentado el primer arranque, acceso SSH y detección de la Manta E3EZ por USB.
- Registrada la restauración de configuración Klipper y la conservación de los archivos nuevos de Moonraker.

### Estado técnico
- Klipper carga la configuración y comunica con la Manta STM32G0B1 y la MCU Linux del CB1.
- Crowsnest inicia ustreamer en `/dev/video0` a 640×480 y 15 FPS.
- Pruebas funcionales de movimiento, sonda, acelerómetro, cámara e impresión todavía pendientes.

### Seguridad
- Se mantiene la microSD original con Bookworm como medio de recuperación.
- No se flashea la Manta durante esta migración.
- No se incorpora el antiguo archivo Eddy residual ni se publican credenciales.
