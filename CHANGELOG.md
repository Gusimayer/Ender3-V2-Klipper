# Changelog

## 2026-12-17 — Inicio de la documentación de migración

### Proyecto
- Creada la estructura inicial del repositorio para Ender 3 V2 con BIGTREETECH Manta E3EZ y CB1.
- Se adopta una organización por hardware, instalación, migración, configuración, periféricos, mantenimiento y recuperación.

### Migración Bookworm → Debian 13 Trixie
- Documentado el uso de la imagen oficial BIGTREETECH CB1 Debian 13 Klipper V3.1.0.
- Documentado el primer arranque, acceso SSH y detección de la Manta E3EZ por USB.
- Registrada la restauración de configuración Klipper y la conservación de los archivos nuevos de Moonraker.

### Estado técnico
- Klipper carga la configuración y comunica con la Manta STM32G0B1 y la MCU Linux del CB1.
- Crowsnest inicia ustreamer en `/dev/video0` a 640×480 y 15 FPS.
- Pruebas funcionales de movimiento, sonda, acelerómetro, cámara y impresión todavía pendientes.

### Seguridad
- Se mantiene la microSD original con Bookworm como medio de recuperación.
- No se flashea la Manta durante esta migración.
- No se incorpora el antiguo archivo Eddy residual ni se publican credenciales.

## 2026-12-17 — Inspección V4L2 de la cámara
- Instalado `v4l-utils` sin actualizar paquetes existentes ni retirar componentes.
- Registrados los formatos GRBG y YUYV y los modos anunciados por el dispositivo.
- Se mantiene Crowsnest a 15 FPS hasta validar la negociación real de ustreamer y la visualización desde Mainsail.

## 2026-12-17 — Identificación y formato actual de la cámara
- Registrado el controlador V4L2 `ov534` y la identificación `USB Camera-B4.09.24.1`.
- Confirmado formato activo YUYV 640×480.
- Aclarado que el valor 255 FPS de Streaming Parameters no se toma como tasa real de captura; se mantiene Crowsnest a 15 FPS hasta verificar el stream efectivo.

## 2026-12-17 — Primer script de diagnóstico
- Añadido `scripts/diagnose.sh`, herramienta de solo lectura para recoger el estado del CB1, servicios, repositorios, MCU y caché APT.
- Incluye simulación `apt-get -s upgrade`; no ejecuta actualizaciones ni modifica el sistema.
- Documentadas sus instrucciones de uso y límites de seguridad.
