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

## Próximos scripts

Los scripts de backup y actualización se diseñarán después de revisar el diagnóstico real. No se debe ejecutar ningún actualizador que todavía no haya sido probado específicamente en esta instalación.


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

El procedimiento crea primero una copia con `backup.sh`, actualiza los índices
APT, vuelve a simular las actualizaciones y exige escribir `ACTUALIZAR` antes
de instalar.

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
- No flashea la Manta, no cambia el firmware del CB1 y no reinicia.

Este es el primer borrador operativo. Debe ejecutarse inicialmente solo con
`--check`; el modo `--update` no se utilizará hasta revisar el resultado
del diagnóstico en el CB1 y validar el comportamiento de APT en esta imagen.

---

## Navegación del proyecto

[⌂ Inicio](../README.md) · [← Recuperación](../docs/recovery/README.md) · [Siguiente → Fin de la ruta](../README.md)

[Índice de documentación](../README.md) · [Historial de cambios](../CHANGELOG.md)
