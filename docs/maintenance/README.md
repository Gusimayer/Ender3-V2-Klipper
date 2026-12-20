# Mantenimiento y actualizaciones

**Guía principal:** [Instalación y uso del actualizador](GUIA-USO-SCRIPTS.md). Explica la descarga del repositorio, los requisitos, el preflight, las confirmaciones, las fases APT/DFU/CB1, la recuperación y los límites.

**Estado real del ciclo de referencia:** [ESTADO-ACTUAL.md](ESTADO-ACTUAL.md).  
**Registro y lista de validación:** [VALIDACION-CONTROLADA.md](VALIDACION-CONTROLADA.md).

## Objetivo y alcance

Mantener la Ender 3 V2 con BIGTREETECH Manta E3EZ + CB1 mediante procesos reproducibles y comprobaciones explícitas. El actualizador coordinado está dirigido al equipo de referencia con Armbian/Debian 13 Trixie ARM64; no es genérico para otras placas.

El comando principal es:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh --update
~~~

Se ejecuta como usuario normal. **Es interactivo y supervisado**, no debe programarse mediante cron ni temporizadores. Conserva el estado entre ejecuciones y solicita confirmaciones para APT, flasheo DFU y sustitución del ejecutable MCU CB1.

## Componentes que actualiza / no actualiza

El coordinador cubre:
1. Backup privilegiado verificado.
2. Actualización APT selectiva para paquetes permitidos.
3. Compilación y flasheo USB DFU del MCU STM32G0B1 de la Manta.
4. Compilación e instalación transaccional del MCU Linux CB1.

No actualiza Klipper Host, Moonraker, Mainsail, Crowsnest ni KlipperScreen; esas aplicaciones continúan en Mainsail → Update Manager. Excluye kernel vendor, DTB, U-Boot y `armbian-firmware`; no ejecuta `full-upgrade` ni `dist-upgrade`. Tampoco reinicia el CB1.

## Preflight y comandos de solo lectura

~~~bash
bash scripts/update_system.sh --help
bash scripts/diagnose.sh
bash scripts/update_system.sh --check
bash scripts/firmware_manager.sh --status
~~~

`--check` comprueba plataforma, estado de servicios, Klipper READY, comunicación MCU, impresión inactiva, paquetes y simulación APT con caché local. No refresca índices, no instala, no compila ni flashea.

## Fases de `--update`

1. **START:** preflight, SCHED_FIFO, backup, `apt-get update`, simulación y posible confirmación `ACTUALIZAR APT`; compila y valida la Manta y guarda `MANTA_DFU_PENDING`.
2. **MANTA_DFU_PENDING:** pide `FLASH MANTA DFU`, detiene temporalmente Klipper, flashea por USB, espera reenumeración/READY y guarda `MANTA_VERIFIED`.
3. **MANTA_VERIFIED:** compila el ejecutable CB1, verifica SCHED_FIFO y binario, pide `INSTALAR CB1 MCU`, guarda el binario previo, instala y espera READY; al completar deja `COMPLETE`.

Se vuelve a ejecutar el mismo comando entre fases, tras revisar la salida y Mainsail. No se repite automáticamente una fase ya completada.

Si la fase queda en `MANTA_DFU_FLASHING`, no se debe repetir el flasheo. La opción `--recover-manta-dfu <log>` solo sirve cuando el log prueba descarga completa a `0x08002000` y Klipper ya volvió a READY; exige confirmación y solo reconcilia el estado. Si APT quedó en `APT_INSTALLING`, hay que revisar dpkg antes de actuar.

La fase persistente vive en `~/klipper-firmware/update-state/phase`. No se borra ni se edita manualmente. Cuando el estado es `COMPLETE`, la versión actual no ofrece un inicio público de nuevo ciclo recurrente: `--update` verifica salud y termina sin repetir. No forzar otra ejecución modificando el archivo.

## Backup

El orquestador invoca `scripts/backup_full.sh` mediante sudo. El resultado se guarda en `~/backups/ender3-v2/` con TAR.GZ, manifiesto y SHA256. Verifica gzip y la estructura del archivo. Puede contener credenciales y debe mantenerse privado.

No es una imagen de microSD, no conserva todos los paquetes .deb y no garantiza restauración bare-metal. Conserva una copia externa del archivo y su checksum.

## Límites de seguridad

- No ejecutar durante una impresión ni con trabajo pausado.
- No ejecutar el orquestador como root ni a través de una tarea programada.
- No ignorar los preflight ni las confirmaciones literales.
- No apagar ni reiniciar el CB1 durante DFU o instalación de MCU.
- No borrar el archivo de fase ni backups después de un error.
- No publicar informes o backups sin revisar secretos y datos de red.

Consulta la [guía paso a paso](GUIA-USO-SCRIPTS.md) antes de utilizar cualquier operación modificadora.
