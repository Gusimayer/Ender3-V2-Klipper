# Scripts — menú de herramientas

**Guía paso a paso · 08 / 08 — Scripts**

[01 Hardware](../docs/hardware/README.md)  ·  [02 Instalación](../docs/installation/README.md)  ·  [03 Configuración](../docs/configuration/README.md)  ·  [04 Periféricos](../docs/peripherals/README.md)  ·  [05 Migración](../docs/migration/README.md)  ·  [06 Mantenimiento](../docs/maintenance/README.md)  ·  [07 Recuperación](../docs/recovery/README.md)  ·  **08 Scripts**

---

[⌂ Inicio del proyecto](../README.md) · [← Recuperación](../docs/recovery/README.md) · [Siguiente → Historial](../CHANGELOG.md)

Este apartado reúne las herramientas disponibles para administrar la Ender 3 V2 con Manta E3EZ + CB1.

## Menú de scripts

| Herramienta | Función | Tipo |
|---|---|---|
| [diagnose.sh](diagnose.sh) | Informe de sistema, servicios, repositorios, MCU y estado APT en caché | Solo lectura |
| [backup.sh](backup.sh) | Copia de seguridad de datos y árboles de trabajo seleccionados | Modifica: crea backup |
| [update_system.sh](update_system.sh) | Herramienta histórica de mantenimiento de paquetes; revisar su estado en la rama actual antes de usar | Requiere revisión |
| [Actualizador automático de MCU](https://github.com/Gusimayer/Ender3-V2-Klipper/tree/maintenance/update-system-v2/scripts) | Firmware Manta STM32G0B1 por USB DFU y MCU Linux CB1 | Rama específica |

## Actualizador automático de MCU

La implementación actualizada está en la rama `maintenance/update-system-v2`. No está incorporada en `main`.

[**Abrir la guía para principiantes del actualizador**](https://github.com/Gusimayer/Ender3-V2-Klipper/blob/maintenance/update-system-v2/docs/maintenance/GUIA-USO-SCRIPTS.md)

La herramienta de esa rama incluye menú interactivo, comprobación previa, backup, confirmaciones, control de estado y comprobación de Klipper READY. Solo actualiza el firmware de las dos MCU: no realiza APT ni reinicia automáticamente el CB1. Requiere supervisión presencial y es exclusiva del hardware documentado.

## diagnose.sh

El diagnóstico recoge sistema operativo, kernel, arquitectura, almacenamiento, memoria, repositorios Git, servicios y dispositivos serie. No instala paquetes ni reinicia servicios.

Ejecución desde la carpeta del repositorio:

```bash
bash scripts/diagnose.sh
```

Antes de compartir el informe, retira credenciales, IP privadas y cualquier dato sensible.

## backup.sh

Consulta primero las opciones disponibles:

```bash
bash scripts/backup.sh --help
```

No confundas el backup de rutas seleccionadas con una imagen completa de la microSD.

## Reglas de seguridad

- No ejecutar herramientas de mantenimiento mientras haya una impresión activa o pausada.
- No anteponer `sudo` al actualizador completo.
- No flashear una MCU por simple diferencia de versión.
- No intercambiar el firmware de STM32G0B1 con el ejecutable MCU Linux del CB1.
- Ante un error durante una fase de firmware, detenerse y conservar los logs.

---

[⌂ Inicio](../README.md) · [← Recuperación](../docs/recovery/README.md) · [Siguiente → Historial](../CHANGELOG.md)
