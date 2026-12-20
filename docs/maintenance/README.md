# Mantenimiento

## Empieza aquí

**[Guía paso a paso: actualizar el firmware de las MCU](GUIA-USO-SCRIPTS.md)**

Desde la raíz del repositorio, abre el menú:

~~~bash
cd ~/Ender3-V2-Klipper
bash scripts/update_system.sh
~~~

Primero usa la opción 2 (comprobación previa). Si todo está correcto, selecciona la opción 1 (actualizar firmware).

## Qué actualiza cada herramienta

| Componente | Dónde se mantiene |
|---|---|
| Klipper Host, Moonraker, Mainsail, Crowsnest, KlipperScreen | Mainsail → Update Manager |
| Paquetes del sistema operativo | Mainsail → Update Manager → System Packages, si `enable_system_updates` está habilitado en Moonraker |
| Firmware STM32G0B1 de Manta E3EZ | Actualizador de este repositorio |
| MCU Linux del CB1 | Actualizador de este repositorio |

El actualizador de este repositorio no ejecuta APT y no reinicia automáticamente el CB1. Antes de aplicar System Packages, revisa los paquetes propuestos; no actualices kernel, DTB, U-Boot o `armbian-firmware` sin un procedimiento específico validado para CB1.

## Seguridad

- No ejecutar durante una impresión activa o pausada.
- Mantener alimentación estable.
- Ejecutar como usuario normal, no anteponer `sudo` al comando completo.
- No apagar ni desconectar el CB1 o la Manta durante DFU o instalación.
- No borrar el estado persistente `~/klipper-firmware/update-state/phase`.
- Si aparece un error, detenerse y conservar el mensaje y los logs.
- No automatizar con cron o temporizadores: necesita supervisión presencial.

## Documentos técnicos

- [Estado actual y alcance](ESTADO-ACTUAL.md)
- [Protocolo de validación](VALIDACION-CONTROLADA.md)
- [Diseño de la herramienta](update-system-v2-design.md)
