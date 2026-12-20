# Scripts de mantenimiento

Herramientas para Ender 3 V2 con BIGTREETECH Manta E3EZ (STM32G0B1) y CB1. Utiliza el repositorio completo clonado en `~/Ender3-V2-Klipper`.

## Guía paso a paso

Empieza por [la guía paso a paso](../docs/maintenance/GUIA-USO-SCRIPTS.md). Está escrita para seguir el procedimiento sin conocimientos previos de Linux.

## Actualizador con menú interactivo

Desde la raíz del repositorio:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

También puedes abrirlo con `--menu`.

### Opciones del menú

1. **Actualizar firmware:** backup + firmware Manta STM32G0B1 por USB DFU + ejecutable MCU Linux CB1.
2. **Comprobación:** preflight de solo lectura.
3. **Diagnóstico:** informe del sistema y servicios.
4. **Estado:** perfiles y artefactos compilados.
5. **Ayuda paso a paso.**
6. **Salir.**

La opción 1 avanza por todas las fases pendientes en una sola sesión. Conserva confirmaciones y un punto de revisión Mainsail antes de la MCU CB1. No requiere repetir manualmente el comando entre las fases.

### Opciones CLI

~~~bash
bash scripts/update_system.sh --help
bash scripts/update_system.sh --check
bash scripts/update_system.sh --update-all
bash scripts/update_system.sh --update
bash scripts/update_system.sh --recover-manta-dfu /ruta/al/log-dfu.log
~~~

- `--update-all`: ciclo completo supervisado.
- `--update`: avanza una fase por ejecución; modo manual/avanzado.
- `--recover-manta-dfu`: solo reconcilia una fase DFU cuando el log demuestra descarga completa y Klipper ya está READY.

Confirmaciones literales:
- `INICIAR NUEVO CICLO` al comenzar otro ciclo desde `COMPLETE`.
- `ACTUALIZAR APT`, solo si hay paquetes elegibles.
- `FLASH MANTA DFU`, si la Manta necesita ser reprogramada.
- `MANTA VERIFICADA`, después del control visual de Mainsail.
- `INSTALAR CB1 MCU`, si cambia el ejecutable instalado.
- `MANTA DFU RECUPERADO`, para reconciliación DFU.

El orquestador no ejecuta APT ni gestiona paquetes del sistema. Klipper Host, Moonraker, Mainsail, Crowsnest, KlipperScreen y fila System (si `enable_system_updates` está habilitado en Moonraker) se gestionan desde Mainsail → Update Manager. Revisa los paquetes antes de aplicar cambios y no actualices kernel, DTB, U-Boot o `armbian-firmware` sin un procedimiento validado para CB1. El script no reinicia el CB1. Es interactivo: no programar con cron ni temporizadores.

La fase persistente está en `~/klipper-firmware/update-state/phase`. No editarla ni borrarla manualmente. Si APT quedó en `APT_INSTALLING` o DFU en `MANTA_DFU_FLASHING`, el script se detiene para revisión/recuperación explícita.

## diagnose.sh

~~~bash
bash scripts/diagnose.sh
bash scripts/diagnose.sh --help
~~~

Diagnóstico de solo lectura; no necesita sudo ni ejecuta `apt update`. Revisa la salida y elimina datos privados antes de compartirla.

## backup_full.sh

~~~bash
sudo bash scripts/backup_full.sh
~~~

Backup privilegiado de rutas seleccionadas, binario MCU CB1 y configuración relevante de sistema/red/arranque. El orquestador lo invoca automáticamente al iniciar un ciclo desde START. Los archivos quedan en `~/backups/ender3-v2/`, con permisos privados, TAR.GZ, manifiesto y checksum. No es imagen completa de microSD ni backup bare-metal probado.

## firmware_manager.sh

~~~bash
bash scripts/firmware_manager.sh --status
bash scripts/firmware_manager.sh --configure manta
bash scripts/firmware_manager.sh --configure cb1
bash scripts/firmware_manager.sh --build manta
bash scripts/firmware_manager.sh --build cb1
~~~

Mantiene perfiles/worktrees independientes. Configurar y compilar no flashea ni instala. El flujo normal `update_system.sh` gestiona estas tareas; no invoques compilaciones manuales para saltarte fases.

## Herramientas de firmware auxiliares

- `flash_manta_dfu.sh`: preflight y flasheo USB DFU Manta; el orquestador lo invoca.
- `install_cb1_mcu.sh`: instalación transaccional del ejecutable Linux MCU; el orquestador lo invoca mediante sudo.
- `prepare_manta_sd.sh`: staging alternativo/manual microSD, fuera del flujo DFU actual.
- `backup.sh`: backup de usuario de árboles y datos; el orquestador utiliza `backup_full.sh`.

No ejecutes los flasher/installer auxiliares directamente para saltarte controles.
