#!/usr/bin/env bash
#
# prepare_manta_sd.sh — stage a verified Manta firmware.bin for manual SD flash.
# Does not mount, write to, or reboot the printer.
set -Eeuo pipefail
export LC_ALL=C
umask 077

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $# -eq 1 ]] || die "Uso: $0 /ruta/al/klipper-manta-stm32g0b1.bin"
SRC="$(readlink -f -- "$1")"
[[ -f "$SRC" && -s "$SRC" ]] || die "No existe el artefacto Manta indicado."
command -v sha256sum >/dev/null || die "sha256sum no disponible."
ROOT="${FIRMWARE_ROOT:-${HOME:-/home/biqu}/klipper-firmware}"
STAGE="$ROOT/artifacts/manta/sd-card-staging/$(date '+%Y%m%d-%H%M%S')-${BASHPID}"
mkdir -p "$(dirname "$STAGE")"
mkdir -m 700 -- "$STAGE"
TMP="$STAGE/firmware.bin.partial"
install -m 600 "$SRC" "$TMP"
cmp -s "$SRC" "$TMP" || die "La copia temporal no coincide con el binario original."
mv -- "$TMP" "$STAGE/firmware.bin"
(
    cd "$STAGE"
    sha256sum firmware.bin > SHA256SUMS
    sha256sum --check SHA256SUMS
)
printf 'Preparación microSD completada: %s\n' "$STAGE"
printf 'Copia manualmente firmware.bin a la raíz de la microSD de la Manta.\n'
printf 'Después expulsa la tarjeta de forma segura, insértala en la Manta y realiza el ciclo de alimentación manual.\n'
printf 'Este script no ha escrito en la tarjeta ni ha reiniciado la impresora.\n'
