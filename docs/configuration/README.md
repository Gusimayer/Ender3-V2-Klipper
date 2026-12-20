# Configuración Klipper, Moonraker y Mainsail

**Guía paso a paso · 03 / 08 — Configuración**

[01 Hardware](../hardware/README.md)  ·  [02 Instalación](../installation/README.md)  ·  **03 Configuración**  ·  [04 Periféricos](../peripherals/README.md)  ·  [05 Migración](../migration/README.md)  ·  [06 Mantenimiento](../maintenance/README.md)  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

## Configuración de Klipper

La configuración principal está en:

```text
~/printer_data/config/printer.cfg
```

La configuración de esta instalación usa BLTouch. La inclusión de Eddy permanece comentada: no hay una BTT Eddy instalada en esta impresora.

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

## Estado validado tras actualizar Klipper host

El 19 de diciembre de 2026 se actualizó el host Klipper a `v0.14.0-17-g9ef7a5b0`. Moonraker informó `klippy_state=ready`, `klippy_connected=true`, sin componentes fallidos ni avisos en el resultado revisado.

Las dos MCU continuaron conectadas:
- Manta STM32G0B1: firmware `v0.13.0-628-g373f200ca`.
- CB1 Linux MCU: firmware `v0.13.0-636-g293e1e9d`.

No se actualizó el firmware de ninguna MCU en esta fase. La comunicación activa con el host v0.14 se verificó; esto no sustituye a la validación funcional de movimiento, homing o sonda.

## Validación funcional inicial

Se comprobaron correctamente las temperaturas mostradas en Mainsail y el funcionamiento del BLTouch. El comando de homing general `G28` finalizó correctamente. La impresión supervisada y otras pruebas funcionales siguen pendientes.

## Archivos heredados y componentes

| Archivo | Estado |
|---|---|
| `printer.cfg` | Configuración principal restaurada y cargada |
| `macros.cfg` | Restaurado desde el backup |
| `adxl.cfg` | Restaurado; sensor físico por confirmar |
| `eddy.cfg` | Inclusión comentada; no corresponde al hardware actual |
| `mainsail.cfg` | Symlink a la instalación de Mainsail Config |
| `timelapse.cfg` | Symlink al repositorio Moonraker Timelapse |
| `print_area_bed_mesh.cfg` | Symlink existente, pero no incluido desde printer.cfg |

El comentario histórico de `printer.cfg` que menciona una SKR Mini E3 v3.0 es un comentario y no modifica los pines configurados. La placa instalada es Manta E3EZ.

## Moonraker

Tras actualizar Moonraker a `v0.11.0-11-g73e8d797`, el servicio se verificó activo, conectado a Klipper y con estado `ready`. La respuesta revisada de `/server/info` informó `failed_components=[]` y `warnings=[]`.

Se conservó la configuración nueva de Moonraker. No sustituirla por un archivo antiguo sin comparar sus secciones y comprobar compatibilidad.

## KlipperScreen y Crowsnest

- KlipperScreen: `v0.4.8-60-gc198419f`; servicio activo y pantalla comprobada visualmente después del reinicio.
- Crowsnest: `v5.0.12-3-g13d772b1`; servicio activo después de la actualización.
- Mainsail: se preparó el paquete 2.19.0 y se verificó la integridad del ZIP. Confirmar la versión desplegada en la interfaz antes de registrar la actualización como completada.

## Macros que requieren revisión

La configuración heredada incluye macros para PID, velocidad, inicio y fin de impresión, carga de mesh por temperatura y retracción.

Durante la revisión del backup se detectó una llamada a `SAVE_AT_END` desde `ADD_BED_MESH`, pero no se encontró una definición de ese macro en los archivos examinados. No ejecutar deliberadamente esa ruta hasta localizar su definición o comprobar si se proporciona externamente.

También hay macros que usan comandos de retracción que podrían depender de otras secciones o extensiones. Deben probarse individualmente antes de considerarlas validadas.

## Confirmación de arranque

El fragmento de registro del 19 de diciembre de 2026 mostró:
- Klipper host `v0.14.0-17-g9ef7a5b0` en estado `ready`.
- MCU principal `mcu` y MCU `CB1` comunicando.
- Bytes inválidos: 0 en ambas MCU en las estadísticas revisadas.
- Retransmisiones contabilizadas: 9 en Manta y 0 en CB1 en el intervalo mostrado.

Esto acredita carga de configuración y comunicación básica. No sustituye a las pruebas funcionales completas de impresión.

---

## Navegación del proyecto

[⌂ Inicio](../../README.md) · [← Instalación](../installation/README.md) · [Siguiente → 04 · Periféricos](../peripherals/README.md)

[Índice de documentación](../README.md) · [Índice técnico](../README.md)
