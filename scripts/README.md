# Scripts de mantenimiento

Herramientas para la Ender 3 V2 con BIGTREETECH Manta E3EZ (STM32G0B1) y CB1. El conjunto completo se utiliza desde la raíz del repositorio clonado en `~/Ender3-V2-Klipper`.

## Guía paso a paso

Lee primero [docs/maintenance/GUIA-USO-SCRIPTS.md](../docs/maintenance/GUIA-USO-SCRIPTS.md). Incluye descarga, instalación, requisitos, comandos, confirmaciones, fases, recuperación y límites de seguridad.

## Actualizador coordinado: update_system.sh

~~~bash
# Ayuda
bash scripts/update_system.sh --help

# Preflight de solo lectura (no refresca APT)
bash scripts/update_system.sh --check

# Ejecutar o reanudar la fase pendiente
bash scripts/update_system.sh --update

# Recuperar únicamente el estado DFU, si el log demuestra descarga completa
bash scripts/update_system.sh --recover-manta-dfu /ruta/al/log-dfu.log
~~~

El orquestador debe ejecutarse como usuario normal, no con sudo delante de todo el comando. Utiliza sudo para las acciones privilegiadas. La actualización completa puede requerir varias ejecuciones del mismo `--update`:

1. Backup y APT selectivo; compilación/preflight de la Manta.
2. Confirmación y flasheo Manta por USB DFU.
3. Verificación CB1 y sustitución transaccional del ejecutable Linux MCU.

Confirmaciones literales:
- `ACTUALIZAR APT`, solo si hay paquetes elegibles.
- `FLASH MANTA DFU`.
- `INSTALAR CB1 MCU`.

El script comprueba la identidad CB1, Trixie/ARM64, servicios, Klipper READY, estado de impresión, disponibilidad SCHED_FIFO, hashes y estado de MCU. Excluye kernel, DTB, U-Boot y `armbian-firmware`. No realiza `full-upgrade`, no actualiza Klipper Host/Moonraker/Mainsail/Crowsnest/KlipperScreen y no reinicia el CB1.

El estado persistente se guarda bajo `~/klipper-firmware/update-state/phase`. Nunca lo borres o edites para forzar una fase. En `COMPLETE`, esta versión no repite el ciclo y no ofrece aún un comando de nuevo ciclo recurrente. No está diseñada para cron ni para ejecución desatendida.

## diagnose.sh

Genera un informe de solo lectura sobre sistema, almacenamiento, memoria, versiones/repositorios, servicios, dispositivos serie y simulación APT local.

~~~bash
bash scripts/diagnose.sh
bash scripts/diagnose.sh --help
~~~

No requiere sudo ni ejecuta `apt update`. Revisa la salida y elimina datos privados antes de compartirla.

## backup_full.sh

Backup privilegiado de rutas seleccionadas, binario MCU CB1 y configuración relevante de sistema/red/arranque.

~~~bash
sudo bash scripts/backup_full.sh
~~~

El orquestador lo ejecuta automáticamente al iniciar su fase APT. Los archivos quedan en `~/backups/ender3-v2/`, con permisos privados, TAR.GZ, manifiesto y checksum. No es imagen completa de microSD ni backup bare-metal probado.

## firmware_manager.sh

Mantiene perfiles y worktrees de compilación separados de `~/klipper`.

~~~bash
bash scripts/firmware_manager.sh --status
bash scripts/firmware_manager.sh --configure manta
bash scripts/firmware_manager.sh --configure cb1
bash scripts/firmware_manager.sh --build manta
bash scripts/firmware_manager.sh --build cb1
~~~

Configurar y compilar no flashea ni instala. Los perfiles deben comprobarse contra el hardware y el commit fuente debe estar limpio y coincidir con el worktree. El flujo normal `update_system.sh --update` gestiona estas tareas y no requiere invocar manualmente los builds para saltarse fases.

## Herramientas de firmware auxiliares

- `flash_manta_dfu.sh`: preflight y flasheo USB DFU de la Manta. El flujo normal lo invoca el orquestador.
- `install_cb1_mcu.sh`: instalador transaccional del ejecutable Linux MCU; el flujo normal lo invoca mediante sudo.
- `prepare_manta_sd.sh`: utilidad de staging para el método microSD alternativo/manual; no forma parte del flujo DFU actual.
- `backup.sh`: backup de usuario de árboles y datos; el orquestador usa el backup privilegiado `backup_full.sh`.

No ejecutes los flasher/installer auxiliares directamente para saltarte comprobaciones del orquestador. Consulta la guía completa antes de cualquier operación modificadora.
