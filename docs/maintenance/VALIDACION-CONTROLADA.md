# Protocolo y registro de validación — Ender 3 V2 / CB1

**Equipo:** Ender 3 V2, BIGTREETECH Manta E3EZ (STM32G0B1), CB1 y Debian 13 Trixie ARM64.  
**Registro de ejecución:** 20 de diciembre de 2026.  
**Resultado del ciclo de mantenimiento:** completado; Klipper volvió a READY.

Este documento diferencia la ejecución real en el hardware de referencia de las pruebas automatizadas de GitHub Actions y de las comprobaciones funcionales que todavía deben realizarse.

## 1. Condiciones de seguridad

- Ejecutar solo en el equipo descrito; no aplicar a la Sovol Zero ni a otra placa.
- No iniciar APT ni detener servicios mientras haya impresión activa o pausada.
- Mantener alimentación estable y supervisión presencial durante DFU e instalación MCU.
- Conservar backup y firmware/binario anterior fuera del CB1.
- No borrar ni editar manualmente `~/klipper-firmware/update-state/phase`.
- No confundir CI simulado con una prueba de hardware.
- El actualizador no reinicia automáticamente el CB1.

## 2. Registro de la ejecución real del 20-12-2026

| Prueba/etapa | Resultado |
|---|---|
| CB1 / Trixie / ARM64 / Device Tree | Identificados correctamente |
| Klipper, klipper-mcu, Moonraker | Activos antes de la intervención |
| Estado de impresión | `standby` |
| Preflight SCHED_FIFO | Correcto; política original restaurada |
| Backup privilegiado | Creado; gzip/TAR verificados; SHA256 generado |
| APT | Índices refrescados; cero paquetes elegibles en el ciclo registrado |
| Manta | Compilada con STM32G0B1, 8 KiB, 8 MHz, USB PA11/PA12 |
| DFU Manta | Descarga completada a `0x08002000`; reenumeración y Klipper READY comprobados |
| MCU Linux CB1 | ELF AArch64 compilado e instalado con hash coincidente |
| Verificación posterior | Klipper READY confirmado por Moonraker; no se reinició el CB1 |
| Fase persistente | `COMPLETE` |

### Backup creado

- Archivo: `~/backups/ender3-v2/bigtreetech-cb1-full-backup-20261220-122032-2264.tar.gz`.
- SHA256: `9a5f15b2137ed1406ee5ff85d063e24d1ab6e49fd2b7c3f718c99099ef6d0aca`.

Es un backup de rutas seleccionadas, no una imagen completa de microSD ni una restauración bare-metal probada.

### Artefacto Manta

- Fuente Klipper: `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247`.
- Artefacto SHA256: `5cc95b75ffc584c09dc526359ee57e1b30140b4573e708bab420aab16f5f4d4e`.
- DFU: 47 384 bytes; log indicó `Download done.` y `File downloaded successfully`. La comunicación regresó después del flasheo.

### Artefacto CB1

- Ruta: `~/klipper-firmware/artifacts/cb1/20261220-135311-17879-9ef7a5b0/klipper-mcu-cb1`.
- SHA256: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- Backup de rollback: `/usr/local/bin/klipper_mcu.previous-20261220-135312-17963`.
- El instalador informó `Klipper READY confirmado` e `INSTALACIÓN CB1 COMPLETADA`.

La comprobación visual en Mainsail de la versión CB1 posterior a esta instalación debe anotarse al realizarla. El retorno a READY confirma comunicación, pero no es por sí solo una lectura criptográfica del firmware.

## 3. Problema detectado y corrección

En la primera tentativa de instalación CB1, el ejecutable anterior se restauró porque el instalador consultó Moonraker una sola vez, tres segundos después del arranque, y obtuvo `startup`. Klipper pasó a READY unos segundos después; los servicios y la comunicación terminaron recuperándose.

Se corrigió el instalador para consultar repetidamente Moonraker durante un máximo de 45 segundos y confirmar READY antes de declarar éxito o completar la recuperación. Se añadió una prueba simulada que entrega varios estados `startup` antes de `ready`.

El intento inicial no se contabiliza como instalación completada; el intento posterior del 20-12-2026 sí terminó con éxito.

## 4. Lista funcional posterior a la actualización

Realizar con la impresora en reposo y de forma supervisada. No asumir que el éxito del instalador sustituye estas verificaciones.

- [ ] Mainsail muestra Klipper Host `v0.14.0-17-g9ef7a5b0`.
- [ ] Mainsail muestra la Manta STM32G0B1 con la versión esperada del firmware.
- [ ] Mainsail muestra la MCU Linux CB1 con la versión esperada del firmware.
- [ ] Servicios `klipper`, `klipper-mcu` y `moonraker` activos.
- [ ] Lecturas de temperaturas coherentes.
- [ ] BLTouch despliega, retrae y responde correctamente.
- [ ] Homing general G28 supervisado.
- [ ] Movimientos manuales X/Y/Z en distancias pequeñas y seguras.
- [ ] ADXL345 visible y operativo antes de cualquier calibración de resonancias.
- [ ] Cámara visible en Mainsail, si se utiliza.
- [ ] Impresión de prueba supervisada; revisar primera capa, calentamiento y finalización.
- [ ] Backup copiado fuera del CB1 y checksum verificado.
- [ ] Prueba de extracción/restauración realizada en un entorno separado, no sobre el CB1 operativo.

Registra fecha, versión observada, comando de prueba y resultado. Si una prueba falla, no continúes con movimientos o impresión hasta diagnosticarla.

## 5. CI y alcance de pruebas automáticas

La ejecución de GitHub Actions del commit de código `00d32fa` terminó correctamente. La suite contiene:

- Sintaxis Bash y ShellCheck.
- Smoke tests de la CLI.
- Pruebas simuladas de instalación, rollback, servicios y SCHED_FIFO.
- Pruebas de staging de la alternativa microSD.
- Pruebas aisladas del gestor de firmware.
- Pruebas de fases y reanudación del orquestador.
- Pruebas de creación, checksum, estructura y extracción de backups con fixtures.

Los tests usan mocks y fixtures: no flashean una Manta real, no sustituyen el binario real del CB1 y no prueban una pérdida de alimentación, recuperación bare-metal ni una impresión física.

## 6. Próximas mejoras del actualizador

La versión actual completó el ciclo inicial y deja la fase `COMPLETE`. No dispone aún de un comando público seguro para abrir un nuevo ciclo recurrente. Antes de usarla como herramienta periódica se debe implementar y probar una gestión de ciclos que compare commit/versión de Klipper, artefactos y MCU actualmente instaladas, y evite reflashear firmware idéntico.

Para la guía operativa y la secuencia actual de comandos, consulta [GUIA-USO-SCRIPTS.md](GUIA-USO-SCRIPTS.md).
