# Estado actual del actualizador de mantenimiento

**Última revisión:** 20 de diciembre de 2026  
**Repositorio:** `Gusimayer/Ender3-V2-Klipper`  
**Rama:** `maintenance/update-system-v2`  
**Equipo de referencia:** Ender 3 V2 + BIGTREETECH Manta E3EZ (STM32G0B1) + BIGTREETECH CB1  
**Sistema:** Armbian 26.11.9 / Debian 13 Trixie / ARM64  
**Estado:** ciclo de actualización inicial completado en el CB1 de referencia. CI verde para el código del actualizador en el commit `00d32fa`.

## 1. Resultado de la ejecución real

El 20 de diciembre de 2026 se ejecutó el flujo coordinado en el CB1 de referencia. La secuencia alcanzó la fase final `COMPLETE`.

| Etapa | Resultado observado |
|---|---|
| Identificación de plataforma | CB1, Trixie y ARM64 reconocidos |
| Salud inicial | Servicios activos, Klipper READY e impresión en standby |
| SCHED_FIFO | Prueba privilegiada completada y política original restaurada |
| Backup | Archivo privilegiado creado y verificado |
| APT | Índices actualizados; no se encontraron paquetes elegibles para upgrade en esa ejecución |
| Compilación Manta | Artefacto generado, manifiesto y SHA256 validados |
| Manta | Flasheo USB DFU completado; Manta reenumerada y Klipper READY |
| Compilación CB1 | ELF AArch64 generado y dependencias comprobadas |
| MCU Linux CB1 | Instalación transaccional completada; binario anterior conservado |
| Verificación final | Instalador confirmó Klipper READY; CB1 no reiniciado |

### Firmware instalado

El host Klipper de referencia utiliza el commit fuente:

`9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247` (`v0.14.0-17-g9ef7a5b0`).

**Manta STM32G0B1**
- Perfil: `~/klipper-firmware/profiles/manta-stm32g0b1/.config`.
- Configuración: STM32G0B1, bootloader 8 KiB, cristal 8 MHz, USB PA11/PA12.
- Artefacto: `klipper-manta-stm32g0b1.bin`.
- SHA256: `5cc95b75ffc584c09dc526359ee57e1b30140b4573e708bab420aab16f5f4d4e`.
- Resultado: DFU descargó 47 384 bytes en la dirección configurada `0x08002000`; el log contiene `File downloaded successfully`; la Manta volvió a enumerarse y Klipper READY fue verificado.

**MCU Linux CB1**
- Perfil: `~/klipper-firmware/profiles/cb1-linux/.config`.
- Configuración SHA256: `90b68e5e57ad3d0b73e0baf6f4f913ffc44fa79a14e2a94cf3de59a8bd41af7c`.
- Artefacto compilado: `/home/biqu/klipper-firmware/artifacts/cb1/20261220-135311-17879-9ef7a5b0/klipper-mcu-cb1`.
- SHA256 del artefacto instalado: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- Binario anterior: `/usr/local/bin/klipper_mcu`, SHA256 `9173c1385ca1c7e91e606646faec801a4f9c34dcb18ddcb902abdf83a8296e9a`.
- Backup de rollback conservado: `/usr/local/bin/klipper_mcu.previous-20261220-135312-17963`.
- Resultado: sustitución atómica completada; servicios arrancados; la nueva espera de disponibilidad confirmó Klipper READY dentro del plazo máximo de 45 segundos; no se reinició el CB1.

La instalación del CB1 es real y el ejecutable tiene el SHA256 del artefacto. La versión visible en Mainsail después de la instalación debe comprobarse como parte de la inspección de cierre; la confirmación READY del instalador por sí sola no equivale a una comprobación visual de la etiqueta de versión.

## 2. Backup realizado

Backup privilegiado del ciclo:

- Archivo: `~/backups/ender3-v2/bigtreetech-cb1-full-backup-20261220-122032-2264.tar.gz`.
- SHA256: `9a5f15b2137ed1406ee5ff85d063e24d1ab6e49fd2b7c3f718c99099ef6d0aca`.
- El propio script validó gzip y la estructura TAR y generó un checksum lateral.
- Se omitieron sockets temporales de Moonraker/Klipper, como corresponde a archivos de socket que no forman parte de una restauración.

Este backup contiene rutas seleccionadas, configuración y binarios necesarios para recuperación; no es una imagen completa de la microSD, no contiene todos los paquetes .deb y no se ha probado una restauración bare-metal. Debe conservarse también fuera del CB1.

## 3. Correcciones relevantes del actualizador

- La Manta se flashea por USB DFU, no por microSD. La ruta usa `make flash` con el dispositivo serie identificado por `/dev/serial/by-id/`.
- Se añadió recuperación controlada de estado DFU para un log que pruebe que la descarga terminó y un equipo que ya volvió a READY; la recuperación no vuelve a flashear.
- El orquestador se ejecuta como usuario normal y utiliza sudo solo para operaciones privilegiadas.
- La comprobación SCHED_FIFO se ejecuta antes del backup/APT y antes de sustituir el MCU CB1; restaura la política original.
- El instalador CB1 conserva el binario anterior y usa sustitución atómica.
- La espera posterior de Klipper ahora consulta Moonraker durante un máximo de 45 segundos. Evita tratar un primer estado `startup` como fallo inmediato.
- Las pruebas simuladas incluyen arranque retardado, fallos de instalación y rollback.

## 4. Estado persistente y alcance de reutilización

La fase final queda guardada en:

`~/klipper-firmware/update-state/phase`

Valor esperado tras la ejecución completada: `COMPLETE`.

En esta versión, una nueva llamada a `bash scripts/update_system.sh --update` con la fase `COMPLETE` comprueba la salud y termina sin repetir el ciclo. No existe todavía una interfaz segura para iniciar un segundo ciclo recurrente; no borrar ni editar manualmente el archivo de fase.

El actualizador actual coordina un ciclo inicial de actualización de paquetes y despliegue de ambos firmware. Para futuras actualizaciones repetibles se necesita diseñar una gestión de ciclos que detecte cambios de versión/commit, determine si cada MCU necesita realmente firmware nuevo y evite reflasheos innecesarios o rechazos por binarios idénticos.

## 5. Qué está validado y qué sigue pendiente

**Validado en el hardware de referencia:**
- Identificación CB1/Trixie/ARM64.
- Backup privilegiado y verificación del archivo.
- Preflight SCHED_FIFO.
- Ausencia de paquetes APT elegibles en el ciclo registrado.
- Flasheo Manta USB DFU y vuelta a comunicación.
- Instalación real del ejecutable MCU Linux CB1.
- Servicios activos y Klipper READY confirmado por Moonraker.
- Ausencia de reinicio del sistema durante el ciclo.

**Pendiente de registrar después del despliegue de ambos firmware:**
- Confirmación visual en Mainsail de las dos MCU mostrando la versión esperada.
- Comprobación funcional posterior de temperaturas y sensores.
- BLTouch, homing y movimientos supervisados.
- Impresión de prueba supervisada.
- Prueba de restauración del backup en un entorno separado. No restaurar sobre el CB1 operativo durante esa prueba.

## 6. CI y límites de las pruebas

El commit `00d32fa` obtuvo CI satisfactorio: sintaxis Bash, smoke tests, transacción/rollback simulado del instalador, staging Manta, gestor de firmware, fases del orquestador, backup de prueba y ShellCheck. Las pruebas utilizan mocks y fixtures. No reproducen un flasheo físico, pérdida eléctrica, recuperación bare-metal ni una impresión real.

La ejecución en el equipo de referencia aporta una validación de hardware adicional para el ciclo completado, pero no convierte las pruebas simuladas en una garantía de recuperación ante cualquier fallo físico.

## 7. Comandos operativos

Desde `~/Ender3-V2-Klipper`:

~~~bash
# Mostrar opciones
bash scripts/update_system.sh --help

# Comprobación sin cambios
bash scripts/update_system.sh --check

# Diagnóstico de solo lectura
bash scripts/diagnose.sh

# Inspeccionar perfiles/artefactos
bash scripts/firmware_manager.sh --status

# Reanudar una fase pendiente del ciclo actual
bash scripts/update_system.sh --update
~~~

El comando de actualización debe ejecutarse como usuario normal, con supervisión y siguiendo [la guía paso a paso](GUIA-USO-SCRIPTS.md). No utilizarlo como tarea programada.

