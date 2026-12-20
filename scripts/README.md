# Scripts

Herramientas de diagnóstico, copia de seguridad y mantenimiento de la Ender 3 V2 con Manta E3EZ y CB1.

## diagnose.sh

Primer script del proyecto. Genera un informe de solo lectura con:
- Sistema operativo, kernel, arquitectura, almacenamiento y memoria.
- Revisiones Git y estado de los repositorios de Klipper y componentes.
- Estado de servicios systemd.
- Dispositivos serie de las MCU y socket de Klipper.
- Paquetes actualizables según la caché APT local.
- Simulación `apt-get -s upgrade`, sin instalar ni retirar paquetes.

No necesita `sudo`, no ejecuta `apt update`, no reinicia servicios, no modifica archivos ni flashea firmware.

### Ejecución

Desde el CB1, una vez descargado el script:

```bash
chmod +x diagnose.sh
./diagnose.sh
```

Ayuda:

```bash
./diagnose.sh --help
```

El informe se imprime en pantalla. Antes de compartirlo públicamente, revisa y elimina cualquier dato privado que pudiera aparecer.

## Guía completa

Consulta [la guía de instalación y uso](../docs/maintenance/GUIA-USO-SCRIPTS.md) para descargar el conjunto completo, conservar la estructura de carpetas, instalarlo en el CB1 y conocer las opciones de cada herramienta.

## update_system.sh

Actualizador conservador de paquetes Debian para la imagen BIGTREETECH CB1 con Debian 13 Trixie.

### Modo de comprobación

```bash
./update_system.sh --check
```

Utiliza la caché APT local para simular las actualizaciones. No refresca índices,
no instala ni elimina paquetes y no requiere `sudo`.

### Modo de actualización

Descarga ambos scripts en el mismo directorio y ejecútalo desde allí:

```bash
./update_system.sh --update
```

El procedimiento utiliza `backup_full.sh` (ubicado junto a `update_system.sh`), actualiza los índices APT, vuelve a simular las actualizaciones y exige escribir exactamente `ACTUALIZAR APT` antes de instalar. La Manta se flashea directamente por USB DFU con `make flash`, previa confirmación `FLASH MANTA DFU`; el firmware MCU del CB1 requiere después su confirmación independiente `INSTALAR CB1 MCU`.

### Exclusiones y límites de seguridad

- Excluye expresamente `linux-image-vendor-sunxi64`,
  `linux-dtb-vendor-sunxi64` y
  `linux-u-boot-bigtreetech-cb1-vendor`.
- Excluye `armbian-firmware` para revisión independiente.
- Respeta los paquetes retenidos mediante `apt-mark hold`.
- Solo solicita actualizar paquetes ya instalados (`--only-upgrade`).
- Cancela si la simulación propone eliminar paquetes o actualizar paquetes
  que no estaban en la lista autorizada.
- No ejecuta `full-upgrade` ni `dist-upgrade`.
- No actualiza Klipper, Moonraker ni componentes Git.
- Flashea la Manta por USB DFU mediante `make flash FLASH_DEVICE=/dev/serial/by-id/...`, después de validar el artefacto y recibir confirmación expresa.
- Verifica la reenumeración de la MCU y el retorno de Klipper a `READY`; deja una pausa antes de actualizar la MCU CB1.
- Si una interrupción deja `MANTA_DFU_FLASHING` pese a que el log acredita la descarga completa y Klipper está `READY`, `--recover-manta-dfu <log>` permite reconciliar la fase sin volver a flashear.
- La fase CB1 instala el ejecutable Linux MCU mediante el instalador transaccional, con confirmación independiente.
- El actualizador se ejecuta como usuario normal y eleva privilegios con `sudo` solo en las operaciones que lo necesitan, incluida la instalación de la MCU CB1.
- Antes del backup, APT o firmware, comprueba como root que el kernel permite `SCHED_FIFO` a la prioridad que usa Klipper; si falla, cancela sin modificar el sistema.
- Después de APT y antes de cada compilación MCU, vuelve a comprobar Klipper `READY`, comunicación MCU, servicios y estado de impresión.
- El instalador repite la prueba `SCHED_FIFO` antes de detener servicios y cancela sin sustituir el ejecutable si falla.
- No reinicia automáticamente el CB1.

La implementación candidata de `--update` coordina APT, backup, compilación y flasheo Manta por USB DFU, pausa de verificación, reanudación y actualización CB1. El estado se conserva en `~/klipper-firmware/update-state/phase`. Sigue en revisión y no debe ejecutarse en la impresora operativa hasta completar pruebas controladas de fallo y recuperación. Consulta la guía completa para el procedimiento y sus límites.
