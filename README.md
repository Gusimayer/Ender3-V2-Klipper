# Ender 3 V2 — Klipper en BIGTREETECH Manta E3EZ + CB1

Documentación técnica, procedimientos reproducibles y herramientas de mantenimiento para una Ender 3 V2 equipada con BIGTREETECH Manta E3EZ y CB1.

> **Estado del proyecto (19-12-2026):** migración a Debian 13 Trixie completada. Klipper host actualizado a v0.14.0-17 y conectado a ambas MCU, que conservan sus firmware anteriores. Moonraker, KlipperScreen y Crowsnest actualizados y verificados. Temperaturas, BLTouch y homing G28 comprobados correctamente. Despliegue de Mainsail 2.19.0 pendiente de confirmar. La impresión supervisada sigue pendiente.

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
- Debian: 13.4 (Trixie).
- Kernel: `7.0.2-vendor-sunxi64`.
- Arquitectura: ARM64 (`aarch64`).
- Almacenamiento: microSD de 16 GB nominales.
- Red: Wi-Fi; acceso de administración por SSH y Mainsail.

No se publican credenciales, direcciones privadas, claves SSH ni copias completas de la configuración personal.

## Estado de componentes

| Componente | Revisión observada | Validación |
|---|---|---|
| Klipper host | `v0.14.0-17-g9ef7a5b0` | API de Moonraker `ready` |
| MCU Manta STM32G0B1 | `v0.13.0-628-g373f200ca` | Comunicación activa; no flasheada |
| MCU Linux CB1 | `v0.13.0-636-g293e1e9d` | Comunicación activa; no flasheada |
| Moonraker | `v0.11.0-11-g73e8d797` | Servicio activo, Klippy conectado |
| KlipperScreen | `v0.4.8-60-gc198419f` | Servicio activo; pantalla comprobada |
| Crowsnest | `v5.0.12-3-g13d772b1` | Servicio activo |
| Mainsail | 2.19.0 | ZIP verificado; despliegue aún por confirmar |

## Validación funcional

- [x] Comprobar temperaturas en Mainsail.
- [x] Comprobar estado y funcionamiento del BLTouch.
- [x] Ejecutar homing general `G28`; completado correctamente.
- [ ] Confirmar Mainsail 2.19.0 desplegado en la interfaz.
- [ ] Completar pruebas de desplazamiento manual de X/Y/Z.
- [ ] Confirmar conexión física y funcionamiento del ADXL345 antes de pruebas de resonancia.
- [ ] Confirmar visualización de la cámara desde Mainsail.
- [ ] Revisar macros heredadas que puedan referirse a comandos externos no definidos localmente.
- [ ] Realizar una impresión supervisada.
- [ ] Diseñar y validar el actualizador del sistema; no se ha aplicado actualización APT masiva.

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
2. No flashear la Manta si el firmware existente comunica correctamente y no existe una necesidad demostrada.
3. No restaurar binarios o perfiles de compilación de la MCU Linux del CB1 como si fueran firmware de la Manta.
4. No activar configuraciones de hardware que no esté instalado físicamente. El antiguo `eddy.cfg` permanece excluido.
5. Inspeccionar los archivos existentes antes de sobrescribirlos.
6. Registrar por separado lo comprobado, lo inferido y lo pendiente de probar.
7. No publicar secretos, credenciales, tokens ni datos privados de la red.

## Registro de cambios

Consulta [CHANGELOG.md](CHANGELOG.md).
