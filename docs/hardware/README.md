# Hardware

**Guía paso a paso · 01 / 08 — Hardware**

**01 Hardware**  ·  [02 Instalación](../installation/README.md)  ·  [03 Configuración](../configuration/README.md)  ·  [04 Periféricos](../peripherals/README.md)  ·  [05 Migración](../migration/README.md)  ·  [06 Mantenimiento](../maintenance/README.md)  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

## Plataforma

| Componente | Identificación |
|---|---|
| Impresora | Creality Ender 3 V2 |
| SBC | BIGTREETECH CB1 |
| Placa | BIGTREETECH Manta E3EZ |
| MCU de la placa | STM32G0B1 |
| Sonda | Creality BLTouch |
| Acelerómetro | ADXL345 (configurado; conexión física por confirmar) |
| Cámara | Dispositivo V4L2 `/dev/video0` |

La instalación se administra sin pantalla conectada al CB1, mediante SSH y la interfaz web Mainsail.

## MCU y comunicación

La Manta E3EZ se identifica por USB como:

```text
/dev/serial/by-id/usb-Klipper_stm32g0b1xx_26003F001850425938323120-if00
```

El enlace apunta a `/dev/ttyACM0`. La configuración de Klipper utiliza además una MCU Linux para el CB1:

```ini
[mcu CB1]
serial: /tmp/klipper_host_mcu
```

No confundir esta MCU Linux con la MCU STM32G0B1 de la Manta. Los perfiles y binarios de compilación son distintos.

## Controladores y sensores configurados

El archivo `printer.cfg` contiene la configuración de cuatro controladores TMC2209:
- X: UART PB8.
- Y: UART PC9.
- Z: UART PD0.
- Extrusor: UART PD1.

La sonda BLTouch usa señal PA6 y control PA7. Los desplazamientos configurados son X = -39 mm e Y = 0 mm.

El archivo `adxl.cfg` configura un ADXL345 por SPI software:
- CS: PC15.
- MISO: PC11.
- MOSI: PC12.
- SCLK: PC10.

La existencia de esta configuración no demuestra que el acelerómetro esté conectado. No ejecutar pruebas de resonancia hasta verificar físicamente el sensor y su cableado.

## Ventiladores y cámara

La configuración heredada utiliza:
- Ventilador de capa: PA8.
- Ventilador del hotend: PB15.
- Ventilador de electrónica: PB14.

Crowsnest inicia ustreamer con `/dev/video0`, puerto local 8080, resolución 640×480 y 15 FPS. La visualización desde Mainsail y los modos máximos de la cámara siguen en validación.

## Precauciones

- No flashear la Manta mientras la MCU existente comunique correctamente y no haya una razón técnica demostrada.
- No asumir que una configuración de sensor equivale a hardware instalado.
- Mantener separados los ajustes de la MCU STM32G0B1 y la MCU Linux del CB1.

---

## Navegación del proyecto

[⌂ Inicio](../../README.md) · [← Menú](../../README.md) · [Siguiente → 02 · Instalación](../installation/README.md)

[Índice de documentación](../README.md) · [Índice técnico](../README.md)
