# Migración Bookworm → Debian 13 Trixie

Se conserva la instalación Bookworm en su microSD original como recuperación. El backup `ender3-pre-migration.tar.gz` fue verificado con `gzip -t` antes de extraerlo en el nuevo CB1.

La restauración se realizó de forma selectiva: configuración de impresora y macros desde backup, conservando la configuración nueva de Moonraker y los componentes provisionados por la imagen BTT.

No se restauran los binarios `out/klipper.bin` ni los perfiles `.config` antiguos como firmware de la Manta: pertenecían a la MCU Linux del CB1. El archivo `eddy.cfg` residual queda excluido porque esta máquina utiliza BLTouch y no tiene BTT Eddy instalado.