#!/usr/bin/env bash
# Isolated firmware_manager build tests using a local Git repository and mock make.
# No Klipper source build, hardware, firmware flash, or live printer files.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

export HOME="$TMP/home"
export FIRMWARE_ROOT="$TMP/firmware-root"
export KLIPPER_DIR="$TMP/klipper"
mkdir -p "$HOME" "$KLIPPER_DIR" "$TMP/mock-bin" "$TMP/live-out"
export MOCK_BUILD_COUNTER="$TMP/build-counter"
printf 'live config sentinel\n' > "$KLIPPER_DIR/.config"
printf 'live output sentinel\n' > "$TMP/live-out/sentinel"

git -C "$KLIPPER_DIR" init -q
git -C "$KLIPPER_DIR" config user.name "CI Test"
git -C "$KLIPPER_DIR" config user.email "ci@example.invalid"
printf 'fixture source\n' > "$KLIPPER_DIR/README"
# Track the sentinel config so the fixture repository starts clean.
git -C "$KLIPPER_DIR" add README .config
git -C "$KLIPPER_DIR" commit -qm "fixture source"
COMMIT="$(git -C "$KLIPPER_DIR" rev-parse HEAD)"

cat > "$TMP/mock-bin/make" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# -eq 0 ]] || { echo "Unexpected make arguments: $*" >&2; exit 2; }
mkdir -p out
n=0
[[ ! -f "$MOCK_BUILD_COUNTER" ]] || n="$(cat "$MOCK_BUILD_COUNTER")"
n=$((n + 1))
printf '%s\n' "$n" > "$MOCK_BUILD_COUNTER"
if grep -qx 'CONFIG_MACH_LINUX=y' .config; then
    printf 'mock CB1 ELF build %s\n' "$n" > out/klipper.elf
else
    printf 'mock Manta BIN build %s\n' "$n" > out/klipper.bin
fi
MOCK
chmod +x "$TMP/mock-bin/make"
export PATH="$TMP/mock-bin:$PATH"

MANTA="$FIRMWARE_ROOT/profiles/manta-stm32g0b1"
CB1="$FIRMWARE_ROOT/profiles/cb1-linux"
mkdir -p "$MANTA" "$CB1"
cat > "$MANTA/.config" <<'CFG'
CONFIG_MACH_STM32=y
CONFIG_MACH_STM32G0B1=y
CONFIG_STM32_FLASH_START_2000=y
CONFIG_STM32_CLOCK_REF_8M=y
CONFIG_STM32_USB_PA11_PA12=y
CFG
cat > "$CB1/.config" <<'CFG'
CONFIG_MACH_LINUX=y
CONFIG_CLOCK_FREQ=50000000
CONFIG_USB_VENDOR_ID=0x1d50
CONFIG_USB_DEVICE_ID=0x614e
CONFIG_USB_SERIAL_NUMBER="12345"
CFG
printf '%s\n' "$COMMIT" > "$MANTA/source-commit"
printf '%s\n' "$COMMIT" > "$CB1/source-commit"

run_build() {
    local profile="$1"
    bash "$ROOT/scripts/firmware_manager.sh" --build "$profile"
}
run_build manta
MANTA_CURRENT="$FIRMWARE_ROOT/artifacts/manta/current"
[[ -L "$MANTA_CURRENT" ]]
[[ -s "$MANTA_CURRENT/klipper-manta-stm32g0b1.bin" ]]
[[ "$(stat -c '%a' "$MANTA_CURRENT/klipper-manta-stm32g0b1.bin")" == 600 ]]
(
    cd "$MANTA_CURRENT"
    sha256sum --check --status SHA256SUMS
)
grep -qx 'profile=manta' "$MANTA_CURRENT/manifest.txt"

run_build cb1
CB1_CURRENT="$FIRMWARE_ROOT/artifacts/cb1/current"
[[ -L "$CB1_CURRENT" ]]
[[ -s "$CB1_CURRENT/klipper-mcu-cb1" ]]
[[ "$(stat -c '%a' "$CB1_CURRENT/klipper-mcu-cb1")" == 700 ]]
[[ -x "$CB1_CURRENT/klipper-mcu-cb1" ]]
(
    cd "$CB1_CURRENT"
    sha256sum --check --status SHA256SUMS
)
grep -qx 'profile=cb1' "$CB1_CURRENT/manifest.txt"

OLD_MANTA="$(readlink -f "$MANTA_CURRENT")"
sleep 1
run_build manta
NEW_MANTA="$(readlink -f "$MANTA_CURRENT")"
[[ "$OLD_MANTA" != "$NEW_MANTA" ]]
[[ -L "$FIRMWARE_ROOT/artifacts/manta/previous" ]]
[[ "$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")" == "$OLD_MANTA" ]]
PREVIOUS_BEFORE_FAILURE="$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")"
(
    cd "$MANTA_CURRENT"
    sha256sum --check --status SHA256SUMS
)

# Inject failure while preparing the new current link. The existing current
# pointer must remain usable and still reference the last successful artifact.
cat > "$TMP/mock-bin/ln" <<'MOCK_LN'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == "$FIRMWARE_ROOT/artifacts/manta/.current."* ]]; then
    echo "injected current-link preparation failure" >&2
    exit 73
  fi
done
exec /usr/bin/ln "$@"
MOCK_LN
chmod +x "$TMP/mock-bin/ln"
rc=0
run_build manta >"$TMP/promotion-failure.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ "$(readlink -f "$MANTA_CURRENT")" == "$NEW_MANTA" ]]
[[ -L "$FIRMWARE_ROOT/artifacts/manta/previous" ]]
[[ "$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")" == "$PREVIOUS_BEFORE_FAILURE" ]]
grep -q 'No se pudo preparar el enlace current' "$TMP/promotion-failure.log"
rm -f "$TMP/mock-bin/ln"

# A failed current promotion must leave both public pointers untouched.
CURRENT_BEFORE_MV_FAILURE="$(readlink -f "$MANTA_CURRENT")"
PREVIOUS_BEFORE_MV_FAILURE="$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")"
cat > "$TMP/mock-bin/mv" <<'MOCK_MV'
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "${1:-}" == -Tf && "${3:-}" == "$FIRMWARE_ROOT/artifacts/manta/${FAIL_PROMOTION_TARGET:-}" ]]; then
  echo "injected ${FAIL_PROMOTION_TARGET} promotion failure" >&2
  exit 76
fi
exec /usr/bin/mv "$@"
MOCK_MV
chmod +x "$TMP/mock-bin/mv"
rc=0
FAIL_PROMOTION_TARGET=current run_build manta >"$TMP/current-mv-failure.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ "$(readlink -f "$MANTA_CURRENT")" == "$CURRENT_BEFORE_MV_FAILURE" ]]
[[ "$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")" == "$PREVIOUS_BEFORE_MV_FAILURE" ]]
grep -q 'No se pudo promover el nuevo artefacto a current' "$TMP/current-mv-failure.log"

# If previous promotion fails after current moves, current must be rolled back.
rc=0
FAIL_PROMOTION_TARGET=previous run_build manta >"$TMP/previous-mv-failure.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ "$(readlink -f "$MANTA_CURRENT")" == "$CURRENT_BEFORE_MV_FAILURE" ]]
[[ "$(readlink -f "$FIRMWARE_ROOT/artifacts/manta/previous")" == "$PREVIOUS_BEFORE_MV_FAILURE" ]]
grep -q 'current se ha restaurado' "$TMP/previous-mv-failure.log"
rm -f "$TMP/mock-bin/mv"

# Never replace a regular file accidentally occupying the previous pointer.
PREVIOUS_PATH="$FIRMWARE_ROOT/artifacts/manta/previous"
PREVIOUS_SAVED="$FIRMWARE_ROOT/artifacts/manta/.previous-test-saved"
mv "$PREVIOUS_PATH" "$PREVIOUS_SAVED"
printf 'do-not-overwrite\\n' > "$PREVIOUS_PATH"
CURRENT_BEFORE_GUARD="$(readlink -f "$MANTA_CURRENT")"
rc=0
run_build manta >"$TMP/previous-regular-file.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ -f "$PREVIOUS_PATH" && ! -L "$PREVIOUS_PATH" ]]
grep -q 'ART/previous existe y no es un enlace simbólico' "$TMP/previous-regular-file.log"
[[ "$(readlink -f "$MANTA_CURRENT")" == "$CURRENT_BEFORE_GUARD" ]]
cmp -s "$PREVIOUS_PATH" <(printf 'do-not-overwrite\\n')
rm -f "$PREVIOUS_PATH"
mv "$PREVIOUS_SAVED" "$PREVIOUS_PATH"

cmp -s "$KLIPPER_DIR/.config" <(printf 'live config sentinel\n')
cmp -s "$TMP/live-out/sentinel" <(printf 'live output sentinel\n')
[[ "$(git -C "$KLIPPER_DIR" status --porcelain)" == "" ]]

echo "PASS: isolated firmware_manager build tests completed."
