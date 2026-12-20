# Mantenimiento y actualizaciones

**Guía paso a paso:** [Instalación y uso del actualizador](GUIA-USO-SCRIPTS.md).  
**Estado real y diseño del menú:** [ESTADO-ACTUAL.md](ESTADO-ACTUAL.md).  
**Registro de pruebas:** [VALIDACION-CONTROLADA.md](VALIDACION-CONTROLADA.md).

## Objetivo y alcance

Mantener la Ender 3 V2 con BIGTREETECH Manta E3EZ + CB1 mediante procesos reproducibles y comprobaciones explícitas. El equipo de referencia utiliza Armbian/Debian 13 Trixie ARM64.

El punto de entrada interactivo es:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

La opción 1 del menú actualiza APT de forma selectiva, Manta STM32G0B1 por USB DFU y MCU Linux CB1 en una sola sesión supervisada. Conserva confirmaciones y una pausa de verificación visual Mainsail. No es una tarea desatendida.

## Componentes gestionados

1. Backup privilegiado verificado.
2. Actualización selectiva de paquetes APT.
3. Compilación y flasheo USB DFU del MCU Manta.
4. Compilación e instalación transaccional del MCU Linux CB1.

Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen siguen en Mainsail → Update Manager. El actualizador excluye kernel, DTB, U-Boot y `armbian-firmware`; no ejecuta `full-upgrade` ni `dist-upgrade`. No reinicia el CB1.

## Comandos principales

~~~bash
# Menú interactivo
bash scripts/update_system.sh

# Preflight solo lectura
bash scripts/update_system.sh --check

# Ejecutar todas las fases pendientes en una sesión
bash scripts/update_system.sh --update-all

# Diagnóstico y perfiles
bash scripts/diagnose.sh
bash scripts/firmware_manager.sh --status
~~~

La opción `--update` sigue disponible para avanzar una fase por ejecución y como modo avanzado.

## Fases y reanudación

El estado se guarda en `~/klipper-firmware/update-state/phase`. No lo borres ni edites manualmente.

- `START`: backup, APT selectivo y compilación/preflight Manta.
- `MANTA_DFU_PENDING`: confirmación y flasheo Manta si el perfil/commit no está ya instalado.
- `MANTA_VERIFIED`: pausa para comprobar Mainsail y continuar con CB1.
- `COMPLETE`: ciclo completado. Una nueva opción 1 requiere `INICIAR NUEVO CICLO`.

Si el commit y perfil de Manta ya coinciden con el artefacto anterior y Klipper informa esa versión, se omite DFU. Si el SHA256 del ejecutable CB1 coincide, se omite la sustitución. Si el proceso encuentra `APT_INSTALLING` o `MANTA_DFU_FLASHING`, se detiene para revisión manual; nunca repite APT o DFU a ciegas.

## Backup y seguridad

El orquestador utiliza `scripts/backup_full.sh` mediante sudo. El resultado se guarda en `~/backups/ender3-v2/` con TAR.GZ, manifiesto y SHA256. Puede contener credenciales y debe mantenerse privado. No es una imagen completa de microSD ni demuestra recuperación bare-metal.

No ejecutar durante una impresión, no apagar el CB1 durante DFU/instalación, no ejecutar el orquestador como root y no programar el menú en cron/systemd timer.
