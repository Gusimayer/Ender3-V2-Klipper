# Instalación del sistema BTT CB1

**Guía paso a paso · 02 / 08 — Instalación**

[01 Hardware](../hardware/README.md)  ·  **02 Instalación**  ·  [03 Configuración](../configuration/README.md)  ·  [04 Periféricos](../peripherals/README.md)  ·  [05 Migración](../migration/README.md)  ·  [06 Mantenimiento](../maintenance/README.md)  ·  [07 Recuperación](../recovery/README.md)  ·  [08 Scripts](../../scripts/README.md)

---

## Imagen utilizada

La instalación actual se realizó con la imagen oficial BIGTREETECH CB1 Debian 13 Klipper:

```text
CB1_Debian13_Klipper_kernel7.0_20260430.img.xz
Release: V3.1.0
SHA256: 4219a3c582a777e96a0cf46d6516c4e8037d7709225c0e9c648dddc2dcdd5afc
```

El SHA256 de la imagen descargada se comparó con el publicado por BIGTREETECH y coincidió.

## Preparación de la microSD

1. Descargar la imagen oficial correspondiente al CB1.
2. Verificar el SHA256 antes de grabarla.
3. Grabar la imagen con Raspberry Pi Imager u otra herramienta fiable de escritura de imágenes.
4. Expulsar la tarjeta de forma segura.
5. Insertar la microSD en el CB1 y encender la máquina.

La tarjeta utilizada era una microSD de 16 GB nominales. Tras el primer arranque, el sistema mostró una partición BOOT FAT de 256 MB y una raíz ext4 de aproximadamente 14,2 GB.

### Nota sobre Windows y las particiones

Windows no siempre muestra o asigna letra a las particiones creadas por imágenes Linux. La partición raíz ext4 no es legible de forma nativa por Windows. Que el Explorador no muestre la partición Linux no significa que la grabación haya fallado.

En esta instalación se verificó la tabla de particiones desde Ubuntu en una máquina virtual, conectando el lector mediante USB passthrough. Se identificaron:
- Partición 1: 256 MB, FAT, etiqueta BOOT.
- Partición 2: ext4, raíz del sistema.

No inicializar ni formatear una tarjeta porque Windows no reconozca la partición ext4.

## Configuración previa de red

La partición BOOT contiene `system.cfg` y `armbianEnv.txt`. El archivo `system.cfg` permite establecer los parámetros de red inalámbrica de la imagen.

Ejemplo de formato, usando valores propios:

```ini
WIFI_SSID='NOMBRE_DE_RED'
WIFI_PASSWD='CONTRASEÑA_WIFI'
```

No guardar contraseñas reales en este repositorio ni en capturas o logs públicos. Editar el archivo localmente y retirar cualquier credencial antes de compartirlo.

En `armbianEnv.txt` se conservó la configuración original de la imagen BTT, incluido el DTB:

```ini
fdtfile=sun50i-h616-bigtreetech-cb1-sd.dtb
```

No añadir overlays ni cambiar parámetros de arranque sin una necesidad concreta. Esta unidad funciona headless; no necesita una pantalla conectada al CB1 para administrarse.

## Primer arranque verificado

Después del primer arranque se pudo acceder por SSH. El sistema informó:

| Elemento | Valor observado |
|---|---|
| Release BTT | V3.1.0-26.05.0-trunk |
| Debian | 13.4 (Trixie) |
| Kernel | 7.0.2-vendor-sunxi64 |
| Arquitectura | aarch64 |
| Hostname inicial | bigtreetech-cb1 |
| Usuario de administración | biqu |

La interfaz Wi-Fi quedó activa. Los valores IP son propios de la red local y no se fijan en esta documentación.

### Cambio de huella SSH tras reinstalar

Al reinstalar el sistema en la misma IP, el cliente SSH de Windows mostró una advertencia de cambio de clave de host. Era esperable porque la instalación nueva generó una clave SSH distinta.

Se retiró la entrada antigua del archivo known_hosts con:

```powershell
ssh-keygen -R DIRECCION_IP_DEL_CB1
```

Después se volvió a conectar y se verificó/aceptó la nueva huella presentada por el CB1. No aceptar una huella nueva en una red no confiable sin verificar el motivo.

## Comprobaciones recomendadas

Después del primer acceso:

```bash
cat /etc/os-release
uname -a
hostname
ip -brief address
lsblk -f
systemctl --no-pager --type=service --state=running
ls -l /dev/serial/by-id/
```

Confirmar especialmente que el dispositivo USB de la Manta aparece bajo `/dev/serial/by-id/` antes de iniciar la validación de Klipper.

---

## Navegación del proyecto

[⌂ Inicio](../../README.md) · [← Hardware](../hardware/README.md) · [Siguiente → 03 · Configuración](../configuration/README.md)

[Índice de documentación](../README.md) · [Índice técnico](../README.md)
