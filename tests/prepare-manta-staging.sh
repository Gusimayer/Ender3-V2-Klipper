#!/usr/bin/env bash
# Isolated tests for Manta SD staging. Never mounts or writes a physical SD card.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

export HOME="$TMP/home"
export FIRMWARE_ROOT="$TMP/firmware-root"
mkdir -p "$HOME" "$TMP/input"
SOURCE="$TMP/input/klipper-manta-stm32g0b1.bin"
printf 'simulated-manta-firmware\0\1\2\3\n' > "$SOURCE"

output="$(bash "$ROOT/scripts/prepare_manta_sd.sh" "$SOURCE")"
grep -q 'Preparación microSD completada:' <<< "$output"
mapfile -t staged < <(find "$FIRMWARE_ROOT/artifacts/manta/sd-card-staging" -mindepth 1 -maxdepth 1 -type d)
[[ "${#staged[@]}" -eq 1 ]] || {
    echo "Expected exactly one staging directory." >&2
    exit 1
}
STAGE="${staged[0]}"
[[ -f "$STAGE/firmware.bin" && -s "$STAGE/firmware.bin" ]]
cmp -s "$SOURCE" "$STAGE/firmware.bin"
(
    cd "$STAGE"
    sha256sum --check --status SHA256SUMS
)
[[ "$(stat -c '%a' "$STAGE")" == 700 ]]
[[ "$(stat -c '%a' "$STAGE/firmware.bin")" == 600 ]]
[[ "$(stat -c '%a' "$STAGE/SHA256SUMS")" == 600 ]]
grep -q 'no ha escrito en la tarjeta ni ha reiniciado' <<< "$output"

expect_failure() {
    local rc=0
    "$@" >/dev/null 2>&1 || rc=$?
    [[ "$rc" -ne 0 ]] || {
        echo "Expected command to fail: $*" >&2
        exit 1
    }
}
expect_failure bash "$ROOT/scripts/prepare_manta_sd.sh"
expect_failure bash "$ROOT/scripts/prepare_manta_sd.sh" "$TMP/input/missing.bin"
: > "$TMP/input/empty.bin"
expect_failure bash "$ROOT/scripts/prepare_manta_sd.sh" "$TMP/input/empty.bin"
expect_failure bash "$ROOT/scripts/prepare_manta_sd.sh" "$SOURCE" extra

# Invalid inputs must not create additional staging directories.
count="$(find "$FIRMWARE_ROOT/artifacts/manta/sd-card-staging" -mindepth 1 -maxdepth 1 -type d | wc -l)"
[[ "$count" -eq 1 ]]

echo "PASS: Manta SD staging tests completed."
