# Ender 3 V2 — Klipper en BIGTREETECH Manta E3EZ + CB1

Documentación técnica, procedimientos reproducibles y herramientas de mantenimiento para Ender 3 V2 con BIGTREETECH Manta E3EZ y CB1.

> **Estado del proyecto (20-12-2026):** Armbian 26.11.9 / Debian 13 Trixie / ARM64. Klipper Host v0.14.0-17-g9ef7a5b0. El ciclo inicial de mantenimiento se completó en el CB1 de referencia: backup verificado, APT sin paquetes elegibles, Manta actualizada por USB DFU e instalación del ejecutable MCU Linux CB1 completada. Klipper volvió a READY y el CB1 no se reinició. La comprobación funcional posterior (sensores, BLTouch, movimientos e impresión supervisada) sigue documentada como pendiente.

## Hardware

- Creality Ender 3 V2.
- BIGTREETECH Manta E3EZ.
- BIGTREETECH CB1.
- MCU principal STM32G0B1.
- BLTouch.
- ADXL345 configurado; conexión física pendiente de confirmar.
- Cámara V4L2 en `/dev/video0`, gestionada por Crowsnest/ustreamer.

## Sistema operativo

- Imagen BIGTREETECH CB1 Debian 13 Klipper.
- Armbian 26.11.9 / Debian 13 Trixie.
- Kernel `7.0.2-vendor-sunxi64`.
- ARM64 (`aarch64`).
- microSD de 16 GB nominales.
- Administración por SSH y Mainsail.

No se publican credenciales, direcciones privadas, claves SSH ni copias completas de configuración personal.

## Estado de componentes

| Componente | Estado registrado |
|---|---|
| Klipper Host | `v0.14.0-17-g9ef7a5b0`; Moonraker confirmó READY |
| Manta STM32G0B1 | Flasheada por USB DFU desde el commit `9ef7a5b0`; reenumeración y READY verificados |
| MCU Linux CB1 | Ejecutable sustituido con SHA256 `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`; READY verificado por Moonraker |
| Moonraker | `v0.11.0-11-g73e8d797`; servicio activo |
| KlipperScreen | `v0.4.8-60-gc198419f`; servicio activo |
| Crowsnest | `v5.0.12-3-g13d772b1`; servicio activo |

La confirmación visual en Mainsail de las versiones MCU posteriores a la instalación debe anotarse al completar las pruebas funcionales.

## Actualizador con menú

Desde la raíz del repositorio:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

La opción 1 coordina APT selectivo, firmware Manta STM32G0B1 por USB DFU y MCU Linux CB1 en una sola sesión supervisada. Mantiene confirmaciones y un punto de control Mainsail. Las opciones adicionales ejecutan preflight, diagnóstico y estado de perfiles.

- No actualiza Klipper Host, Moonraker, Mainsail, Crowsnest ni KlipperScreen; se gestionan desde Mainsail → Update Manager.
- Excluye kernel, DTB, U-Boot y `armbian-firmware`.
- No reinicia automáticamente el CB1.
- No es desatendido ni debe programarse con cron/systemd timer.
- Una nueva ejecución desde `COMPLETE` exige `INICIAR NUEVO CICLO` y omite MCU que ya coincidan por commit/perfil o SHA256.

Consulta la [guía paso a paso del actualizador](docs/maintenance/GUIA-USO-SCRIPTS.md).

## Validación funcional

- [x] Temperaturas comprobadas antes del ciclo de firmware.
- [x] BLTouch y homing G28 comprobados previamente.
- [x] Manta DFU y vuelta a comunicación Klipper READY.
- [x] Instalador MCU Linux CB1 completado; Moonraker confirmó READY.
- [ ] Confirmar en Mainsail las versiones de ambas MCU después del ciclo.
- [ ] Repetir BLTouch, homing y movimientos después de la actualización.
- [ ] Confirmar ADXL345 antes de calibración de resonancias.
- [ ] Confirmar la cámara en Mainsail.
- [ ] Realizar impresión supervisada posterior a la actualización.
- [ ] Probar restauración del backup en un entorno separado.

## Estructura documental

- `docs/README.md`: índice general.
- `docs/hardware/`: hardware, MCU, cableado y periféricos.
- `docs/installation/`: instalación, microSD, primer arranque y red.
- `docs/migration/`: backup, restauración y migración Bookworm → Trixie.
- `docs/configuration/`: Klipper, Moonraker y Mainsail.
- `docs/peripherals/`: BLTouch, ADXL345 y cámara.
- `docs/maintenance/`: actualizaciones y scripts.
- `docs/recovery/`: copias de seguridad y recuperación.
- `scripts/`: herramientas de diagnóstico, backup y actualización.
- `CHANGELOG.md`: historial de cambios.

## Principios de mantenimiento seguro

1. Crear y verificar un backup antes de modificar el sistema.
2. No flashear firmware si no existe una necesidad o diferencia demostrada.
3. Mantener separados el perfil/binario Linux CB1 y el perfil/binario STM32G0B1.
4. No activar hardware que no esté instalado físicamente.
5. Registrar por separado lo comprobado y lo pendiente.
6. No publicar secretos, credenciales, tokens ni datos privados de red.

Consulta [CHANGELOG.md](CHANGELOG.md) para el historial.
