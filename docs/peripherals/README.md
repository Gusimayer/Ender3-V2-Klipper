# Periféricos

## BLTouch
La configuración heredada utiliza BLTouch. Realizar pruebas de sonda y homing de forma controlada antes de imprimir.

## ADXL345
Existe un `adxl.cfg` restaurado con configuración de ADXL345 por SPI software. Confirmar físicamente el sensor y su cableado antes de ejecutar pruebas de resonancia.

## Cámara

Crowsnest está activo y ustreamer inicia con `/dev/video0`, resolución 640×480 y 15 FPS.

Se instaló el paquete Debian `v4l-utils` (versión 1.30.1-1) para inspeccionar los formatos V4L2. El comando:

```bash
v4l2-ctl --device=/dev/video0 --list-formats-ext
```

mostró dos formatos de captura:
- `GRBG` (Bayer 8-bit).
- `YUYV` (YUYV 4:2:2).

Ambos formatos anuncian 320×240 y 640×480. Para 640×480, el listado del controlador incluye 15, 30, 40, 50 y 60 FPS. Esto indica que el dispositivo anuncia esos modos, pero no demuestra todavía que ustreamer los negocie o que el CB1 pueda mantenerlos de forma estable.

En los logs de Crowsnest/ustreamer revisados anteriormente se observaron intervalos de 0,033 s (30 FPS) y 0,067 s (15 FPS). Por tanto, se mantiene `max_fps: 15` hasta verificar los modos que realmente negocia ustreamer y comprobar la visualización desde Mainsail.

La prueba de visualización y el ajuste final de FPS siguen pendientes.
