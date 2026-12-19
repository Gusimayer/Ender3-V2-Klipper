# Diseño de mantenimiento v2 — Ender 3 V2 / Manta E3EZ / CB1

## Estado

Implementación candidata en revisión en la rama `maintenance/update-system-v2`. Esta especificación no autoriza ni ejecuta actualizaciones, compilaciones, flasheos ni reinicios en la impresora. Las pruebas CI son simulaciones aisladas y no sustituyen una validación controlada en hardware.

Rama de trabajo: `maintenance/update-system-v2`.

## Objetivos

- Mantener un único punto de entrada de actualización: `scripts/update_system.sh --update`.
- Mantener `--check` como diagnóstico local, sin red ni cambios.
- Dejar las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen en Mainsail Update Manager. El script no las duplica.
- Gestionar APT permitido y las dos MCU con perfiles, artefactos y verificaciones independientes.
- Detenerse ante cualquier error o estado ambiguo.
- No reiniciar automáticamente.
- No flashear la Manta ni reemplazar el ejecutable CB1 sin confirmación explícita.

## Orden de las fases

1. Preflight completo.
2. Backup verificado.
3. Actualización APT selectiva y simulada.
4. Preparación y compilación del firmware Manta E3EZ.
5. Entrega manual del firmware Manta a la tarjeta microSD y pausa del flujo.
6. Reanudación tras el arranque manual de la placa y verificación de comunicación.
7. Compilación independiente de la MCU Linux del CB1.
8. Instalación transaccional del ejecutable CB1, con copia del anterior y posibilidad de restauración.
9. Verificación de servicios, estado Klipper y comunicación de ambas MCU.
10. Registro del resultado y hashes.

La fase de Manta precede siempre a la fase CB1. Si la Manta no supera su verificación, el proceso no continúa con CB1.

## Punto de control manual de la Manta

El método previsto inicialmente es microSD, documentado por BIGTREETECH para Manta E3EZ:

- El artefacto de Klipper se genera como `klipper.bin`.
- Se conserva el original con nombre versionado y SHA256.
- Se prepara una copia llamada `firmware.bin` para la raíz de la tarjeta.
- El usuario realiza la transferencia y el ciclo de alimentación manualmente.
- El script no interpreta el mero cambio de nombre a `FIRMWARE.CUR` como prueba suficiente de éxito.
- La reanudación exige comprobar que el MCU STM32G0B1 vuelve a aparecer y que Klipper informa de estado `ready`.

La implementación debe documentar que el firmware compilado se entrega para instalación; no automatiza el acceso físico a la tarjeta ni el reinicio. La tarjeta debe contener `firmware.bin` en su raíz; el usuario realiza el ciclo de alimentación manual.

## Perfiles de compilación independientes

Directorio de trabajo previsto: `~/klipper-firmware/`. Se ha añadido `scripts/firmware_manager.sh` como gestor aislado de perfiles. Crea un worktree Git independiente por MCU para que cada una tenga su propio `.config` y directorio `out/`; nunca usa el `.config` ni el `out/` activos de `~/klipper`.

- `profiles/manta-stm32g0b1/.config`
- `profiles/cb1-linux/.config`
- `artifacts/manta/current/` y `artifacts/manta/previous/`
- `artifacts/cb1/current/` y `artifacts/cb1/previous/`
- `manifests/`

Cada perfil se configura con `--configure manta|cb1`, que abre `make menuconfig`, valida las opciones obligatorias y guarda el `.config` separado. `--build manta|cb1` restaura esa configuración en su worktree, compila y archiva artefacto, `.config`, commit de origen, versión y SHA256. El gestor mantiene enlaces `current` y `previous`. No flashea, no instala el ejecutable CB1, no reinicia servicios ni modifica los binarios activos. Nunca se comparte el `~/klipper/.config` activo como almacenamiento de ambos perfiles.

### Perfil CB1 recuperado

Se ha recuperado `~/migration-backup/klipper/.config`, con:

- `CONFIG_MACH_LINUX=y`
- `CONFIG_CLOCK_FREQ=50000000`
- USB VID `0x1d50`
- USB PID `0x614e`
- número de serie `12345`

Este archivo se conserva como referencia de configuración. No se afirma que coincida exactamente con el ejecutable instalado, porque no se dispone del `.config` de la compilación original.

El ejecutable actualmente instalado se conserva como referencia binaria:
`/usr/local/bin/klipper_mcu`

SHA256 observado: `9173c1385ca1c7e91e606646faec801a4f9c34dcb18ddcb902abdf83a8296e9a`.

### Perfil Manta E3EZ

Parámetros confirmados por el usuario y la documentación consultada:

- Arquitectura STM32.
- MCU STM32G0B1.
- Bootloader de 8 KiB.
- Cristal externo de 8 MHz.
- USB PA11/PA12.

Símbolos Kconfig confirmados en el árbol local: `CONFIG_MACH_STM32=y`, `CONFIG_MACH_STM32G0B1=y`, `CONFIG_STM32_FLASH_START_2000=y`, `CONFIG_STM32_CLOCK_REF_8M=y` y `CONFIG_STM32_USB_PA11_PA12=y`. El `.config` completo debe generarse con la revisión local mediante Kconfig y validarse antes de compilar; no se debe fabricar manualmente ni asumir valores adicionales.

## Backup y recuperación

Se ha añadido `scripts/backup_full.sh` como backup privilegiado previo a APT. Incluye datos/repositorios del usuario, el ejecutable `/usr/local/bin/klipper_mcu`, unidades systemd y configuración de sistema/red/arranque presente. El archivo queda con permisos privados porque puede contener credenciales. Verifica gzip, estructura tar y SHA256. No es una imagen de microSD ni demuestra por sí solo que la restauración haya sido probada. El backup anterior `backup.sh` se conserva como copia de datos de usuario. La versión ampliada deberá seguir documentando:

1. Datos y configuración de la impresora.
2. Repositorios y estado Git.
3. Ejecutable actual `/usr/local/bin/klipper_mcu`.
4. Unidades y overrides systemd relacionados con Klipper.
5. Configuración de red y sistema necesaria para reconstruir servicios, evitando publicar secretos.
6. Información de versiones, paquetes, kernel, DTB y dispositivos MCU.

Cada archivo de backup debe tener manifiesto, tamaño y SHA256. El archivo comprimido se verifica con `gzip -t` y `tar -tzf`; se genera un manifiesto con inventario de paquetes, kernel, rutas incluidas, hash del ejecutable MCU y estado Git de repositorios seleccionados. Los archivos y el directorio final quedan restringidos (0600/0700). El script falla si falta una ruta obligatoria o si la creación/verificación del archivo no termina correctamente.

La prueba automatizada `tests/backup-archive.sh` crea un sistema de archivos ficticio en un directorio temporal, genera el backup, valida checksum, permisos y estructura, extrae el TAR.GZ y compara varios archivos recuperados con sus originales. También comprueba que la ausencia del ejecutable obligatorio impide producir un archivo de backup. Esto valida el archivo y una recuperación selectiva desde un fixture; **no** es una restauración completa del sistema real.

No se sobrescriben backups anteriores. Se aplicará retención solo cuando esté definida y nunca borrará la única copia válida.

## APT

- Ejecutar `apt-get update` solo en la fase `--update`.
- Obtener candidatos mediante una función que propague errores; evitar process substitution que oculte el código de salida.
- Simular la transacción completa y validar que no haya eliminaciones, paquetes nuevos ni cambios en paquetes protegidos.
- Excluir como mínimo kernel, DTB, U-Boot de CB1 y `armbian-firmware`.
- Respetar paquetes retenidos.
- Mostrar la lista exacta y exigir confirmación escrita antes de instalar.
- Ejecutar comprobaciones DPKG y de servicios después de APT.

## Seguridad de ejecución

- Plataforma limitada a esta Ender 3 V2 con BIGTREETECH CB1, Debian Trixie ARM64 y Manta STM32G0B1.
- Rechazar ejecución durante una impresión activa o pausada; exigir respuesta válida de Moonraker, Klipper en `ready` y `print_stats.state` en `standby`, `complete` o `cancelled`. Esta comprobación ya está incorporada en `update_system.sh`.
- Rechazar repositorios Git con cambios no respaldados o, alternativamente, registrar y respaldar explícitamente esos cambios.
- No continuar si Klipper, Moonraker o las MCU están en estado inesperado.
- No ejecutar `make clean` como parte del flujo.
- No usar `make flash` en la fase Manta inicial.
- No reemplazar `/usr/local/bin/klipper_mcu` sin guardar y verificar el binario previo.
- Instalar el ejecutable CB1 mediante copia temporal, verificación y sustitución atómica; conservar rollback.
- No reiniciar automáticamente ni apagar la impresora.

## Verificación posterior

La verificación debe distinguir entre:

- Compilación correcta.
- Artefacto íntegro (SHA256).
- Firmware transferido a la placa.
- MCU detectada por el host.
- Comunicación Klipper activa.
- Estado Klipper `ready`.
- Validación funcional de sensores, BLTouch, movimiento e impresión.

El script puede comprobar automáticamente los estados de software y comunicación disponibles. No debe afirmar que el movimiento o una impresión están validados si el usuario no los ha probado.

## Alcance real y límites del backup

`backup_full.sh` es un archivo de recuperación de archivos y configuración, no una imagen completa del almacenamiento. Incluye como rutas obligatorias `printer_data`, el repositorio `klipper`, `/usr/local/bin/klipper_mcu`, la unidad `klipper-mcu.service` y archivos básicos de sistema (`os-release`, `fstab`, `hostname`, `hosts`). Añade cuando existen los directorios de aplicaciones seleccionados (Moonraker, Mainsail, Crowsnest, KlipperScreen y complementos), `/etc/systemd/system`, configuración de red, udev, defaults, Armbian y `/boot`.

El manifiesto registra el inventario de paquetes y versiones, pero no almacena los paquetes .deb ni una imagen de las particiones. Tampoco garantiza recuperar particiones, tabla de particiones, bootloader/U-Boot, firmware del almacenamiento, estado de hardware o cualquier ruta no incluida. Los contenidos que no estén presentes en la lista de rutas no se respaldan. La restauración de archivos de sistema requiere procedimiento manual y puede requerir reinstalar paquetes o reconstruir el medio de arranque.

Los backups pueden contener credenciales Wi-Fi, tokens y secretos de configuración. Deben mantenerse privados y no adjuntarse a incidencias públicas. La prueba CI confirma extracción y comparación de ficheros seleccionados en un fixture, no una recuperación bare-metal ni una restauración real del CB1.

## Estado de validación automatizada

En CI #44 (commit `c38a8f4`) pasó la validación de sintaxis Bash, smoke tests, pruebas transaccionales simuladas del instalador CB1, staging Manta, gestor de perfiles con compilador simulado, orquestador con dependencias simuladas, prueba de backup/extracción desde fixture y ShellCheck. Las pruebas no compilan firmware real ni operan servicios o MCU físicos. El CI no valida compatibilidad eléctrica, flasheo, instalación real del ejecutable CB1 ni impresión.

## Criterios para considerar v2 lista

- ShellCheck sin errores relevantes y Bash syntax check correcto.
- Pruebas con simulaciones o entorno de prueba, sin escribir en la impresora.
- Pruebas de rutas de error: APT falla, backup falla, compilación falla, hash no coincide, MCU no reaparece y rollback.
- Revisión manual de las listas APT y de los comandos de instalación.
- Documentación de instalación, uso, pausa/reanudación y recuperación.
- Ningún flasheo ni actualización real durante las pruebas de desarrollo.

## Datos pendientes antes de implementar los perfiles

- Confirmación Kconfig local completada para STM32G0B1: `MACH_STM32G0B1`, `STM32_FLASH_START_2000`, `STM32_CLOCK_REF_8M` y `STM32_USB_PA11_PA12`. La referencia de 8 MHz se expresa mediante `CONFIG_STM32_CLOCK_REF_8M=y`; `CLOCK_REF_FREQ` se deriva como 8000000. No confundir la referencia externa con `CONFIG_CLOCK_FREQ` (frecuencia de CPU).
- Definir una forma fiable de detectar impresión activa y estado `ready` mediante Moonraker.
- Definir los paths y permisos exactos para la tarjeta microSD si se decide automatizar la copia; la transferencia física seguirá siendo manual.
- Comprobar si la MCU Linux CB1 puede actualizarse con seguridad sin reiniciar todo el sistema y cómo se reiniciará solo `klipper-mcu` tras sustituir el ejecutable.
