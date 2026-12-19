#!/usr/bin/env bash
#
# update_system.sh — Conservative Debian package updater for BIGTREETECH CB1.
#
# --check: local-cache simulation only; no network access or system changes.
# --update: verified backup, refresh APT indexes, simulate, review, then upgrade
#           eligible already-installed packages only.
#
# Deliberately excluded:
#   - CB1 kernel, DTB and board-specific U-Boot package
#   - armbian-firmware (sensitive; review/update separately)
#   - packages already held by the administrator (APT preserves holds)
# No automatic reboot, firmware flashing, package removal or new dependency install.

set -Eeuo pipefail
export LC_ALL=C
umask 077

HOME_DIR="${HOME:-/home/biqu}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SCRIPT="$SCRIPT_DIR/backup_full.sh"

PROTECTED_PACKAGES=(
    linux-image-vendor-sunxi64
    linux-dtb-vendor-sunxi64
    linux-u-boot-bigtreetech-cb1-vendor
    armbian-firmware
)

usage() {
    cat <<'HELP'
Uso:
  ./update_system.sh --check
  ./update_system.sh --update

--check
  Simula actualizaciones usando exclusivamente la caché APT existente.
  No necesita sudo, no accede a Internet y no modifica el sistema.

--update
  1. Comprueba que el equipo es una BIGTREETECH CB1 con Debian 13 Trixie.
  2. Comprueba DPKG, espacio, servicios y presencia de la Manta.
  3. Crea y verifica un backup usando backup.sh.
  4. Actualiza los índices APT.
  5. Excluye kernel/DTB/U-Boot de CB1 y armbian-firmware.
  6. Simula la actualización explícita de paquetes ya instalados.
  7. Solo continúa tras confirmación escrita.

No instala paquetes nuevos, no elimina paquetes, no flashea MCU y no reinicia.
El script backup.sh debe estar en el mismo directorio.
HELP
}

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

section() {
    printf '\n========== %s ==========\n' "$1"
}

is_protected() {
    local candidate="$1" protected
    for protected in "${PROTECTED_PACKAGES[@]}"; do
        [[ "$candidate" == "$protected" ]] && return 0
    done
    return 1
}

check_platform() {
    [[ -r /etc/os-release ]] || die "No se puede leer /etc/os-release."
    # shellcheck disable=SC1091
    source /etc/os-release

    [[ "${VERSION_CODENAME:-}" == "trixie" ]] ||
        die "Se requiere Debian 13 Trixie; detectado: ${VERSION_CODENAME:-desconocido}."
    [[ "${ID:-}" == "bigtreetech-cb1" || "${PRETTY_NAME:-}" == *"BIGTREETECH-CB1"* ]] ||
        die "Este script está limitado a la imagen BIGTREETECH CB1."

    [[ "$(dpkg --print-architecture)" == "arm64" ]] ||
        die "Arquitectura inesperada: $(dpkg --print-architecture)."

    local manta
    manta="$(find /dev/serial/by-id -maxdepth 1 -type l -name '*stm32g0b1xx*' -print -quit 2>/dev/null || true)"
    [[ -n "$manta" ]] || die "No se detecta el enlace serie USB de la Manta STM32G0B1."
    printf 'Plataforma validada: %s / Debian %s / arm64\n' "$PRETTY_NAME" "$VERSION_CODENAME"
    printf 'Manta detectada: %s\n' "$manta"
}

check_health() {
    section "COMPROBACIONES PREVIAS"

    command -v apt-get >/dev/null || die "apt-get no está disponible."
    command -v dpkg >/dev/null || die "dpkg no está disponible."
    command -v timeout >/dev/null || die "timeout no está disponible."
    command -v curl >/dev/null || die "curl es necesario para verificar Moonraker."
    command -v python3 >/dev/null || die "python3 es necesario para interpretar la API de Moonraker."

    local audit
    audit="$(dpkg --audit 2>&1)" || die "dpkg --audit ha fallado: $audit"
    [[ -z "$audit" ]] || die "DPKG requiere reparación antes de actualizar:\n$audit"

    local available_kb
    available_kb="$(df -Pk / | awk 'NR==2 {print $4}')"
    [[ "$available_kb" =~ ^[0-9]+$ ]] || die "No se pudo determinar el espacio libre."
    (( available_kb >= 1048576 )) || die "Se requiere al menos 1 GiB libre en /."

    printf 'Espacio libre en /: '
    df -hP / | awk 'NR==2 {print $4}'
    printf 'Paquetes retenidos (hold):\n'
    apt-mark showhold || true

    local service state
    for service in klipper klipper-mcu moonraker; do
        state="$(systemctl is-active "$service" 2>/dev/null || true)"
        printf '%-16s %s\n' "$service" "${state:-unknown}"
        [[ "$state" == "active" ]] || die "El servicio $service no está activo."
    done

    section "ESTADO KLIPPER Y ACTIVIDAD DE IMPRESIÓN"
    local info stats
    info="$(curl --fail --silent --show-error --max-time 5 http://127.0.0.1:7125/printer/info)" ||
        die "No se pudo consultar /printer/info en Moonraker."
    stats="$(curl --fail --silent --show-error --max-time 5 'http://127.0.0.1:7125/printer/objects/query?print_stats=state')" ||
        die "No se pudo consultar print_stats en Moonraker."
    python3 -c 'import json,sys; d=json.load(sys.stdin); state=d.get("result",{}).get("state"); print("Klipper:",state); sys.exit(0 if state=="ready" else 1)' <<< "$info" ||
        die "Klipper no está en estado ready."
    python3 -c 'import json,sys; d=json.load(sys.stdin); state=d.get("result",{}).get("status",{}).get("print_stats",{}).get("state"); print("Impresión:",state); sys.exit(0 if state in ("standby","complete","cancelled") else 1)' <<< "$stats" ||
        die "La impresora no está inequívocamente inactiva (posible impresión, pausa o error)."
}

# Parse apt-get simulation output. We only accept upgrades of packages explicitly
# listed as already-upgradable and never accept removals or new package installs.
collect_upgrade_candidates() {
    local simulation
    simulation="$(apt-get -s upgrade 2>&1)" ||
        die "La simulación general de APT ha fallado:\\n$simulation"
    awk '
        /^Inst / {
            name=$2
            sub(/:.*/, "", name)
            if (name != "") print name
        }
        /^Remv / { print "!!REMOVAL!!" }
    ' <<< "$simulation"
}

simulate_explicit_upgrades() {
    local -n packages_ref=$1
    local output line name
    local -A allowed=()
    local -a install_lines=()
    local removals=0
    local unexpected=0

    (("${#packages_ref[@]}" > 0)) || {
        echo "No hay paquetes elegibles para actualizar."
        return 0
    }

    for name in "${packages_ref[@]}"; do allowed["$name"]=1; done

    output="$(apt-get -s --only-upgrade install "${packages_ref[@]}" 2>&1)" ||
        die "La simulación de actualización selectiva ha fallado:\n$output"

    while IFS= read -r line; do
        case "$line" in
            "Remv "*)
                printf 'ELIMINACIÓN NO PERMITIDA: %s\n' "$line"
                removals=1
                ;;
            "Inst "*)
                name="$(awk '{print $2}' <<<"$line")"
                name="${name%%:*}"
                install_lines+=("$line")
                if [[ -z "${allowed[$name]+x}" ]]; then
                    printf 'PAQUETE NO PREVISTO: %s\n' "$line"
                    unexpected=1
                fi
                ;;
        esac
    done <<< "$output"

    (( removals == 0 )) || die "La simulación propone eliminar paquetes; se cancela."
    (( unexpected == 0 )) || die "La simulación contiene paquetes no incluidos en la lista autorizada."
    printf '%s\n' "${install_lines[@]}"
}

run_check() {
    section "DIAGNÓSTICO LOCAL (SIN CAMBIOS)"
    check_platform
    check_health

    local candidate_output
    candidate_output="$(collect_upgrade_candidates)" ||
        die "No se pudieron obtener los candidatos APT."
    local -a candidates=()
    if [[ -n "$candidate_output" ]]; then
        mapfile -t candidates <<< "$candidate_output"
    fi
    local -a eligible=()
    local package
    for package in "${candidates[@]}"; do
        [[ "$package" == "!!REMOVAL!!" ]] &&
            die "La simulación general de APT propone eliminar paquetes."
        if ! is_protected "$package"; then
            eligible+=("$package")
        fi
    done

    printf '\nPaquetes con actualización disponible en caché: %d\n' "${#candidates[@]}"
    printf 'Paquetes elegibles (excluyendo firmware y arranque CB1): %d\n' "${#eligible[@]}"
    printf 'Excluidos expresamente: %s\n' "${PROTECTED_PACKAGES[*]}"
    printf '\nSimulación selectiva:\n'
    simulate_explicit_upgrades eligible
    echo
    echo "CHECK COMPLETADO: no se ha actualizado la caché APT ni modificado el sistema."
}

run_update() {
    section "VALIDACIÓN DE PLATAFORMA"
    check_platform
    check_health

    [[ -f "$BACKUP_SCRIPT" ]] ||
        die "No se encuentra backup_full.sh junto a este script: $BACKUP_SCRIPT"

    command -v sudo >/dev/null || die "sudo no está disponible."
    echo
    echo "Se solicitará autenticación sudo. A continuación se creará un backup."
    sudo -v

    section "COPIA DE SEGURIDAD"
    sudo bash "$BACKUP_SCRIPT"
    echo "Backup privilegiado terminado y verificado. Continuando con la actualización de índices APT..."

    section "ACTUALIZACIÓN DE ÍNDICES APT"
    sudo apt-get update || die "apt-get update ha fallado. No se instalará nada."

    section "SELECCIÓN DE PAQUETES"
    local candidate_output
    candidate_output="$(collect_upgrade_candidates)" ||
        die "No se pudieron obtener los candidatos APT."
    local -a candidates=()
    if [[ -n "$candidate_output" ]]; then
        mapfile -t candidates <<< "$candidate_output"
    fi
    local -a eligible=()
    local package
    for package in "${candidates[@]}"; do
        [[ "$package" == "!!REMOVAL!!" ]] &&
            die "La simulación general de APT propone eliminar paquetes."
        if ! is_protected "$package"; then
            eligible+=("$package")
        fi
    done

    printf 'Actualizaciones detectadas: %d\n' "${#candidates[@]}"
    printf 'Actualizaciones elegibles: %d\n' "${#eligible[@]}"
    printf 'Excluidos: %s\n' "${PROTECTED_PACKAGES[*]}"
    printf '\nSimulación de los paquetes elegibles:\n'
    simulate_explicit_upgrades eligible

    (("${#eligible[@]}" > 0)) || {
        echo "No hay actualizaciones elegibles. Finalizado sin instalar paquetes."
        exit 0
    }

    echo
    echo "IMPORTANTE:"
    echo " - No se actualizarán kernel, DTB ni U-Boot específico de la CB1."
    echo " - armbian-firmware queda excluido para revisión manual."
    echo " - No se instalarán paquetes nuevos ni se eliminarán paquetes."
    echo " - No se flasheará la Manta ni se reiniciará el CB1."
    echo
    read -r -p "Para autorizar la actualización escribe exactamente ACTUALIZAR: " answer
    [[ "$answer" == "ACTUALIZAR" ]] || die "Operación cancelada por el usuario."

    section "INSTALACIÓN"
    sudo apt-get --only-upgrade install "${eligible[@]}" ||
        die "APT ha informado de un error durante la actualización."

    section "COMPROBACIÓN FINAL"
    local audit
    audit="$(dpkg --audit 2>&1)" || die "dpkg --audit ha fallado tras actualizar: $audit"
    [[ -z "$audit" ]] || die "DPKG informa de paquetes pendientes:\n$audit"

    local service state
    for service in klipper klipper-mcu moonraker; do
        state="$(systemctl is-active "$service" 2>/dev/null || true)"
        printf '%-16s %s\n' "$service" "${state:-unknown}"
    done

    echo
    echo "ACTUALIZACIÓN COMPLETADA."
    echo "Revisa Mainsail y los servicios antes de imprimir."
    echo "No se ha reiniciado el sistema."
}

case "${1:-}" in
    --help|-h) usage ;;
    --check)
        [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."
        run_check
        ;;
    --update)
        [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."
        run_update
        ;;
    *)
        usage
        exit 2
        ;;
esac
