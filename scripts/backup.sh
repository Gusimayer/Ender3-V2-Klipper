#!/usr/bin/env bash
#
# Ender 3 V2 / BIGTREETECH CB1 backup
# Read-only with respect to the printer installation; creates a new archive.
# GNU tar stores symbolic links as links (it does not dereference them).
#
set -Eeuo pipefail
umask 077

SCRIPT_NAME="$(basename "$0")"
TIMESTAMP="$(date '+%Y%m%d-%H%M%S')"
HOSTNAME_SHORT="$(hostname -s 2>/dev/null || hostname)"
BACKUP_DIR="${BACKUP_DIR:-$HOME/backups/ender3-v2}"
ARCHIVE="$BACKUP_DIR/${HOSTNAME_SHORT}-backup-$TIMESTAMP.tar.gz"
PARTIAL="$ARCHIVE.partial"
WORK_DIR="$(mktemp -d)"
MANIFEST="$WORK_DIR/backup-manifest.txt"

cleanup() {
    rm -rf "$WORK_DIR"
    if [[ -f "$PARTIAL" ]]; then
        echo "ERROR: backup incompleto conservado en: $PARTIAL" >&2
    fi
}
trap cleanup EXIT

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

command -v tar >/dev/null || fail "No se encuentra tar."
command -v gzip >/dev/null || fail "No se encuentra gzip."
command -v df >/dev/null || fail "No se encuentra df."

mkdir -p "$BACKUP_DIR"
[[ -d "$BACKUP_DIR" && -w "$BACKUP_DIR" ]] || fail "No se puede escribir en $BACKUP_DIR"
[[ ! -e "$ARCHIVE" && ! -e "$PARTIAL" ]] || fail "El archivo de destino ya existe."

AVAILABLE_KB="$(df -Pk "$BACKUP_DIR" | awk 'NR==2 {print $4}')"
[[ "$AVAILABLE_KB" =~ ^[0-9]+$ ]] || fail "No se pudo comprobar el espacio libre."
(( AVAILABLE_KB >= 524288 )) || fail "Se requieren al menos 512 MiB libres en el destino."

# Include the complete printer data and application/component working trees.
# Missing optional directories are skipped and recorded in the manifest.
CANDIDATES=(
    printer_data
    klipper
    moonraker
    moonraker-timelapse
    mainsail-config
    mainsail
    crowsnest
    sonar
    print_area_bed_mesh
    KlipperScreen
    katapult
    kiauh
)

INCLUDE=()
MISSING=()
for item in "${CANDIDATES[@]}"; do
    if [[ -e "$HOME/$item" || -L "$HOME/$item" ]]; then
        INCLUDE+=("$item")
    else
        MISSING+=("$item")
    fi
done

(("${#INCLUDE[@]}" > 0)) || fail "No se encontró ningún directorio para respaldar."

{
    echo "Ender 3 V2 / BIGTREETECH CB1 backup"
    echo "Created: $(date --iso-8601=seconds)"
    echo "Hostname: $(hostname)"
    echo "User: $(id -un)"
    echo "Kernel: $(uname -a)"
    echo
    echo "Operating system:"
    cat /etc/os-release 2>/dev/null || true
    echo
    echo "Included paths (relative to HOME):"
    printf '  %s\n' "${INCLUDE[@]}"
    echo
    echo "Missing optional paths:"
    if (("${#MISSING[@]}" > 0)); then
        printf '  %s\n' "${MISSING[@]}"
    else
        echo "  none"
    fi
    echo
    echo "Git working-tree status:"
    for item in "${INCLUDE[@]}"; do
        if [[ -d "$HOME/$item/.git" ]]; then
            echo "--- $item ---"
            git -C "$HOME/$item" status --short 2>&1 || true
            git -C "$HOME/$item" log -1 --format='commit: %H%nsubject: %s' 2>&1 || true
        fi
    done
    echo
    echo "Symbolic links in printer_data/config:"
    if [[ -d "$HOME/printer_data/config" ]]; then
        find "$HOME/printer_data/config" -maxdepth 1 -type l -printf '%f -> %l\n' 2>/dev/null || true
    fi
} > "$MANIFEST"

echo "Backup de Ender 3 V2 / CB1"
echo "Destino: $ARCHIVE"
echo "Incluyendo: ${INCLUDE[*]}"
echo "Creando archivo..."

# -P preserves symbolic links as links. Component directories referenced by
# printer_data symlinks are included separately above when present.
tar --create --gzip --file="$PARTIAL" --preserve-permissions \
    --warning=no-file-changed \
    -C "$HOME" "${INCLUDE[@]}" \
    -C "$WORK_DIR" "$(basename "$MANIFEST")" ||
    fail "tar no pudo completar la copia."

echo "Verificando gzip..."
gzip -t "$PARTIAL" || fail "La comprobación gzip ha fallado."

echo "Verificando estructura tar..."
tar -tzf "$PARTIAL" >/dev/null || fail "La comprobación tar ha fallado."

mv -- "$PARTIAL" "$ARCHIVE"

echo
echo "BACKUP COMPLETADO Y VERIFICADO"
ls -lh "$ARCHIVE"
sha256sum "$ARCHIVE"
echo
echo "No se ha actualizado ni modificado ningún componente de Klipper."
