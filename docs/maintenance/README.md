# Mantenimiento y actualizaciones

**Guía paso a paso · 06 / 08 — Mantenimiento**

[01 Hardware](../hardware/README.md)  ·  [02 Instalación](../installation/README.md)  ·  [03 Configuración](../configuration/README.md)  ·  [04 Periféricos](../peripherals/README.md)  ·  [05 Migración](../migration/README.md)  ·  **06 Mantenimiento**  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

[⌂ Inicio del proyecto](../../README.md) · [← Migración](../migration/README.md) · [Siguiente → Recuperación](../recovery/README.md)

Esta sección explica cómo mantener la Ender 3 V2 con BIGTREETECH Manta E3EZ + CB1 con procedimientos seguros, verificables y separados por componente.

## Menú de mantenimiento

| Ruta | Para qué sirve |
|---|---|
| [Diagnóstico](../../scripts/diagnose.sh) | Recoger el estado del sistema sin modificarlo |
| [Copias de seguridad](../recovery/README.md) | Preparar y verificar copias antes de intervenir |
| [Scripts de mantenimiento](../../scripts/README.md) | Consultar las herramientas incluidas en el repositorio |
| [Actualizador automático de MCU](https://github.com/Gusimayer/Ender3-V2-Klipper/blob/maintenance/update-system-v2/docs/maintenance/GUIA-USO-SCRIPTS.md) | Actualizar la Manta STM32G0B1 y la MCU Linux CB1 desde su rama específica |

> **Importante:** el actualizador automático de MCU está publicado en la rama `maintenance/update-system-v2`, no en `main`. Es para la combinación Ender 3 V2 + Manta E3EZ STM32G0B1 + CB1. Lee la guía completa y sigue sus comprobaciones antes de ejecutarlo. Requiere supervisión presencial.

## Capas que deben tratarse por separado

1. Sistema operativo Debian/Armbian del CB1.
2. Klipper host.
3. Moonraker.
4. Mainsail.
5. Crowsnest y otros servicios auxiliares.
6. Firmware de la MCU Linux del CB1.
7. Firmware STM32G0B1 de la Manta E3EZ.

Una actualización de Klipper host no implica que deban flashearse de inmediato las MCU. Comprobar comunicación, logs y compatibilidad funcional antes de decidirlo.

## Diagnóstico de solo lectura

Usar [scripts/diagnose.sh](../../scripts/diagnose.sh) para recoger una fotografía del sistema. Revisar el informe y retirar los datos privados antes de compartirlo.

## Copias de seguridad

Antes de actualizar un componente:
- Comprobar que no hay una impresión activa.
- Revisar el estado Git y conservar los cambios locales.
- Crear un backup fechado.
- Verificar gzip, estructura TAR y SHA256.
- Comprobar que el destino tiene espacio suficiente.

El backup no es una imagen completa de microSD ni demuestra por sí solo que se haya probado una restauración bare-metal.

## Estado de mantenimiento registrado

El 19 de diciembre de 2026 se actualizó Klipper host y se verificó la comunicación con ambas MCU. El firmware de la Manta y del CB1 se conservó en aquella fase. Consulta [Configuración](../configuration/README.md) y el [historial](../../CHANGELOG.md) para el detalle de versiones y comprobaciones.

## Seguridad

No reiniciar ni detener servicios durante una impresión. No flashear firmware por simple diferencia de versión. Mantener separados los perfiles de compilación de la MCU STM32 y de la MCU Linux CB1.

---

[⌂ Inicio](../../README.md) · [← Migración](../migration/README.md) · [Siguiente → Recuperación](../recovery/README.md)
[