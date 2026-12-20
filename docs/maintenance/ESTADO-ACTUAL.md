# Estado actual del actualizador de mantenimiento

**Última revisión:** 20 de diciembre de 2026  
**Repositorio:** `Gusimayer/Ender3-V2-Klipper`  
**Rama:** `maintenance/update-system-v2`  
**Equipo de referencia:** Ender 3 V2 + BIGTREETECH Manta E3EZ (STM32G0B1) + BIGTREETECH CB1  
**Sistema:** Armbian 26.11.9 / Debian 13 Trixie / ARM64

## 1. Resultado de la ejecución real

El 20 de diciembre de 2026 se ejecutó el ciclo inicial del actualizador en el CB1 de referencia. El proceso terminó en fase `COMPLETE`.

| Etapa | Resultado observado |
|---|---|
| Identificación de plataforma | CB1, Trixie y ARM64 reconocidos |
| Salud inicial | Servicios activos, Klipper READY e impresión en standby |
| SCHED_FIFO | Prueba privilegiada completada y política original restaurada |
| Backup | Archivo privilegiado creado y verificado |
| APT | Índices actualizados; no hubo paquetes elegibles en esa ejecución |
| Compilación Manta | Artefacto generado, manifiesto y SHA256 validados |
| Manta | Flasheo USB DFU completado; reenumeración y Klipper READY |
| Compilación CB1 | ELF AArch64 generado y dependencias comprobadas |
| MCU Linux CB1 | Instalación transaccional completada; binario anterior conservado |
| Verificación final | Klipper READY confirmado por Moonraker; CB1 no reiniciado |

### Firmware instalado

Fuente Klipper: commit `9ef7a5b018ce7e5c35ea1a5f25ffe332d9bf9247` (`v0.14.0-17-g9ef7a5b0`).

**Manta STM32G0B1**
- Perfil: `~/klipper-firmware/profiles/manta-stm32g0b1/.config`.
- Opciones: STM32G0B1, bootloader 8 KiB, cristal 8 MHz, USB PA11/PA12.
- Artefacto SHA256: `5cc95b75ffc584c09dc526359ee57e1b30140b4573e708bab420aab16f5f4d4e`.
- DFU descargó 47 384 bytes en `0x08002000`; el log contiene `File downloaded successfully`; la Manta volvió a enumerarse y Klipper READY se verificó.

**MCU Linux CB1**
- Configuración SHA256: `90b68e5e57ad3d0b73e0baf6f4f913ffc44fa79a14e2a94cf3de59a8bd41af7c`.
- Artefacto: `/home/biqu/klipper-firmware/artifacts/cb1/20261220-135311-17879-9ef7a5b0/klipper-mcu-cb1`.
- SHA256 instalado: `cd717729a50478155a9d7a3b32b08816cd85fdd395f1388733d5e648c0f057a7`.
- Binario anterior conservado: `/usr/local/bin/klipper_mcu.previous-20261220-135312-17963`.
- Resultado: sustitución atómica completada; el instalador esperó hasta confirmar Klipper READY y no reinició el CB1.

La versión visual de ambas MCU en Mainsail después de la instalación debe registrarse en la lista funcional de cierre. El hash del ejecutable CB1 y el retorno a READY están comprobados; la confirmación visual de la versión es una comprobación adicional.

## 2. Backup realizado

- Archivo: `~/backups/ender3-v2/bigtreetech-cb1-full-backup-20261220-122032-2264.tar.gz`.
- SHA256: `9a5f15b2137ed1406ee5ff85d063e24d1ab6e49fd2b7c3f718c99099ef6d0aca`.
- El script validó gzip, estructura TAR y checksum lateral.

El backup contiene rutas seleccionadas, no es una imagen completa de la microSD, no contiene todos los paquetes .deb y no se ha probado una restauración bare-metal. Debe conservarse también fuera del CB1.

## 3. Menú interactivo y alcance actual

La entrada normal es:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

El menú actual ofrece:
1. Actualizar firmware: backup + Manta STM32G0B1 por USB DFU + MCU Linux CB1.
2. Comprobación previa, solo lectura.
3. Diagnóstico del sistema.
4. Estado de firmware y perfiles.
5. Ayuda paso a paso.
6. Salir.

La opción 1 actualiza exclusivamente las dos MCU. **Ya no ejecuta APT**. Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen se mantienen desde Mainsail → Update Manager. Allí también puede aparecer System Packages si `enable_system_updates` está habilitado en Moonraker. Revisa la lista antes de actualizar y no apliques kernel, DTB, U-Boot o `armbian-firmware` sin un procedimiento validado para CB1.

Se mantienen las confirmaciones:
- `FLASH MANTA DFU`, si la Manta necesita firmware nuevo.
- `MANTA VERIFICADA`, después de comprobar visualmente Mainsail.
- `INSTALAR CB1 MCU`, si cambia el ejecutable instalado.

Tras una ejecución completa, una nueva opción 1 requiere `INICIAR NUEVO CICLO`. Para evitar operaciones innecesarias, la implementación compara el commit/perfil Manta con el artefacto anterior y la versión comunicada por Klipper; para CB1 compara el SHA256 del binario instalado con el nuevo artefacto.

La guía de uso para principiantes está en [GUIA-USO-SCRIPTS.md](GUIA-USO-SCRIPTS.md) y es el punto de entrada recomendado.

## 4. Correcciones de seguridad y robustez

- Flasheo Manta por USB DFU, sin microSD ni botón.
- Recuperación DFU restringida a logs que demuestran descarga completa y sistema READY; no repite escritura.
- Orquestador normal con sudo solo para operaciones privilegiadas.
- Preflight SCHED_FIFO antes del backup/firmware y antes de sustituir el MCU CB1.
- Backup privilegiado con manifiesto, gzip, estructura TAR y SHA256.
- Instalador CB1 conserva el binario anterior y usa sustitución atómica.
- Espera de hasta 45 segundos, consultando Moonraker, para distinguir un arranque lento (`startup`) de un fallo real.
- Nuevo modo `--update-all` que avanza por todas las fases en una sesión y conserva puntos de control.
- Omite la reescritura de Manta cuando commit y configuración coinciden con el artefacto anterior y Klipper informa que esa versión ya está cargada.
- Omite la sustitución CB1 cuando el SHA256 ya coincide.

## 5. Estado de validación

**Validado en el hardware de referencia:**
- Identificación CB1/Trixie/ARM64.
- Preflight SCHED_FIFO.
- Backup privilegiado y verificación de archivo.
- APT sin paquetes elegibles en el ciclo registrado.
- Flasheo Manta USB DFU y vuelta a comunicación.
- Instalación real del ejecutable MCU Linux CB1.
- Servicios activos y Klipper READY confirmado.
- Sin reinicio automático del CB1.

**Pendiente de registrar:**
- Confirmación visual en Mainsail de las dos MCU después de la instalación.
- Comprobación funcional posterior de temperaturas y sensores.
- BLTouch, homing y movimientos supervisados.
- Impresión de prueba supervisada.
- Prueba de restauración del backup en un entorno separado.

La opción de menú y la ejecución de todas las fases en una sesión tienen cobertura de pruebas simuladas. El comportamiento de omisión de firmware idéntico en futuros ciclos debe observarse en una próxima ejecución real. Las pruebas CI no simulan una avería eléctrica, recuperación bare-metal ni una impresión física.

## 6. Comandos

~~~bash
# Abrir menú
bash scripts/update_system.sh

# Preflight solo lectura
bash scripts/update_system.sh --check

# Ciclo completo supervisado
bash scripts/update_system.sh --update-all

# Diagnóstico
bash scripts/diagnose.sh

# Estado de perfiles
bash scripts/firmware_manager.sh --status
~~~

El menú/actualizador no es una tarea desatendida. No debe programarse en cron o con un temporizador systemd.
