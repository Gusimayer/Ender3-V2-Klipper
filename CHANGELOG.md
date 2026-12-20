# Changelog

## 2026-12-20 — Actualizador de firmware independiente y documentación simplificada

- Se elimina APT del flujo del actualizador: la opción 1 se limita al firmware STM32G0B1 de Manta y a la MCU Linux del CB1.
- Se renombra la opción principal del menú a «ACTUALIZAR FIRMWARE».
- Se reorganiza el menú con comprobación previa, diagnóstico, estado de firmware, ayuda paso a paso y salida.
- Se añade una guía de ejecución para principiantes y se convierte en el punto de entrada desde README y el índice de documentación.
- Se simplifica la portada de mantenimiento para priorizar las instrucciones prácticas.
- Se actualizan las pruebas simuladas para asegurar que el actualizador no invoca APT.

## 2026-12-20 — Menú interactivo y actualización completa en una sesión

- El actualizador abre un menú cuando se ejecuta sin argumentos o con `--menu`.
- La opción 1 coordina APT selectivo, Manta STM32G0B1 por USB DFU y MCU Linux CB1 en una sola sesión supervisada.
- Se conserva el control visual de Mainsail después del flasheo Manta antes de continuar con CB1.
- Añadido `--update-all` para ejecutar/reanudar todas las fases pendientes sin relanzar el comando entre etapas.
- Un nuevo ciclo desde `COMPLETE` requiere confirmación literal `INICIAR NUEVO CICLO`.
- Se omite la reescritura Manta cuando el commit, la configuración validada y la versión cargada coinciden con el artefacto anterior; se omite CB1 si el SHA256 ya coincide.
- Añadidas pruebas simuladas del menú, del ciclo completo en una sesión y de la cancelación segura de un nuevo ciclo.
- Documentada la instalación, el menú, la secuencia completa y los límites: no desatendido, sin actualizar Klipper Host/Moonraker/Mainsail, ni kernel/DTB/U-Boot.

## 2026-12-20 — Documentación del actualizador y registro de ejecución real

- Reescrita la guía de instalación y uso con clonación Git, requisitos del CB1, preflight, confirmaciones, fases, recuperación, backup y límites.
- Se registra el ciclo real del CB1 de referencia: backup verificado, APT sin paquetes elegibles, Manta USB DFU y MCU Linux CB1 instalado.
- Actualizados índices, README de scripts, README principal y documentación de mantenimiento.

## 2026-12-20 — Corrección del cierre DFU y recuperación segura de fase

- Corregido el alcance del indicador de Klipper detenido para el manejador EXIT.
- Añadido `--recover-manta-dfu <log>` para reconciliar una fase DFU si el log acredita descarga completa a `0x08002000` y Manta vuelve a READY.
- La recuperación comprueba plataforma, servicios, estado inactivo, artefacto y preflight DFU; requiere confirmación y nunca vuelve a escribir firmware.

## 2026-12-20 — Flasheo Manta E3EZ por USB DFU

- Sustituido el paso obligatorio de microSD por flasheo directo desde el CB1 usando `make flash FLASH_DEVICE=/dev/serial/by-id/...`.
- Añadido tratamiento restringido de `get_status` posterior a `File downloaded successfully`; la reconexión y READY siguen siendo obligatorios.
- La fase persistente distingue `MANTA_DFU_PENDING`, `MANTA_DFU_FLASHING` y `MANTA_VERIFIED`.

## 2026-12-20 — Endurecimiento del actualizador CB1/MCU

- El orquestador utiliza sudo solo para operaciones privilegiadas.
- Añadida comprobación SCHED_FIFO y restauración de la política original.
- Añadidas comprobaciones de salud, comunicación MCU, estado de impresión y verificación posterior de Moonraker READY.
- El instalador conserva el binario anterior, sustituye atómicamente y realiza rollback ante errores detectables.
- La espera posterior de Klipper consulta Moonraker durante un máximo de 45 segundos.

## 2026-12-20 — Actualización real del firmware MCU en el CB1 de referencia

- Backup privilegiado creado y verificado.
- El ciclo APT no encontró paquetes elegibles.
- Flasheada Manta STM32G0B1 por USB DFU.
- Instalado el ejecutable Linux MCU CB1 desde Klipper commit `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247`.
- SHA256 CB1: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- El instalador confirmó Klipper READY y el CB1 no se reinició.
- Pendiente completar la validación funcional posterior.

## 2026-12-19 — Validación inicial de la impresora

- Comprobadas temperaturas y BLTouch.
- Ejecutado G28 correctamente.
- Impresión supervisada y otras pruebas funcionales pendientes.

## 2026-12-17 — Inicio de la documentación de migración

- Creada la estructura inicial del repositorio Ender 3 V2 / Manta E3EZ / CB1.
- Documentada la migración Bookworm → Debian 13 Trixie.
- Se mantiene la microSD original como medio de recuperación.
