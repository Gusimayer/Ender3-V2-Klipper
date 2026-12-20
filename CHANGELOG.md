# Changelog

## 2026-12-20 — Documentación del actualizador y registro de ejecución real

- Reescrita la guía de instalación y uso con el procedimiento de clonación/actualización Git, requisitos del CB1, preflight, confirmaciones literales, ejecución por fases, recuperación DFU, backup y límites.
- Se aclara que `--update` es interactivo y supervisado; no es una tarea desatendida ni se debe programar con cron.
- Documentado el resultado real del ciclo en el CB1 de referencia: backup verificado, APT sin paquetes elegibles, Manta por USB DFU y MCU Linux CB1 instalado, con Klipper READY y sin reiniciar el CB1.
- Actualizados los índices, el README del proyecto y la documentación de mantenimiento para retirar instrucciones obsoletas de flasheo microSD como paso principal.
- Documentado que la fase COMPLETE no se reinicia automáticamente: el soporte para ciclos recurrentes requiere diseño adicional y no debe forzarse editando el archivo de fase.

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
- Añadido tratamiento restringido del `get_status` posterior a `File downloaded successfully`; la reconexión y READY también son obligatorios.
- La fase persistente distingue `MANTA_DFU_PENDING`, `MANTA_DFU_FLASHING` y `MANTA_VERIFIED`; las interrupciones durante DFU se bloquean para revisión y no se repiten automáticamente.
- Añadida una pausa tras el DFU antes de instalar la MCU Linux del CB1.

## 2026-12-20 — Endurecimiento del actualizador CB1/MCU

- El orquestador ejecuta el instalador CB1 mediante sudo, sin exigir que el proceso completo se ejecute como root.
- Añadida comprobación previa SCHED_FIFO y restauración de la política original.
- Añadidas comprobaciones de salud, comunicación MCU, estado de impresión y verificación posterior de Moonraker READY.
- El instalador conserva el binario anterior, sustituye atómicamente y realiza rollback ante errores detectables.
- Se amplían pruebas simuladas de instalación, rollback, rechazo SCHED_FIFO y reanudación.

## 2026-12-20 — Actualización real del firmware MCU en el CB1 de referencia

- Backup privilegiado creado y verificado: `bigtreetech-cb1-full-backup-20261220-122032-2264.tar.gz`.
- El ciclo APT no encontró paquetes elegibles para actualizar.
- Flasheada la Manta STM32G0B1 por USB DFU y verificada su reenumeración/comunicación.
- Instalado el ejecutable Linux MCU CB1 compilado desde Klipper commit `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247`.
- SHA256 del binario CB1 instalado: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- El instalador confirmó Klipper READY e instalación completada; el CB1 no se reinició.
- Pendiente completar y registrar la validación funcional posterior (Mainsail, sensores, BLTouch, movimientos e impresión supervisada).

## 2026-12-19 — Validación inicial de la impresora

- Comprobadas correctamente las temperaturas en Mainsail.
- Comprobado correctamente el BLTouch.
- Ejecutado el homing general `G28`; finalizó correctamente.
- Se mantiene pendiente la impresión supervisada y el resto de validaciones funcionales.

## 2026-12-19 — Actualización controlada de Klipper y servicios

### Klipper host
- Actualizado a `v0.14.0-17-g9ef7a5b0`.
- Moonraker confirmó Klipper en estado `ready`.
- Se verificó comunicación activa con la Manta y la MCU Linux CB1.

### Servicios
- Moonraker actualizado a `v0.11.0-11-g73e8d797`.
- KlipperScreen actualizado a `v0.4.8-60-gc198419f`.
- Crowsnest actualizado a `v5.0.12-3-g13d772b1`.
- Mainsail: se registró la descarga y validación del paquete 2.19.0; la versión desplegada debe comprobarse en la interfaz.

## 2026-12-17 — Inspección V4L2 de la cámara

- Registrado el controlador V4L2 `ov534` y la identificación `USB Camera-B4.09.24.1`.
- Confirmado formato activo YUYV 640×480.
- Aclarado que el valor 255 FPS de Streaming Parameters no se toma como tasa real de captura; se mantiene Crowsnest a 15 FPS hasta verificar el stream efectivo.

## 2026-12-17 — Inicio de la documentación de migración

- Creada la estructura inicial del repositorio para Ender 3 V2 con BIGTREETECH Manta E3EZ y CB1.
- Documentado el uso de la imagen oficial BIGTREETECH CB1 Debian 13 Klipper V3.1.0.
- Registrada la migración Bookworm → Debian 13 Trixie y la restauración de configuración Klipper.
- Se mantiene la microSD original con Bookworm como medio de recuperación.
