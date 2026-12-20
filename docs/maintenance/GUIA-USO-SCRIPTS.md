# Instalación y uso del actualizador de Ender 3 V2 / CB1

**Equipo compatible:** Creality Ender 3 V2 con BIGTREETECH Manta E3EZ (STM32G0B1), BIGTREETECH CB1, Armbian/Debian 13 Trixie y arquitectura ARM64.

**Rama documentada:** `maintenance/update-system-v2`.

> **Actualizador interactivo y supervisado.** Al ejecutar el script sin argumentos aparece un menú. La opción 1 coordina APT, firmware STM32 de la Manta y MCU Linux del CB1 en una sola sesión. Se mantienen confirmaciones escritas y una pausa para inspeccionar Mainsail; no es una tarea desatendida ni debe programarse con cron o temporizadores systemd.

Esta guía describe el comportamiento de esta rama. No utilices estos scripts en una Sovol Zero, Raspberry Pi, otra placa o una instalación distinta sin adaptar y validar los perfiles y comprobaciones.

## 1. Qué hace el actualizador

El punto de entrada es `scripts/update_system.sh`. El menú ofrece:

| Opción | Acción |
|---|---|
| 1 | Actualizar todo: APT selectivo + Manta STM32G0B1 + MCU Linux CB1 |
| 2 | Comprobación del sistema, de solo lectura |
| 3 | Diagnóstico detallado |
| 4 | Estado de perfiles y artefactos de firmware |
| 5 | Salir |

La opción 1 automatiza el ciclo completo y realiza ambas operaciones de firmware por software:

1. Identifica el CB1 y comprueba sistema operativo, arquitectura, espacio, servicios, Klipper `READY`, comunicación con las MCU y estado de impresión.
2. Comprueba que el kernel permite `SCHED_FIFO` a la prioridad que necesita Klipper y restaura la política original.
3. Crea y verifica un backup privilegiado.
4. Refresca índices APT, simula las actualizaciones y solicita confirmación antes de instalar paquetes elegibles.
5. Compila el firmware STM32G0B1 en un worktree aislado.
6. Programa la Manta mediante USB DFU. No requiere copiar un `firmware.bin` a una microSD ni pulsar BOOT/RESET.
7. Espera la reenumeración de la Manta y Klipper `READY`; se detiene para que revises Mainsail.
8. Compila el ejecutable Linux MCU del CB1 y, si su SHA256 difiere del instalado, lo sustituye transaccionalmente.
9. Comprueba que Klipper vuelve a `READY`, conserva el binario anterior y guarda la fase `COMPLETE`.

No hay que volver a ejecutar el comando entre fases durante el flujo normal de la opción 1. Si una comprobación falla o se cancela una confirmación, el estado persistente permite retomar la fase pendiente desde el menú.

### Qué significa «Actualizar todo»

En este repositorio significa actualizar los paquetes APT permitidos y mantener los dos firmware MCU alineados con el commit/configuración de Klipper del host. **No actualiza Klipper Host, Moonraker, Mainsail, Crowsnest ni KlipperScreen**; estos componentes continúan gestionándose desde **Mainsail → Update Manager**.

Tampoco actualiza kernel, DTB, U-Boot ni `armbian-firmware`, no ejecuta `full-upgrade`/ `dist-upgrade` y no reinicia automáticamente el CB1.

## 2. Requisitos previos

- Ender 3 V2 con Manta E3EZ STM32G0B1 y CB1.
- Armbian/Debian 13 Trixie, arquitectura ARM64.
- Cuenta normal de usuario con acceso SSH y permiso para utilizar `sudo`. En el equipo de referencia, el usuario es `biqu`.
- Repositorio Klipper operativo en `~/klipper`, Git funcional y árbol de trabajo limpio. El gestor usa ese commit como fuente de compilación.
- Servicios `klipper`, `klipper-mcu` y `moonraker` activos.
- Moonraker operativo y Klipper en `READY`.
- Ambas MCU conectadas y la impresora inactiva: `standby`, `complete` o `cancelled`. Una impresión pausada tampoco es segura.
- Manta detectada mediante un enlace serie STM32G0B1 en `/dev/serial/by-id/`.
- Herramientas utilizadas por los scripts: Bash, Git, Make, APT/dpkg, systemd, curl, Python 3, sudo, find, timeout, sha256sum, tar y gzip. Para USB DFU se necesita `dfu-util`, disponible mediante sudo.
- Al menos 1 GiB libre en la raíz y en el destino de backup.
- Red disponible para refrescar índices APT.
- Alimentación estable durante toda la operación. No apagues el CB1 ni desconectes la Manta durante el flasheo o la instalación.

### Planificación en tiempo real (SCHED_FIFO)

El kernel debe permitir que un proceso privilegiado utilice `SCHED_FIFO` a la prioridad de Klipper. El actualizador lo comprueba antes del backup/APT y el instalador CB1 lo vuelve a comprobar antes de detener servicios. La prueba restaura la política original.

En el CB1 de referencia se resolvió el rechazo `EPERM` con `rt_group_sched=0` en `/boot/armbianEnv.txt`. El actualizador no cambia el kernel ni modifica parámetros de arranque. Si falla el preflight SCHED_FIFO, detente y revisa el sistema; no saltes la comprobación.

## 3. Descargar e instalar desde GitHub

Conéctate por SSH al CB1 como usuario normal y clona el repositorio completo:

~~~bash
git clone --branch maintenance/update-system-v2 --single-branch https://github.com/Gusimayer/Ender3-V2-Klipper.git ~/Ender3-V2-Klipper
cd ~/Ender3-V2-Klipper
~~~

No descargues solo `update_system.sh`: necesita los demás scripts auxiliares y rutas relativas.

### Si ya existe el repositorio

No vuelvas a clonarlo encima. Revisa primero si tienes cambios locales:

~~~bash
cd ~/Ender3-V2-Klipper
git status --short --branch
~~~

Si hay cambios locales, consérvalos y revísalos antes de actualizar. Si el árbol está limpio:

~~~bash
git pull --ff-only origin maintenance/update-system-v2
git log -1 --oneline
~~~

Si Git informa de conflictos, divergencia o cambios locales, detente. No utilices `git reset --hard` ni `git clean` para resolverlos a ciegas.

### Comprobar los archivos

~~~bash
cd ~/Ender3-V2-Klipper
test -f scripts/update_system.sh && echo "Actualizador: OK"
test -f scripts/backup_full.sh && echo "Backup: OK"
test -f scripts/firmware_manager.sh && echo "Gestor de firmware: OK"
test -f scripts/flash_manta_dfu.sh && echo "Flasher Manta: OK"
test -f scripts/install_cb1_mcu.sh && echo "Instalador CB1: OK"
bash -n scripts/update_system.sh
~~~

No es obligatorio marcar los archivos como ejecutables porque todos los ejemplos utilizan `bash`.

## 4. Abrir el menú

Desde la raíz del repositorio:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

También puedes abrirlo explícitamente:

~~~bash
bash scripts/update_system.sh --menu
~~~

Aparecerá un menú similar a este:

~~~text
========================================================
 Ender 3 V2 — Actualizador de mantenimiento
 BIGTREETECH Manta E3EZ (STM32G0B1) + CB1
========================================================
 1) ACTUALIZAR TODO — APT + Manta STM32 + MCU Linux CB1
 2) Comprobación del sistema (solo lectura)
 3) Diagnóstico detallado
 4) Estado de perfiles y artefactos de firmware
 5) Salir
~~~

### Opción 2 — Comprobación del sistema

Equivale a:

~~~bash
bash scripts/update_system.sh --check
~~~

Comprueba identificación del CB1, Trixie/ARM64, servicios, Klipper `READY`, estado de impresión, espacio, auditoría dpkg y simulación APT con la caché local. No ejecuta `apt-get update`, no instala paquetes, no compila y no flashea firmware.

### Opción 3 — Diagnóstico detallado

Genera un informe de solo lectura con sistema, kernel, memoria, almacenamiento, repositorios, servicios, dispositivos serie y simulación APT local.

~~~bash
bash scripts/diagnose.sh
~~~

Revisa y elimina datos privados antes de compartir el informe.

### Opción 4 — Perfiles y artefactos

Muestra el estado de los perfiles aislados y los últimos artefactos de firmware:

~~~bash
bash scripts/firmware_manager.sh --status
~~~

### Opción 1 — Actualizar todo

Antes de empezar, comprueba Mainsail `Ready`, impresora en reposo, alimentación estable y backup externo disponible. Selecciona `1` en el menú.

El actualizador avanza secuencialmente por todas las fases pendientes en esa misma sesión. No es necesario cerrar el script y volverlo a lanzar entre Manta y CB1. Sí se detiene para confirmaciones y para la comprobación visual de Mainsail.

## 5. Secuencia detallada de «Actualizar todo»

### Fase A — Identificación, backup y APT

1. Comprueba que el hardware es el CB1 previsto mediante identidad del sistema o Device Tree, que Debian es Trixie y que la arquitectura es ARM64.
2. Comprueba servicios, comunicación MCU, Klipper `READY`, estado de impresión y espacio.
3. Comprueba SCHED_FIFO con privilegios y restaura la política original.
4. Ejecuta `scripts/backup_full.sh` mediante sudo. Guarda TAR.GZ, manifiesto y SHA256 en `~/backups/ender3-v2/`; verifica gzip y la estructura TAR.
5. Ejecuta `apt-get update`.
6. Simula las actualizaciones y presenta los paquetes candidatos. Solo permite actualizar paquetes ya instalados mediante `--only-upgrade`.
7. Si hay paquetes elegibles, revisa la lista y escribe exactamente:

   ~~~text
   ACTUALIZAR APT
   ~~~

   Si cancelas, no se instalarán esos paquetes. Si no hay paquetes elegibles, APT se omite.
8. Excluye expresamente:
   - `linux-image-vendor-sunxi64`
   - `linux-dtb-vendor-sunxi64`
   - `linux-u-boot-bigtreetech-cb1-vendor`
   - `armbian-firmware`
9. Comprueba que dpkg no quedó con operaciones pendientes y vuelve a comprobar la salud de Klipper.

No ejecuta `full-upgrade`, `dist-upgrade` ni elimina paquetes de forma automática.

### Fase B — Compilar y actualizar Manta STM32G0B1

1. Conserva el perfil validado o lo configura si falta.
2. Compila en un worktree aislado, separado del `~/klipper/.config` y `~/klipper/out` activos.
3. Valida MCU STM32G0B1, bootloader de 8 KiB, cristal de 8 MHz, USB PA11/PA12, commit fuente, configuración y SHA256.
4. Comprueba el dispositivo serie y que `dfu-util` funciona mediante sudo.
5. Si el firmware cargado ya corresponde al mismo commit y al mismo perfil que el artefacto anterior validado, omite el flasheo para no reescribir firmware idéntico.
6. Si necesita actualizarse, solicita escribir exactamente:

   ~~~text
   FLASH MANTA DFU
   ~~~

7. Detiene temporalmente Klipper, solicita el bootloader por USB y ejecuta el flasheo DFU con el artefacto verificado. No requiere microSD ni pulsar botones.
8. Inicia Klipper y espera la reenumeración de la Manta, Moonraker `READY` y estado de impresión inactivo.

El log se conserva en `~/klipper-firmware/update-logs/`. Puede aparecer `Error during download get_status` después de `File downloaded successfully`; solo se tolera esa combinación concreta y, aun así, se exige la reconexión de la Manta y Klipper `READY`.

### Punto de control — Revisar Mainsail

Antes de sustituir el ejecutable Linux del CB1, el menú se detiene y solicita:

~~~text
MANTA VERIFICADA
~~~

Abre Mainsail y confirma que la impresora está en `Ready` y que la Manta aparece conectada. Escribe la frase exactamente para continuar. Si no la introduces, el proceso queda pausado en `MANTA_VERIFIED`; no pierde la fase alcanzada.

### Fase C — Actualizar MCU Linux del CB1

1. Comprueba de nuevo que los servicios están activos, Klipper está `READY` y la impresión sigue inactiva.
2. Conserva el perfil Linux del CB1 o lo configura si falta.
3. Compila el ejecutable Linux MCU en el worktree aislado.
4. Valida ELF ARM64/AArch64, bibliotecas dinámicas y SHA256.
5. Compara el SHA256 del artefacto nuevo con `/usr/local/bin/klipper_mcu`. Si son idénticos, omite la sustitución y evita reiniciar servicios innecesariamente.
6. Si el binario es distinto, repite el preflight SCHED_FIFO y solicita escribir exactamente:

   ~~~text
   INSTALAR CB1 MCU
   ~~~

7. Detiene temporalmente `klipper` y `klipper-mcu`, conserva el binario anterior como `/usr/local/bin/klipper_mcu.previous-FECHA-PID` y sustituye el ejecutable mediante una operación atómica.
8. Arranca `klipper-mcu` y Klipper. Espera hasta 45 segundos, consultando Moonraker periódicamente, a que Klipper alcance `READY`.
9. Verifica estado de impresión inactivo y guarda la fase `COMPLETE`.

El CB1 no se reinicia automáticamente. Conserva el archivo de rollback; no lo borres hasta completar las pruebas funcionales posteriores.

## 6. Repetir el mantenimiento en futuras actualizaciones

Al terminar correctamente, la fase queda en `COMPLETE`. Cuando quieras iniciar otro ciclo desde el menú, selecciona de nuevo la opción 1. El script comprobará la salud y solicitará escribir exactamente:

~~~text
INICIAR NUEVO CICLO
~~~

Entonces actualizará índices APT y volverá a evaluar los componentes. No vuelve a flashear automáticamente firmware idéntico:

- Manta: compara commit, hash de configuración del artefacto anterior y versión comunicada por la MCU en el registro actual de Klipper.
- CB1: compara SHA256 del ejecutable nuevo con el binario instalado.

Si el commit o el perfil cambió, la Manta se programa. Si el ejecutable CB1 cambió, se instala. Si no hay cambios de firmware, esas operaciones se omiten.

Para actualizar primero Klipper Host, Moonraker, Mainsail u otros componentes de aplicación, utiliza **Mainsail → Update Manager** y después ejecuta el menú para alinear los MCU con el repositorio `~/klipper` actualizado. El gestor de firmware exige que ese repositorio esté limpio; si hay cambios locales no revisados, detiene el proceso.

## 7. Recuperación ante interrupciones

El estado persistente está en:

~~~text
~/klipper-firmware/update-state/phase
~~~

No lo borres ni edites manualmente.

### Fase `APT_INSTALLING`

Una operación APT fue interrumpida. El script no la reintenta automáticamente. Revisa primero:

~~~bash
sudo dpkg --audit
sudo apt-get -s upgrade
~~~

No continúes hasta aclarar el estado de dpkg.

### Fase `MANTA_DFU_FLASHING`

Un flasheo DFU quedó sin verificar. No selecciones de nuevo la actualización para repetirlo a ciegas. Solo cuando el log de esa operación demuestre descarga completa en `0x08002000`, incluya `Download done.` y `File downloaded successfully`, y Klipper haya vuelto a `READY`, se puede reconciliar el estado:

~~~bash
bash scripts/update_system.sh --recover-manta-dfu /home/biqu/klipper-firmware/update-logs/manta-dfu-FECHA-PID.log
~~~

Sustituye el nombre por la ruta real del log. La recuperación exige confirmación `MANTA DFU RECUPERADO`, comprueba salud y evidencia, y solo actualiza la fase a `MANTA_VERIFIED`. Nunca vuelve a escribir firmware.

### Fallo al instalar el CB1

El instalador intenta restaurar el binario anterior desde el backup verificado y reiniciar los servicios. Si no consigue que Klipper vuelva a `READY`, informa un estado crítico. Conserva la ruta de rollback y la salida completa para revisión.

La recuperación cubre errores detectables y señales atendidas por el script. No garantiza protección frente a pérdida eléctrica, SIGKILL, fallo del almacenamiento o avería física.

### Reglas generales

- No ejecutar mantenimiento durante una impresión ni con trabajo pausado.
- No apagar ni reiniciar el CB1 durante DFU o instalación.
- No ejecutar el orquestador completo como root.
- No ejecutar manualmente los flasher/installer para saltarse fases.
- No borrar backups o archivos de fase después de un error.
- Ante un fallo no contemplado, detente y conserva la salida completa y los logs.

## 8. Backups

El backup automatizado queda en:

~~~text
~/backups/ender3-v2/
~~~

Se genera un TAR.GZ, un manifiesto y un archivo `.sha256`. Para verificarlo posteriormente:

~~~bash
cd ~/backups/ender3-v2
sha256sum -c NOMBRE-DEL-BACKUP.tar.gz.sha256
~~~

Copia el TAR.GZ y su checksum fuera del CB1.

El backup incluye rutas seleccionadas: datos y configuración de la impresora, repositorios presentes, ejecutable MCU CB1, unidades systemd y configuración de sistema/red/arranque existente. **No es una imagen completa de la microSD**, no contiene todos los paquetes .deb y no garantiza una restauración bare-metal. Puede contener credenciales, tokens y datos privados; no lo publiques ni lo adjuntes a incidencias públicas.

También se puede crear manualmente:

~~~bash
sudo bash scripts/backup_full.sh
~~~

## 9. Opciones de línea de comandos

| Comando | Efecto |
|---|---|
| `bash scripts/update_system.sh` | Abre el menú interactivo |
| `bash scripts/update_system.sh --menu` | Abre el menú explícitamente |
| `bash scripts/update_system.sh --check` | Preflight de solo lectura |
| `bash scripts/update_system.sh --update-all` | Ejecuta todas las fases pendientes en una sesión supervisada |
| `bash scripts/update_system.sh --update` | Avanza una sola fase; modo de reanudación manual |
| `bash scripts/update_system.sh --recover-manta-dfu <log>` | Reconciliación segura de fase DFU con evidencia |

No utilices `--update-all` como tarea programada. Conserva las confirmaciones y la supervisión presencial.

## 10. Estado de fases

| Fase | Significado |
|---|---|
| `START` | No hay un ciclo iniciado |
| `APT_INSTALLING` | APT comenzó una transacción; requiere revisión si fue interrumpida |
| `APT_COMPLETED` | APT terminó; falta preparar la Manta |
| `MANTA_DFU_PENDING` | Firmware Manta compilado y validado; espera DFU o comprobación de firmware idéntico |
| `MANTA_DFU_FLASHING` | DFU iniciado; requiere verificación/recuperación explícita si se interrumpe |
| `MANTA_VERIFIED` | Manta confirmada; queda instalar/verificar MCU CB1 |
| `COMPLETE` | Ciclo terminado; una nueva opción 1 requiere `INICIAR NUEVO CICLO` |

## 11. Alcance de las pruebas

GitHub Actions comprueba sintaxis Bash, ShellCheck, CLI, transacciones/rollback simulados, fases del orquestador, compilación aislada con dependencias simuladas y estructura/extracción de backups. Estas pruebas no sustituyen la comprobación física de la impresora.

El ciclo inicial se ejecutó en el CB1 de referencia el 20 de diciembre de 2026: backup verificado, APT sin paquetes elegibles, Manta por USB DFU y MCU Linux CB1 instalado, con Klipper `READY` y sin reiniciar el CB1. La nueva modalidad de menú y recorrido completo en una sesión está cubierta por pruebas automatizadas; su uso repetido debe seguirse observando en el equipo.

## 12. Documentos relacionados

- [Estado actual del actualizador](ESTADO-ACTUAL.md).
- [Protocolo y registro de validación](VALIDACION-CONTROLADA.md).
- [Diseño inicial de la versión 2](update-system-v2-design.md).
- [README de scripts](../../scripts/README.md).
