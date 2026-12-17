# Mantenimiento y actualizaciones

## Objetivo original

El proyecto comenzó con la intención de crear un script para automatizar las actualizaciones de la Ender 3 V2. Durante la preparación se decidió instalar una imagen limpia y actual de BIGTREETECH Debian 13 Trixie en el CB1. El trabajo de actualización automática queda pendiente y se abordará sobre esta base ya documentada.

## Capas que deben tratarse por separado

1. Sistema operativo Debian/Armbian del CB1.
2. Klipper host.
3. Moonraker.
4. Mainsail y sus componentes.
5. Crowsnest y otros servicios auxiliares.
6. Firmware de la MCU Linux del CB1.
7. Firmware de la MCU STM32G0B1 de la Manta E3EZ.

No debe asumirse que una actualización de Klipper host requiere automáticamente actualizar el firmware de la Manta.

## Estado de partida

- Debian 13.4 Trixie.
- Kernel 7.0.2-vendor-sunxi64.
- Klipper host v0.13.0-636-g293e1e9d.
- Moonraker 1ed102e.
- Firmware actual de Manta reportado por Klipper: v0.13.0-628-g373f200ca.
- Comunicación estable de ambas MCU observada después de la migración.

## Requisitos para el futuro actualizador

El script deberá:
- Comprobar el sistema operativo y la arquitectura antes de actuar.
- Detectar repositorios, ramas, estado Git y cambios locales.
- Crear backups fechados de configuración y datos requeridos.
- Verificar los backups antes de continuar.
- Mostrar un resumen y detenerse ante condiciones inesperadas.
- Actualizar los componentes de forma explícita y controlada.
- Reiniciar servicios solo cuando sea necesario.
- Comprobar estado de servicios, MCU y logs después de cada fase.
- No flashear automáticamente el STM32 sin perfil de compilación, hardware y procedimiento de recuperación verificados.
- Registrar salida y errores de forma que el usuario pueda auditar el proceso.

Hasta que esas condiciones estén implementadas y probadas, no usar un actualizador automático en esta impresora.

## Comandos de diagnóstico de referencia

```bash
cat /etc/os-release
uname -a
systemctl --failed
systemctl status klipper moonraker crowsnest
ls -l /dev/serial/by-id/
```

Consultar logs de forma específica, por ejemplo:

```bash
journalctl -u klipper -n 100 --no-pager
journalctl -u moonraker -n 100 --no-pager
journalctl -u crowsnest -n 100 --no-pager
```

No compartir públicamente salidas que incluyan contraseñas, tokens, direcciones privadas o identificadores sensibles.
