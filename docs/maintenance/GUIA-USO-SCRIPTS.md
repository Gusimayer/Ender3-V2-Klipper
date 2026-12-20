# Instalación y uso del actualizador de Ender 3 V2 / CB1

**Equipo compatible:** Creality Ender 3 V2 con BIGTREETECH Manta E3EZ (STM32G0B1), BIGTREETECH CB1, Armbian/Debian 13 Trixie y arquitectura ARM64.

**Rama documentada:** `maintenance/update-system-v2`.

> **Importante: actualizador interactivo, no desatendido.** El flujo automatiza comprobaciones, backup, APT, compilación y operaciones de firmware, pero se detiene entre fases y solicita confirmaciones escritas. Debe ejecutarse desde una sesión SSH/terminal atendida por una persona. No está diseñado para cron, temporizadores systemd ni ejecución sin supervisión.

Esta guía describe el comportamiento real de los scripts de esta rama. No lo utilices en una Sovol Zero, Raspberry Pi, otra placa o una instalación distinta sin adaptar y validar antes los perfiles, rutas y comprobaciones.

## 1. Qué hace el actualizador

El punto de entrada es `scripts/update_system.sh`. Gestiona, por fases y en este orden:

1. Identificación del CB1, verificación de servicios, Klipper `READY`, comunicación con las MCU y estado de impresión.
2. Prueba de que el sistema permite usar `SCHED_FIFO` a la prioridad que necesita Klipper.
3. Backup privilegiado y verificado del sistema y la configuración seleccionada.
4. Actualización selectiva de paquetes APT, precedida de simulación y confirmación.
5. Compilación aislada del firmware STM32G0B1 de la Manta.
6. Flasheo de la Manta por USB DFU, sin microSD ni pulsar BOOT/RESET.
7. Pausa para revisar Mainsail y confirmar que la Manta volvió a comunicar.
8. Compilación del ejecutable Linux MCU del CB1 e instalación transaccional con copia del binario anterior y rollback ante fallos detectables.
9. Verificación final de servicios, Klipper `READY` y estado de impresión.

Las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen siguen haciéndose desde **Mainsail → Update Manager**. El script no las actualiza.

### Lo que no hace

- No actualiza el kernel, DTB, U-Boot ni el paquete `armbian-firmware`.
- No ejecuta `full-upgrade` ni `dist-upgrade`.
- No cambia automáticamente parámetros de arranque ni configura `rt_group_sched`.
- No reinicia automáticamente el CB1.
- No sustituye una imagen completa de la microSD ni garantiza recuperación bare-metal.
- No flashea ni instala firmware sin una confirmación específica.
- No es un actualizador periódico/desatendido. En esta versión, el ciclo completo queda marcado como `COMPLETE` y una nueva ejecución no lo repite. No borres ni edites manualmente ese estado para iniciar otro ciclo.

## 2. Requisitos previos

Antes de instalar o ejecutar:

- Impresora objetivo: Ender 3 V2 + Manta E3EZ STM32G0B1 + CB1.
- Sistema: Debian 13 Trixie/Armbian, ARM64.
- Cuenta normal de usuario con acceso SSH y posibilidad de utilizar `sudo`. No ejecutes el orquestador completo como root.
- Repositorio Klipper operativo en `~/klipper`, con Git funcional y árbol de trabajo limpio. El gestor usa el commit actual de ese repositorio para crear los worktrees de compilación.
- Servicios `klipper`, `klipper-mcu` y `moonraker` activos.
- Moonraker debe responder y Klipper debe estar en `READY`.
- Ambas MCU deben comunicar y la impresora debe estar inactiva: `standby`, `complete` o `cancelled`. Una impresión pausada tampoco es un estado seguro.
- Manta visible mediante un enlace serie `/dev/serial/by-id/` de STM32G0B1.
- Herramientas del sistema utilizadas por los scripts: Bash, Git, Make, APT/dpkg, systemd, curl, Python 3, sudo, find, timeout, sha256sum, tar y gzip. El flasheo DFU también requiere `dfu-util`, disponible mediante sudo. El instalador comprueba además el formato ELF y sus dependencias.
- Al menos 1 GiB libre en la partición raíz y al menos 1 GiB libre en el destino de backup.
- Conectividad de red para refrescar los índices APT y acceso a los repositorios necesarios.
- Alimentación estable. No apagues el CB1 ni desconectes la Manta durante una operación.

### Requisito de planificación en tiempo real

El kernel debe permitir que el proceso privilegiado use `SCHED_FIFO` a la prioridad de Klipper. El actualizador lo comprueba antes del backup, APT y firmware; el instalador CB1 lo vuelve a comprobar antes de detener servicios. La prueba restaura la política de planificación original.

En el CB1 de referencia se resolvió el rechazo `EPERM` con el parámetro de arranque `rt_group_sched=0` en `/boot/armbianEnv.txt`. **El script no añade ni modifica ese parámetro.** Si la comprobación SCHED_FIFO falla, detente y revisa el sistema; no intentes saltarte el preflight.

## 3. Descargar e instalar los scripts

### Opción recomendada: clonar el repositorio

Conéctate por SSH al CB1 como usuario normal (en el equipo de referencia, `biqu`) y ejecuta:

~~~bash
git clone --branch maintenance/update-system-v2 --single-branch https://github.com/Gusimayer/Ender3-V2-Klipper.git ~/Ender3-V2-Klipper
cd ~/Ender3-V2-Klipper
~~~

El repositorio completo es necesario. No descargues solamente `update_system.sh`: utiliza scripts auxiliares mediante rutas relativas.

### Si el repositorio ya está instalado

No vuelvas a clonarlo encima. Entra en la carpeta existente y comprueba primero si hay cambios locales:

~~~bash
cd ~/Ender3-V2-Klipper
git status --short --branch
~~~

Si hay modificaciones locales, no las descartes. Revísalas y consérvalas antes de actualizar. Si el árbol está limpio, actualiza la rama de forma fast-forward:

~~~bash
git pull --ff-only origin maintenance/update-system-v2
git log -1 --oneline
~~~

La opción `--ff-only` evita crear un merge inesperado. Si Git informa de divergencia, conflicto o cambios locales, detente y revisa el repositorio; no utilices `git reset --hard` ni `git clean` como solución rápida.

### Alternativa: ZIP

1. Abre el repositorio en GitHub y selecciona la rama `maintenance/update-system-v2`.
2. Descarga el ZIP completo desde **Code → Download ZIP**.
3. Copia el archivo al CB1 y extráelo conservando la carpeta del proyecto.
4. Comprueba que existen los directorios `scripts/`, `docs/` y `tests/`.

El método Git es preferible porque permite comprobar la rama, el commit y actualizar el conjunto de archivos posteriormente.

## 4. Comprobar la instalación

Desde la raíz del repositorio:

~~~bash
cd ~/Ender3-V2-Klipper

git branch --show-current
git status --short
git log -1 --oneline

test -f scripts/update_system.sh && echo "update_system.sh: OK"
test -f scripts/backup_full.sh && echo "backup_full.sh: OK"
test -f scripts/firmware_manager.sh && echo "firmware_manager.sh: OK"
test -f scripts/flash_manta_dfu.sh && echo "flash_manta_dfu.sh: OK"
test -f scripts/install_cb1_mcu.sh && echo "install_cb1_mcu.sh: OK"
~~~

La rama esperada es `maintenance/update-system-v2`. Se puede invocar todo con `bash`; no es obligatorio ejecutar `chmod +x`.

Consulta las opciones disponibles:

~~~bash
bash scripts/update_system.sh --help
bash scripts/firmware_manager.sh --status
~~~

## 5. Comprobaciones antes de modificar el equipo

Realiza estos pasos en cada ventana de mantenimiento:

1. Comprueba en Mainsail que Klipper está en `Ready`, que ambas MCU aparecen conectadas y que no existe una impresión activa o pausada.
2. Comprueba que no estás modificando simultáneamente `~/klipper` ni otro repositorio utilizado por el gestor.
3. Revisa espacio libre:
   
   ~~~bash
   df -h /
   df -h ~/backups
   ~~~
4. Ejecuta el diagnóstico de solo lectura y revisa la salida antes de compartirla:
   
   ~~~bash
   bash scripts/diagnose.sh
   ~~~
5. Ejecuta el preflight del actualizador:
   
   ~~~bash
   bash scripts/update_system.sh --check
   ~~~

### Qué comprueba `--check`

- Identidad del CB1 mediante la información del sistema o el Device Tree.
- Debian Trixie y arquitectura ARM64.
- Detección de la Manta STM32G0B1.
- Herramientas y estado de los servicios.
- Respuesta de Moonraker y Klipper `READY`.
- Estado inactivo de la impresora.
- Auditoría dpkg y espacio libre.
- Simulación de actualizaciones APT usando los índices locales.
- Fase persistente del ciclo.

`--check` no ejecuta `apt-get update`, no instala paquetes, no compila y no flashea firmware. La simulación utiliza la caché APT existente, por lo que su lista puede cambiar después de refrescar índices durante `--update`.

No continúes si el preflight devuelve un error. No fuerces el siguiente paso ni edites el estado persistente manualmente.

## 6. Ejecutar el mantenimiento coordinado

Ejecuta siempre el orquestador como usuario normal, desde la raíz del repositorio:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh --update
~~~

No antepongas `sudo` al comando completo. El orquestador solicitará elevación únicamente para las operaciones que la necesitan.

El flujo se reanuda por fases. Es normal ejecutar el mismo comando en más de una ocasión; no significa que se repita todo el mantenimiento.

### Fase 1 — Backup, APT y preparación de la Manta

Cuando el estado guardado sea `START` (o no exista todavía):

1. Valida la plataforma, los servicios y la impresión.
2. Solicita credenciales de sudo y comprueba SCHED_FIFO.
3. Ejecuta `scripts/backup_full.sh` mediante sudo.
4. Guarda el backup en `~/backups/ender3-v2/`, con archivo, manifiesto y checksum SHA256. Comprueba gzip y la estructura TAR antes de darlo por bueno.
5. Ejecuta `apt-get update`.
6. Simula las actualizaciones y presenta los paquetes candidatos. Solo se permite actualizar paquetes ya instalados y no protegidos.
7. Si hay paquetes elegibles, muestra la simulación y exige escribir exactamente:

   ~~~text
   ACTUALIZAR APT
   ~~~

   Revisa los paquetes antes de aceptar. Si no quieres aplicar esa lista, cancela. Si no hay paquetes elegibles, la fase APT se omite.
8. Excluye siempre:
   - `linux-image-vendor-sunxi64`
   - `linux-dtb-vendor-sunxi64`
   - `linux-u-boot-bigtreetech-cb1-vendor`
   - `armbian-firmware`
9. Comprueba que dpkg no queda con operaciones pendientes.
10. Conserva o configura el perfil Manta, compila el firmware en un worktree aislado y valida el manifiesto, configuración, commit y SHA256.
11. Ejecuta el preflight DFU y guarda la fase `MANTA_DFU_PENDING`.

Al terminar esta ejecución **todavía no se ha flasheado la Manta**. El script se detiene para que revises el resultado y vuelvas a ejecutarlo manualmente.

### Primera configuración de perfiles

En el equipo de referencia ya existen perfiles validados y el actualizador los conserva. Si instalas el conjunto en otro CB1 y falta un perfil, el gestor puede abrir `make menuconfig`.

- Perfil Manta: STM32G0B1, bootloader de 8 KiB, cristal de 8 MHz y USB por PA11/PA12.
- Perfil CB1: Linux process, reloj de 50 MHz, VID 0x1d50, PID 0x614e y número de serie 12345.

No aceptes valores por intuición. Comprueba las opciones con la documentación de la placa. Para el perfil CB1, la configuración inicial utiliza como referencia `~/migration-backup/klipper/.config`; si ese archivo no existe y el perfil todavía no está configurado, el gestor no podrá generar automáticamente la configuración de partida. La compilación exige que el repositorio `~/klipper` esté limpio y que el commit del worktree coincida con el commit fuente.

### Fase 2 — Flasheo de la Manta por USB DFU

En la siguiente ejecución del mismo comando:

~~~bash
bash scripts/update_system.sh --update
~~~

el script:

1. Vuelve a verificar servicios, Klipper `READY`, impresión inactiva y artefacto.
2. Comprueba el dispositivo Manta en `/dev/serial/by-id/` y que `dfu-util` funciona mediante sudo.
3. Presenta la confirmación y exige escribir exactamente:

   ~~~text
   FLASH MANTA DFU
   ~~~

4. Guarda la fase `MANTA_DFU_FLASHING`.
5. Detiene temporalmente Klipper para liberar el puerto USB.
6. Ejecuta el flasheo desde el worktree de Klipper con `make flash` y el dispositivo serie validado. La operación usa USB DFU: no requiere microSD ni pulsar botones.
7. Inicia Klipper, espera que la Manta vuelva a enumerarse y exige Moonraker `READY` y la impresión inactiva.
8. Guarda `MANTA_VERIFIED` y termina esta ejecución.

El registro DFU se guarda en `~/klipper-firmware/update-logs/`. Conserva su ruta si hay cualquier incidencia. Puede aparecer el mensaje `Error during download get_status` después de que dfu-util haya indicado `File downloaded successfully`; el script solo tolera esa combinación concreta y, aun así, requiere reconexión de la Manta y Klipper `READY`.

**Pausa obligatoria:** abre Mainsail y comprueba que la impresora está Ready y que la Manta aparece conectada. Solo después vuelve a ejecutar el comando para pasar a la fase CB1.

### Fase 3 — Instalación del MCU Linux CB1

En la siguiente ejecución, cuando la fase sea `MANTA_VERIFIED`:

1. Repite las comprobaciones de salud y estado de impresión.
2. Conserva el perfil CB1 validado o lo configura si falta.
3. Compila el ejecutable Linux MCU en el worktree aislado.
4. Valida que el binario es ELF ARM64/AArch64, revisa las bibliotecas dinámicas y compara SHA256.
5. Vuelve a comprobar SCHED_FIFO como root antes de tocar los servicios.
6. Muestra los hashes del binario instalado y del nuevo, y el nombre del archivo de rollback.
7. Exige escribir exactamente:

   ~~~text
   INSTALAR CB1 MCU
   ~~~

8. Detiene temporalmente `klipper` y `klipper-mcu`, conserva el ejecutable anterior en `/usr/local/bin/klipper_mcu.previous-FECHA-PID` y sustituye el binario mediante una operación atómica.
9. Arranca `klipper-mcu` y Klipper. La versión actual del instalador espera hasta 45 segundos, consultando Moonraker periódicamente, a que Klipper alcance `READY`.
10. Comprueba el estado inactivo de la impresora. Si todo pasa, informa `INSTALACIÓN CB1 COMPLETADA`, conserva el rollback y el orquestador guarda la fase `COMPLETE`.

No apagues el CB1 ni cierres la alimentación durante esta operación. El script no reinicia el sistema.

## 7. Recuperación y situaciones de error

### La fase termina en `MANTA_DFU_FLASHING`

No ejecutes otra vez `--update` de inmediato. El orquestador bloquea deliberadamente esa fase para impedir repetir un flasheo incierto.

Solo si se cumplen **todas** estas condiciones:
- El log DFU pertenece a esa ejecución y está en `~/klipper-firmware/update-logs/`.
- Contiene la dirección `0x08002000`.
- Contiene `Download done.`.
- Contiene `File downloaded successfully`.
- La Manta vuelve a aparecer y Mainsail/Moonraker confirma Klipper `READY`.
- La impresión está inactiva.

se puede reconciliar el estado con el comando siguiente, sustituyendo el nombre por la ruta real del log:

~~~bash
bash scripts/update_system.sh --recover-manta-dfu /home/biqu/klipper-firmware/update-logs/manta-dfu-FECHA-PID.log
~~~

El comando pide la confirmación exacta `MANTA DFU RECUPERADO` y solo cambia el estado a `MANTA_VERIFIED`. No detiene servicios ni vuelve a escribir firmware. Si falta cualquier evidencia o Klipper no está READY, no lo utilices.

### La fase queda en `APT_INSTALLING`

Significa que una ejecución anterior se interrumpió durante la transacción APT. El actualizador no la repite automáticamente. No edites la fase. Revisa primero:

~~~bash
sudo dpkg --audit
sudo apt-get -s upgrade
~~~

Conserva la salida y los registros para revisar el estado de dpkg antes de continuar.

### Falla la instalación CB1

El instalador intenta detener los servicios, restaurar el binario anterior desde el backup verificado y volver a iniciar ambos servicios. Si no consigue que Klipper vuelva a READY, informa un estado crítico. Conserva la ruta de rollback indicada por pantalla y no borres ni sustituyas manualmente el binario.

La recuperación automática cubre errores detectables y señales manejadas por el script; no puede garantizar recuperación frente a pérdida eléctrica, SIGKILL, fallo del almacenamiento o avería física.

### Otras reglas

- No borres ni edites `~/klipper-firmware/update-state/phase`.
- No cambies el contenido de los backups ni los sobrescribas.
- No ejecutes directamente `make flash` o el instalador CB1 para saltarte una fase.
- No ejecutes el orquestador como root.
- Ante un error no contemplado, detente y conserva la salida completa, la fase y los logs.

## 8. Consultar el backup generado

El backup automatizado se guarda en:

~~~text
~/backups/ender3-v2/
~~~

El nombre incluye host, fecha, hora y PID. Junto al TAR.GZ se crea un archivo `.sha256`. Para comprobarlo posteriormente, entra en la carpeta y ejecuta:

~~~bash
cd ~/backups/ender3-v2
sha256sum -c NOMBRE-DEL-BACKUP.tar.gz.sha256
~~~

Sustituye el nombre por el archivo real. Copia el TAR.GZ y su checksum a otro dispositivo o ubicación segura.

El backup incluye rutas de recuperación seleccionadas: datos y configuración de la impresora, repositorios presentes, ejecutable MCU CB1, unidades systemd y configuración de sistema/red/arranque existente. **No es una imagen completa de la microSD**, no contiene todos los paquetes .deb ni garantiza una restauración bare-metal. Puede contener credenciales, tokens y datos privados; no lo publiques ni lo adjuntes a incidencias públicas.

También se puede crear manualmente, fuera del flujo coordinado:

~~~bash
sudo bash scripts/backup_full.sh
~~~

## 9. Consultar el estado y las herramientas auxiliares

~~~bash
# Ayuda
bash scripts/update_system.sh --help

# Diagnóstico de solo lectura
bash scripts/diagnose.sh

# Preflight sin cambios
bash scripts/update_system.sh --check

# Estado de perfiles y artefactos aislados
bash scripts/firmware_manager.sh --status
~~~

El gestor de firmware también admite `--configure manta`, `--configure cb1`, `--build manta` y `--build cb1`. No utilices estas operaciones manualmente para saltarte el flujo coordinado; configurar y compilar no equivale a instalar ni flashear.

## 10. Cómo interpretar el estado final

La fase persistente se guarda en:

~~~text
~/klipper-firmware/update-state/phase
~~~

Valores relevantes:

| Fase | Significado |
|---|---|
| `START` | No hay un ciclo iniciado todavía. |
| `APT_INSTALLING` | APT comenzó una transacción; requiere revisión si quedó interrumpida. |
| `APT_COMPLETED` | APT terminó; falta preparar la Manta. |
| `MANTA_DFU_PENDING` | Firmware Manta compilado y validado; espera confirmación DFU. |
| `MANTA_DFU_FLASHING` | Flasheo iniciado; requiere verificación/recuperación explícita si se interrumpe. |
| `MANTA_VERIFIED` | Manta volvió a comunicar; queda instalar MCU Linux CB1. |
| `COMPLETE` | El ciclo coordinado terminó correctamente. |

Cuando el estado sea `COMPLETE`, el comando `--update` no repite el trabajo. Esta implementación documenta y valida el ciclo de actualización inicial; no ofrece todavía un comando público para iniciar de forma segura un ciclo recurrente. No elimines el archivo de fase para forzarlo. La reutilización periódica requiere una gestión de ciclos que compare el firmware actual y el nuevo antes de decidir si debe volver a flashear cada MCU.

## 11. Alcance de las pruebas

GitHub Actions comprueba sintaxis Bash, ShellCheck, CLI, transacciones y rollback simulados, fases del orquestador, compilación aislada con dependencias simuladas y estructura/extracción de backups de prueba. Estas pruebas no sustituyen la comprobación en la impresora real ni prueban pérdida eléctrica, recuperación bare-metal o una impresión.

En el CB1 de referencia se completó el 20 de diciembre de 2026 la secuencia real de APT/backup, flasheo Manta por USB DFU e instalación transaccional de la MCU Linux CB1. El instalador confirmó Klipper `READY`, estado de impresión inactivo y ausencia de reinicio del CB1. La comprobación funcional posterior de sensores, BLTouch, movimientos e impresión supervisada debe registrarse por separado.

## 12. Documentos relacionados

- [Estado actual del actualizador](ESTADO-ACTUAL.md).
- [Protocolo y registro de validación](VALIDACION-CONTROLADA.md).
- [Diseño inicial de la versión 2](update-system-v2-design.md).
- [README de scripts](../../scripts/README.md).
