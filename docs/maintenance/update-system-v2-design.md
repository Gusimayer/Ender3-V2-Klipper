# Diseño inicial de mantenimiento v2 — Ender 3 V2 / Manta E3EZ / CB1

> **Documento histórico de diseño.** Esta propuesta describe la arquitectura inicial del actualizador. Algunas decisiones fueron sustituidas durante la implementación: en particular, el flasheo operativo de la Manta utiliza USB DFU y no el procedimiento microSD que aparece en las secciones de este documento. Para instalar y ejecutar los scripts, sigue [la guía operativa vigente](GUIA-USO-SCRIPTS.md) y consulta [el estado actual](ESTADO-ACTUAL.md).

## Estado original

Especificación inicial que dio lugar a la rama `maintenance/update-system-v2`. Sus diagramas y alternativas se conservan como registro de diseño, no como una lista de instrucciones ejecutables. La implementación actual incorpora fases persistentes, backup, APT selectivo, flasheo Manta por USB DFU y sustitución transaccional del MCU Linux CB1.

## Objetivos de diseño

- Mantener un único punto de entrada: `scripts/update_system.sh --update`.
- Mantener `--check` como diagnóstico local, sin red ni cambios.
- Dejar las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest y KlipperScreen en Mainsail Update Manager.
- Gestionar APT permitido y las dos MCU con perfiles, artefactos y verificaciones independientes.
- Detenerse ante cualquier error o estado ambiguo.
- No reiniciar automáticamente.
- No flashear la Manta ni reemplazar el ejecutable CB1 sin confirmación explícita.

## Flujo actual implementado

1. Preflight de plataforma, servicios, MCU, estado de impresión, espacio y APT.
2. Prueba SCHED_FIFO y backup privilegiado verificado.
3. APT selectivo, con simulación y confirmación cuando hay paquetes elegibles.
4. Compilación aislada de la Manta STM32G0B1.
5. Flasheo directo USB DFU con confirmación `FLASH MANTA DFU`.
6. Espera de reenumeración de MCU, Moonraker READY e impresión inactiva.
7. Pausa de revisión en Mainsail.
8. Compilación del ejecutable Linux MCU CB1.
9. Instalación transaccional con confirmación `INSTALAR CB1 MCU`, respaldo versionado y rollback ante errores detectables.
10. Verificación de Klipper READY y estado inactivo; fase final COMPLETE.

La Manta se flashea desde el CB1; no requiere microSD ni pulsar botones. La utilidad `prepare_manta_sd.sh` se conserva como alternativa manual separada, no como paso del flujo DFU.

## Perfiles independientes

El gestor usa `~/klipper` como origen y mantiene worktrees/configuraciones separados bajo `~/klipper-firmware/` para Manta y CB1. La compilación no instala ni flashea por sí misma. El repositorio Klipper de origen debe estar limpio y los worktrees deben corresponder al mismo commit.

Parámetros obligatorios:
- Manta: STM32G0B1, bootloader 8 KiB, cristal 8 MHz y USB PA11/PA12.
- CB1: Linux process, reloj 50 MHz, USB VID 0x1d50, PID 0x614e y número de serie 12345.

## Estado, recuperación y límites

La fase se guarda en `~/klipper-firmware/update-state/phase`. No borrar ni editar manualmente. La recuperación DFU solo reconcilia el estado si el log acredita descarga completa y el dispositivo ya volvió a READY; no repite el flasheo.

Las pruebas CI son simulaciones. El backup no es una imagen completa de microSD ni demuestra recuperación bare-metal. La versión actual finaliza en COMPLETE y todavía no expone un comando seguro de nuevo ciclo recurrente.

Para el procedimiento reproducible, confirmaciones, errores y requisitos, consulta la guía operativa vigente.
