#!/usr/bin/env bash
#
# diagnose.sh — Read-only diagnostic snapshot for Ender 3 V2 / Manta E3EZ / CB1.
#
# This script does not install, upgrade, remove, restart, flash, or modify anything.
# It does not run apt update. It only reads local system and repository state and
# performs an APT simulation using the package lists already present on the CB1.

set -u
export LC_ALL=C

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
Usage: ./diagnose.sh

Collects a read-only diagnostic snapshot:
  - OS, kernel, architecture and storage summary
  - installed versions of Klipper-related services (where available)
  - systemd service states
  - Git branch, commit and working-tree state of known repositories
  - MCU serial device links
  - count of packages marked upgradable in the local APT cache
  - APT upgrade simulation (no packages are changed)

No sudo is required. No network refresh is performed.
The report is printed to standard output. Review it before sharing publicly.
HELP
    exit 0
fi

if [[ $# -ne 0 ]]; then
    echo "ERROR: unsupported argument: $1" >&2
    echo "Run ./diagnose.sh --help for usage." >&2
    exit 2
fi

HOME_DIR="${HOME:-/home/biqu}"

section() {
    printf '\n========== %s ==========\n' "$1"
}

show_command() {
    local label="$1"
    shift
    printf '\n-- %s --\n' "$label"
    "$@" 2>&1 || true
}

section "IDENTITY"
printf 'Date: '
date --iso-8601=seconds 2>/dev/null || date
printf 'User: %s\n' "$(id -un)"
printf 'Hostname: %s\n' "$(hostname 2>/dev/null || echo unknown)"
printf 'Uptime: '
uptime -p 2>/dev/null || uptime

section "OPERATING SYSTEM"
if [[ -r /etc/os-release ]]; then
    grep -E '^(PRETTY_NAME|VERSION|VERSION_CODENAME|ID)=' /etc/os-release || true
fi
printf 'Kernel: %s\n' "$(uname -r)"
printf 'Architecture: %s\n' "$(dpkg --print-architecture 2>/dev/null || uname -m)"

section "STORAGE AND MEMORY"
show_command "Filesystem usage" df -h /
show_command "Block devices" lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT
show_command "Memory" free -h

section "INSTALLED COMPONENT VERSIONS"
for item in klipper moonraker crowsnest mainsail klipperscreen; do
    path="$HOME_DIR/$item"
    if [[ -d "$path/.git" ]]; then
        commit="$(git -C "$path" rev-parse --short HEAD 2>/dev/null || echo unknown)"
        describe="$(git -C "$path" describe --tags --always 2>/dev/null || echo unknown)"
        printf '%s: %s (%s)\n' "$item" "$describe" "$commit"
    else
        printf '%s: repository not found at %s\n' "$item" "$path"
    fi
done

section "GIT WORKING-TREE STATUS"
for item in klipper moonraker mainsail mainsail-config crowsnest sonar KlipperScreen moonraker-timelapse print_area_bed_mesh; do
    path="$HOME_DIR/$item"
    if git -C "$path" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        branch="$(git -C "$path" branch --show-current 2>/dev/null || true)"
        commit="$(git -C "$path" rev-parse --short HEAD 2>/dev/null || echo unknown)"
        if [[ -z "$(git -C "$path" status --porcelain 2>/dev/null)" ]]; then
            state="clean"
        else
            state="modified/untracked files present"
        fi
        printf '%s: branch=%s commit=%s state=%s\n' "$item" "${branch:-detached}" "$commit" "$state"
    else
        printf '%s: not a Git working tree\n' "$item"
    fi
done

section "SYSTEMD SERVICE STATES"
for service in klipper klipper-mcu moonraker crowsnest nginx NetworkManager; do
    state="$(systemctl is-active "$service" 2>/dev/null || true)"
    printf '%-18s %s\n' "$service" "${state:-unknown}"
done
printf '\nFailed units:\n'
systemctl --failed --no-legend --no-pager 2>/dev/null || true

section "MCU AND SERIAL DEVICES"
if [[ -d /dev/serial/by-id ]]; then
    find /dev/serial/by-id -maxdepth 1 -type l -printf '%f -> %l\n' 2>/dev/null | sort
else
    echo "/dev/serial/by-id does not exist"
fi
if [[ -S "$HOME_DIR/printer_data/comms/klippy.sock" ]]; then
    echo "Klipper Unix socket: present"
else
    echo "Klipper Unix socket: not found at $HOME_DIR/printer_data/comms/klippy.sock"
fi
if [[ -e /tmp/klipper_host_mcu ]]; then
    ls -l /tmp/klipper_host_mcu
else
    echo "/tmp/klipper_host_mcu: not present"
fi

section "APT PACKAGE STATE (LOCAL CACHE ONLY)"
if command -v apt >/dev/null 2>&1; then
    upgradable="$(apt list --upgradable 2>/dev/null | awk 'NR > 1 && index($0, \"/\") { n++ } END { print n+0 }')"
    printf 'Packages marked upgradable in local APT cache: %s\n' "$upgradable"
    echo "APT upgrade simulation (no package changes are made):"
    if command -v apt-get >/dev/null 2>&1; then
        apt-get -s upgrade 2>/dev/null | awk '
            /^Inst / { install++ }
            /^Remv / { remove++ }
            END {
                printf "  Packages to install/upgrade in simulation: %d\n", install+0
                printf "  Packages to remove in simulation: %d\n", remove+0
            }'
    else
        echo "apt-get not found; simulation skipped"
    fi
else
    echo "APT not found"
fi

section "END"
echo "Diagnostic only: no packages, services, repositories, configuration files, or firmware were changed."
echo "Review this output and redact private details before posting it publicly."
