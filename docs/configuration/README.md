# Configuración Klipper, Moonraker y Mainsail

## Configuración de Klipper

La configuración principal está en:

```text
~/printer_data/config/printer.cfg
```

El archivo incluye:
```ini
[include mainsail.cfg]
[include adxl.cfg]
[include macros.cfg]
[include timelapse.cfg]
#[include eddy.cfg]
```

La inclusión de Eddy permanece comentada porque esta máquina utiliza BLTouch y no tiene BTT Eddy instalada.

El archivo principal contiene la configuración de movimiento, TMC2209, extrusor, cama, BLTouch, bed mesh, ventiladores, sensores de temperatura, MCU y calibraciones guardadas.

### MCU

La MCU principal de la impresora es la Manta E3EZ STM32G0B1:

```ini
[mcu]
serial: /dev/serial/by-id/usb-Klipper_stm32g0b1xx_26003F001850425938323120-if00
```

La MCU host del CB1 se configura separadamente:

```ini
[mcu CB1]
serial: /tmp/klipper_host_mcu
```

No intercambiar estos dispositivos ni reutilizar el firmware de uno en el otro.

## Archivos heredados y componentes

| Archivo | Estado |
|---|---|
| `printer.cfg` | Restaurado desde el backup y cargado por Klipper |
| `macros.cfg` | Restaurado desde el backup |
| `adxl.cfg` | Restaurado; sensor físico por confirmar |
| `eddy.cfg` | Excluido; no corresponde al hardware actual |
| `mainsail.cfg` | Symlink a la instalación nueva de Mainsail Config |
| `timelapse.cfg` | Symlink al repositorio nuevo Moonraker Timelapse |
| `print_area_bed_mesh.cfg` | Symlink existente, pero no incluido desde printer.cfg |

El comentario histórico de `printer.cfg` que menciona una SKR Mini E3 v3.0 es un comentario y no modifica los pines configurados. La placa instalada es Manta E3EZ. Cualquier limpieza de ese comentario debe hacerse como cambio documental separado y no como parte de una migración funcional.

## Moonraker

Se conservó `moonraker.conf` de la instalación nueva. No sustituirlo por el archivo antiguo sin comparar sus secciones y comprobar compatibilidad.

La configuración nueva incorpora entradas Update Manager para los componentes instalados y usa el formato actual de configuración de Crowsnest, Sonar y KlipperScreen.

## Macros que requieren revisión

La configuración heredada incluye macros para PID, velocidad, inicio y fin de impresión, carga de mesh por temperatura y retracción.

Durante la revisión del backup se detectó una llamada a `SAVE_AT_END` desde `ADD_BED_MESH`, pero no se encontró una definición de ese macro en los archivos examinados. No ejecutar deliberadamente esa ruta hasta localizar su definición o comprobar si se proporciona externamente.

También hay macros que usan comandos de retracción que podrían depender de otras secciones o extensiones. Deben probarse individualmente antes de considerarlas validadas.

## Confirmación de arranque

Después de restaurar los archivos que faltaban, el log de Klipper mostró:
- MCU principal `mcu` cargada e identificada como `stm32g0b1xx`.
- MCU `CB1` cargada e identificada como `linux`.
- Ambas MCU configuradas.
- Inicio de comprobaciones de seguridad de calentador de cama y extrusor.
- Sin errores de comunicación recientes ni bytes inválidos en el fragmento de log revisado.

Esto acredita carga de configuración y comunicación básica. No sustituye a las pruebas funcionales de la impresora.
