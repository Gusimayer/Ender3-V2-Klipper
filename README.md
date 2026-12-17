# Ender 3 V2 — Klipper en BIGTREETECH Manta E3EZ + CB1

Documentación técnica, procedimientos reproducibles y herramientas de mantenimiento para una Ender 3 V2 equipada con BIGTREETECH Manta E3EZ y CB1.

El proyecto recoge la instalación del sistema operativo, la configuración de Klipper, la migración desde una instalación anterior y el desarrollo de herramientas seguras de actualización.

> **Estado del proyecto:** migración de Bookworm a la imagen oficial BIGTREETECH CB1 Debian 13 Trixie completada. Klipper carga la configuración restaurada y establece comunicación con la Manta E3EZ y la MCU Linux del CB1. La validación funcional completa de la impresora está todavía en curso.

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
- Imagen utilizada: `CB1_Debian13_Klipper_kernel7.0_20260430.img.xz`.
- Debian: 13.4 (Trixie).
- Kernel: `7.0.2-vendor-sunxi64`.
- Arquitectura: ARM64 (`aarch64`).
- Almacenamiento: microSD de 16 GB nominales.
- Red: Wi-Fi; acceso de administración por SSH y Mainsail.
- Hostname observado en el primer arranque: `bigtreetech-cb1`.

No se publican credenciales, direcciones privadas, claves SSH ni copias completas de la configuración personal.

## Estado de la migración

### Completado

- [x] Backup de la instalación anterior Debian 12 Bookworm.
- [x] Verificación de integridad del archivo comprimido de backup.
- [x] Escritura y verificación de la imagen oficial BTT Debian 13 Klipper.
- [x] Primer arranque de CB1 y acceso SSH.
- [x] Reconocimiento USB de la Manta E3EZ (STM32G0B1).
- [x] Restauración de `printer.cfg`, `macros.cfg` y `adxl.cfg`.
- [x] Conservación de la configuración nueva de Moonraker y sus gestores de actualización.
- [x] Verificación de los enlaces simbólicos de Mainsail, Timelapse y Print Area Bed Mesh.
- [x] Klipper carga la configuración y comunica con las MCU `mcu` y `CB1`.
- [x] Crowsnest inicia ustreamer usando `/dev/video0` a 640×480 y 15 FPS.

### Pendiente de validar

- [ ] Estado Ready estable en Mainsail.
- [ ] Pruebas controladas de movimiento, homing y BLTouch.
- [ ] Confirmar conexión física y funcionamiento del ADXL345 antes de pruebas de resonancia.
- [ ] Confirmar visualización de la cámara desde Mainsail y formatos/FPS soportados.
- [ ] Revisar macros heredadas que puedan referirse a comandos externos no definidos localmente.
- [ ] Prueba de impresión supervisada.
- [ ] Diseñar, probar y documentar el script de actualización automática.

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
4. No activar configuraciones de hardware que no esté instalado físicamente. El antiguo `eddy.cfg` se considera residual y permanece excluido.
5. Inspeccionar los archivos existentes antes de sobrescribirlos.
6. Registrar por separado lo comprobado, lo inferido y lo pendiente de probar.
7. No publicar secretos, credenciales, tokens ni datos privados de la red.

## Registro de cambios

Consulta [CHANGELOG.md](CHANGELOG.md).
