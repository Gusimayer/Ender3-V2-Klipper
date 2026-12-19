# Estado actual del actualizador automático

**Revisión:** 20 de diciembre de 2026  
**Repositorio:** `Gusimayer/Ender3-V2-Klipper`  
**Rama:** `maintenance/update-system-v2`  
**Equipo objetivo:** Ender 3 V2 + BIGTREETECH Manta E3EZ (STM32G0B1) + CB1  
**Estado:** código endurecido y en validación CI; pendiente de validación controlada del flujo modificador en el hardware real.

> Este documento pertenece exclusivamente al proyecto de actualización de la Ender 3 V2. El proyecto de Sovol Zero se utiliza únicamente como referencia técnica cuando resulte útil; sus scripts no son el objetivo ni se copian como solución de este repositorio.

## 1. Alcance y comportamiento previsto

El objetivo es coordinar de forma conservadora:

1. Diagnóstico de plataforma, Klipper, MCU, estado de impresión y APT.
2. Backup verificado del CB1 antes de las operaciones modificadoras.
3. Actualización selectiva de paquetes Debian, sin tocar kernel, DTB, U-Boot ni `armbian-firmware`.
4. Compilación y preparación del firmware STM32G0B1 de la Manta para microSD.
5. Pausa obligatoria para el flasheo físico manual de la Manta.
6. Reanudación, verificación operativa y actualización transaccional del ejecutable MCU Linux del CB1.
7. Registro persistente de fase, verificación de resultados y recuperación ante fallos detectables.

Las actualizaciones del Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen siguen gestionándose desde Mainsail → Update Manager; no se duplican en este actualizador.

## 2. Estado actual del CB1

Último estado comunicado y comprobado después de corregir la restricción de planificación en tiempo real:

- Armbian 26.11.9, Debian 13 Trixie, ARM64.
- Kernel `7.0.2-vendor-sunxi64`.
- Device Tree: modelo `BigTreeTech CB1`, compatible `bigtreetech,cb1`.
- Klipper Host: `v0.14.0-17-g9ef7a5b0`.
- Moonraker: `v0.11.0-11-g73e8d797`.
- Manta E3EZ: firmware comunicado `v0.13.0-628-g373f200ca`.
- MCU Linux CB1: firmware comunicado `v0.13.0-636-g293e1e9d`.
- Servicios `klipper` y `klipper-mcu`: activos.
- Mainsail: `Klipper state: Ready`.

### Restricción de planificación en tiempo real

Se identificó que el kernel tenía `CONFIG_RT_GROUP_SCHED=y` y cgroups v2, y que el uso de `SCHED_FIFO` era rechazado con `EPERM`. En este CB1 se añadió a `/boot/armbianEnv.txt`:

```ini
extraargs=rt_group_sched=0
```

La copia anterior se conservó como `/boot/armbianEnv.txt.bak-rt-group-20261219-224303`. Se verificó que el parámetro aparece en `/proc/cmdline` y que una prueba con privilegios de root puede establecer `SCHED_FIFO` y restaurar `SCHED_OTHER`.

El actualizador no modifica el arranque ni el kernel. La nueva versión prueba la capacidad real de planificación a la prioridad que utiliza Klipper, restaura la política original y cancela antes de efectuar cambios si la prueba falla.

## 3. Backup del CB1

Backup completo de rutas seleccionadas, creado el 19 de diciembre de 2026:

- Archivo: `bigtreetech-cb1-full-backup-20261219-212257-60438.tar.gz`.
- SHA256: `64a6be948db3139f901f03551fcae56f5ac42bbc63be02fea9f7375be88b3844`.
- Tamaño aproximado: 128 MB.
- Verificaciones realizadas: `sha256sum -c`, `gzip -t`, manifiesto y rutas obligatorias.
- El usuario copió el archivo y su checksum a Windows y confirmó que el hash coincidía.

Este backup **no es una imagen completa de la microSD**, no contiene todos los paquetes `.deb` y no se ha probado una restauración bare-metal. Debe conservarse también fuera del CB1.

## 4. Componentes del repositorio

### `scripts/update_system.sh`

- `--check`: diagnóstico de solo lectura y simulación APT con la caché existente. No descarga índices, no instala paquetes, no compila y no modifica archivos.
- `--update`: coordinador de fases con estado persistente en `~/klipper-firmware/update-state/phase`.
- Se ejecuta como usuario normal; utiliza `sudo` únicamente en las operaciones privilegiadas.
- Antes del backup, APT o firmware, comprueba como root que `SCHED_FIFO` funciona a la prioridad de Klipper y restaura la política anterior.
- Vuelve a comprobar Klipper `READY`, MCU, servicios y estado de impresión después de APT y antes de cada compilación MCU; si la salud falla, conserva la fase y no prepara firmware.
- Excluye `linux-image-vendor-sunxi64`, `linux-dtb-vendor-sunxi64`, `linux-u-boot-bigtreetech-cb1-vendor` y `armbian-firmware`.
- Solo actualiza paquetes ya instalados, simula los cambios y cancela si APT propone eliminaciones o paquetes no autorizados.
- No reinicia automáticamente el CB1 ni flashea automáticamente la Manta.

Fases previstas:

```text
START
  → backup + comprobación RT + APT selectivo
  → APT_COMPLETED
  → build Manta + staging microSD
  → MANTA_WAITING_FOR_MANUAL_FLASH
  → confirmación manual y verificación operativa de Manta
  → MANTA_VERIFIED
  → build MCU Linux CB1 + instalación transaccional
  → COMPLETE
```

Si una transacción APT queda interrumpida en `APT_INSTALLING`, el script no reintenta automáticamente. Se requiere revisar el estado de paquetes antes de continuar.

### `scripts/firmware_manager.sh`

Gestiona perfiles y worktrees de compilación aislados para Manta y CB1. Compilar no instala ni flashea firmware.

### `scripts/prepare_manta_sd.sh`

Prepara el artefacto Manta con nombre `firmware.bin`, checksum y carpeta de staging. No escribe una tarjeta microSD ni realiza el flasheo físico.

### `scripts/install_cb1_mcu.sh`

Instalador transaccional del ejecutable Linux MCU del CB1:

- Requiere root; el orquestador lo invoca mediante `sudo`.
- Valida el ELF AArch64, dependencias y SHA256.
- Comprueba `SCHED_FIFO` a la prioridad de Klipper antes de detener servicios.
- Comprueba que Klipper esté `ready` y la impresión inactiva.
- Conserva el ejecutable anterior con nombre versionado y checksum.
- Sustituye el binario atómicamente.
- Reinicia MCU y Klipper, exige servicios activos, Moonraker `ready` e impresión inactiva.
- En errores detectables intenta restaurar el binario y recuperar los servicios; conserva el backup para intervención manual.

## 5. Perfiles y artefactos compilados en el CB1

Se configuraron y compilaron ambos perfiles desde el Klipper instalado en `~/klipper`, commit fuente `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247`.

### Manta STM32G0B1

- Perfil: `~/klipper-firmware/profiles/manta-stm32g0b1/.config`.
- SHA256 de configuración: `43b4967f2ed57c6123f5ef528ea74cc5e603acd8e5f1c3eae9b247c03bd0ab14`.
- Opciones revisadas: STM32G0B1, bootloader 8 KiB, cristal 8 MHz, USB PA11/PA12.
- Artefacto: `klipper-manta-stm32g0b1.bin`.
- SHA256: `5cc95b75ffc584c09dc526359ee57e1b30140b4573e708bab420aab16f5f4d4e`.

No se ha flasheado este artefacto en la Manta; el firmware que comunica actualmente sigue siendo el registrado en la sección 2.

### MCU Linux CB1

- Perfil: `~/klipper-firmware/profiles/cb1-linux/.config`.
- SHA256 de configuración: `90b68e5e57ad3d0b73e0baf6f4f913ffc44fa79a14e2a94cf3de59a8bd41af7c`.
- Opciones: Linux process, 50 MHz, VID/PID y número de serie configurados.
- Artefacto: `klipper-mcu-cb1`, ELF AArch64 dinámico.
- SHA256: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- Las bibliotecas requeridas se comprobaron con `ldd`; no se encontraron dependencias ausentes.

El binario original en producción se restauró tras una prueba anterior fallida cuando `SCHED_FIFO` estaba bloqueado. Su SHA256 es `9173c1385ca1c7e91e606646faec801a4f9c34dcb18ddcb902abdf83a8296e9a`. La instalación del nuevo artefacto mediante la versión actual del instalador aún no se ha validado en el hardware.

## 6. Correcciones de código recientes

- Corregido el uso de la raíz del sistema de archivos en el TAR del backup de producción.
- Corregida la invocación del instalador CB1: el coordinador eleva privilegios con `sudo`, sin exigir ejecutar todo el actualizador como root.
- Añadida la comprobación `SCHED_FIFO` al principio del ciclo, antes del backup, APT o firmware, y repetida por el instalador antes de tocar servicios.
- La prueba usa la prioridad máxima RT dividida por dos, igual que la lógica de Klipper, y restaura la política anterior.
- Añadida comprobación posterior de `print_stats.state`; no se declara éxito si la impresora no está inequívocamente inactiva.
- Ampliadas las pruebas de instalación, recuperación, ejecución privilegiada y rechazo temprano cuando no hay planificación RT.

## 7. Validación automatizada y estado de publicación

GitHub Actions ejecuta:

- Sintaxis Bash y ShellCheck.
- Pruebas seguras de CLI.
- Pruebas simuladas de instalación, rollback y fallo de `SCHED_FIFO`.
- Pruebas de staging de microSD Manta.
- Pruebas aisladas del gestor de firmware.
- Pruebas de fases, reanudación, idempotencia, APT y rechazo temprano del orquestador.
- Pruebas de backup, checksum y extracción desde fixtures.

Estas pruebas usan mocks/fixtures. No validan el flasheo físico, una instalación real del firmware MCU, una pérdida de alimentación ni una impresión real. GitHub Actions #126 (commit `f9ec5f84`) completó correctamente la suite completa, incluida la prueba que simula la pérdida de salud tras APT y verifica que no se prepara firmware. Las actualizaciones documentales posteriores #127 y #128 también pasaron; la comprobación documental #129 estaba en curso al redactar esta revisión.

**El flujo `--update` no se ha ejecutado en el CB1 operativo.** La última comprobación `--check` realizada antes de estas modificaciones no encontró paquetes APT elegibles; debe repetirse con la versión actual del repositorio. La validación en hardware del nuevo instalador y una impresión supervisada siguen pendientes. No declarar el actualizador listo para producción hasta que el CI de la revisión actual esté verde y se complete el protocolo de `VALIDACION-CONTROLADA.md`.

## 8. Próxima secuencia

1. En el CB1, revisar `git status --short --branch` dentro de `~/Ender3-V2-Klipper`. Si no hay cambios locales que deban conservarse, actualizar la rama con `git pull --ff-only`; nunca usar `reset --hard` ni `git clean`.
2. Ejecutar únicamente `bash scripts/update_system.sh --check` y revisar toda la salida.
3. Revisar `bash scripts/firmware_manager.sh --status`, perfiles, manifiestos y hashes.
4. Antes del primer `--update`, confirmar backup externo, estado Klipper `READY`, impresión inactiva y aceptación explícita de la ventana de mantenimiento: el flujo actualizará APT según la lista aprobada y después preparará un firmware nuevo para flasheo manual de la Manta.
5. Completar las fases de Manta y CB1 bajo supervisión, registrar los resultados reales y realizar las pruebas funcionales de la impresora.

No ejecutar `--update` como prueba de diagnóstico: es una operación modificadora y deliberadamente se detiene para intervención manual entre el flasheo de Manta y la instalación CB1.
