#!/usr/bin/env bash
# Isolated installer transaction tests. All paths/services/HTTP are mocked.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
MOCK="$TMP/mock-bin"
mkdir -p "$MOCK" "$TMP/success" "$TMP/rollback"
cat > "$MOCK/systemctl" <<'MOCK_SYSTEMCTL'
#!/usr/bin/env bash
set -Eeuo pipefail
state="${MOCK_STATE_DIR:?}/services"
mkdir -p "$state"
action="$1"; shift
case "$action" in
  is-active)
    [[ "${1:-}" == --quiet ]] && shift
    [[ -f "$state/$1" ]] && [[ "$(cat "$state/$1")" == active ]]
    ;;
  stop)
    for service in "$@"; do
      [[ "$service" != "${FAIL_STOP_SERVICE:-}" ]] || exit 1
      echo inactive > "$state/$service"
    done
    ;;
  start)
    service="$1"
    if [[ "$service" == "${FAIL_START_SERVICE:-}" && ! -e "$MOCK_STATE_DIR/fail-once" ]]; then
      : > "$MOCK_STATE_DIR/fail-once"
      exit 1
    fi
    echo active > "$state/$service"
    ;;
  *) echo "unexpected systemctl call: $action $*" >&2; exit 90 ;;
esac
MOCK_SYSTEMCTL
cat > "$MOCK/curl" <<'MOCK_CURL'
#!/usr/bin/env bash
case "$*" in
  */printer/info) printf '{"result":{"state":"ready"}}' ;;
  *print_stats=state*) printf '{"result":{"status":{"print_stats":{"state":"standby"}}}}' ;;
  *) exit 91 ;;
esac
MOCK_CURL
cat > "$MOCK/file" <<'MOCK_FILE'
#!/usr/bin/env bash
echo "$1: ELF 64-bit LSB pie executable, ARM aarch64, dynamically linked"
MOCK_FILE
cat > "$MOCK/ldd" <<'MOCK_LDD'
#!/usr/bin/env bash
echo "statically linked"
MOCK_LDD
chmod +x "$MOCK"/*
init_case() {
  local dir="$1"
  mkdir -p "$dir/state/services"
  echo active > "$dir/state/services/klipper"
  echo active > "$dir/state/services/klipper-mcu"
  printf 'OLD-KLIPPER-MCU\n' > "$dir/klipper_mcu"
  printf 'NEW-KLIPPER-MCU\n' > "$dir/new-artifact"
  chmod 755 "$dir/klipper_mcu" "$dir/new-artifact"
}
run_installer() {
  local dir="$1" fail_service="${2:-}"
  printf 'INSTALAR CB1 MCU\n' | sudo env PATH="$MOCK:$PATH" \
    MOCK_STATE_DIR="$dir/state" KLIPPER_MCU_BIN="$dir/klipper_mcu" \
    FAIL_START_SERVICE="$fail_service" FAIL_STOP_SERVICE="${FAIL_STOP_SERVICE:-}" \
    bash "$ROOT/scripts/install_cb1_mcu.sh" "$dir/new-artifact"
}
init_case "$TMP/success"
run_installer "$TMP/success" >"$TMP/success/output.log"
grep -Eq 'Respaldo de rollback previsto: .+previous-[0-9]{8}-[0-9]{6}-[0-9]+' "$TMP/success/output.log" || { cat "$TMP/success/output.log" >&2; echo "FAIL: rollback backup name lacks a numeric PID suffix." >&2; exit 1; }
cmp -s "$TMP/success/klipper_mcu" "$TMP/success/new-artifact"
[[ "$(cat "$TMP/success/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/success/state/services/klipper-mcu")" == active ]]
compgen -G "$TMP/success/klipper_mcu.previous-*" >/dev/null || { echo "FAIL: success case did not retain previous binary." >&2; exit 1; }
echo "PASS: installer successful replacement and previous-binary retention."

init_case "$TMP/rollback"
rc=0
run_installer "$TMP/rollback" klipper >"$TMP/rollback/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/rollback/klipper_mcu"
[[ "$(cat "$TMP/rollback/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/rollback/state/services/klipper-mcu")" == active ]]
grep -q 'Binario anterior restaurado' "$TMP/rollback/output.log" || { cat "$TMP/rollback/output.log" >&2; echo "FAIL: Klipper-start rollback did not restore old binary." >&2; exit 1; }
echo "PASS: rollback after Klipper start failure."

init_case "$TMP/rollback-mcu-start"
rc=0
run_installer "$TMP/rollback-mcu-start" klipper-mcu >"$TMP/rollback-mcu-start/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/rollback-mcu-start/klipper_mcu"
[[ "$(cat "$TMP/rollback-mcu-start/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/rollback-mcu-start/state/services/klipper-mcu")" == active ]]
grep -q 'Binario anterior restaurado' "$TMP/rollback-mcu-start/output.log" || { cat "$TMP/rollback-mcu-start/output.log" >&2; echo "FAIL: klipper-mcu-start rollback did not restore old binary." >&2; exit 1; }
echo "PASS: rollback after klipper-mcu start failure."

# Failure stopping klipper-mcu must restart both services without replacing
# the original executable.
init_case "$TMP/stop-failure"
rc=0
FAIL_STOP_SERVICE=klipper-mcu run_installer "$TMP/stop-failure" >"$TMP/stop-failure/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/stop-failure/klipper_mcu"
[[ "$(cat "$TMP/stop-failure/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/stop-failure/state/services/klipper-mcu")" == active ]]
echo "PASS: recovery after service-stop failure."

echo "PASS: installer success and rollback simulations completed."
