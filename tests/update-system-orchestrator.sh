#!/usr/bin/env bash
# End-to-end phase tests for update_system.sh using isolated command/script mocks.
# Runs only in non-root CI; never invokes real APT, systemd, Moonraker or hardware.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

SCENARIO="$TMP/success"
mkdir -p "$SCENARIO/home" "$SCENARIO/mock-bin" "$SCENARIO/serial" "$SCENARIO/device-tree" "$SCENARIO/firmware-root/profiles/manta-stm32g0b1" "$SCENARIO/firmware-root/profiles/cb1-linux"
printf 'ID=bigtreetech-cb1\nPRETTY_NAME="BIGTREETECH CB1"\nVERSION_CODENAME=trixie\n' > "$SCENARIO/os-release"
printf 'BigTreeTech CB1\0' > "$SCENARIO/device-tree/model"
printf 'bigtreetech,cb1\0allwinner,sun50i-h616\0' > "$SCENARIO/device-tree/compatible"
: > "$SCENARIO/firmware-root/profiles/manta-stm32g0b1/.config"
: > "$SCENARIO/firmware-root/profiles/cb1-linux/.config"
touch "$SCENARIO/serial/usb-Klipper_stm32g0b1xx-test"
ln -s "$SCENARIO/serial/usb-Klipper_stm32g0b1xx-test" "$SCENARIO/serial/usb-Klipper_stm32g0b1xx-test-link"
export TEST_LOG="$SCENARIO/actions.log"

cat > "$SCENARIO/mock-bin/dpkg" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  --print-architecture) echo arm64 ;;
  --audit) exit 0 ;;
  *) echo "unexpected dpkg args: $*" >&2; exit 2 ;;
esac
MOCK
cat > "$SCENARIO/mock-bin/df" <<'MOCK'
#!/usr/bin/env bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/root 4000000 1000000 3000000 25%% /\n'
MOCK
cat > "$SCENARIO/mock-bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == is-active ]] || exit 2
echo active
MOCK
cat > "$SCENARIO/mock-bin/curl" <<'MOCK'
#!/usr/bin/env bash
url="${!#}"
case "$url" in
  */printer/info) printf '{"result":{"state":"ready"}}\n' ;;
  *print_stats=state*) printf '{"result":{"status":{"print_stats":{"state":"standby"}}}}\n' ;;
  *) echo "unexpected curl URL: $url" >&2; exit 2 ;;
esac
MOCK
cat > "$SCENARIO/mock-bin/python3" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == -c && "${2:-}" == *os.sched_setscheduler* ]]; then
  if [[ "${MOCK_RT_SCHEDULER_FAIL:-0}" == 1 ]]; then
    echo "SCHED_FIFO rejected: Operation not permitted" >&2
    exit 1
  fi
  echo "SCHED_FIFO available at Klipper priority; original policy restored."
  exit 0
fi
exec /usr/bin/python3 "$@"
MOCK
cat > "$SCENARIO/mock-bin/apt-get" <<'MOCK'
#!/usr/bin/env bash
printf 'APT %s\n' "$*" >> "$TEST_LOG"
case "$*" in
  update) [[ "${MOCK_APT_UPDATE_FAIL:-0}" != 1 ]] || exit 31; exit 0 ;;
  '-s upgrade')
    printf 'Inst curl [1.0] (2.0 repo)\n'
    printf 'Inst armbian-firmware [1.0] (2.0 repo)\n'
    ;;
  '-s --only-upgrade install '*)
    printf 'Inst curl [1.0] (2.0 repo)\n'
    ;;
  '--only-upgrade install '*)
    [[ "${MOCK_APT_INSTALL_FAIL:-0}" != 1 ]] || exit 32
    exit 0
    ;;
  *) echo "unexpected apt-get args: $*" >&2; exit 2 ;;
esac
MOCK
cat > "$SCENARIO/mock-bin/sudo" <<'MOCK'
#!/usr/bin/env bash
printf 'SUDO %s\n' "$*" >> "$TEST_LOG"
if [[ "$1" == -v ]]; then exit 0; fi
exec "$@"
MOCK
cat > "$SCENARIO/mock-bin/make" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
chmod +x "$SCENARIO/mock-bin/"*

cat > "$SCENARIO/backup.sh" <<'MOCK'
#!/usr/bin/env bash
printf 'BACKUP\n' >> "$TEST_LOG"
[[ "${MOCK_BACKUP_FAIL:-0}" != 1 ]]
MOCK
cat > "$SCENARIO/firmware-manager.sh" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf 'FIRMWARE_MANAGER %s\n' "$*" >> "$TEST_LOG"
[[ "${MOCK_MANAGER_FAIL:-}" != "${2:-}" ]] || exit 17
if [[ "$1" == --build ]]; then
  profile="$2"
  if [[ "$profile" == manta ]]; then
    dir="$FIRMWARE_ROOT/artifacts/manta/build"
    mkdir -p "$dir"
    printf 'fake manta firmware\n' > "$dir/klipper-manta-stm32g0b1.bin"
    mkdir -p "$FIRMWARE_ROOT/artifacts/manta"
    ln -sfn "$dir" "$FIRMWARE_ROOT/artifacts/manta/current"
  else
    dir="$FIRMWARE_ROOT/artifacts/cb1/build"
    mkdir -p "$dir"
    printf 'fake cb1 executable\n' > "$dir/klipper-mcu-cb1"
    chmod 700 "$dir/klipper-mcu-cb1"
    mkdir -p "$FIRMWARE_ROOT/artifacts/cb1"
    ln -sfn "$dir" "$FIRMWARE_ROOT/artifacts/cb1/current"
  fi
fi
MOCK
cat > "$SCENARIO/prepare-manta.sh" <<'MOCK'
#!/usr/bin/env bash
printf 'PREPARE_MANTA %s\n' "$1" >> "$TEST_LOG"
[[ "${MOCK_PREPARE_FAIL:-0}" != 1 && -s "$1" ]]
MOCK
cat > "$SCENARIO/install-cb1.sh" <<'MOCK'
#!/usr/bin/env bash
printf 'INSTALL_CB1 %s\n' "$1" >> "$TEST_LOG"
[[ "${MOCK_INSTALL_FAIL:-0}" != 1 && -x "$1" ]]
MOCK
chmod +x "$SCENARIO/"*.sh

export CI=true
export UPDATE_SYSTEM_TEST_MODE=1
export HOME="$SCENARIO/home"
export FIRMWARE_ROOT="$SCENARIO/firmware-root"
export PATH="$SCENARIO/mock-bin:$PATH"
export UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release"
export UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model"
export UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible"
export UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial"
export UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh"
export UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh"
export UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh"
export UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh"
export UPDATE_SYSTEM_MOONRAKER="http://mock.invalid"

# Armbian identity is accepted only with the positive CB1 Device Tree marker.
ARMBIAN_FIXTURE="$TMP/armbian-device-tree"
mkdir -p "$ARMBIAN_FIXTURE"
printf 'ID=armbian\nPRETTY_NAME="Armbian 26.11.9 trixie"\nVERSION_CODENAME=trixie\n' > "$ARMBIAN_FIXTURE/os-release"
printf 'BigTreeTech CB1\0' > "$ARMBIAN_FIXTURE/model"
printf 'bigtreetech,cb1\0allwinner,sun50i-h616\0' > "$ARMBIAN_FIXTURE/compatible"
env CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$ARMBIAN_FIXTURE/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$ARMBIAN_FIXTURE/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$ARMBIAN_FIXTURE/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" \
  PATH="$SCENARIO/mock-bin:$PATH" \
  bash "$ROOT/scripts/update_system.sh" --check >/dev/null

# An Armbian/H616 identity without the CB1-specific marker must be rejected.
printf 'allwinner,sun50i-h616\0' > "$ARMBIAN_FIXTURE/compatible"
printf 'Generic H616 board\0' > "$ARMBIAN_FIXTURE/model"
rc=0
env CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$ARMBIAN_FIXTURE/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$ARMBIAN_FIXTURE/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$ARMBIAN_FIXTURE/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" \
  PATH="$SCENARIO/mock-bin:$PATH" \
  bash "$ROOT/scripts/update_system.sh" --check >"$ARMBIAN_FIXTURE/rejected.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
grep -q 'No se pudo identificar BIGTREETECH CB1' "$ARMBIAN_FIXTURE/rejected.log"

# A scheduler failure must stop the update before backup, APT or firmware work.
FAIL_RT="$TMP/realtime-preflight-failure"
mkdir -p "$FAIL_RT/home" "$FAIL_RT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_RT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_RT/home" FIRMWARE_ROOT="$FAIL_RT/firmware-root" TEST_LOG="$FAIL_RT/actions.log"
export MOCK_RT_SCHEDULER_FAIL=1 MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >"$FAIL_RT/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
! grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q 'Se cancela antes del backup, APT o firmware' "$FAIL_RT/output.log"

# First invocation: backup, selective APT, Manta build and staging pause.
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
export MOCK_RT_SCHEDULER_FAIL=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^APT update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q 'Se cancela antes del backup, APT o firmware' "$FAIL_RT/output.log"

# First invocation: backup, selective APT, Manta build and staging pause.
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
export MOCK_RT_SCHEDULER_FAIL=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^APT update
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^APT update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q 'Se cancela antes del backup, APT o firmware' "$FAIL_RT/output.log"

# First invocation: backup, selective APT, Manta build and staging pause.
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
export MOCK_RT_SCHEDULER_FAIL=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q 'Se cancela antes del backup, APT o firmware' "$FAIL_RT/output.log"

# First invocation: backup, selective APT, Manta build and staging pause.
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
export MOCK_RT_SCHEDULER_FAIL=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^APT update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
 "$TEST_LOG"
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q 'Se cancela antes del backup, APT o firmware' "$FAIL_RT/output.log"

# First invocation: backup, selective APT, Manta build and staging pause.
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
export MOCK_RT_SCHEDULER_FAIL=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_WAITING_FOR_MANUAL_FLASH ]]
grep -q '^BACKUP$' "$TEST_LOG"
grep -q '^PREPARE_MANTA ' "$TEST_LOG"
! grep -q '^INSTALL_CB1 ' "$TEST_LOG"
! grep -q 'APT --only-upgrade install armbian-firmware' "$TEST_LOG"

# Second invocation: Manta verification, then CB1 build/install and completion.
printf 'MANTA FLASHEADA\n' | bash "$ROOT/scripts/update_system.sh" --update
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == COMPLETE ]]
grep -q '^INSTALL_CB1 ' "$TEST_LOG"
grep -q '^SUDO bash .*/install-cb1.sh ' "$TEST_LOG"

# A completed run is idempotent and does not invoke another installation.
before="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
bash "$ROOT/scripts/update_system.sh" --update
after="$(grep -c '^INSTALL_CB1 ' "$TEST_LOG")"
[[ "$before" == "$after" ]]

# Backup failure must stop before APT and must not advance persistent state.
FAIL_SCENARIO="$TMP/backup-failure"
mkdir -p "$FAIL_SCENARIO"
export FIRMWARE_ROOT="$FAIL_SCENARIO/firmware-root"
export HOME="$FAIL_SCENARIO/home"
mkdir -p "$HOME" "$FIRMWARE_ROOT/profiles/manta-stm32g0b1" "$FIRMWARE_ROOT/profiles/cb1-linux"
export TEST_LOG="$FAIL_SCENARIO/actions.log"
export MOCK_BACKUP_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
grep -q '^BACKUP$' "$TEST_LOG"
! grep -q '^APT update$' "$TEST_LOG"


# APT failure must leave START (no phase file) and must not build Manta.
FAIL_APT="$TMP/apt-failure"
mkdir -p "$FAIL_APT/home" "$FAIL_APT/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT/home" FIRMWARE_ROOT="$FAIL_APT/firmware-root" TEST_LOG="$FAIL_APT/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && ! -e "$FIRMWARE_ROOT/update-state/phase" ]]
! grep -q '^FIRMWARE_MANAGER ' "$TEST_LOG"

# Manta build and SD-staging failures must retain APT_COMPLETED for safe retry.
for failure in manager staging; do
  FAIL_DIR="$TMP/manta-$failure"
  mkdir -p "$FAIL_DIR/home" "$FAIL_DIR/firmware-root/profiles/manta-stm32g0b1" "$FAIL_DIR/firmware-root/profiles/cb1-linux"
  export HOME="$FAIL_DIR/home" FIRMWARE_ROOT="$FAIL_DIR/firmware-root" TEST_LOG="$FAIL_DIR/actions.log"
  mkdir -p "$FIRMWARE_ROOT/update-state"
  printf 'APT_COMPLETED\n' > "$FIRMWARE_ROOT/update-state/phase"
  export MOCK_APT_UPDATE_FAIL=0 MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0
  if [[ "$failure" == manager ]]; then export MOCK_MANAGER_FAIL=manta; else export MOCK_PREPARE_FAIL=1; fi
  rc=0
  bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_COMPLETED ]]
done

# CB1 installer failure must retain MANTA_VERIFIED; it must not claim COMPLETE.
FAIL_CB1="$TMP/cb1-failure"
mkdir -p "$FAIL_CB1/home" "$FAIL_CB1/firmware-root/profiles/manta-stm32g0b1" "$FAIL_CB1/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_CB1/home" FIRMWARE_ROOT="$FAIL_CB1/firmware-root" TEST_LOG="$FAIL_CB1/actions.log"
mkdir -p "$FIRMWARE_ROOT/update-state" "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1"
printf 'MANTA_VERIFIED\n' > "$FIRMWARE_ROOT/update-state/phase"
printf 'fake cb1 executable\n' > "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
chmod 700 "$FIRMWARE_ROOT/artifacts/cb1/build/klipper-mcu-cb1"
ln -s "$FIRMWARE_ROOT/artifacts/cb1/build" "$FIRMWARE_ROOT/artifacts/cb1/current"
export MOCK_MANAGER_FAIL= MOCK_PREPARE_FAIL=0 MOCK_INSTALL_FAIL=1
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 && "$(cat "$FIRMWARE_ROOT/update-state/phase")" == MANTA_VERIFIED ]]

# --check and an already-COMPLETE --update must not require git/make.
NO_BUILD_BIN="$TMP/no-build-bin"
mkdir -p "$NO_BUILD_BIN"
for cmd in bash dirname dpkg df systemctl curl apt-get find awk timeout python3 sha256sum cat; do
  target="$(command -v "$cmd")"
  ln -s "$target" "$NO_BUILD_BIN/$cmd"
done
for cmd in dpkg df systemctl curl apt-get; do
  ln -sf "$SCENARIO/mock-bin/$cmd" "$NO_BUILD_BIN/$cmd"
done
export HOME="$SCENARIO/home" FIRMWARE_ROOT="$SCENARIO/firmware-root" TEST_LOG="$SCENARIO/actions.log"
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --check >/dev/null
env PATH="$NO_BUILD_BIN" CI=true UPDATE_SYSTEM_TEST_MODE=1 \
  UPDATE_SYSTEM_OS_RELEASE_FILE="$SCENARIO/os-release" \
  UPDATE_SYSTEM_DEVICE_TREE_MODEL_FILE="$SCENARIO/device-tree/model" \
  UPDATE_SYSTEM_DEVICE_TREE_COMPATIBLE_FILE="$SCENARIO/device-tree/compatible" \
  UPDATE_SYSTEM_SERIAL_DIR="$SCENARIO/serial" \
  UPDATE_SYSTEM_BACKUP_SCRIPT="$SCENARIO/backup.sh" \
  UPDATE_SYSTEM_FIRMWARE_MANAGER="$SCENARIO/firmware-manager.sh" \
  UPDATE_SYSTEM_MANTA_PREPARE="$SCENARIO/prepare-manta.sh" \
  UPDATE_SYSTEM_CB1_INSTALLER="$SCENARIO/install-cb1.sh" \
  UPDATE_SYSTEM_MOONRAKER="http://mock.invalid" \
  HOME="$HOME" FIRMWARE_ROOT="$FIRMWARE_ROOT" \
  /bin/bash "$ROOT/scripts/update_system.sh" --update >/dev/null
# An interrupted/failed APT package transaction must fail closed on retry.
FAIL_APT_INSTALL="$TMP/apt-install-failure"
mkdir -p "$FAIL_APT_INSTALL/home" "$FAIL_APT_INSTALL/firmware-root/profiles/manta-stm32g0b1" "$FAIL_APT_INSTALL/firmware-root/profiles/cb1-linux"
export HOME="$FAIL_APT_INSTALL/home" FIRMWARE_ROOT="$FAIL_APT_INSTALL/firmware-root" TEST_LOG="$FAIL_APT_INSTALL/actions.log"
export MOCK_BACKUP_FAIL=0 MOCK_APT_UPDATE_FAIL=0 MOCK_APT_INSTALL_FAIL=1
rc=0
printf 'ACTUALIZAR APT\n' | bash "$ROOT/scripts/update_system.sh" --update >"$FAIL_APT_INSTALL/output.log" 2>&1 || rc=$?
if [[ ! -f "$FIRMWARE_ROOT/update-state/phase" || "$(cat "$FIRMWARE_ROOT/update-state/phase")" != APT_INSTALLING ]]; then
  cat "$FAIL_APT_INSTALL/output.log" >&2
  echo "Expected APT_INSTALLING after injected APT install failure (exit=$rc)." >&2
  exit 1
fi
[[ "$rc" -ne 0 ]]
install_calls_before="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
export MOCK_APT_INSTALL_FAIL=0
rc=0
bash "$ROOT/scripts/update_system.sh" --update </dev/null >/dev/null 2>&1 || rc=$?
install_calls_after="$(grep -c '^APT --only-upgrade install ' "$TEST_LOG")"
[[ "$rc" -ne 0 && "$install_calls_before" == "$install_calls_after" ]]
[[ "$(cat "$FIRMWARE_ROOT/update-state/phase")" == APT_INSTALLING ]]

echo "PASS: update_system success, resume, idempotency and injected failure tests completed."
