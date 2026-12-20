#!/usr/bin/env bash
#
# install_cb1_mcu.sh — transactional replacement of the Linux MCU executable.
# Separate explicit operation; never called automatically by the build manager.
# EXIT/INT/TERM recovery attempts to restore the previous executable and bring
# both services back if an interruption occurs after service shutdown begins.
set -Eeuo pipefail
export LC_ALL=C
umask 077

BIN="${KLIPPER_MCU_BIN:-/usr/local/bin/klipper_mcu}"
SERVICE_MCU="${KLIPPER_MCU_SERVICE:-klipper-mcu}"
SERVICE_HOST="${KLIPPER_HOST_SERVICE:-klipper}"
MOONRAKER="${MOONRAKER_URL:-http://127.0.0.1:7125}"
TMP=""
BACKUP=""
OLD_HASH=""
NEW_HASH=""
SERVICES_TOUCHED=0
BIN_REPLACED=0
RECOVERY_RUNNING=0

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

check_realtime_scheduler() {
    local output
    output="$(python3 -c '
import os
import sys

policy = os.sched_getscheduler(0)
parameters = os.sched_getparam(0)
priority = os.sched_get_priority_max(os.SCHED_FIFO) // 2
try:
    os.sched_setscheduler(0, os.SCHED_FIFO, os.sched_param(priority))
except OSError as exc:
    print(f"SCHED_FIFO rechazado: errno={exc.errno}: {exc.strerror}", file=sys.stderr)
    sys.exit(1)

try:
    os.sched_setscheduler(0, policy, parameters)
except OSError as exc:
    print(f"No se pudo restaurar la política original: errno={exc.errno}: {exc.strerror}", file=sys.stderr)
    sys.exit(2)

print("SCHED_FIFO disponible; política original restaurada.")
' 2>&1)" || die "El kernel/entorno no permite SCHED_FIFO. No se ha detenido ningún servicio ni modificado el ejecutable. Detalle: $output"
    printf '%s\n' "$output"
}

wait_for_klipper_ready() {
    local timeout="${KLIPPER_READY_TIMEOUT:-45}"
    local interval="${KLIPPER_READY_INTERVAL:-1}"
    local started=$SECONDS info state last_state="sin respuesta de Moonraker"

    [[ "$timeout" =~ ^[0-9]+$ ]] || timeout=45
    [[ "$interval" =~ ^[0-9]+$ ]] || interval=1
    (( timeout >= 1 )) || timeout=45
    (( interval >= 1 )) || interval=1

    printf 'Esperando READY de Klipper (máximo %ss)...\\n' "$timeout"
    while (( SECONDS - started <= timeout )); do
        info="$(curl --fail --silent --max-time 3 "$MOONRAKER/printer/info" 2>/dev/null || true)"
        if [[ -n "$info" ]]; then
            state="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("state",""))' <<< "$info" 2>/dev/null || true)"
            if [[ "$state" == ready ]]; then
                echo "Klipper READY confirmado."
                return 0
            fi
            [[ -z "$state" ]] || last_state="$state"
        fi
        sleep "$interval"
    done

    printf 'Klipper no confirmó READY en %ss (último estado: %s).\\n' "$timeout" "$last_state" >&2
    return 1
}

recover_on_exit() {
    local rc=$?
    trap - EXIT INT TERM
    if (( rc != 0 && SERVICES_TOUCHED == 1 && RECOVERY_RUNNING == 0 )); then
        RECOVERY_RUNNING=1
        echo "Interrupción/error durante la instalación: intentando dejar servicios y binario en estado recuperable." >&2
        systemctl stop "$SERVICE_HOST" "$SERVICE_MCU" >/dev/null 2>&1 || true
        if (( BIN_REPLACED == 1 )); then
            if [[ -n "$BACKUP" && -f "$BACKUP" ]] &&
                [[ "$(sha256sum "$BACKUP" | awk '{print $1}')" == "$OLD_HASH" ]]; then
                local restore_tmp
                restore_tmp="$(mktemp "${BIN}.restore.XXXXXX")" || restore_tmp=""
                if [[ -n "$restore_tmp" ]] &&
                    install -m 755 "$BACKUP" "$restore_tmp" &&
                    [[ "$(sha256sum "$restore_tmp" | awk '{print $1}')" == "$OLD_HASH" ]] &&
                    mv -fT "$restore_tmp" "$BIN"; then
                    echo "Binario anterior restaurado desde: $BACKUP" >&2
                else
                    [[ -z "$restore_tmp" ]] || rm -f -- "$restore_tmp"
                    echo "CRÍTICO: no se pudo restaurar automáticamente $BIN. El backup verificado permanece en $BACKUP" >&2
                fi
            else
                echo "CRÍTICO: falta el backup del binario anterior o su SHA256 no coincide; no se ha podido restaurar." >&2
            fi
        fi
        systemctl start "$SERVICE_MCU" >/dev/null 2>&1 || echo "AVISO: no arrancó $SERVICE_MCU." >&2
        systemctl start "$SERVICE_HOST" >/dev/null 2>&1 || echo "AVISO: no arrancó $SERVICE_HOST." >&2
        if ! systemctl is-active --quiet "$SERVICE_MCU"; then
            echo "CRÍTICO: $SERVICE_MCU no está activo tras la recuperación." >&2
        fi
        if ! systemctl is-active --quiet "$SERVICE_HOST"; then
            echo "CRÍTICO: $SERVICE_HOST no está activo tras la recuperación." >&2
        fi
        if systemctl is-active --quiet "$SERVICE_MCU" &&
            systemctl is-active --quiet "$SERVICE_HOST"; then
            if ! wait_for_klipper_ready; then
                echo "CRÍTICO: los servicios están activos, pero Klipper no ha confirmado READY tras la recuperación." >&2
            fi
        fi
    fi
    [[ -z "$TMP" ]] || rm -f -- "$TMP"
    exit "$rc"
}
trap recover_on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ "$EUID" -eq 0 ]] || die "Ejecuta mediante sudo."
[[ $# -eq 1 ]] || die "Uso: sudo $0 /ruta/al/klipper-mcu-cb1"
SRC="$(readlink -f -- "$1")"
[[ -f "$SRC" && -s "$SRC" && -x "$SRC" ]] || die "El artefacto no existe, está vacío o no es ejecutable."
[[ -f "$BIN" && ! -L "$BIN" && -x "$BIN" ]] || die "El ejecutable actual no existe, no es un archivo regular o no es ejecutable: $BIN."
for cmd in systemctl sha256sum curl python3 file ldd; do
    command -v "$cmd" >/dev/null || die "$cmd no disponible."
done

check_realtime_scheduler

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
FILE_INFO="$(file "$SRC" 2>/dev/null)" || die "No se pudo identificar el artefacto."
grep -q 'ELF' <<< "$FILE_INFO" || die "El artefacto no parece un ejecutable ELF."
grep -qi 'ARM aarch64' <<< "$FILE_INFO" || die "El artefacto no es ELF ARM64/AArch64 para el CB1."
LDD_OUTPUT="$(ldd "$SRC" 2>&1 || true)"
if grep -q 'not found' <<< "$LDD_OUTPUT"; then
    die "El nuevo ejecutable tiene bibliotecas dinámicas ausentes: $LDD_OUTPUT"
fi

STAMP="$(date '+%Y%m%d-%H%M%S')-${BASHPID}"
BACKUP="${BIN}.previous-${STAMP}"
[[ ! -e "$BACKUP" && ! -L "$BACKUP" ]] || die "El destino del backup ya existe; no se sobrescribirá: $BACKUP"
TMP="${BIN}.new.${BASHPID}"
[[ ! -e "$TMP" && ! -L "$TMP" ]] || die "El temporal ya existe; no se sobrescribirá: $TMP"
install -m 755 "$SRC" "$TMP"
[[ "$(sha256sum "$TMP" | awk '{print $1}')" == "$NEW_HASH" ]] || die "El binario temporal no supera SHA256."

echo "Binario actual SHA256: $OLD_HASH"
echo "Binario nuevo   SHA256: $NEW_HASH"
echo "Respaldo de rollback previsto: $BACKUP"
echo "Se detendrán temporalmente klipper y klipper-mcu."
read -r -p "Escribe exactamente INSTALAR CB1 MCU para continuar: " answer
[[ "$answer" == "INSTALAR CB1 MCU" ]] || die "Cancelado; no se ha modificado el ejecutable."

# From this point, any non-zero exit or INT/TERM attempts to restart services.
SERVICES_TOUCHED=1
systemctl stop "$SERVICE_HOST" || die "No se pudo detener klipper."
systemctl stop "$SERVICE_MCU" || die "No se pudo detener klipper-mcu."
cp -a "$BIN" "$BACKUP" || die "No se pudo guardar el binario anterior."
[[ "$(sha256sum "$BACKUP" | awk '{print $1}')" == "$OLD_HASH" ]] ||
    die "El backup del binario anterior no coincide."
# Mark replacement as pending before mv, so a signal in the tiny window around
# the atomic rename still triggers restoration from the verified backup.
BIN_REPLACED=1
mv -fT "$TMP" "$BIN" || die "No se pudo sustituir klipper_mcu atómicamente."
TMP=""
[[ "$(sha256sum "$BIN" | awk '{print $1}')" == "$NEW_HASH" ]] ||
    die "El ejecutable instalado no coincide con el artefacto."

systemctl start "$SERVICE_MCU" || die "No arrancó klipper-mcu."
sleep 2
systemctl is-active --quiet "$SERVICE_MCU" || die "klipper-mcu no quedó activo."
systemctl start "$SERVICE_HOST" || die "No arrancó Klipper."
sleep 3
systemctl is-active --quiet "$SERVICE_HOST" || die "Klipper no quedó activo."

wait_for_klipper_ready ||
    die "Klipper no confirmó READY tras la instalación dentro del plazo de espera."
PRINT="$(curl --fail --silent --show-error --max-time 8 "$MOONRAKER/printer/objects/query?print_stats=state")" ||
    die "No se pudo comprobar el estado de impresión tras la instalación."
PSTATE="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("status",{}).get("print_stats",{}).get("state",""))' <<< "$PRINT")"
[[ "$PSTATE" == standby || "$PSTATE" == complete || "$PSTATE" == cancelled ]] ||
    die "El estado de impresión tras la instalación no es inequívocamente inactivo (print_stats=$PSTATE)."

SERVICES_TOUCHED=0
BIN_REPLACED=0
echo "INSTALACIÓN CB1 COMPLETADA."
echo "Nuevo SHA256: $NEW_HASH"
echo "Rollback conservado: $BACKUP"
echo "No se ha reiniciado el sistema."
