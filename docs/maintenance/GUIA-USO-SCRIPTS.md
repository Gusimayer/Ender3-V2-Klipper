# Actualizador de firmware — guía paso a paso

Esta guía explica cómo usar el actualizador desde el menú, sin conocimientos previos de Linux.

## Qué hace

Actualiza exclusivamente:
- Firmware STM32G0B1 de la Manta E3EZ, por USB DFU.
- MCU Linux del CB1, sustituyendo el ejecutable de Klipper cuando corresponde.

Antes crea un backup de las rutas seleccionadas del CB1. Comprueba los requisitos, solicita confirmaciones antes de las operaciones delicadas y verifica que Klipper vuelve a READY.

No actualiza Armbian/Debian ni las aplicaciones Klipper. Actualiza Klipper Host, Moonraker, Mainsail, Crowsnest, KlipperScreen y, cuando está habilitado, **System Packages** desde **Mainsail → Update Manager**. En Moonraker, System Packages depende de `enable_system_updates`.

> Este procedimiento es específico para Ender 3 V2 + Manta E3EZ STM32G0B1 + CB1 con Debian 13 Trixie ARM64. No lo uses en otras impresoras o placas.

## Antes de empezar

1. No debe haber una impresión activa ni pausada. Espera a que Mainsail indique **Ready**.
2. Mantén la impresora y el CB1 con alimentación estable.
3. Comprueba que tienes espacio libre y conserva un backup reciente fuera del CB1.
4. Antes de programar las MCU, actualiza desde Mainsail → Update Manager los componentes de Klipper que correspondan. Si aparece **System Packages**, revisa primero la lista de paquetes. No aceptes actualizaciones de kernel, DTB, U-Boot o `armbian-firmware` sin un procedimiento específico validado para CB1.
5. Conéctate al CB1 por SSH con tu usuario normal (en el equipo de referencia, `biqu`). No entres como root.

## Descargar o actualizar el repositorio

Si todavía no tienes el repositorio en el CB1:

~~~bash
git clone --branch maintenance/update-system-v2 --single-branch https://github.com/Gusimayer/Ender3-V2-Klipper.git ~/Ender3-V2-Klipper
cd ~/Ender3-V2-Klipper
~~~

Si ya existe:

~~~bash
cd ~/Ender3-V2-Klipper
git status --short --branch
~~~

Continúa solo si no tienes cambios locales que debas conservar. Después:

~~~bash
git pull --ff-only origin maintenance/update-system-v2
~~~

Si Git informa de conflictos, divergencia o cambios locales, detente y conserva esos cambios. No utilices `git reset --hard` ni `git clean`.

## Abrir el menú

Desde la carpeta del repositorio:

~~~bash
bash scripts/update_system.sh
~~~

El menú ofrece:

| Opción | Función |
|---|---|
| 1. Actualizar firmware | Backup y actualización supervisada de ambas MCU |
| 2. Comprobación previa | Comprueba los requisitos sin modificar nada |
| 3. Diagnóstico | Muestra datos técnicos para investigar problemas |
| 4. Estado de firmware | Muestra perfiles y artefactos compilados |
| 5. Ayuda paso a paso | Muestra instrucciones breves |
| 6. Salir | Cierra el menú |

### Paso 1 — Comprobar antes de actualizar

Selecciona **2**.

- Si termina con **COMPROBACIÓN COMPLETADA**, vuelve al menú.
- Si aparece **ERROR**, no sigas con la opción 1. Guarda el mensaje completo para revisarlo.

La comprobación verifica placa, versión del sistema, servicios principales, estado READY, impresión inactiva y conexión de la Manta. No instala ni modifica nada.

### Paso 2 — Actualizar firmware

Selecciona **1** y lee los mensajes de la pantalla.

El procedimiento:
1. Comprueba los requisitos y solicita permisos administrativos cuando los necesita.
2. Crea y verifica un backup.
3. Prepara y compila el firmware STM32G0B1 de la Manta.
4. Si la Manta necesita actualizarse, solicita la confirmación exacta `FLASH MANTA DFU` y la programa por USB. No necesita microSD ni pulsar botones.
5. Comprueba que la Manta vuelve a conectarse y que Klipper alcanza READY.
6. Se detiene para que revises Mainsail. Cuando veas **Ready** y la Manta conectada, escribe exactamente la confirmación que solicite el programa.
7. Prepara el ejecutable MCU Linux del CB1. Si hace falta sustituirlo, solicita confirmación.
8. Comprueba que Klipper vuelve a READY y completa el ciclo.

El programa puede omitir una programación cuando detecta que el firmware ya coincide con el perfil/versión que espera. Eso es normal.

**No escribas una confirmación si no has comprobado la condición que describe.** Si algo no coincide, cancela y pide revisión.

## Después de actualizar

En Mainsail comprueba:
- Estado **Ready** y ausencia de errores.
- Conexión y versiones de ambas MCU.
- Temperaturas y sensores.
- BLTouch: despliegue, retracción y respuesta.
- Homing y movimientos X/Y/Z supervisados, empezando con movimientos pequeños.
- Cámara y ADXL345, si están instalados.
- Una impresión de prueba supervisada antes de volver al uso normal.

La validación de movimiento e impresión después de este ciclo sigue pendiente de realizarse en la máquina.

## Si aparece un error

- Detente; no repitas una operación de firmware a ciegas.
- Conserva el mensaje completo y los logs que indique el programa.
- No borres ni edites `~/klipper-firmware/update-state/phase`.
- No apagues ni reinicies el CB1 durante DFU o instalación.
- No ejecutes el actualizador como root ni uses `sudo bash scripts/update_system.sh`.
- Si no estás seguro de una confirmación, no la introduzcas.

El backup se guarda en `~/backups/ender3-v2/`. Incluye rutas seleccionadas y datos de recuperación, pero no es una imagen completa de la microSD ni una restauración bare-metal probada. Copia el archivo y su checksum fuera del CB1.

## Comandos avanzados

Para uso habitual, utiliza el menú. Estos comandos se reservan para diagnóstico y recuperación controlada:

~~~bash
bash scripts/update_system.sh --check
bash scripts/update_system.sh --update-all
bash scripts/update_system.sh --update
bash scripts/update_system.sh --recover-manta-dfu /ruta/al/log-dfu.log
~~~

El actualizador requiere supervisión presencial. No lo programes con cron ni con temporizadores systemd.

Consulta la [documentación de Moonraker sobre actualizaciones del sistema](https://moonraker.readthedocs.io/en/stable/configuration/#update_manager): System Packages solo aparece cuando la función está habilitada.
