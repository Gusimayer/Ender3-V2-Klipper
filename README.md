# Ender 3 V2 — Klipper en BIGTREETECH Manta E3EZ + CB1

Documentación técnica, procedimientos reproducibles y herramientas de mantenimiento para una Ender 3 V2 equipada con BIGTREETECH Manta E3EZ y CB1.

> **Estado del proyecto (20-12-2026):** Armbian 26.11.9 / Debian 13 Trixie / ARM64. Klipper Host v0.14.0-17-g9ef7a5b0. El ciclo coordinado de mantenimiento de esta rama se completó en el CB1 de referencia: backup verificado, APT sin paquetes elegibles, firmware Manta actualizado por USB DFU e instalación del ejecutable MCU Linux CB1 completada. Klipper volvió a READY y no se reinició el CB1. La validación funcional posterior (sensores, BLTouch, movimientos e impresión supervisada) debe registrarse por separado.

## Hardware documentado

- Impresora: Creality Ender 3 V2.
- Controladora: BIGTREETECH Manta E3EZ.
- SBC: BIGTREETECH CB1.
- MCU principal: STM32G0B1.
- Sonda: Creality BLTouch.
- Acelerómetro: ADXL345 configurado en Klipper; conexión física pendiente de confirmar.
- Cámara: dispositivo V4L2 en `/dev/video0`, gestionado por Crowsnest y ustreamer.

## Sistema operativo actual

- Imagen: BIGTREETECH CB1 Debian 13 Klipper, release V3.1.0.
- Debian: 13 Trixie.
- Kernel: `7.0.2-vendor-sunxi64`.
- Arquitectura: ARM64 (`aarch64`).
- Almacenamiento: microSD de 16 GB nominales.
- Red: Wi-Fi; administración mediante SSH y Mainsail.

No se publican credenciales, direcciones privadas, claves SSH ni copias completas de la configuración personal.

## Estado de componentes

| Componente | Estado registrado |
|---|---|
| Klipper Host | `v0.14.0-17-g9ef7a5b0`; Moonraker confirmó READY |
| Manta STM32G0B1 | Flasheada por USB DFU con artefacto construido desde commit `9ef7a5b0`; reenumeración y READY verificados |
| MCU Linux CB1 | Sustitución del ejecutable completada; SHA256 `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`; READY verificado por Moonraker |
| Moonraker | `v0.11.0-11-g73e8d797`; servicio activo |
| KlipperScreen | `v0.4.8-60-gc198419f`; servicio activo |
| Crowsnest | `v5.0.12-3-g13d772b1`; servicio activo |
| Mainsail | La interfaz se utiliza para comprobaciones; registrar la versión desplegada en una revisión posterior |

La instalación de MCU CB1 se confirmó por el instalador mediante hash del artefacto y estado READY. La lectura visual en Mainsail de la versión posterior al cambio debe anotarse cuando se compruebe en la interfaz.

## Actualizador y guía de uso

El punto de entrada es `scripts/update_system.sh`. La guía detallada es [Instalación y uso del actualizador](docs/maintenance/GUIA-USO-SCRIPTS.md).

- `--check`: preflight de solo lectura y simulación APT desde la caché local.
- `--update`: backup, APT selectivo, compilación y DFU Manta y actualización transaccional CB1 por fases.
- `--recover-manta-dfu <log>`: reconciliación de fase DFU solo cuando el registro acredita descarga completa y Klipper ya está READY.

**Es interactivo y supervisado, no desatendido.** Requiere confirmaciones escritas; no debe ejecutarse desde cron/systemd timer. Excluye kernel, DTB, U-Boot y `armbian-firmware`; las actualizaciones de Klipper Host/Moonraker/Mainsail/Crowsnest/KlipperScreen siguen en Mainsail Update Manager. No reinicia automáticamente el CB1.

Esta implementación deja la fase `COMPLETE` al finalizar y no ofrece todavía una interfaz pública para iniciar un ciclo recurrente. No se debe borrar ni editar manualmente su estado.

## Validación funcional

- [x] Temperaturas comprobadas antes del ciclo de firmware.
- [x] BLTouch y homing general G28 comprobados previamente.
- [x] Manta DFU y vuelta a comunicación Klipper READY.
- [x] Instalador MCU Linux CB1 completado; Moonraker confirmó READY.
- [ ] Confirmar en Mainsail la versión visible de ambas MCU tras el ciclo.
- [ ] Repetir pruebas de BLTouch, homing y movimientos después de la actualización.
- [ ] Confirmar conexión física y funcionamiento del ADXL345 antes de pruebas de resonancia.
- [ ] Confirmar visualización de la cámara desde Mainsail.
- [ ] Realizar una impresión supervisada posterior a la actualización.
- [ ] Probar la restauración del backup en un entorno separado.

## Estructura documental

- `docs/README.md`: índice general.
- `docs/hardware/`: hardware, MCU, cableado y periféricos.
- `docs/installation/`: imagen BTT, microSD, primer arranque y red.
- `docs/migration/`: backup, restauración y migración Bookworm → Trixie.
- `docs/configuration/`: Klipper, Moonraker, Mainsail y configuración.
- `docs/peripherals/`: BLTouch, ADXL345 y cámara.
- `docs/maintenance/`: actualizaciones del SO, Klipper y servicios.
- `docs/recovery/`: copias de seguridad y procedimientos de recuperación.
- `scripts/`: herramientas de diagnóstico, backup y actualización.
- `CHANGELOG.md`: historial de cambios documentales y técnicos.

## Principios de mantenimiento seguro

1. Crear y verificar una copia de seguridad antes de modificar el sistema o las configuraciones.
2. No flashear una MCU si el firmware existente comunica correctamente y no existe una necesidad demostrada.
3. Mantener separados el perfil/binario Linux del CB1 y el perfil/binario STM32G0B1 de la Manta.
4. No activar hardware que no esté instalado físicamente.
5. Registrar por separado lo comprobado, lo inferido y lo pendiente de probar.
6. No publicar secretos, credenciales, tokens ni datos privados de la red.

## Registro de cambios

Consulta [CHANGELOG.md](CHANGELOG.md).
