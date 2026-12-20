# Protocolo y registro de validación — Ender 3 V2 / CB1

**Equipo:** Ender 3 V2, BIGTREETECH Manta E3EZ (STM32G0B1), CB1 y Debian 13 Trixie ARM64.  
**Registro de ejecución de hardware:** 20 de diciembre de 2026.  
**Resultado del ciclo inicial:** completado; Klipper volvió a READY.

## 1. Reglas de seguridad

- Aplicar únicamente al equipo descrito; no utilizar en Sovol Zero u otras placas.
- No iniciar APT ni detener servicios durante una impresión activa o pausada.
- Mantener alimentación estable y supervisión presencial durante DFU e instalación MCU.
- Conservar backup y firmware/binario anterior fuera del CB1.
- No editar ni borrar `~/klipper-firmware/update-state/phase`.
- El CI usa mocks y fixtures; no sustituye pruebas físicas.
- El actualizador no reinicia automáticamente el CB1 ni es desatendido.

## 2. Ciclo inicial real — 20-12-2026

| Prueba/etapa | Resultado |
|---|---|
| CB1 / Trixie / ARM64 / Device Tree | Identificados |
| Servicios Klipper, klipper-mcu y Moonraker | Activos antes de la intervención |
| Estado de impresión | `standby` |
| Preflight SCHED_FIFO | Correcto; política original restaurada |
| Backup privilegiado | Creado; gzip/TAR verificados; SHA256 generado |
| APT | Índices refrescados; cero paquetes elegibles |
| Manta | Compilada con STM32G0B1, 8 KiB, 8 MHz, USB PA11/PA12 |
| DFU Manta | Descarga completada en `0x08002000`; reenumeración y READY comprobados |
| MCU Linux CB1 | ELF AArch64 compilado e instalado con hash coincidente |
| Verificación posterior | Klipper READY confirmado por Moonraker; CB1 no reiniciado |
| Estado persistente | `COMPLETE` |

### Backup

- Archivo: `~/backups/ender3-v2/bigtreetech-cb1-full-backup-20261220-122032-2264.tar.gz`.
- SHA256: `9a5f15b2137ed1406ee5ff85d063e24d1ab6e49fd2b7c3f718c99099ef6d0aca`.

Es un backup de rutas seleccionadas, no una imagen completa de microSD ni una restauración bare-metal probada.

### Artefactos

Manta:
- Commit fuente: `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247`.
- SHA256: `5cc95b75ffc584c09dc526359ee57e1b30140b4573e708bab420aab16f5f4d4e`.

CB1:
- Ruta: `~/klipper-firmware/artifacts/cb1/20261220-135311-17879-9ef7a5b0/klipper-mcu-cb1`.
- SHA256: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- Rollback: `/usr/local/bin/klipper_mcu.previous-20261220-135312-17963`.

## 3. Corrección del arranque retardado

En la primera tentativa de instalación CB1, el binario anterior se restauró porque Moonraker devolvió `startup` en una única consulta realizada demasiado pronto. Klipper pasó a READY unos segundos después.

El instalador se corrigió para consultar Moonraker periódicamente hasta 45 segundos. Una prueba simulada añadió varios estados `startup` antes de `ready`. La instalación posterior del CB1 terminó correctamente y el instalador confirmó READY.

## 4. Menú interactivo y ciclo completo

Se añadió entrada de menú al ejecutable principal:

~~~bash
bash scripts/update_system.sh
~~~

Opción 1: backup + Manta STM32G0B1 por USB DFU + MCU Linux CB1. En la revisión posterior se retiró APT del actualizador; el mantenimiento de paquetes queda fuera de este flujo. La opción `--update-all` utiliza la misma secuencia en una sola sesión, conservando confirmaciones y el punto de control Mainsail.

Pruebas automatizadas añadidas:
- El menú aparece al ejecutar sin argumentos y puede cerrarse desde la opción 5.
- El ciclo completo recorre APT, Manta DFU y CB1 en una sola sesión usando mocks.
- El ciclo nuevo desde `COMPLETE` requiere la confirmación `INICIAR NUEVO CICLO`.
- Cancelar el nuevo ciclo conserva `COMPLETE` y no inicia acciones.
- Las pruebas existentes de fallo/recuperación y reanudación se mantienen.

La omisión de firmware idéntico se realiza comparando commit/configuración/version Manta y SHA256 CB1. Esta lógica automatizada debe observarse durante los siguientes ciclos reales; el primer ciclo de hardware se realizó antes de incorporar el menú.

## 5. Verificación funcional pendiente

- [ ] Confirmar en Mainsail las versiones de ambas MCU después de la instalación.
- [ ] Servicios `klipper`, `klipper-mcu` y `moonraker` activos.
- [ ] Lecturas de temperaturas coherentes.
- [ ] BLTouch despliega, retrae y responde.
- [ ] Homing general G28 supervisado.
- [ ] Movimientos manuales X/Y/Z en distancias pequeñas y seguras.
- [ ] ADXL345 visible y operativo antes de calibración de resonancias.
- [ ] Cámara visible en Mainsail, si se utiliza.
- [ ] Impresión de prueba supervisada.
- [ ] Backup externo y checksum verificados.
- [ ] Prueba de extracción/restauración en un entorno separado, no en el CB1 operativo.

Registra fecha, versión observada, comando y resultado. Si una prueba falla, no continúes a movimientos o impresión.

## 6. Alcance de GitHub Actions

GitHub Actions comprueba sintaxis Bash, ShellCheck, smoke tests, transacción/rollback simulados, perfiles/compilación simulados, fases del orquestador y backups de fixture. No flashea hardware real, no prueba pérdida eléctrica ni restaura una microSD completa.

## 7. Límites operativos

- El menú es interactivo y supervisado, no apto para cron o temporizadores systemd.
- La opción 1 actualiza exclusivamente firmware de Manta y CB1 MCU; no ejecuta APT.
- La guía paso a paso está en `docs/maintenance/GUIA-USO-SCRIPTS.md` y se enlaza desde README y el menú.
- Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen se actualizan desde Mainsail Update Manager.
- Kernel, DTB, U-Boot y `armbian-firmware` permanecen excluidos.
- `COMPLETE` exige `INICIAR NUEVO CICLO` para una nueva revisión; no editar el estado a mano.
- Las fases `APT_INSTALLING` y `MANTA_DFU_FLASHING` bloquean el reintento automático y requieren revisión explícita.
