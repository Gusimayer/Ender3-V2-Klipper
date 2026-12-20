#!/usr/bin/env bash
# Safe smoke tests: no APT, hardware access, firmware build, flash or service changes.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
export HOME="$TMP/home"
export FIRMWARE_ROOT="$TMP/klipper-firmware"
mkdir -p "$HOME"

for script in \
    "$ROOT/scripts/update_system.sh" \
    "$ROOT/scripts/firmware_manager.sh" \
    "$ROOT/scripts/install_cb1_mcu.sh" \
    "$ROOT/scripts/prepare_manta_sd.sh" \
    "$ROOT/scripts/backup_full.sh"; do
    bash -n "$script"
done

bash "$ROOT/scripts/update_system.sh" --help >/dev/null
menu_output="$(printf '6\n' | bash "$ROOT/scripts/update_system.sh")"
grep -q 'ACTUALIZAR FIRMWARE' <<< "$menu_output"
grep -q 'Manta STM32' <<< "$menu_output"
bash "$ROOT/scripts/update_system.sh" --menu <<< '6' >/dev/null
help_output="$(printf '5\\n6\\n' | bash "$ROOT/scripts/update_system.sh")"
grep -q 'AYUDA RÁPIDA' <<< "$help_output"
grep -q 'docs/maintenance/GUIA-USO-SCRIPTS.md' <<< "$help_output"
bash "$ROOT/scripts/firmware_manager.sh" --help >/dev/null
status="$(bash "$ROOT/scripts/firmware_manager.sh" --status)"
grep -q '^\[manta\]' <<< "$status"
grep -q '^\[cb1\]' <<< "$status"
[[ -d "$FIRMWARE_ROOT/profiles" && -d "$FIRMWARE_ROOT/worktrees" ]]

expect_usage_error() {
    local script="$1" output rc=0
    output="$(bash "$script" --invalid 2>&1)" || rc=$?
    [[ "$rc" -eq 2 ]] || {
        printf 'Expected exit 2 from %s, got %s\n%s\n' "$script" "$rc" "$output" >&2
        return 1
    }
}
expect_usage_error "$ROOT/scripts/update_system.sh"
expect_usage_error "$ROOT/scripts/firmware_manager.sh"

echo "PASS: safe CLI smoke tests completed."
