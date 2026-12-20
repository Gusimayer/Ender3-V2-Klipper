# Ender 3 V2 — Centro de documentación

Bienvenido a la documentación de la Ender 3 V2 con BIGTREETECH Manta E3EZ + CB1.

Esta página funciona como menú principal. Entra en cada apartado, vuelve aquí con el enlace **⌂ Inicio**, o continúa al siguiente apartado mediante **Siguiente →**.

> **Estado del proyecto:** los documentos distinguen entre pasos comprobados en esta máquina y operaciones todavía pendientes. No des por validada una función solo porque exista su configuración.

## Menú principal

| Apartado | Qué encontrarás |
|---|---|
| [01 · Hardware](docs/hardware/README.md) | Placa Manta, CB1, MCU, pines, sensores, ventiladores y cámara |
| [02 · Instalación](docs/installation/README.md) | Imagen BTT, microSD, primer arranque, red y acceso SSH |
| [03 · Configuración](docs/configuration/README.md) | Klipper, Moonraker, Mainsail, MCU, macros y servicios |
| [04 · Periféricos](docs/peripherals/README.md) | BLTouch, ADXL345 y cámara |
| [05 · Migración](docs/migration/README.md) | Migración Bookworm → Debian 13 Trixie y restauración selectiva |
| [06 · Mantenimiento](docs/maintenance/README.md) | Diagnóstico, copias de seguridad y mantenimiento de firmware |
| [07 · Recuperación](docs/recovery/README.md) | Backups, restauración y precauciones de recuperación |
| [08 · Scripts](scripts/README.md) | Herramientas de diagnóstico, backup y actualización |

## Rutas guiadas

### Configurar la máquina desde cero
[Hardware →](docs/hardware/README.md) · [Instalación →](docs/installation/README.md) · [Configuración →](docs/configuration/README.md) · [Periféricos →](docs/peripherals/README.md)

### Mantener una instalación existente
[Diagnóstico y mantenimiento →](docs/maintenance/README.md) · [Scripts →](scripts/README.md) · [Recuperación →](docs/recovery/README.md)

### Actualizar el firmware de las MCU
El actualizador automático está disponible en la rama `maintenance/update-system-v2`. Es específico para Ender 3 V2 + Manta E3EZ STM32G0B1 + CB1 y requiere supervisión presencial.

[Ir a la guía del actualizador automático](https://github.com/Gusimayer/Ender3-V2-Klipper/blob/maintenance/update-system-v2/docs/maintenance/GUIA-USO-SCRIPTS.md)

No ejecutes un actualizador de firmware desde `main`: primero revisa la rama, la guía y las condiciones de validación. El menú de `main` enlaza a esta documentación; la rama de mantenimiento contiene la implementación más reciente del actualizador.

## Control de navegación

Al comienzo de cada apartado encontrarás una barra de progreso **01 / 08** con enlaces directos a las ocho secciones; la sección actual aparece resaltada. Al final de cada página encontrarás:
- **⌂ Inicio:** regresar a este menú principal.
- **← Anterior:** volver al apartado previo de la ruta.
- **Siguiente →:** avanzar al próximo apartado recomendado.

## Historial y estado
- [Changelog](CHANGELOG.md)
- [Índice técnico de documentación](docs/README.md)
