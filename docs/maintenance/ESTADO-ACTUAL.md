# Estado actual del actualizador automático

**Última revisión:** 19 de diciembre de 2026  
**Rama:** `maintenance/update-system-v2`  
**Commit revisado:** `06497665104415b265fb29fb0247e7624b7ee4d5`  
**Equipo:** Ender 3 V2 + BIGTREETECH Manta E3EZ (STM32G0B1) + CB1  
**Estado general:** candidato en validación; todavía no autorizado para ejecutar la fase modificadora `--update`.

## 1. Estado de GitHub y CI

La rama de trabajo apunta al commit `06497665104415b265fb29fb0247e7624b7ee4d5` (`docs: add controlled hardware validation protocol`).

La ejecución GitHub Actions **#97 — Shell validation** terminó correctamente (`success`). Pasaron:
- Sintaxis Bash.
- Smoke tests de CLI.
- Pruebas simuladas de transacción del instalador CB1.
- Pruebas de preparación de microSD Manta.
- Pruebas del gestor de firmware aislado.
- Pruebas de fases del orquestador de actualización.
- Pruebas de archivo, checksum y extracción del backup de prueba.
- ShellCheck con severidad error.

Estas pruebas se ejecutan con mocks/fixtures en CI. No prueban el hardware real, el APT real del CB1, el flasheo físico ni la restauración real del sistema.

## 2. Script que se debe probar

El objetivo es **`scripts/update_system.sh` de esta rama**, no los scripts locales homónimos de `~/migration-tools`.

- Blob SHA revisado: `521949213752a8db392bed661e49bfd688f642d4`.
- `--check`: diagnóstico de solo lectura y simulación APT con caché local. No instala, no descarga índices, no compila y no modifica archivos.
- `--update`: flujo modificador y por fases. Realiza backup, puede actualizar paquetes APT elegibles, prepara firmware Manta para flasheo manual y, en una segunda ejecución, puede instalar el ejecutable MCU Linux del CB1.
- No reinicia automáticamente el CB1 y no flashea automáticamente la Manta.
- Las exclusiones APT incluyen kernel, DTB, U-Boot y `armbian-firmware`.

## 3. Datos ya comprobados del CB1

En el equipo se había registrado:
- Hostname: `bigtreetech-cb1`.
- Sistema: Armbian 26.11.9 Trixie; `ID=armbian`, `VERSION_CODENAME=trixie`.
- Arquitectura: ARM64.
- Kernel: `7.0.2-vendor-sunxi64`.
- Servicios Klipper, klipper-mcu, Moonraker y Crowsnest activos en la última comprobación comunicada.
- Klipper Host: `v0.14.0-17-g9ef7a5b0`.
- Firmware Manta: `v0.13.0-628-g373f200ca`.
- Firmware MCU Linux CB1: `v0.13.0-636-g293e1e9d`.
- Moonraker: `v0.11.0-11-g73e8d797`.

La auditoría APT independiente ya realizada el 19-12-2026 no encontró paquetes elegibles: `0 upgraded, 0 newly installed, 0 to remove`; `armbian-plymouth-theme` quedó retenido. Esta auditoría se hizo con un script local distinto y **no equivale a ejecutar el `--check` del repositorio**.

## 4. Identificación del CB1 mediante Device Tree

La salida obtenida directamente en el CB1 confirma:
- Modelo: `BigTreeTech CB1`.
- Compatible: `bigtreetech,cb1` y `allwinner,sun50i-h616`.
- El sistema operativo se identifica como Armbian (`ID=armbian`), no como la imagen vendor.

Se ha adaptado `check_platform()` para aceptar el identificador de placa específico `bigtreetech,cb1` en `/proc/device-tree/compatible` o el modelo exacto `BigTreeTech CB1`, manteniendo Trixie, ARM64 y detección de la Manta como requisitos independientes. No se acepta el hostname ni el SoC H616 genérico como prueba suficiente.

Se añadieron fixtures CI para comprobar:
- Aceptación de Armbian cuando el Device Tree identifica explícitamente el CB1.
- Rechazo de una placa H616 genérica sin identificador CB1.

```bash
printf '%s\n' '--- Device Tree model ---'
tr -d '\0' </proc/device-tree/model 2>/dev/null; echo
printf '%s\n' '--- Device Tree compatible ---'
tr '\0' '\n' </proc/device-tree/compatible 2>/dev/null
```

## 5. Perfiles de firmware y artefactos

Ya se comprobó:
- `~/klipper-firmware` no existe todavía.
- No se encontraron binarios `klipper.bin`, `klipper.elf` ni `klipper_mcu` en los directorios inspeccionados.
- `~/migration-backup/klipper/.config` es la semilla histórica Linux CB1 y contiene los símbolos esperados (Linux process, 50 MHz, VID/PID y número de serie).
- `~/klipper/.config` es una configuración AVR ATmega2560; no debe reutilizarse como perfil CB1 ni Manta.
- La primera configuración Manta/CB1 mediante `firmware_manager.sh` todavía requiere revisión manual de `menuconfig`. No aceptar perfiles automáticamente sin validar sus opciones contra el hardware.

## 6. Próximos pasos — orden obligatorio

1. Confirmar CI verde para la nueva validación de Device Tree.
2. Obtener el repositorio de esta rama en el CB1 (no ejecutar el script homónimo de `~/migration-tools`) y ejecutar **solo**:
   `bash scripts/update_system.sh --check`.
3. Revisar la salida completa. No ejecutar `--update` si falla una comprobación, si hay una impresión activa o si el estado real no coincide.
4. Antes de cualquier operación modificadora, revisar el backup privilegiado, verificar su checksum y extracción y disponer de una copia externa. Revisar también el procedimiento de recuperación.
5. Revisar y configurar por separado los perfiles Manta y CB1; compilar y verificar manifiestos, hashes y artefactos antes de cualquier instalación.
6. Solo tras completar y aprobar las fases anteriores, realizar la validación controlada de APT, flasheo manual Manta e instalación CB1 descrita en `VALIDACION-CONTROLADA.md`.

## 7. Regla de registro

Actualizar este documento y `VALIDACION-CONTROLADA.md` después de cada prueba real, indicando fecha, comando exacto, resultado observado y si fue CI simulado o hardware real. No marcar como completado ningún paso que no se haya ejecutado y verificado.
