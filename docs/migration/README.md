# Migración Bookworm → Debian 13 Trixie

**Guía paso a paso · 05 / 08 — Migración**

[01 Hardware](../hardware/README.md)  ·  [02 Instalación](../installation/README.md)  ·  [03 Configuración](../configuration/README.md)  ·  [04 Periféricos](../peripherals/README.md)  ·  **05 Migración**  ·  [06 Mantenimiento](../maintenance/README.md)  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

## Estrategia

La migración se realizó instalando la imagen oficial BTT Debian 13 Klipper en una microSD distinta. La microSD anterior con Debian 12 Bookworm se conserva intacta como medio de recuperación.

No se hizo una actualización in-place de Bookworm a Trixie. Se instaló un sistema limpio y se migraron selectivamente los datos necesarios.

## Sistema anterior

- Armbian 26.2.1 Bookworm.
- Debian 12.
- Kernel `6.6.66-vendor-sunxi64`.
- CB1 ARM64.
- Klipper `v0.13.0-628-g373f200ca`.
- Moonraker `v0.10.0-19-g1ed102e`.
- Manta E3EZ con MCU STM32G0B1.
- MCU Linux del CB1 en `/tmp/klipper_host_mcu`.

## Backup previo

Antes de sustituir la tarjeta se creó el archivo:

```text
ender3-pre-migration.tar.gz
Tamaño: 6.499.309 bytes
```

El archivo se guardó fuera de la microSD original y se copió también al nuevo CB1 en `~/migration-backup/`.

La integridad gzip se comprobó sin errores:

```bash
gzip -t ~/migration-backup/ender3-pre-migration.tar.gz
```

Se extrajo en un directorio de trabajo separado, sin volcarlo encima de la configuración nueva:

```bash
mkdir -p ~/migration-backup
tar -xzf ~/migration-backup/ender3-pre-migration.tar.gz -C ~/migration-backup/
```

El backup incluía la configuración de Klipper, macros y componentes auxiliares, además de la configuración de compilación de la MCU Linux. No incluía todos los directorios completos de Klipper y Moonraker ni todos los logs. Por tanto, no debe considerarse una imagen completa del sistema anterior.

## Qué se restauró

Se recuperaron selectivamente los archivos de configuración de la impresora, incluyendo:
- `printer.cfg`.
- `macros.cfg`.
- `adxl.cfg`.

Los archivos auxiliares `adxl.cfg` y `macros.cfg` se copiaron desde el área extraída:

```bash
cp -av ~/migration-backup/printer_data/config/adxl.cfg ~/printer_data/config/
cp -av ~/migration-backup/printer_data/config/macros.cfg ~/printer_data/config/
```

Después se reinició Klipper y el log confirmó la carga de la configuración y la conexión con ambas MCU.

## Qué se conservó de la instalación nueva

No se reemplazó el `moonraker.conf` nuevo con la copia antigua. La versión provisionada por la imagen BTT contiene entradas actuales de Update Manager y dependencias de componentes; se decidió conservarla.

También se mantuvieron los repositorios y enlaces simbólicos proporcionados por la instalación nueva:

| Enlace en `printer_data/config` | Destino |
|---|---|
| `mainsail.cfg` | `/home/biqu/mainsail-config/mainsail.cfg` |
| `timelapse.cfg` | `/home/biqu/moonraker-timelapse/klipper_macro/timelapse.cfg` |
| `print_area_bed_mesh.cfg` | `/home/biqu/print_area_bed_mesh/print_area_bed_mesh.cfg` |

El enlace `print_area_bed_mesh.cfg` existe, pero el `printer.cfg` restaurado no lo incluye. Por tanto, el macro que redefine `BED_MESH_CALIBRATE` no debe considerarse activo.

## Archivos y configuraciones excluidos

### Firmware de la Manta

El archivo `~/klipper/.config` del sistema antiguo correspondía a la MCU Linux del CB1:

```text
CONFIG_MACH_LINUX=y
CONFIG_CLOCK_FREQ=50000000
USB IDs: 1d50:614e
```

Los binarios antiguos `out/klipper.bin` y `out/klipper.elf` eran también para la MCU Linux. No son firmware del STM32G0B1 y no se deben flashear en la Manta.

No se encontró un perfil de compilación STM32 verificable en el backup. Por ello, no se actualizó el firmware de la Manta.

### Eddy

El archivo antiguo `eddy.cfg` apunta a un RP2040 que no forma parte del hardware instalado actualmente. Esta impresora utiliza BLTouch; no hay una BTT Eddy instalada. La inclusión de Eddy permanece comentada y el archivo queda fuera de la configuración activa.

### Symlink de Timelapse

El backup contenía componentes de Moonraker Timelapse y un symlink especial en la instalación anterior. Se conservó la instalación nueva y se verificó el enlace actual a `klipper_macro/timelapse.cfg`; no se restauró el árbol antiguo completo sobre el nuevo.

## Versiones después de la migración

| Componente | Versión / revisión observada |
|---|---|
| BTT CB1 | V3.1.0-26.05.0-trunk |
| Debian | 13.4 Trixie |
| Kernel | 7.0.2-vendor-sunxi64 |
| Klipper host | v0.13.0-636-g293e1e9d |
| Moonraker | 1ed102e |
| Firmware MCU Manta reportado por Klipper | v0.13.0-628-g373f200ca |

La MCU de la Manta siguió usando su firmware existente. Su comunicación correcta con Klipper host fue confirmada; no había motivo para reflashearla durante esta migración.

## Resultado

La migración base del sistema y la restauración selectiva quedaron completadas. Klipper cargó la configuración, configuró la MCU STM32G0B1 y la MCU Linux del CB1, y comenzó las comprobaciones de calentadores con temperaturas ambiente.

Esto confirma inicialización y comunicación, no una validación completa de movimiento, homing, BLTouch, calentamiento o impresión. Esas pruebas se documentan aparte y deben realizarse de forma controlada.

---

## Navegación del proyecto

[⌂ Inicio](../../README.md) · [← Periféricos](../peripherals/README.md) · [Siguiente → 06 · Mantenimiento](../maintenance/README.md)

[Índice de documentación](../README.md) · [Índice técnico](../README.md)
