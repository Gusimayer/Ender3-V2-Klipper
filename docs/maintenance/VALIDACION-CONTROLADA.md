# Protocolo de validación controlada — Ender 3 V2 / CB1

> **Estado: protocolo de pruebas; no constituye autorización para ejecutar automáticamente operaciones destructivas.**
>
> Equipo objetivo: Ender 3 V2, BIGTREETECH Manta E3EZ (STM32G0B1), CB1 y Debian 13 Trixie ARM64.
>
> Este protocolo no debe aplicarse a la Sovol Zero ni a otra placa. Las pruebas de firmware y de instalación se realizan únicamente en el equipo indicado y con supervisión presencial.

## 1. Límites y reglas de seguridad

- No ejecutar el flujo completo `update_system.sh --update` como primera prueba.
- No iniciar una actualización APT ni detener servicios mientras haya una impresión activa.
- No flashear la Manta hasta revisar el perfil, el artefacto, su SHA256 y el procedimiento DFU.
- El DFU por USB se ejecuta únicamente con Klipper READY, la impresora inactiva y una confirmación expresa.
- No sustituir `/usr/local/bin/klipper_mcu` hasta disponer de un backup externo verificado y haber revisado el artefacto CB1.
- No reiniciar automáticamente el CB1. Los reinicios y el flasheo de microSD son operaciones manuales.
- Conservar los firmwares MCU actuales y los backups fuera del CB1.
- Si cualquier comprobación no coincide con lo esperado, detenerse; no improvisar ni borrar el estado persistente.
- La CI usa mocks y fixtures. No demuestra compatibilidad eléctrica, funcionamiento en la impresora ni recuperación ante pérdida de alimentación.

## 2. Fase A — Identificación y estado inicial (solo lectura)

Desde una sesión SSH del CB1, con la impresora inactiva:

1. Confirmar físicamente que se trata de la Ender 3 V2 con Manta E3EZ y CB1.
2. Registrar versiones de Debian, kernel, Klipper Host, Moonraker y firmware actual de ambas MCU.
3. Confirmar que Mainsail muestra Klipper en `READY`, que no hay impresión activa y que BLTouch y movimientos conocidos funcionan.
4. Revisar espacio libre, estado de paquetes y servicios.
5. Ejecutar el diagnóstico de solo lectura y revisar el informe antes de compartirlo; puede contener datos privados.

Comando de comprobación previsto:

```bash
bash scripts/update_system.sh --check
```

No continuar si hay errores de paquetes, servicios, comunicación MCU, espacio o identificación de plataforma. La identificación del CB1 debe provenir de la identidad vendor o del Device Tree específico (`bigtreetech,cb1` / modelo `BigTreeTech CB1`); el SoC H616 genérico o el hostname no bastan.

## 3. Fase B — Backup y comprobación de recuperación

Antes de actualizar paquetes o firmware:

1. Crear el backup privilegiado con el script incluido.
2. Verificar el SHA256 del archivo y comprobar que el archivo se puede listar y extraer.
3. Copiar el archivo `.tar.gz` y su `.sha256` a otro dispositivo o ubicación segura.
4. Comprobar que el backup incluye las rutas obligatorias indicadas por el script.
5. Preparar una prueba de restauración en un medio/entorno separado. No restaurar sobre el CB1 operativo durante esta validación inicial.

El backup actual es un archivo de recuperación de configuraciones y rutas seleccionadas; **no** es una imagen completa de la microSD, no conserva los paquetes `.deb` y no garantiza recuperación bare-metal.

No continuar si el archivo o su checksum no se verifican o si no existe una copia externa.

## 4. Fase C — Revisión de perfiles de firmware

Usar el gestor aislado, que mantiene worktrees y configuraciones separados:

```bash
bash scripts/firmware_manager.sh --status
```

Revisar cada perfil en una sesión independiente:

```bash
bash scripts/firmware_manager.sh --configure manta
bash scripts/firmware_manager.sh --configure cb1
```

Validar visualmente todas las opciones de `menuconfig` contra la documentación de la placa y la configuración conocida del equipo. No aceptar un perfil únicamente porque pase las comprobaciones de símbolos del script.

- Manta: STM32G0B1, bootloader 8 KiB, cristal 8 MHz, USB PA11/PA12.
- CB1: Linux process, 50 MHz, VID/PID y número de serie configurados en el perfil.
- El perfil CB1 parte de un `.config` histórico que debe revisarse antes de compilar.

Si las opciones mostradas no coinciden exactamente con el hardware y la configuración esperada, salir sin guardar y detener la prueba.

## 5. Fase D — Compilación y revisión de artefactos

Solo después de aprobar ambos perfiles:

```bash
bash scripts/firmware_manager.sh --build manta
bash scripts/firmware_manager.sh --build cb1
bash scripts/firmware_manager.sh --status
```

Para cada artefacto, revisar el manifiesto, commit de origen, hash de configuración, SHA256 del binario y tipo de archivo. Comprobar que Manta produce `klipper-manta-stm32g0b1.bin` y CB1 produce `klipper-mcu-cb1`.

La compilación no instala ni flashea nada. Conservar los artefactos y manifiestos. No continuar ante diferencias no explicadas.

## 6. Fase E — Manta (flasheo directo USB DFU)

La Manta E3EZ admite el flasheo directo mediante `make flash FLASH_DEVICE=/dev/serial/by-id/...`. Klipper solicita la entrada al bootloader por la conexión USB virtual y su herramienta `flash_usb.py` utiliza la señal DTR a 1200 baudios; no se necesita microSD ni pulsar BOOT/RESET.

1. Confirmar backup externo y que Mainsail muestra Klipper `READY`, sin impresión activa o pausada.
2. Revisar el manifiesto, el SHA256 y que `out/klipper.bin` del worktree coincida exactamente con el artefacto archivado.
3. Confirmar el dispositivo único `usb-Klipper_stm32g0b1xx...`, que `dfu-util` funciona mediante sudo y que el perfil sigue siendo STM32G0B1, offset 8 KiB, cristal 8 MHz y USB PA11/PA12.
4. Detener Klipper para liberar el puerto, ejecutar `make flash` desde el worktree aislado y volver a iniciar Klipper.
5. Esperar que la MCU vuelva a enumerarse y que Moonraker informe `READY`; comprobar también que `print_stats.state` continúa inactivo.
6. Si la transferencia no se puede verificar o Klipper no vuelve a `READY`, no continuar con el CB1. Conservar el log DFU y recuperar la placa con el método de recuperación documentado para la Manta.
7. Si la descarga aparece completada y Klipper vuelve a `READY`, pero un fallo de cierre deja la fase `MANTA_DFU_FLASHING`, usar `--recover-manta-dfu <log>`. El comando comprueba la evidencia del log y la salud del sistema, exige confirmación y solo reconcilia el estado; no vuelve a flashear.

BIGTREETECH documenta que `dfu-util: Error during download get_status` puede aparecer después de `File downloaded successfully`; el actualizador solo acepta esa combinación como advertencia y, aun así, exige reconexión serie y Klipper `READY`. El estado `READY` demuestra comunicación, pero no constituye una lectura criptográfica del firmware cargado.

## 7. Fase F — MCU Linux CB1 (instalación transaccional)

No realizar esta fase hasta que Manta haya superado todas las comprobaciones anteriores.

1. Confirmar que no hay impresión activa y Klipper está `READY`.
2. Revisar el artefacto CB1, arquitectura AArch64, dependencias y SHA256.
3. Confirmar que existe una copia externa del ejecutable anterior y de su checksum.
4. Confirmar que el entorno permite `SCHED_FIFO`. El instalador realiza esta prueba como root y restaura la política anterior; si falla, debe detenerse antes de parar servicios o reemplazar el binario. En el CB1 validado, el parámetro `rt_group_sched=0` está presente en el arranque. El script no modifica el kernel ni sus parámetros.
5. Ejecutar el instalador CB1 por separado y leer la confirmación y los destinos antes de aceptar. El orquestador lo invoca mediante `sudo`; si se ejecuta directamente, requiere `sudo bash scripts/install_cb1_mcu.sh RUTA_DEL_EJECUTABLE_CB1`.
6. Comprobar que `klipper-mcu` y `klipper` quedan activos, Moonraker devuelve `READY` y `print_stats.state` continúa en estado inactivo.
7. Revisar logs y probar sensores y funciones de la impresora de forma supervisada.

El instalador intenta rollback ante errores detectados y señales INT/TERM. No puede garantizar recuperación ante pérdida de alimentación, SIGKILL, fallo del almacenamiento o daño físico.

## 8. Fase G — Flujo coordinado completo

Solo después de validar por separado las fases anteriores se podrá valorar el uso del coordinador:

```bash
bash scripts/update_system.sh --update
```

En la primera ejecución, el flujo comprueba como root que `SCHED_FIFO` funciona a la prioridad usada por Klipper y restaura la política anterior. Si la prueba falla, se detiene antes del backup, APT o firmware. Si pasa, realiza el backup y la actualización APT selectiva; antes de compilar Manta vuelve a verificar servicios, comunicación MCU, Klipper `READY` y estado de impresión. El paso DFU realiza primero una prevalidación, solicita `FLASH MANTA DFU`, conserva el estado `MANTA_DFU_FLASHING` durante la operación y solo avanza si vuelve la comunicación y Klipper `READY`. Después deja una pausa para inspección. Una ejecución posterior instala el ejecutable MCU Linux CB1 con su confirmación independiente. El instalador repite la prueba de planificación justo antes de detener los servicios.

Antes de autorizarlo, revisar la lista exacta de paquetes APT elegibles y las exclusiones. No asumir que `--update` es una operación de solo lectura.

## 9. Criterios de aceptación

La validación solo se considera satisfactoria si:

- Los backups y sus checksums se verifican y existe copia externa.
- Ambos perfiles se han revisado manualmente y los artefactos se compilan sin errores.
- La Manta se flashea por DFU desde el CB1 y mantiene comunicación estable con Klipper.
- La instalación CB1 termina con ambos servicios activos y Klipper `READY`.
- Se han comprobado sensores, BLTouch, homing y movimientos.
- Se ha probado la extracción y restauración en un entorno separado.
- No quedan errores relevantes en logs ni cambios inesperados en configuración.

Registrar fecha, versiones, commits, SHA256, resultados y cualquier incidencia. No declarar validado un paso que no se haya probado realmente en el hardware.

## 10. Alcance de las pruebas automatizadas

Las GitHub Actions ejecutan sintaxis Bash, ShellCheck y pruebas simuladas. El test de backup valida el archivo de fixture, su checksum, estructura y extracción; no restaura el sistema operativo real. Las pruebas del instalador simulan servicios y respuestas Moonraker. Las pruebas del gestor de firmware usan un `make` simulado y no compilan Klipper real.
