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
    [[ "$service" != "${FAIL_START_ALWAYS_SERVICE:-}" ]] || exit 1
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
  */printer/info)
    state_file="$MOCK_STATE_DIR/ready-attempts"
    attempts=0
    [[ ! -f "$state_file" ]] || attempts="$(cat "$state_file")"
    attempts=$((attempts + 1))
    printf '%s\\n' "$attempts" > "$state_file"
    delay="${MOCK_READY_DELAY:-0}"
    if [[ "$attempts" -gt 1 && "$attempts" -le $((delay + 1)) ]]; then
      printf '{"result":{"state":"startup"}}'
    else
      printf '{"result":{"state":"ready"}}'
    fi
    ;;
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
cat > "$MOCK/python3" <<'MOCK_PYTHON'
#!/usr/bin/env bash
if [[ "${1:-}" == -c && "${2:-}" == *os.sched_setscheduler* ]]; then
  if [[ "${FAIL_RT_SCHEDULER:-0}" == 1 ]]; then
    echo "SCHED_FIFO rejected: Operation not permitted" >&2
    exit 1
  fi
  echo "SCHED_FIFO available; original policy restored."
  exit 0
fi
exec /usr/bin/python3 "$@"
MOCK_PYTHON
cat > "$MOCK/cp" <<'MOCK_CP'
#!/usr/bin/env bash
if [[ "${FAIL_BACKUP_COPY:-0}" == 1 && "${1:-}" == -a ]]; then
  echo "injected backup copy failure" >&2
  exit 74
fi
exec /usr/bin/cp "$@"
MOCK_CP
cat > "$MOCK/mv" <<'MOCK_MV'
#!/usr/bin/env bash
if [[ "${FAIL_REPLACE_MV:-0}" == 1 && "${1:-}" == -fT && "${2:-}" == *.new.* ]]; then
  echo "injected executable replacement failure" >&2
  exit 75
fi
exec /usr/bin/mv "$@"
MOCK_MV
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
    FAIL_START_ALWAYS_SERVICE="${FAIL_START_ALWAYS_SERVICE:-}" \
    FAIL_BACKUP_COPY="${FAIL_BACKUP_COPY:-0}" FAIL_REPLACE_MV="${FAIL_REPLACE_MV:-0}" \
    FAIL_RT_SCHEDULER="${FAIL_RT_SCHEDULER:-0}" \
    MOCK_READY_DELAY="${MOCK_READY_DELAY:-0}" \
    bash "$ROOT/scripts/install_cb1_mcu.sh" "$dir/new-artifact"
}
# Scheduler failure must block before services stop or the executable changes.
init_case "$TMP/realtime-failure"
rc=0
FAIL_RT_SCHEDULER=1 run_installer "$TMP/realtime-failure" >"$TMP/realtime-failure/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/realtime-failure/klipper_mcu"
[[ "$(cat "$TMP/realtime-failure/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/realtime-failure/state/services/klipper-mcu")" == active ]]
grep -q 'no permite SCHED_FIFO' "$TMP/realtime-failure/output.log"
echo "PASS: realtime scheduler preflight blocks replacement before touching services."

init_case "$TMP/success"
run_installer "$TMP/success" >"$TMP/success/output.log"
grep -Eq 'Respaldo de rollback previsto: .+previous-[0-9]{8}-[0-9]{6}-[0-9]+' "$TMP/success/output.log" || { cat "$TMP/success/output.log" >&2; echo "FAIL: rollback backup name lacks a numeric PID suffix." >&2; exit 1; }
cmp -s "$TMP/success/klipper_mcu" "$TMP/success/new-artifact"
[[ "$(cat "$TMP/success/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/success/state/services/klipper-mcu")" == active ]]
compgen -G "$TMP/success/klipper_mcu.previous-*" >/dev/null || { echo "FAIL: success case did not retain previous binary." >&2; exit 1; }
echo "PASS: installer successful replacement and previous-binary retention."

# Klipper may need several seconds after both services start. The installer
# must poll Moonraker until READY instead of treating an initial startup state
# as a failed installation.
init_case "$TMP/delayed-ready"
MOCK_READY_DELAY=4 run_installer "$TMP/delayed-ready" >"$TMP/delayed-ready/output.log"
cmp -s "$TMP/delayed-ready/klipper_mcu" "$TMP/delayed-ready/new-artifact"
grep -q 'Klipper READY confirmado' "$TMP/delayed-ready/output.log"
echo "PASS: installer waits for delayed Klipper READY."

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

# A failed backup copy occurs after both services stop but before replacement.
init_case "$TMP/backup-copy-failure"
rc=0
FAIL_BACKUP_COPY=1 run_installer "$TMP/backup-copy-failure" >"$TMP/backup-copy-failure/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/backup-copy-failure/klipper_mcu"
[[ "$(cat "$TMP/backup-copy-failure/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/backup-copy-failure/state/services/klipper-mcu")" == active ]]
echo "PASS: recovery after previous-binary backup-copy failure."

# A failed atomic replacement must restore the original from the verified backup.
init_case "$TMP/replace-mv-failure"
rc=0
FAIL_REPLACE_MV=1 run_installer "$TMP/replace-mv-failure" >"$TMP/replace-mv-failure/output.log" 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/replace-mv-failure/klipper_mcu"
[[ "$(cat "$TMP/replace-mv-failure/state/services/klipper")" == active ]]
[[ "$(cat "$TMP/replace-mv-failure/state/services/klipper-mcu")" == active ]]
grep -q 'Binario anterior restaurado' "$TMP/replace-mv-failure/output.log"
echo "PASS: recovery after atomic executable replacement failure."

# If a service cannot be restarted during recovery, report the degraded state.
init_case "$TMP/recovery-service-start-failure"
rc=0
FAIL_REPLACE_MV=1 FAIL_START_ALWAYS_SERVICE=klipper-mcu \
  run_installer "$TMP/recovery-service-start-failure" >"$TMP/recovery-service-start-failure/output.log" 2>&1 || rc=$?
if [[ "$rc" -eq 0 ]]; then
  cat "$TMP/recovery-service-start-failure/output.log" >&2
  echo "FAIL: expected installer failure when recovery cannot start klipper-mcu." >&2
  exit 1
fi
if ! grep -q 'CRÍTICO: klipper-mcu no está activo tras la recuperación' "$TMP/recovery-service-start-failure/output.log"; then
  cat "$TMP/recovery-service-start-failure/output.log" >&2
  echo "FAIL: missing degraded-service recovery diagnostic." >&2
  exit 1
fi
if ! printf 'OLD-KLIPPER-MCU\n' | cmp -s - "$TMP/recovery-service-start-failure/klipper_mcu"; then
  echo "FAIL: original binary changed in degraded-service test." >&2
  exit 1
fi
echo "PASS: recovery reports a service that remains inactive."

echo "PASS: installer success and rollback simulations completed."
