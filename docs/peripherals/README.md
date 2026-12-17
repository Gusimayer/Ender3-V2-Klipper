# Periféricos

## BLTouch
La configuración heredada utiliza BLTouch. Realizar pruebas de sonda y homing de forma controlada antes de imprimir.

## ADXL345
Existe un `adxl.cfg` restaurado con configuración de ADXL345 por SPI software. Confirmar físicamente el sensor y su cableado antes de ejecutar pruebas de resonancia.

## Cámara
Crowsnest está activo y ustreamer inicia con `/dev/video0`, 640×480 y 15 FPS. La consulta de formatos con `v4l2-ctl` queda pendiente de instalar `v4l-utils` y comprobar los modos admitidos.