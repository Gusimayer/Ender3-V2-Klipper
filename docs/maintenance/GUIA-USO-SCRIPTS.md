# Guía de instalación y uso de las herramientas de mantenimiento

> **Estado de esta rama: desarrollo y revisión.** Esta guía explica cómo obtener y colocar los archivos y qué hace cada opción. No significa que el flujo integral esté listo para producción. Hasta que se cierre la integración de `update_system.sh`, se validen las pruebas y se publique una versión estable, no ejecutes `--update`, no compiles firmware y no instales ni flashees ninguna MCU en la impresora operativa.

Equipo objetivo: Ender 3 V2 con BIGTREETECH Manta E3EZ (STM32G0B1), CB1 y Debian 13 Trixie ARM64. No utilizar estos scripts en una Sovol Zero, Raspberry Pi distinta ni otra placa.

## 1. Qué archivos hay que copiar

No copies únicamente `update_system.sh`. Los scripts auxiliares y las rutas relativas forman parte del conjunto. Mantén esta estructura:

```text
~/maintenance/ender3-v2-klipper/
├── scripts/
│   ├── diagnose.sh
│   ├── backup.sh
│   ├── backup_full.sh
│   ├── update_system.sh
│   ├── firmware_manager.sh
│   ├── prepare_manta_sd.sh
│   └── install_cb1_mcu.sh
└── docs/
    └── maintenance/
```

La carpeta `docs` es documentación; los scripts operativos deben permanecer juntos en `scripts/`. No renombres los archivos.

## 2. Obtener los archivos desde GitHub

La rama de desarrollo actual es `maintenance/update-system-v2`. Cuando exista una versión estable, se indicará expresamente la rama o etiqueta que debe utilizarse. No confundas esta rama de pruebas con `main`.

### Método recomendado: clonar el repositorio

Conéctate por SSH al CB1 con tu usuario habitual (en esta instalación, `biqu`) y ejecuta:

```bash
mkdir -p ~/maintenance
cd ~/maintenance
git clone --branch maintenance/update-system-v2 --single-branch https://github.com/Gusimayer/Ender3-V2-Klipper.git ender3-v2-klipper
```

Si ya existe la carpeta porque descargaste antes el proyecto, no vuelvas a clonar encima. Entra en ella y actualiza la copia únicamente cuando se te indique:

```bash
cd ~/maintenance/ender3-v2-klipper
git status --short --branch
git pull --ff-only
```

Si `git pull` informa de cambios locales o conflictos, detente. No uses `reset --hard`, no borres la carpeta y no sobrescribas archivos para resolverlo sin revisar primero los cambios.

### Alternativa: descargar un ZIP desde el navegador

1. Abre el repositorio y selecciona la rama `maintenance/update-system-v2`.
2. Pulsa **Code → Download ZIP**.
3. Copia el ZIP al CB1 (por ejemplo, con WinSCP o SCP).
4. Descomprímelo dentro de `~/maintenance/`.
5. Comprueba que la carpeta resultante contiene `scripts/` y que dentro están todos los archivos enumerados arriba.

No descargues un único archivo desde el botón **Raw**: los scripts auxiliares deben estar junto a él.

## 3. Comprobar la instalación

En el terminal SSH del CB1:

```bash
cd ~/maintenance/ender3-v2-klipper
find scripts -maxdepth 1 -type f -name '*.sh' -printf '%f\n' | sort
```

Deben aparecer los siete scripts enumerados en el apartado anterior. Comprueba también que el script principal y el backup están en el mismo directorio:

```bash
test -f scripts/update_system.sh && echo "update_system.sh: OK"
test -f scripts/backup_full.sh && echo "backup_full.sh: OK"
```

No es obligatorio marcar los archivos como ejecutables si los invocas con `bash`. Si quieres ejecutarlos directamente, puedes conceder permiso de ejecución:

```bash
chmod +x scripts/*.sh
```

Esto solo cambia los permisos de los archivos de la carpeta descargada; no actualiza Klipper ni modifica el firmware.

## 4. Cómo ejecutar los scripts

Ejecuta los comandos desde la raíz del repositorio, es decir, desde `~/maintenance/ender3-v2-klipper`. Así las rutas relativas de los ejemplos serán correctas.

### 4.1 Ayuda del actualizador

```bash
bash scripts/update_system.sh --help
```

Muestra las opciones reconocidas. No realiza cambios.

### 4.2 Diagnóstico

```bash
bash scripts/diagnose.sh
```

Genera un informe de solo lectura. No instala paquetes, no reinicia servicios ni flashea firmware. Revisa el informe antes de compartirlo: puede mostrar nombres de host, direcciones IP, rutas o información del sistema que prefieras mantener privada.

### 4.3 Comprobación del actualizador

```bash
bash scripts/update_system.sh --check
```

Comprueba plataforma, servicios, estado Klipper/impresión y simula APT con la caché local. No actualiza índices, no instala paquetes, no compila y no modifica archivos.

### 4.4 Actualización coordinada: una sola opción `--update`

La opción `--update` es el punto de entrada para las fases gestionadas por este proyecto. Se ejecuta como usuario normal (no antepongas `sudo`):

```bash
bash scripts/update_system.sh --update
```

El procedimiento conserva su fase en `~/klipper-firmware/update-state/phase`. No borres ese archivo para intentar reanudar.

**Primera ejecución:**
1. Comprueba que se trata del CB1 previsto, que Klipper está `ready`, que las MCU responden y que no hay impresión activa o pausada.
2. Solicita `sudo` y comprueba que el kernel permite `SCHED_FIFO` a la prioridad que usa Klipper; la prueba restaura la política original. Si falla, cancela antes del backup, APT o firmware.
3. Crea y verifica el backup privilegiado.
4. Actualiza los índices APT, simula los cambios y muestra los paquetes permitidos. Para instalar exige escribir exactamente `ACTUALIZAR APT`. Kernel, DTB, U-Boot y `armbian-firmware` están excluidos.
5. Vuelve a comprobar que Klipper, las MCU y el estado de impresión siguen sanos tras APT. Si falla, conserva la fase `APT_COMPLETED` y no compila ni prepara firmware.
6. Prepara o utiliza el perfil Manta y compila el firmware en el worktree aislado.
7. Deja el artefacto validado en espera de una segunda ejecución; todavía no detiene Klipper ni escribe firmware.

**Flasheo DFU por software:**
1. En la siguiente ejecución, el script verifica el artefacto, el SHA256, el perfil, el worktree y el puerto serie de la Manta.
2. Solicita escribir exactamente `FLASH MANTA DFU`.
3. Detiene temporalmente Klipper y ejecuta `make flash FLASH_DEVICE=/dev/serial/by-id/usb-Klipper_stm32g0b1xx_...`. Klipper solicita el bootloader sobre USB y `dfu-util` realiza la escritura.
4. Inicia Klipper y espera la reenumeración de la MCU, Moonraker `READY` y estado de impresión inactivo.
5. Si el comando devuelve el conocido `get_status` posterior a `File downloaded successfully`, el script lo registra como advertencia, pero no acepta el paso hasta verificar la reconexión y `READY`.

El actualizador conserva una pausa después de DFU. Revisa Mainsail y ejecuta de nuevo `bash scripts/update_system.sh --update` para continuar con la MCU CB1. No se toca el firmware CB1 en la misma ejecución que flashea la Manta.

**Recuperación tras una interrupción posterior a la descarga:**
Si la fase queda en `MANTA_DFU_FLASHING` pero el log contiene la dirección `0x08002000`, `Download done.` y `File downloaded successfully`, y Klipper vuelve a `READY`, no repitas el flasheo. Usa la recuperación explícita con la ruta del log de esa ejecución:

```bash
bash scripts/update_system.sh --recover-manta-dfu /home/biqu/klipper-firmware/update-logs/manta-dfu-FECHA-PID.log
```

El comando vuelve a comprobar la plataforma, los servicios, Klipper `READY`, estado inactivo, el artefacto y la comunicación DFU; solicita `MANTA DFU RECUPERADO` y solo cambia la fase a `MANTA_VERIFIED`. No detiene servicios ni escribe firmware. No uses esta recuperación si el log no demuestra que la descarga se completó o si la impresora no está `READY`.

A continuación prepara/compila el perfil Linux del CB1 y llama al instalador transaccional mediante `sudo`; por eso el comando principal se sigue ejecutando como usuario normal y no debes anteponerle `sudo`. El instalador comprueba arquitectura, hash, servicios y estado de impresión y exige escribir exactamente `INSTALAR CB1 MCU`. Antes de detener servicios, prueba como root que el kernel permite establecer `SCHED_FIFO` y restaurar la política anterior. Si la prueba falla, cancela antes de tocar los servicios o el ejecutable. En este CB1 se resolvió la restricción del planificador con el parámetro de arranque `rt_group_sched=0`; el script no modifica parámetros de arranque ni intenta cambiar la configuración del kernel automáticamente. Conserva el binario anterior con nombre versionado, verifica su SHA256 y usa sustitución atómica. Después verifica que ambos servicios estén activos, que Moonraker informe `ready` y que la impresora siga inactiva. Si falla la operación, el manejador de recuperación intenta restaurar el binario y arrancar ambos servicios; comprueba además que estén activos y que Moonraker vuelva a informar `ready`. Si alguna comprobación falla, muestra un diagnóstico crítico y conserva el backup para intervención manual. Esta recuperación no protege frente a pérdida de alimentación, `SIGKILL` ni fallos físicos. Si se cancela o falla, la fase se conserva para inspección y reintento; no se reinicia automáticamente el CB1.

**Si algo falla:** no borres `~/klipper-firmware/update-state/phase`, no edites su contenido a mano y no ejecutes comandos de compilación/flasheo alternativos para saltarte una fase. Guarda el error y solicita revisión. Si la fase figura como `COMPLETE`, una nueva ejecución no repite el ciclo.

Las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen siguen haciéndose desde **Mainsail → Update Manager**; no se duplican aquí.

### 4.5 Copia de seguridad privilegiada independiente

El backup ampliado se puede invocar manualmente de esta forma:

```bash
sudo bash scripts/backup_full.sh
```

Solicita la contraseña de sudo. El archivo se guarda en:

```text
~/backups/ender3-v2/
```

El archivo contiene configuraciones que pueden incluir credenciales o datos privados. Está creado con permisos restringidos; no lo publiques ni lo adjuntes a incidencias públicas. El script comprueba el archivo comprimido y genera SHA256. Los nombres del archivo y del manifiesto incorporan fecha, hora y PID del proceso para reducir el riesgo de colisiones; el script comprueba que el destino del manifiesto no exista antes de crearlo. El manifiesto se incluye dentro del TAR.GZ. El backup incluye obligatoriamente:

- `~/printer_data` y `~/klipper`.
- `/usr/local/bin/klipper_mcu` y la unidad `/etc/systemd/system/klipper-mcu.service`.
- Archivos básicos del sistema: `/etc/os-release`, `/etc/fstab`, `/etc/hostname` y `/etc/hosts`.

Cuando existen, añade repositorios y configuración de Moonraker, Mainsail, Crowsnest, KlipperScreen y complementos, unidades systemd, configuración de NetworkManager/netplan, udev, defaults, Armbian y `/boot`. El manifiesto registra el inventario de paquetes y versiones, el kernel, las rutas incluidas, el hash del ejecutable MCU y el estado Git de algunos repositorios.

**Límites importantes:** el manifiesto registra los paquetes instalados, pero no guarda sus paquetes .deb. El archivo no es una imagen completa de la microSD ni una copia de las particiones, tabla de particiones o bootloader/U-Boot. Tampoco garantiza recuperar rutas que no estén en su lista de inclusión. La recuperación de servicios y archivos de sistema puede exigir reinstalar paquetes y reconstruir manualmente el arranque.

El CI prueba el checksum, los permisos, la estructura, la extracción del archivo y la comparación de varios ficheros de un sistema ficticio. También comprueba que el script rechaza un backup si falta el ejecutable MCU obligatorio. **No se ha probado una restauración completa del CB1 real ni una recuperación bare-metal.**

El archivo y sus rutas pueden contener credenciales Wi-Fi, tokens y otros secretos. Conserva el backup en un lugar privado y no lo publiques ni lo adjuntes a incidencias públicas. El nombre del archivo, su manifiesto y el fichero lateral `.sha256` no se sobrescriben si ya existe un destino con ese nombre.

No confundas este backup con una imagen completa de la microSD.

## 5. Herramientas de firmware: estado y opciones

Estas herramientas están separadas deliberadamente para impedir que una compilación termine automáticamente instalando firmware.

### 5.1 Gestor de perfiles

Opciones disponibles:

```bash
bash scripts/firmware_manager.sh --status
bash scripts/firmware_manager.sh --configure manta
bash scripts/firmware_manager.sh --configure cb1
bash scripts/firmware_manager.sh --build manta
bash scripts/firmware_manager.sh --build cb1
```

- `--status`: muestra el estado de los perfiles y artefactos.
- `--configure manta`: prepara el perfil STM32G0B1 de la Manta y abre la configuración Kconfig.
- `--configure cb1`: prepara el perfil Linux process de la MCU CB1.
- `--build manta`: compila el firmware STM32 de la Manta y archiva el resultado.
- `--build cb1`: compila el ejecutable Linux de la MCU CB1 y archiva el resultado.

Los perfiles, configuraciones y artefactos se guardan bajo `~/klipper-firmware/`, separados del `~/klipper/.config` y `~/klipper/out` activos. La configuración CB1 recuperada es una referencia histórica y debe revisarse antes de compilar.

**No ejecutes estas opciones de configuración o compilación en la impresora de producción mientras la rama siga en revisión.** Compilar no es lo mismo que flashear, pero aún falta validar el flujo completo en un entorno controlado.

### 5.2 Flasheo directo de la Manta por DFU

El actualizador coordinado usa `scripts/flash_manta_dfu.sh`. La herramienta valida el manifiesto, el SHA256, la configuración, el commit y el binario exacto del worktree; verifica que `dfu-util` esté disponible y que Klipper esté READY. En modo `--flash`, detiene Klipper, ejecuta `make flash FLASH_DEVICE=/dev/serial/by-id/...`, reinicia Klipper y espera que la MCU se reenumere y que Moonraker vuelva a READY.

La ejecución normal se realiza mediante `update_system.sh --update`, no llamando directamente al flasher. `prepare_manta_sd.sh` se conserva como alternativa manual de recuperación, no como paso del actualizador.

No ejecutes el ejemplo sustituyendo el argumento por una ruta inventada: primero hay que comprobar la ruta real que haya devuelto el gestor.

### 5.3 Instalador de la MCU Linux del CB1

El instalador requiere una ruta de artefacto CB1 y privilegios de root:

```bash
sudo bash scripts/install_cb1_mcu.sh RUTA_DEL_EJECUTABLE_CB1
```

El orquestador `update_system.sh --update` ya lo invoca con `sudo`; no ejecutes el actualizador completo como root. El instalador comprueba que el proceso puede usar `SCHED_FIFO` y restaurar su política original antes de detener Klipper. Después valida el binario, la arquitectura AArch64, el hash y el estado de Klipper/impresión; solicita escribir exactamente `INSTALAR CB1 MCU`. Conserva el ejecutable anterior e intenta restaurarlo si falla la verificación posterior.

Es una operación crítica: detiene y arranca servicios Klipper. No lo ejecutes hasta que el código haya superado revisión y pruebas de recuperación y se haya autorizado expresamente la instalación. No es un comando de diagnóstico.

## 6. Opciones y efectos resumidos

| Comando | Requiere sudo | Efecto |
|---|---:|---|
| `diagnose.sh` | No | Diagnóstico de solo lectura |
| `update_system.sh --help` | No | Muestra ayuda |
| `update_system.sh --check` | No | Comprobación y simulación APT con caché local |
| `backup_full.sh` | Sí | Crea backup privilegiado |
| `firmware_manager.sh --status` | No | Consulta perfiles/artefactos |
| `firmware_manager.sh --configure manta` | No | Configura perfil; abre Kconfig |
| `firmware_manager.sh --configure cb1` | No | Configura perfil; abre Kconfig |
| `firmware_manager.sh --build manta` | No | Compila firmware Manta |
| `firmware_manager.sh --build cb1` | No | Compila ejecutable CB1 |
| `flash_manta_dfu.sh --check <binario>` | Sí (sudo -v) | Preflight DFU sin detener Klipper ni escribir firmware |
| `flash_manta_dfu.sh --flash <binario>` | Sí (para systemctl/dfu-util) | Flashea Manta por USB DFU y verifica READY |
| `prepare_manta_sd.sh <binario>` | No | Alternativa manual de recuperación: prepara copia `firmware.bin` |
| `install_cb1_mcu.sh <binario>` | Sí | Sustituye el ejecutable MCU CB1 |

La tabla describe la implementación de esta rama y no constituye autorización para ejecutar las operaciones de riesgo.

## 7. Qué actualiza Mainsail y qué no

Las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest, KlipperScreen y otros componentes de aplicación se seguirán gestionando desde **Mainsail → Update Manager**. No se deben duplicar desde este conjunto de scripts.

El actualizador APT gestiona paquetes del sistema operativo dentro de las exclusiones definidas en el propio script. El kernel, DTB, U-Boot y `armbian-firmware` se mantienen fuera del alcance de esta actualización conservadora.

La implementación candidata de `update_system.sh --update` coordina APT, preparación Manta, flasheo Manta por USB DFU y pausa de verificación, reanudación y actualización CB1 mediante estado persistente. Sigue en revisión; el CI automatizado no sustituye la validación controlada de APT, flasheo y recuperación en el hardware real.

## 8. Reglas de seguridad

- No ejecutar mantenimiento durante una impresión ni con una impresión pausada.
- No cerrar ni reiniciar la impresora mientras haya una operación en curso.
- No borrar backups anteriores para liberar espacio.
- No compartir backups, informes o archivos de configuración sin revisar si contienen credenciales.
- No ejecutar `make clean`, `make flash`, `apt full-upgrade` ni `dist-upgrade` como parte de estos procedimientos.
- No flashear la Manta ni reemplazar `/usr/local/bin/klipper_mcu` basándose solo en que una compilación terminó correctamente.
- Si aparece un error, un estado distinto del esperado o una pregunta que no se entiende, responde cancelando y conserva el mensaje completo para revisarlo.
- Ningún script de este conjunto debe reiniciar automáticamente el CB1.

## 9. Estado de las pruebas automatizadas

El CI #44 de esta rama ha terminado correctamente. Incluye comprobaciones de sintaxis y ShellCheck, pruebas de CLI, simulación de instalación/rollback CB1, staging Manta, gestor de perfiles con compilador simulado, reanudación e idempotencia del orquestador y prueba de backup/extracción desde un sistema de archivos ficticio.

Estas pruebas no compilan firmware real, no flashean la Manta, no sustituyen el ejecutable CB1 real, no prueban recuperación ante pérdida de energía y no validan una impresión. Un CI verde no significa que el actualizador esté listo para producción.

## 10. Antes de declarar una versión lista

La publicación estable requiere completar la integración del flujo `--update`, validar el comportamiento real de las rutas de compilación, probar las rutas de error y recuperación, revisar los cambios APT y conseguir CI verde. También debe actualizarse esta guía para que las instrucciones de ejecución correspondan exactamente al comportamiento final del script.
