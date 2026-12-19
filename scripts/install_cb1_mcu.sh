#!/usr/bin/env bash
#
# install_cb1_mcu.sh — transactional replacement of the Linux MCU executable.
# This is a separate, explicit operation; never called automatically by build.
# Stops Klipper services briefly, keeps a timestamped rollback binary, replaces
# atomically, restarts services, and rolls back if post-checks fail.
set -Eeuo pipefail
export LC_ALL=C
umask 077

BIN="/usr/local/bin/klipper_mcu"
SERVICE_MCU="klipper-mcu"
SERVICE_HOST="klipper"
MOONRAKER="http://127.0.0.1:7125"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "$EUID" -eq 0 ]] || die "Ejecuta mediante sudo."
[[ $# -eq 1 ]] || die "Uso: sudo $0 /ruta/al/klipper-mcu-cb1"
SRC="$(readlink -f -- "$1")"
[[ -f "$SRC" && -s "$SRC" && -x "$SRC" ]] || die "El artefacto no existe, está vacío o no es ejecutable."
[[ -x "$BIN" ]] || die "No existe el ejecutable actual $BIN."
command -v systemctl >/dev/null || die "systemctl no disponible."
command -v sha256sum >/dev/null || die "sha256sum no disponible."
command -v curl >/dev/null || die "curl no disponible."
command -v python3 >/dev/null || die "python3 no disponible."
command -v file >/dev/null || die "file no disponible."
command -v ldd >/dev/null || die "ldd no disponible."

systemctl is-active --quiet "$SERVICE_MCU" || die "$SERVICE_MCU no está activo."
systemctl is-active --quiet "$SERVICE_HOST" || die "$SERVICE_HOST no está activo."
INFO="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/info")" ||
    die "Moonraker no responde."
STATE="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("state",""))' <<< "$INFO")"
[[ "$STATE" == ready ]] || die "Klipper no está ready (estado: $STATE)."
PRINT="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/objects/query?print_stats=state")" ||
    die "No se pudo consultar el estado de impresión."
PSTATE="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("status",{}).get("print_stats",{}).get("state",""))' <<< "$PRINT")"
[[ "$PSTATE" == standby || "$PSTATE" == complete || "$PSTATE" == cancelled ]] ||
    die "La impresora no está inequívocamente inactiva (print_stats=$PSTATE)."

NEW_HASH="$(sha256sum "$SRC" | awk '{print $1}')"
OLD_HASH="$(sha256sum "$BIN" | awk '{print $1}')"
[[ "$NEW_HASH" != "$OLD_HASH" ]] || die "El nuevo ejecutable es idéntico al instalado."
STAMP="$(date '+%Y%m%d-%H%M%S')"
BACKUP="${BIN}.previous-${STAMP}"
TMP="${BIN}.new.$$"
install -m 755 "$SRC" "$TMP"
[[ "$(sha256sum "$TMP" | awk '{print $1}')" == "$NEW_HASH" ]] || die "El binario temporal no supera SHA256."
FILE_INFO="$(file "$TMP" 2>/dev/null)" || die "No se pudo identificar el artefacto."
grep -q 'ELF' <<< "$FILE_INFO" || die "El artefacto no parece un ejecutable ELF."
grep -qi 'ARM aarch64' <<< "$FILE_INFO" || die "El artefacto no es ELF ARM64/AArch64 para el CB1."
ldd "$TMP" >/dev/null 2>&1 || {
    if ldd "$TMP" 2>&1 | grep -q 'not found'; then
        rm -f "$TMP"
        die "El nuevo ejecutable tiene bibliotecas dinámicas ausentes."
    fi
}

echo "Binario actual SHA256: $OLD_HASH"
echo "Binario nuevo   SHA256: $NEW_HASH"
echo "Respaldo de rollback: $BACKUP"
echo "Se detendrán temporalmente klipper y klipper-mcu."
read -r -p "Escribe exactamente INSTALAR CB1 MCU para continuar: " answer
[[ "$answer" == "INSTALAR CB1 MCU" ]] || {
    rm -f "$TMP"
    die "Cancelado; no se ha modificado el ejecutable."
}

rollback() {
    local reason="$1"
    echo "FALLO: $reason. Iniciando rollback..." >&2
    systemctl stop "$SERVICE_HOST" "$SERVICE_MCU" >/dev/null 2>&1 || true
    if [[ -f "$BACKUP" ]]; then
        install -m 755 "$BACKUP" "$TMP.rollback"
        mv -fT "$TMP.rollback" "$BIN"
        systemctl start "$SERVICE_MCU" >/dev/null 2>&1 || true
        systemctl start "$SERVICE_HOST" >/dev/null 2>&1 || true
    fi
    rm -f "$TMP"
    exit 1
}

systemctl stop "$SERVICE_HOST" || { rm -f "$TMP"; die "No se pudo detener klipper."; }
systemctl stop "$SERVICE_MCU" || {
    systemctl start "$SERVICE_HOST" >/dev/null 2>&1 || true
    rm -f "$TMP"
    die "No se pudo detener klipper-mcu."
}
cp -a "$BIN" "$BACKUP" || {
    systemctl start "$SERVICE_MCU" >/dev/null 2>&1 || true
    systemctl start "$SERVICE_HOST" >/dev/null 2>&1 || true
    rm -f "$TMP"
    die "No se pudo guardar el binario anterior."
}
[[ "$(sha256sum "$BACKUP" | awk '{print $1}')" == "$OLD_HASH" ]] ||
    rollback "El backup del binario anterior no coincide"
mv -fT "$TMP" "$BIN" || rollback "No se pudo sustituir klipper_mcu atómicamente"
[[ "$(sha256sum "$BIN" | awk '{print $1}')" == "$NEW_HASH" ]] ||
    rollback "El ejecutable instalado no coincide con el artefacto"

systemctl start "$SERVICE_MCU" || rollback "No arrancó klipper-mcu"
sleep 2
systemctl is-active --quiet "$SERVICE_MCU" || rollback "klipper-mcu no quedó activo"
systemctl start "$SERVICE_HOST" || rollback "No arrancó Klipper"
sleep 3
systemctl is-active --quiet "$SERVICE_HOST" || rollback "Klipper no quedó activo"

INFO="$(curl --fail --silent --show-error --max-time 8 "$MOONRAKER/printer/info")" ||
    rollback "Moonraker no pudo consultar Klipper tras la instalación"
STATE="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("state",""))' <<< "$INFO")"
[[ "$STATE" == ready ]] || rollback "Klipper no está ready tras la instalación (estado: $STATE)"

echo "INSTALACIÓN CB1 COMPLETADA."
echo "Nuevo SHA256: $NEW_HASH"
echo "Rollback conservado: $BACKUP"
echo "No se ha reiniciado el sistema."
