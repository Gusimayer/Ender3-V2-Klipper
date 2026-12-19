# Mantenimiento y actualizaciones

**Guía paso a paso de descarga, instalación y ejecución:** [GUIA-USO-SCRIPTS.md](GUIA-USO-SCRIPTS.md). Incluye cómo copiar los archivos al CB1, dónde colocarlos, comandos y opciones, permisos y advertencias de seguridad.

## Objetivo

Mantener la Ender 3 V2 con BIGTREETECH Manta E3EZ + CB1 mediante procedimientos verificables, separados por componente y con recuperación disponible antes de cualquier operación de riesgo.

## Capas que deben tratarse por separado

1. Sistema operativo Debian/Armbian del CB1.
2. Klipper host (Python en el CB1).
3. Moonraker.
4. Mainsail (archivos estáticos servidos por Nginx).
5. Crowsnest y otros servicios auxiliares.
6. Firmware de la MCU Linux del CB1.
7. Firmware STM32G0B1 de la Manta E3EZ.

Una actualización de Klipper host no implica que deban flashearse de inmediato las MCU. Comprobar comunicación, logs y compatibilidad funcional antes de decidirlo.

## Diagnóstico de solo lectura

Usar [scripts/diagnose.sh](../../scripts/diagnose.sh) para recoger una fotografía del sistema. El script consulta versiones, repositorios, servicios, dispositivos MCU, espacio y estado APT desde la caché local. No ejecuta `apt update`, no instala paquetes, no reinicia servicios ni modifica archivos.

```bash
chmod +x diagnose.sh
./diagnose.sh
```

Revisar el informe antes de compartirlo y eliminar credenciales, tokens, direcciones privadas y otros datos sensibles.

## Copias de seguridad

Antes de actualizar un componente:
- Comprobar que no hay una impresión activa.
- Revisar el estado Git y conservar los cambios locales.
- Crear un backup fechado.
- Verificar gzip y estructura tar, y calcular SHA256.
- Comprobar que el destino tiene espacio suficiente.

El script [backup.sh](../../scripts/backup.sh) respalda los datos de impresión y árboles de trabajo de componentes presentes. Para una operación de mantenimiento con privilegios, usar [backup_full.sh](../../scripts/backup_full.sh) mediante `sudo`: incluye el ejecutable CB1 `klipper_mcu`, unidades systemd y configuración del sistema/red/arranque que esté presente; valida gzip, estructura tar y SHA256. El archivo puede contener credenciales y queda protegido con permisos privados. Ninguno de estos backups equivale a una imagen completa de microSD ni demuestra que la restauración haya sido probada.

## Actualización registrada — 19 de diciembre de 2026

Equipo: Ender 3 V2, BIGTREETECH Manta E3EZ (STM32G0B1) y CB1, Debian 13 Trixie ARM64.

### Estado de la plataforma después de la actualización

| Componente | Estado registrado |
|---|---|
| Host Klipper | `v0.14.0-17-g9ef7a5b0` |
| Firmware MCU Manta | `v0.13.0-628-g373f200ca` |
| Firmware MCU Linux CB1 | `v0.13.0-636-g293e1e9d` |
| Moonraker | `v0.11.0-11-g73e8d797` |
| KlipperScreen | `v0.4.8-60-gc198419f` |
| Crowsnest | `v5.0.12-3-g13d772b1` |
| Mainsail | Se descargó y verificó el paquete 2.19.0; confirmar despliegue y versión efectiva en la interfaz antes de darlo por aplicado. |

La actualización del host Klipper fue confirmada por la API de Moonraker: estado `ready`, versión `v0.14.0-17-g9ef7a5b0`. La conexión con la Manta y la MCU Linux CB1 estaba activa. En el fragmento de estadísticas revisado no se observaron bytes inválidos; se contabilizaron 9 retransmisiones en Manta y 0 en CB1. Este dato aislado no demuestra un fallo.

Moonraker quedó activo, conectado a Klipper, sin componentes fallidos ni avisos reportados por `/server/info`. KlipperScreen y Crowsnest se reiniciaron y se verificó que quedaron activos; la pantalla se comprobó visualmente.

### Firmware de las MCU

No se flashearon las MCU durante esta actualización. Ambas conservan firmware v0.13 y comunican correctamente con el host Klipper v0.14. Se mantiene esta decisión hasta validar movimiento, homing, BLTouch y una impresión supervisada, o hasta que exista una necesidad funcional concreta.

No actualizar el firmware STM32 por simple diferencia de versión. Mantener separados el perfil/binario Linux del CB1 y el perfil/binario STM32G0B1 de la Manta.

### Sistema operativo y kernel

No se ejecutó una actualización general APT ni se cambió el kernel, DTB o U-Boot de la CB1. La auditoría encontró un conjunto amplio de paquetes actualizables, incluyendo componentes críticos del sistema; la simulación no se consideró autorización suficiente para aplicar una actualización masiva. El kernel observado continúa siendo `7.0.2-vendor-sunxi64`.

El actualizador `scripts/update_system.sh` es un borrador conservador para paquetes Debian y no debe considerarse validado para esta instalación. Ejecutar inicialmente solo `--check`; revisar su simulación y las exclusiones antes de usar `--update`. Las actualizaciones del kernel/DTB/U-Boot y de `armbian-firmware` requieren un procedimiento independiente y recuperación probada.

## Orden recomendado para futuras actualizaciones

1. Diagnóstico de solo lectura y comprobación de impresión inactiva.
2. Backup verificado.
3. Actualizar un único componente de aplicación cada vez.
4. Reiniciar solo el servicio afectado.
5. Comprobar estado del servicio, conexión Klipper–MCU y logs.
6. Validar sensores/sonda y después realizar pruebas funcionales controladas.
7. Registrar versiones reales y cualquier incidencia.

## Perfiles de firmware MCU (en desarrollo)

El gestor [firmware_manager.sh](../../scripts/firmware_manager.sh) mantiene worktrees independientes para la Manta STM32G0B1 y la MCU Linux del CB1. Cada perfil tiene su propio `.config` y su propio directorio de compilación, evitando que el cambio de arquitectura de una MCU sobrescriba el perfil de la otra o el `~/klipper/.config` activo.

Comandos disponibles:

```bash
./scripts/firmware_manager.sh --status
./scripts/firmware_manager.sh --configure manta
./scripts/firmware_manager.sh --configure cb1
./scripts/firmware_manager.sh --build manta
./scripts/firmware_manager.sh --build cb1
```

La primera configuración abre `make menuconfig`; el perfil CB1 usa como semilla el `.config` histórico de `~/migration-backup/klipper/.config`, que debe revisarse. La compilación archiva el artefacto, la configuración, el commit y SHA256, con referencias `current` y `previous`. Este gestor **no flashea la Manta, no instala `klipper_mcu`, no reinicia servicios y no sustituye el actualizador integral**. Se encuentra en fase de revisión; no ejecutar en la impresora hasta completar validación estática y pruebas controladas.

## Preparación e instalación de firmware MCU (en desarrollo)

El flujo se ha separado en tres herramientas para que compilar no implique instalar:

1. [firmware_manager.sh](../../scripts/firmware_manager.sh): configura y compila cada perfil aislado.
2. [prepare_manta_sd.sh](../../scripts/prepare_manta_sd.sh): crea una carpeta de preparación con el nombre exacto `firmware.bin` y verifica la copia. El usuario copia manualmente ese archivo a la raíz de la microSD y realiza el ciclo de alimentación.
3. [install_cb1_mcu.sh](../../scripts/install_cb1_mcu.sh): instalador explícito del ejecutable Linux CB1. Verifica arquitectura AArch64, SHA256, estado Klipper y ausencia de impresión; conserva el ejecutable anterior, detiene los servicios en orden, sustituye atómicamente y comprueba la reconexión. Si la comprobación falla, restaura el binario previo e intenta recuperar los servicios.

El instalador CB1 es una herramienta independiente y **no se ejecuta desde el gestor de compilación ni desde APT**. Exige confirmación escrita. No reinicia el sistema. Antes de usar cualquiera de estas herramientas en el equipo real deben completarse la revisión del código, los tests de ShellCheck y una prueba de recuperación controlada. No ejecutar todavía sobre la impresora operativa.

## Servicios: comprobaciones útiles

```bash
systemctl is-active klipper klipper-mcu moonraker crowsnest nginx
systemctl --failed --no-pager
journalctl -u klipper -n 100 --no-pager
journalctl -u moonraker -n 100 --no-pager
journalctl -u crowsnest -n 100 --no-pager
```

No reiniciar ni detener servicios mientras se ejecuta una impresión.

## Futuro actualizador

El actualizador automático solo se considerará listo cuando incluya detección de plataforma, estado Git limpio o tratamiento explícito de cambios, backup verificado, simulación revisable, autorización explícita, comprobaciones post-actualización y recuperación documentada. No debe flashear MCU ni actualizar kernel automáticamente.
