#!/usr/bin/env bash
#
# backup_full.sh — Privileged, verified recovery archive for Ender 3 V2 / CB1.
# Run through sudo. The archive is private (0600) because it may contain
# Wi-Fi credentials, printer secrets and other system configuration.
#
set -Eeuo pipefail
export LC_ALL=C
umask 077

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "${EUID}" -eq 0 ]] || fail "Ejecuta este script mediante sudo."
command -v tar >/dev/null || fail "tar no disponible."
command -v gzip >/dev/null || fail "gzip no disponible."
command -v sha256sum >/dev/null || fail "sha256sum no disponible."

BACKUP_USER="${SUDO_USER:-}"
[[ -n "$BACKUP_USER" && "$BACKUP_USER" != root ]] || fail "No se pudo identificar al usuario que invocó sudo."
ROOT_PREFIX=""
if [[ "${BACKUP_TEST_MODE:-0}" == 1 ]]; then
    [[ "${CI:-}" == true && "$EUID" -eq 0 ]] || fail "El modo de prueba solo se permite como root dentro de CI."
    ROOT_PREFIX="${BACKUP_TEST_ROOT:?Falta BACKUP_TEST_ROOT}"
    [[ "$ROOT_PREFIX" == /tmp/* && -d "$ROOT_PREFIX" ]] || fail "BACKUP_TEST_ROOT debe ser un directorio temporal existente bajo /tmp."
    ROOT_PREFIX="$(realpath -e -- "$ROOT_PREFIX")"
    [[ "$ROOT_PREFIX" != / && "$ROOT_PREFIX" == /tmp/* ]] || fail "BACKUP_TEST_ROOT no es seguro."
    BACKUP_HOME="${BACKUP_TEST_HOME:?Falta BACKUP_TEST_HOME}"
    [[ "$BACKUP_HOME" =~ ^/home/[a-zA-Z0-9._-]+$ ]] || fail "BACKUP_TEST_HOME debe ser un HOME simple bajo /home."
else
    BACKUP_HOME="$(getent passwd "$BACKUP_USER" | cut -d: -f6)"
fi
[[ -n "$BACKUP_HOME" && -d "$ROOT_PREFIX$BACKUP_HOME" ]] || fail "No se encontró el HOME de $BACKUP_USER."

STAMP="$(date '+%Y%m%d-%H%M%S')-${BASHPID}"
DEST_DIR="${ROOT_PREFIX}${BACKUP_HOME}/backups/ender3-v2"
ARCHIVE="${DEST_DIR}/$(hostname -s)-full-backup-${STAMP}.tar.gz"
PARTIAL="${ARCHIVE}.partial"
CHECKSUM="${ARCHIVE}.sha256"
MANIFEST="$(mktemp)"
PATHS_FILE="$(mktemp)"
cleanup() {
    rm -f -- "$MANIFEST" "$PATHS_FILE"
    [[ ! -e "$PARTIAL" ]] || printf 'AVISO: archivo parcial conservado: %s\n' "$PARTIAL" >&2
}
trap cleanup EXIT

mkdir -p "$DEST_DIR"
chown "$BACKUP_USER":"$(id -gn "$BACKUP_USER")" "$DEST_DIR"
chmod 700 "$DEST_DIR"
[[ ! -e "$ARCHIVE" && ! -L "$ARCHIVE" && ! -e "$PARTIAL" && ! -L "$PARTIAL" ]] || fail "El destino del archivo ya existe."
[[ ! -e "$CHECKSUM" && ! -L "$CHECKSUM" ]] || fail "El destino del checksum ya existe."
FREE_KB="$(df -Pk "$DEST_DIR" | awk 'NR==2 {print $4}')"
[[ "$FREE_KB" =~ ^[0-9]+$ ]] && (( FREE_KB >= 1048576 )) || fail "Se requiere al menos 1 GiB libre."

# Mandatory recovery-critical files. If any is missing, do not claim a full backup.
REQUIRED=(
    "$BACKUP_HOME/printer_data"
    "$BACKUP_HOME/klipper"
    /usr/local/bin/klipper_mcu
    /etc/systemd/system/klipper-mcu.service
    /etc/os-release
    /etc/fstab
    /etc/hostname
    /etc/hosts
)
for i in "${!REQUIRED[@]}"; do
    p="${REQUIRED[$i]}"
    [[ -e "$ROOT_PREFIX$p" || -L "$ROOT_PREFIX$p" ]] || fail "Falta una ruta obligatoria: $p"
done

# Add present system configuration and application trees. These may contain
# credentials; keep the resulting archive readable only by the owner.
CANDIDATES=(
    "$BACKUP_HOME/moonraker"
    "$BACKUP_HOME/mainsail"
    "$BACKUP_HOME/mainsail-config"
    "$BACKUP_HOME/crowsnest"
    "$BACKUP_HOME/KlipperScreen"
    "$BACKUP_HOME/sonar"
    "$BACKUP_HOME/print_area_bed_mesh"
    /etc/systemd/system
    /etc/NetworkManager
    /etc/netplan
    /etc/udev/rules.d
    /etc/default
    /etc/armbian
    /boot
)
: > "$PATHS_FILE"
for p in "${REQUIRED[@]}" "${CANDIDATES[@]}"; do
    if [[ -e "$ROOT_PREFIX$p" || -L "$ROOT_PREFIX$p" ]]; then
        rel="${p#/}"
        grep -Fqx -- "$rel" "$PATHS_FILE" || printf '%s\n' "$rel" >> "$PATHS_FILE"
    fi
done

{
    echo "Ender 3 V2 / BIGTREETECH CB1 privileged backup"
    echo "Created: $(date --iso-8601=seconds)"
    echo "Hostname: $(hostname)"
    echo "Invoking user: $BACKUP_USER"
    echo "Kernel: $(uname -a)"
    echo
    echo "Included paths relative to /:"
    cat "$PATHS_FILE"
    echo
    echo "Package and MCU inventory:"
    dpkg-query -W -f='${binary:Package}\t${Version}\n' 2>/dev/null || true
    echo
    echo "MCU executable SHA256:"
    sha256sum "$ROOT_PREFIX/usr/local/bin/klipper_mcu"
    echo
    echo "Git status:"
    for repo in "$ROOT_PREFIX$BACKUP_HOME/klipper" "$ROOT_PREFIX$BACKUP_HOME/moonraker" "$ROOT_PREFIX$BACKUP_HOME/mainsail-config"; do
        if [[ -d "$repo/.git" ]]; then
            echo "--- $repo ---"
            git -C "$repo" status --short 2>&1 || true
            git -C "$repo" log -1 --format='%H %s' 2>&1 || true
        fi
    done
} > "$MANIFEST"

# Store the manifest at a unique path inside the archive.
MANIFEST_COPY="$DEST_DIR/backup-manifest-$STAMP.txt"
[[ ! -e "$MANIFEST_COPY" && ! -L "$MANIFEST_COPY" ]] || fail "El manifiesto de destino ya existe."
trap 'rm -f -- "$MANIFEST" "$PATHS_FILE" "$MANIFEST_COPY"; [[ ! -e "$PARTIAL" ]] || printf "AVISO: archivo parcial conservado: %s\\n" "$PARTIAL" >&2' EXIT
cp "$MANIFEST" "$MANIFEST_COPY"
chmod 600 "$MANIFEST_COPY"

mapfile -t PATHS < "$PATHS_FILE"
TAR_ROOT="${ROOT_PREFIX:-/}"
tar --create --gzip --file="$PARTIAL" --numeric-owner --acls --xattrs \
    --warning=no-file-changed -C "$TAR_ROOT" "${PATHS[@]}" \
    -C "$DEST_DIR" "$(basename "$MANIFEST_COPY")" ||
    fail "tar no pudo completar el backup."

gzip -t "$PARTIAL" || fail "Falló gzip -t."
tar -tzf "$PARTIAL" >/dev/null || fail "Falló la lectura de la estructura tar."
mv -- "$PARTIAL" "$ARCHIVE"
chown "$BACKUP_USER":"$(id -gn "$BACKUP_USER")" "$ARCHIVE"
chmod 600 "$ARCHIVE"
HASH="$(sha256sum "$ARCHIVE" | awk '{print $1}')"
printf '%s  %s\n' "$HASH" "$(basename "$ARCHIVE")" > "$CHECKSUM"
chown "$BACKUP_USER":"$(id -gn "$BACKUP_USER")" "$CHECKSUM"
chmod 600 "$ARCHIVE.sha256"

echo "BACKUP PRIVILEGIADO COMPLETADO Y VERIFICADO"
printf 'Archivo: %s\nSHA256: %s\n' "$ARCHIVE" "$HASH"
echo "Nota: la integridad del archivo se ha comprobado; todavía no equivale a una prueba de restauración."
