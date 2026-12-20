#!/usr/bin/env bash
#
# update_system.sh — staged maintenance orchestrator for Ender 3 V2 / CB1.
#
# --check  : read-only platform/health and APT-cache inspection.
# --update : APT + verified backup, then Manta USB-DFU flash, then CB1 MCU.
# The Manta flash uses Klipper's make flash/flash_usb.py path; no SD card needed.
# Application components remain managed by Mainsail Update Manager.

set -Eeuo pipefail
export LC_ALL=C
umask 077

HOME_DIR="${HOME:-/home/biqu}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEST_MODE="${UPDATE_SYSTEM_TEST_MODE:-0}"

# Test-only dependency injection is accepted only inside CI and never as root.
# Production defaults remain fixed to the real CB1 paths and local Moonraker.
if [[ "$TEST_MODE" == 1 ]]; then
    [[ "${CI:-}" == true && "$EUID" -ne 0 ]] ||
        { printf 'ERROR: test mode is restricted to non-root CI runs.\n' >&2; exit 1; }
    OS_RELEASE_FILE="${UPDATE_SYSTEM_OS_RELEASE_FILE:?Missing test OS release fixture}"
    DEVICE_TREE_MODEL_FILE="${UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE:?Missing test Device Tree model fixture}"
    DEVICE_TREE_COMPATIBLE_FILE="${UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE:?Missing test Device Tree compatible fixture}"
    SERIAL_BY_ID_DIR="${UPDATE_SYSTEM_SERIAL_DIR:?Missing test serial directory}"
    BACKUP_SCRIPT="${UPDATE_SYSTEM_BACKUP_SCRIPT:?Missing test backup mock}"
    FIRMWARE_MANAGER="${UPDATE_SYSTEM_FIRMWARE_MANAGER:?Missing test firmware manager mock}"
    MANTA_FLASHER="${UPDATE_SYSTEM_MANTA_FLASHER:?Missing test Manta DFU flasher mock}"
    CB1_INSTALLER="${UPDATE_SYSTEM_CB1_INSTALLER:?Missing test CB1 installer mock}"
    MOONRAKER="${UPDATE_SYSTEM_MOONRAKER:?Missing test Moonraker URL}"
else
    OS_RELEASE_FILE="/etc/os-release"
    DEVICE_TREE_MODEL_FILE="/proc/device-tree/model"
    DEVICE_TREE_COMPATIBLE_FILE="/proc/device-tree/compatible"
    SERIAL_BY_ID_DIR="/dev/serial/by-id"
    BACKUP_SCRIPT="$SCRIPT_DIR/backup_full.sh"
    FIRMWARE_MANAGER="$SCRIPT_DIR/firmware_manager.sh"
    MANTA_FLASHER="$SCRIPT_DIR/flash_manta_dfu.sh"
    CB1_INSTALLER="$SCRIPT_DIR/install_cb1_mcu.sh"
    MOONRAKER="http://127.0.0.1:7125"
    CB1_MCU_BIN="/usr/local/bin/klipper_mcu"
fi
if [[ "$TEST_MODE" == 1 ]]; then
    CB1_MCU_BIN="${UPDATE_SYSTEM_CB1_MCU_BIN:-$HOME_DIR/.mock-klipper_mcu-test}"
fi

FIRMWARE_ROOT="${FIRMWARE_ROOT:-$HOME_DIR/klipper-firmware}"
STATE_DIR="$FIRMWARE_ROOT/update-state"
STATE_FILE="$STATE_DIR/phase"

PROTECTED_PACKAGES=(
    linux-image-vendor-sunxi64
    linux-dtb-vendor-sunxi64
    linux-u-boot-bigtreetech-cb1-vendor
    armbian-firmware
)

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
section() { printf '\n========== %s ==========\n' "$1"; }

usage() {
    cat <<'HELP'
Uso:
  bash scripts/update_system.sh                 # abrir menú interactivo
  bash scripts/update_system.sh --menu
  bash scripts/update_system.sh --check
  bash scripts/update_system.sh --update         # avanzar una fase
  bash scripts/update_system.sh --update-all     # ciclo completo supervisado
  bash scripts/update_system.sh --recover-manta-dfu /ruta/al/log-dfu.log
  bash scripts/update_system.sh --help

--check
  Diagnóstico de solo lectura y simulación APT con la caché existente.
  No descarga índices, no instala paquetes, no compila y no modifica archivos.

--update
  Avanza una sola etapa del ciclo guardado. Repite el comando para continuar.

--update-all
  Ejecuta en una sola sesión supervisada todas las fases pendientes:
  backup, APT selectivo, build/DFU Manta, pausa de verificación Mainsail
  e instalación MCU Linux CB1. Conserva confirmaciones específicas en cada
  operación de riesgo. Si una fase falla, se detiene y conserva el estado.

--menu (o ejecutar sin argumentos)
  Abre el menú interactivo. La opción 1 ejecuta --update-all.

La fase se guarda en ~/klipper-firmware/update-state/phase.
No borres ni edites ese estado. Si queda en MANTA_DFU_FLASHING, no repitas
el flasheo: revisa el log y utiliza --recover-manta-dfu solo cuando las
evidencias de descarga completa y Klipper READY se hayan confirmado.
El flasheo DFU de la Manta se realiza por USB; no requiere microSD ni pulsar botones.
No reinicia el CB1.
Las actualizaciones de Klipper Host, Moonraker, Mainsail, Crowsnest y
KlipperScreen siguen haciéndose desde Mainsail > Update Manager.

IMPORTANTE: esta versión es candidata en rama de desarrollo. No usar en
producción hasta revisión y validación controlada.
HELP
}

section() { printf '\n========== %s ==========\n' "$1"; }

is_protected() {
    local candidate="$1" protected
    for protected in "${PROTECTED_PACKAGES[@]}"; do
        [[ "$candidate" == "$protected" ]] && return 0
    done
    return 1
}

check_platform() {
    [[ "$EUID" -ne 0 ]] || die "Ejecuta como usuario biqu, no con sudo delante de todo el script."
    [[ -r "$OS_RELEASE_FILE" ]] || die "No se puede leer $OS_RELEASE_FILE."
    # shellcheck disable=SC1091
    source "$OS_RELEASE_FILE"
    [[ "${VERSION_CODENAME:-}" == trixie ]] || die "Se requiere Debian 13 Trixie."

    # Accept either the vendor OS identity or a positive hardware identity from
    # the Device Tree. Do not infer the board from hostname or generic H616 SoC.
    local device_tree_model="" compatible="" cb1_detected=0
    if [[ -r "$DEVICE_TREE_MODEL_FILE" ]]; then
        IFS= read -r -d '' device_tree_model < "$DEVICE_TREE_MODEL_FILE" || true
    fi
    if [[ "${ID:-}" == bigtreetech-cb1 || "${PRETTY_NAME:-}" == *BIGTREETECH-CB1* ]]; then
        cb1_detected=1
    elif [[ "$device_tree_model" == "BigTreeTech CB1" && -n "$device_tree_model" ]]; then
        cb1_detected=1
    elif [[ -r "$DEVICE_TREE_COMPATIBLE_FILE" ]]; then
        while IFS= read -r -d '' compatible; do
            if [[ "$compatible" == "bigtreetech,cb1" ]]; then
                cb1_detected=1
                break
            fi
        done < "$DEVICE_TREE_COMPATIBLE_FILE"
    fi
    [[ "$cb1_detected" == 1 ]] ||
        die "No se pudo identificar BIGTREETECH CB1 mediante os-release o Device Tree."
    [[ "$(dpkg --print-architecture)" == arm64 ]] || die "Se requiere arquitectura arm64."
    local manta
    manta="$(find "$SERIAL_BY_ID_DIR" -maxdepth 1 -type l -name '*stm32g0b1xx*' -print -quit 2>/dev/null || true)"
    [[ -n "$manta" ]] || die "No se detecta la Manta STM32G0B1 en /dev/serial/by-id."
    printf 'Plataforma: %s / %s / arm64\n' "${PRETTY_NAME:-${ID:-unknown}}" "$VERSION_CODENAME"
    [[ -n "$device_tree_model" ]] && printf 'Device Tree: %s\n' "$device_tree_model"
    printf 'Manta: %s\n' "$manta"
}

check_health() {
    local require_build_tools="${1:-1}"
    local audit available_kb service state info stats cmd
    local -a required_commands=(apt-get dpkg timeout curl python3 systemctl sha256sum)
    if [[ "$require_build_tools" == 1 ]]; then
        required_commands+=(git make sudo find)
    else
        required_commands+=(find)
    fi
    for cmd in "${required_commands[@]}"; do
        command -v "$cmd" >/dev/null || die "Falta el comando requerido: $cmd"
    done
    audit="$(dpkg --audit 2>&1)" || die "dpkg --audit falló: $audit"
    [[ -z "$audit" ]] || die "DPKG necesita reparación antes de continuar: $audit"
    available_kb="$(df -Pk / | awk 'NR==2 {print $4}')"
    [[ "$available_kb" =~ ^[0-9]+$ ]] && (( available_kb >= 1048576 )) ||
        die "Se requiere al menos 1 GiB libre en /."
    for service in klipper klipper-mcu moonraker; do
        state="$(systemctl is-active "$service" 2>/dev/null || true)"
        [[ "$state" == active ]] || die "$service no está activo (estado: ${state:-unknown})."
    done
    info="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/info")" ||
        die "Moonraker no responde en /printer/info."
    stats="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/objects/query?print_stats=state")" ||
        die "No se pudo consultar print_stats."
    python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin).get("result",{}).get("state")=="ready" else 1)' <<< "$info" ||
        die "Klipper no está ready."
    python3 -c 'import json,sys; s=json.load(sys.stdin).get("result",{}).get("status",{}).get("print_stats",{}).get("state"); print("Estado impresión:",s); sys.exit(0 if s in ("standby","complete","cancelled") else 1)' <<< "$stats" ||
        die "La impresora está imprimiendo, pausada o en estado ambiguo."
}

collect_upgrade_candidates() {
    local simulation
    simulation="$(apt-get -s upgrade 2>&1)" || die "Falló la simulación APT: $simulation"
    awk '/^Inst / {n=$2; sub(/:.*/,"",n); if(n!="") print n} /^Remv / {print "!!REMOVAL!!"}' <<< "$simulation"
}

simulate_explicit_upgrades() {
    local -n packages_ref=$1
    local output line name
    local -A allowed=()
    local removals=0 unexpected=0
    (("${#packages_ref[@]}" > 0)) || { echo "No hay paquetes elegibles."; return 0; }
    for name in "${packages_ref[@]}"; do allowed["$name"]=1; done
    output="$(apt-get -s --only-upgrade install "${packages_ref[@]}" 2>&1)" ||
        die "Falló la simulación selectiva: $output"
    while IFS= read -r line; do
        case "$line" in
            "Remv "*) printf 'ELIMINACIÓN NO PERMITIDA: %s\n' "$line"; removals=1 ;;
            "Inst "*)
                name="$(awk '{print $2}' <<< "$line")"; name="${name%%:*}"
                if [[ -z "${allowed[$name]+x}" ]]; then
                    printf 'PAQUETE NO PREVISTO: %s\n' "$line"; unexpected=1
                else
                    printf '%s\n' "$line"
                fi
                ;;
        esac
    done <<< "$output"
    (( removals == 0 )) || die "APT propone eliminar paquetes; se cancela."
    (( unexpected == 0 )) || die "APT propone instalar/actualizar paquetes fuera de la lista permitida."
}

check_realtime_scheduler() {
    local output
    output="$(sudo python3 -c '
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

print("SCHED_FIFO disponible a prioridad Klipper; política original restaurada.")
' 2>&1)" || die "El kernel/entorno no permite la planificación en tiempo real que necesita Klipper. Se cancela antes del backup, APT o firmware. Detalle: $output"
    printf '%s\n' "$output"
}

apt_phase() {
    local candidate_output package
    local -a candidates=() eligible=()
    [[ -f "$BACKUP_SCRIPT" ]] || die "No se encuentra $BACKUP_SCRIPT."
    section "COMPROBACIÓN DE PLANIFICACIÓN EN TIEMPO REAL"
    sudo -v
    check_realtime_scheduler
    section "BACKUP PRIVILEGIADO"
    sudo bash "$BACKUP_SCRIPT" || die "El backup falló; no se continuará."
    section "ÍNDICES APT"
    sudo apt-get update || die "apt-get update falló."
    candidate_output="$(collect_upgrade_candidates)"
    if [[ -n "$candidate_output" ]]; then mapfile -t candidates <<< "$candidate_output"; fi
    for package in "${candidates[@]}"; do
        [[ "$package" != "!!REMOVAL!!" ]] || die "La simulación APT propone eliminaciones."
        if ! is_protected "$package"; then eligible+=("$package"); fi
    done
    printf 'Candidatos detectados: %d; elegibles: %d\n' "${#candidates[@]}" "${#eligible[@]}"
    printf 'Exclusiones: %s\n' "${PROTECTED_PACKAGES[*]}"
    simulate_explicit_upgrades eligible
    if (("${#eligible[@]}" > 0)); then
        local answer
        read -r -p "Escribe exactamente ACTUALIZAR APT para instalar solo esos paquetes: " answer
        [[ "$answer" == "ACTUALIZAR APT" ]] || die "Actualización APT cancelada."
        # Persist an in-progress marker before touching dpkg. If power or the
        # process is interrupted, the next run must stop for manual recovery
        # instead of blindly retrying a possibly partial package transaction.
        set_state APT_INSTALLING
        sudo apt-get --only-upgrade install "${eligible[@]}" ||
            die "APT falló durante la instalación; la fase queda en APT_INSTALLING para revisión manual."
    else
        echo "No hay paquetes APT elegibles."
    fi
    local audit
    audit="$(dpkg --audit 2>&1)" || die "dpkg --audit falló tras APT: $audit"
    [[ -z "$audit" ]] || die "DPKG informa de paquetes pendientes: $audit"
}

get_state() {
    [[ -f "$STATE_FILE" ]] && cat "$STATE_FILE" || printf 'START'
}

manifest_value() {
    local key="$1" manifest="$2"
    [[ -s "$manifest" ]] || return 1
    awk -F= -v wanted="$key" '$1 == wanted {sub(/^[^=]*=/, ""); print; exit}' "$manifest"
}

manta_artifact_already_installed() {
    local artifact="$1" artifact_dir previous_dir current_commit previous_commit
    local current_config previous_config short_commit log_file loaded_line
    local artifact_root="$FIRMWARE_ROOT/artifacts/manta"

    [[ -L "$artifact_root/previous" ]] || return 1
    previous_dir="$(readlink -f -- "$artifact_root/previous" 2>/dev/null || true)"
    artifact_dir="$(dirname -- "$artifact")"
    [[ -n "$previous_dir" && -s "$previous_dir/manifest.txt" && -s "$artifact_dir/manifest.txt" ]] || return 1

    current_commit="$(manifest_value source_commit "$artifact_dir/manifest.txt" 2>/dev/null || true)"
    previous_commit="$(manifest_value source_commit "$previous_dir/manifest.txt" 2>/dev/null || true)"
    current_config="$(manifest_value config_sha256 "$artifact_dir/manifest.txt" 2>/dev/null || true)"
    previous_config="$(manifest_value config_sha256 "$previous_dir/manifest.txt" 2>/dev/null || true)"
    [[ -n "$current_commit" && "$current_commit" == "$previous_commit" &&
       -n "$current_config" && "$current_config" == "$previous_config" ]] || return 1

    short_commit="${current_commit:0:8}"
    log_file="$HOME_DIR/printer_data/logs/klippy.log"
    [[ -s "$log_file" ]] || return 1
    loaded_line="$(grep -E "^Loaded MCU 'mcu' .*\\(v" "$log_file" | tail -n 1 || true)"
    [[ -n "$loaded_line" && "$loaded_line" == *"$short_commit"* ]]
}

set_state() {
    local next="$1" tmp
    mkdir -p "$STATE_DIR"
    chmod 700 "$FIRMWARE_ROOT" "$STATE_DIR"
    tmp="$(mktemp "$STATE_DIR/.phase.XXXXXX")" || die "No se pudo crear el estado temporal."
    if ! printf '%s\n' "$next" > "$tmp"; then
        rm -f -- "$tmp"
        die "No se pudo escribir el estado temporal."
    fi
    chmod 600 "$tmp"
    mv -f -- "$tmp" "$STATE_FILE" || {
        rm -f -- "$tmp"
        die "No se pudo guardar la fase $next."
    }
}
ensure_profile() {
    local profile="$1" config
    if [[ "$profile" == manta ]]; then
        config="$FIRMWARE_ROOT/profiles/manta-stm32g0b1/.config"
    else
        config="$FIRMWARE_ROOT/profiles/cb1-linux/.config"
    fi
    if [[ ! -s "$config" ]]; then
        section "CONFIGURAR PERFIL $profile"
        bash "$FIRMWARE_MANAGER" --configure "$profile"
    else
        echo "Perfil $profile existente: se conserva su configuración validada."
    fi
}

prepare_manta_phase() {
    local artifact
    section "PREPARACIÓN FIRMWARE MANTA PARA DFU"
    check_health 1
    ensure_profile manta
    bash "$FIRMWARE_MANAGER" --build manta
    artifact="$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/current/klipper-manta-stm32g0b1.bin")"
    [[ -s "$artifact" ]] || die "No se encuentra el artefacto Manta compilado."
    bash "$MANTA_FLASHER" --check "$artifact"
    set_state MANTA_DFU_PENDING
    echo
    echo "FIRMWARE MANTA COMPILADO Y VALIDADO."
    echo "En la siguiente ejecución se solicitará autorización para flashear por USB DFU."
    echo "No se ha detenido Klipper ni se ha escrito firmware todavía."
}

flash_manta_phase() {
    local artifact answer
    section "FLASHEO DIRECTO MANTA POR USB DFU"
    check_health 1
    artifact="$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/current/klipper-manta-stm32g0b1.bin")"
    [[ -s "$artifact" ]] || die "No se encuentra el artefacto Manta compilado."
    bash "$MANTA_FLASHER" --check "$artifact"
    if manta_artifact_already_installed "$artifact"; then
        echo "La Manta ya ejecuta el mismo commit Klipper y el mismo perfil de compilación."
        echo "Se omite el flasheo DFU; no se reescribe firmware idéntico."
        set_state MANTA_VERIFIED
        return 0
    fi
    read -r -p "Escribe exactamente FLASH MANTA DFU para detener Klipper y programar la Manta: " answer
    [[ "$answer" == "FLASH MANTA DFU" ]] || die "Flasheo DFU cancelado; se conserva la fase pendiente."
    set_state MANTA_DFU_FLASHING
    bash "$MANTA_FLASHER" --flash "$artifact" ||
        die "El intento DFU no se ha podido verificar. Se conserva MANTA_DFU_FLASHING para revisión; no se continuará con el CB1."
    check_health 1
    set_state MANTA_VERIFIED
    echo
    echo "MANTA DFU COMPLETADO; Klipper vuelve a READY."
    echo "Pausa de seguridad: revisa Mainsail antes de continuar."
    echo "Cuando confirmes el estado, ejecuta de nuevo: bash scripts/update_system.sh --update"
}

install_cb1_phase() {
    local artifact
    section "FIRMWARE MCU LINUX CB1"
    check_health 1
    ensure_profile cb1
    bash "$FIRMWARE_MANAGER" --build cb1
    artifact="$(readlink -f "$FIRMWARE_ROOT/artifacts/cb1/current/klipper-mcu-cb1")"
    [[ -s "$artifact" && -x "$artifact" ]] || die "No se encuentra el ejecutable CB1 compilado."
    local artifact_hash installed_hash
    artifact_hash="$(sha256sum "$artifact" | awk '{print $1}')"
    if [[ -f "$CB1_MCU_BIN" ]]; then
        installed_hash="$(sha256sum "$CB1_MCU_BIN" | awk '{print $1}')"
    else
        installed_hash=""
    fi
    if [[ -n "$installed_hash" && "$installed_hash" == "$artifact_hash" ]]; then
        echo "La MCU Linux CB1 ya utiliza exactamente este ejecutable (SHA256 coincidente)."
        echo "Se omite la sustitución; no se reinician servicios innecesariamente."
    else
        # The installer explicitly requires EUID 0; keep the orchestrator itself unprivileged.
        sudo bash "$CB1_INSTALLER" "$artifact"
    fi
    set_state COMPLETE
    echo "MANTENIMIENTO COMPLETADO. No se ha reiniciado el CB1."
    echo "Comprueba Mainsail, sensores, BLTouch y realiza las pruebas funcionales de forma supervisada."
}

run_check() {
    section "COMPROBACIÓN SIN CAMBIOS"
    check_platform
    check_health 0
    local candidate_output package
    local -a candidates=() eligible=()
    candidate_output="$(collect_upgrade_candidates)"
    if [[ -n "$candidate_output" ]]; then mapfile -t candidates <<< "$candidate_output"; fi
    for package in "${candidates[@]}"; do
        [[ "$package" != "!!REMOVAL!!" ]] || die "La simulación APT propone eliminaciones."
        if ! is_protected "$package"; then eligible+=("$package"); fi
    done
    printf 'Candidatos APT: %d; elegibles: %d\n' "${#candidates[@]}" "${#eligible[@]}"
    simulate_explicit_upgrades eligible
    printf 'Fase guardada: %s\n' "$(get_state)"
    echo "CHECK COMPLETADO: no se han realizado cambios."
}

recover_manta_dfu() {
    local log artifact answer
    [[ "$(get_state)" == MANTA_DFU_FLASHING ]] ||
        die "La recuperación solo se admite cuando la fase guardada es MANTA_DFU_FLASHING."
    [[ "$#" -eq 1 ]] || die "Uso: --recover-manta-dfu /ruta/al/log-dfu.log"

    log="$(readlink -f -- "$1" 2>/dev/null || true)"
    [[ -n "$log" && -f "$log" && -s "$log" ]] ||
        die "No existe el log DFU indicado."
    case "$log" in
        "$FIRMWARE_ROOT"/update-logs/manta-dfu-*.log) ;;
        *) die "El log debe estar dentro de $FIRMWARE_ROOT/update-logs y tener nombre manta-dfu-*.log." ;;
    esac

    # Accept only proof that the STM32G0B1 payload was downloaded at the
    # configured 8 KiB bootloader offset. Runtime READY is checked separately.
    grep -Fq 'Downloading element to address = 0x08002000' "$log" ||
        die "El log no demuestra escritura en la dirección esperada 0x08002000."
    grep -Fq 'Download done.' "$log" ||
        die "El log no contiene la confirmación de fin de descarga DFU."
    grep -Fq 'File downloaded successfully' "$log" ||
        die "El log no confirma que dfu-util completó la descarga."

    section "RECUPERACIÓN DE ESTADO TRAS DFU"
    check_platform
    check_health 1
    artifact="$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/current/klipper-manta-stm32g0b1.bin")"
    [[ -s "$artifact" ]] || die "No se encuentra el artefacto Manta validado."
    bash "$MANTA_FLASHER" --check "$artifact"

    printf 'Evidencia DFU: %s\n' "$log"
    echo "La descarga terminó y la Manta vuelve a estar comunicada; Klipper está READY."
    echo "Esta recuperación no detiene servicios ni vuelve a escribir firmware."
    read -r -p "Escribe exactamente MANTA DFU RECUPERADO para avanzar a MANTA_VERIFIED: " answer
    [[ "$answer" == "MANTA DFU RECUPERADO" ]] ||
        die "No se confirma la recuperación; la fase MANTA_DFU_FLASHING se conserva."

    set_state MANTA_VERIFIED
    echo "Fase actualizada a MANTA_VERIFIED. No se ha repetido el flasheo."
    echo "Revisa Mainsail y, cuando esté todo correcto, ejecuta: bash scripts/update_system.sh --update"
}

run_update() {
    local phase
    phase="$(get_state)"
    if [[ "$phase" == APT_INSTALLING ]]; then
        die "La ejecución anterior se interrumpió durante la transacción APT. No se reintentará automáticamente. Revisa dpkg --audit y el estado de paquetes; conserva la fase APT_INSTALLING y solicita revisión antes de continuar."
    fi
    if [[ "$phase" == MANTA_DFU_FLASHING ]]; then
        die "Un intento DFU anterior quedó interrumpido o no se verificó. No se repetirá automáticamente. Comprueba el estado de la Manta, dfu-util y Klipper; conserva esta fase para revisión."
    fi
    check_platform
    if [[ "$phase" == COMPLETE ]]; then
        check_health 0
    else
        check_health 1
        [[ -x "$FIRMWARE_MANAGER" || -f "$FIRMWARE_MANAGER" ]] || die "Falta firmware_manager.sh."
        [[ -f "$MANTA_FLASHER" ]] || die "Falta flash_manta_dfu.sh."
        [[ -f "$CB1_INSTALLER" ]] || die "Falta install_cb1_mcu.sh."
    fi
    case "$phase" in
        START)
            section "FASE APT Y BACKUP"
            apt_phase
            set_state APT_COMPLETED
            phase=APT_COMPLETED
            ;;
        APT_COMPLETED)
            ;;
        MANTA_DFU_PENDING|MANTA_WAITING_FOR_MANUAL_FLASH)
            ;;
        MANTA_VERIFIED)
            ;;
        COMPLETE)
            echo "Este ciclo ya figura como COMPLETADO. No se repite."
            exit 0
            ;;
        *) die "Estado de actualización desconocido ('$phase'). No se modifica; solicita revisión." ;;
    esac

    case "$phase" in
        APT_COMPLETED) prepare_manta_phase ;;
        MANTA_DFU_PENDING|MANTA_WAITING_FOR_MANUAL_FLASH) flash_manta_phase ;;
        MANTA_VERIFIED) install_cb1_phase ;;
    esac
}

run_update_all() {
    local phase previous_phase next_phase answer

    phase="$(get_state)"
    if [[ "$phase" == COMPLETE ]]; then
        check_platform
        check_health 1
        echo "El ciclo anterior figura como COMPLETE."
        echo "Se puede iniciar otro ciclo: APT se volverá a revisar y los firmware"
        echo "idénticos se omitirán cuando las comprobaciones de versión/perfil coincidan."
        read -r -p "Escribe exactamente INICIAR NUEVO CICLO para continuar: " answer
        [[ "$answer" == "INICIAR NUEVO CICLO" ]] ||
            { echo "Nuevo ciclo cancelado; no se ha modificado el estado."; return 0; }
        set_state START
    fi

    while true; do
        phase="$(get_state)"
        case "$phase" in
            COMPLETE)
                check_health 0
                echo
                echo "========== ACTUALIZACIÓN COMPLETA =========="
                echo "APT, Manta y MCU Linux CB1 han finalizado o ya estaban actualizados."
                echo "No se ha reiniciado el CB1."
                return 0
                ;;
            MANTA_VERIFIED)
                echo
                echo "La Manta está comunicando y Klipper ha vuelto a READY."
                echo "Revisa Mainsail antes de continuar con el ejecutable MCU del CB1."
                read -r -p "Escribe exactamente MANTA VERIFICADA para continuar: " answer
                [[ "$answer" == "MANTA VERIFICADA" ]] ||
                    { echo "Proceso pausado en MANTA_VERIFIED. Puedes reanudar desde el menú."; return 0; }
                ;;
            APT_INSTALLING)
                die "La transacción APT anterior requiere revisión manual. No se reintentará automáticamente."
                ;;
            MANTA_DFU_FLASHING)
                die "El intento DFU anterior requiere verificación/recuperación explícita. No se repetirá automáticamente."
                ;;
        esac

        previous_phase="$phase"
        run_update
        next_phase="$(get_state)"
        [[ "$next_phase" != "$previous_phase" ]] ||
            die "La fase no avanzó ($phase). Se detiene para evitar un bucle; revisa la salida y el estado guardado."
    done
}

maintenance_menu() {
    local choice
    while true; do
        cat <<'MENU'

========================================================
 Ender 3 V2 — Actualizador de mantenimiento
 BIGTREETECH Manta E3EZ (STM32G0B1) + CB1
========================================================
 1) ACTUALIZAR TODO — APT + Manta STM32 + MCU Linux CB1
 2) Comprobación del sistema (solo lectura)
 3) Diagnóstico detallado
 4) Estado de perfiles y artefactos de firmware
 5) Salir

El menú no actualiza Klipper Host ni Moonraker/Mainsail:
esas aplicaciones siguen en Mainsail > Update Manager.
MENU
        read -r -p "Selecciona una opción: " choice || return 0
        case "$choice" in
            1) run_update_all ;;
            2) run_check ;;
            3)
                [[ -f "$SCRIPT_DIR/diagnose.sh" ]] || die "No se encuentra scripts/diagnose.sh."
                bash "$SCRIPT_DIR/diagnose.sh"
                ;;
            4)
                [[ -f "$FIRMWARE_MANAGER" ]] || die "No se encuentra firmware_manager.sh."
                bash "$FIRMWARE_MANAGER" --status
                ;;
            5) echo "Saliendo del actualizador."; return 0 ;;
            *) echo "Opción no válida. Selecciona 1, 2, 3, 4 o 5." >&2 ;;
        esac
    done
}

case "${1:-}" in
    --help|-h) [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."; usage ;;
    --menu) [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."; maintenance_menu ;;
    --check) [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."; run_check ;;
    --update) [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."; run_update ;;
    --update-all) [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."; run_update_all ;;
    --recover-manta-dfu) [[ $# -eq 2 ]] || die "Uso: --recover-manta-dfu /ruta/al/log-dfu.log"; recover_manta_dfu "$2" ;;
    "") maintenance_menu ;;
    *) usage; exit 2 ;;
esac
