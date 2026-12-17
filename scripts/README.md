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
