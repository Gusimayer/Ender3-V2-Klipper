# Periféricos

**Guía paso a paso · 04 / 08 — Periféricos**

[01 Hardware](../hardware/README.md)  ·  [02 Instalación](../installation/README.md)  ·  [03 Configuración](../configuration/README.md)  ·  **04 Periféricos**  ·  [05 Migración](../migration/README.md)  ·  [06 Mantenimiento](../maintenance/README.md)  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

## BLTouch
La configuración heredada utiliza BLTouch. Realizar pruebas de sonda y homing de forma controlada antes de imprimir.

## ADXL345
Existe un `adxl.cfg` restaurado con configuración de ADXL345 por SPI software. Confirmar físicamente el sensor y su cableado antes de ejecutar pruebas de resonancia.

## Cámara

Crowsnest está activo y ustreamer inicia con `/dev/video0`, resolución 640×480 y 15 FPS.

Se instaló el paquete Debian `v4l-utils` (versión 1.30.1-1) para inspeccionar las capacidades V4L2.

### Identificación y formato actual

La salida de `v4l2-ctl --device=/dev/video0 --all` identifica:
- Driver: `ov534`.
- Cámara: `USB Camera-B4.09.24.1`.
- Bus USB: `usb-5200000.usb-1.3`.
- Formato actual: `YUYV` (YUYV 4:2:2).
- Resolución actual: 640×480.
- Tamaño de imagen: 614400 bytes.

El listado de formatos del dispositivo anuncia GRBG (Bayer 8-bit) y YUYV, ambos en 320×240 y 640×480. Para 640×480, anuncia intervalos correspondientes a 15, 30, 40, 50 y 60 FPS.

### Precaución con la lectura de FPS

La consulta `--all` muestra `Frames per second: 255.000 (255/1)` en Streaming Parameters. Este valor no coincide con los intervalos discretos anunciados por `--list-formats-ext` ni con la configuración de ustreamer; no se interpreta como una tasa real de captura. Es necesario medir/verificar la tasa efectiva del stream servido por ustreamer.

En los logs de Crowsnest/ustreamer revisados anteriormente se observaron intervalos de 0,033 s (30 FPS) y 0,067 s (15 FPS). Por tanto, se mantiene `max_fps: 15` hasta verificar la visualización desde Mainsail y el comportamiento estable a una tasa superior.

La prueba de visualización y el ajuste final de FPS siguen pendientes.

---

## Navegación del proyecto

[⌂ Inicio](../../README.md) · [← Configuración](../configuration/README.md) · [Siguiente → 05 · Migración](../migration/README.md)

[Índice de documentación](../README.md) · [Índice técnico](../README.md)
