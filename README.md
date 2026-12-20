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

## Empieza aquí — menú de mantenimiento

Para utilizar el actualizador de firmware, entra por SSH al CB1 y ejecuta:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

El menú ofrece:

| Opción | Función |
|---|---|
| 1. Actualizar firmware | Backup y actualización supervisada de Manta STM32G0B1 y MCU Linux CB1 |
| 2. Comprobación previa | Comprueba los requisitos sin modificar el equipo |
| 3. Diagnóstico | Informe técnico del sistema |
| 4. Estado de firmware | Perfiles y artefactos compilados |
| 5. Ayuda paso a paso | Instrucciones dentro del menú |
| 6. Salir | Cierra el menú |

**Uso recomendado:** selecciona primero la opción 2. Si las comprobaciones terminan correctamente, vuelve al menú y selecciona la opción 1.

[**Abrir la guía paso a paso del actualizador**](docs/maintenance/GUIA-USO-SCRIPTS.md)

El actualizador solo programa las dos MCU. No ejecuta APT ni actualiza Klipper Host, Moonraker, Mainsail, Crowsnest o KlipperScreen: esos componentes se mantienen desde **Mainsail → Update Manager**. Allí también puede aparecer **System Packages** para los paquetes del sistema, si `enable_system_updates` está habilitado en Moonraker. Revisa la lista antes de aplicar cambios; no actualices kernel, DTB, U-Boot o `armbian-firmware` sin un procedimiento validado para CB1.

No es desatendido: requiere supervisión presencial, confirmaciones en las operaciones delicadas y alimentación estable. No reinicia automáticamente el CB1.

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
