#!/usr/bin/env bash
# Backup archive integrity and fixture restore test. Uses only a disposable root.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'sudo rm -rf -- "$TMP"' EXIT
RUN_USER="${SUDO_USER:-${USER:-runner}}"
RUN_GROUP="$(id -gn "$RUN_USER")"
FIXTURE="$TMP/rootfs"
HOME_VIRTUAL="/home/$RUN_USER"
mkdir -p "$FIXTURE$HOME_VIRTUAL/printer_data/config" \
         "$FIXTURE$HOME_VIRTUAL/klipper/src" \
         "$FIXTURE/usr/local/bin" \
         "$FIXTURE/etc/systemd/system" \
         "$FIXTURE/etc/NetworkManager"
printf 'printer config fixture\n' > "$FIXTURE$HOME_VIRTUAL/printer_data/config/printer.cfg"
printf 'klipper source fixture\n' > "$FIXTURE$HOME_VIRTUAL/klipper/src/klippy.py"
printf 'fake executable fixture\n' > "$FIXTURE/usr/local/bin/klipper_mcu"
chmod 755 "$FIXTURE/usr/local/bin/klipper_mcu"
printf '[Unit]\nDescription=fixture\n' > "$FIXTURE/etc/systemd/system/klipper-mcu.service"
printf 'ID=fixture\n' > "$FIXTURE/etc/os-release"
printf 'UUID=fixture / ext4 defaults 0 1\n' > "$FIXTURE/etc/fstab"
printf 'fixture-host\n' > "$FIXTURE/etc/hostname"
printf '127.0.0.1 localhost\n' > "$FIXTURE/etc/hosts"
printf 'network fixture\n' > "$FIXTURE/etc/NetworkManager/NetworkManager.conf"
mkdir -p "$FIXTURE$HOME_VIRTUAL"

sudo env CI=true BACKUP_TEST_MODE=1 BACKUP_TEST_ROOT="$FIXTURE" \
  BACKUP_TEST_HOME="$HOME_VIRTUAL" SUDO_USER="$RUN_USER" \
  bash "$ROOT/scripts/backup_full.sh"

DEST="$FIXTURE$HOME_VIRTUAL/backups/ender3-v2"
# The backup script deliberately creates owner-only files as root; hand the
# disposable fixture back to the CI user before inspecting it.
sudo chown -R "$RUN_USER:$RUN_GROUP" "$FIXTURE$HOME_VIRTUAL/backups"
mapfile -t ARCHIVES < <(find "$DEST" -maxdepth 1 -type f -name '*-full-backup-*.tar.gz' -print)
[[ "${#ARCHIVES[@]}" -eq 1 ]]
ARCHIVE="${ARCHIVES[0]}"
[[ "$(basename "$ARCHIVE")" =~ -full-backup-[0-9]{8}-[0-9]{6}-[0-9]+\\.tar\\.gz$ ]]
[[ "$(stat -c '%a' "$ARCHIVE")" == 600 ]]
[[ "$(stat -c '%a' "$DEST")" == 700 ]]
[[ "$(stat -c '%a' "$ARCHIVE.sha256")" == 600 ]]
(
  cd "$DEST"
  sha256sum -c "$(basename "$ARCHIVE").sha256"
)
gzip -t "$ARCHIVE"
tar -tzf "$ARCHIVE" > "$TMP/archive.list"
grep -Eq '^home/'"$RUN_USER"'/backups/ender3-v2/backup-manifest-[0-9]{8}-[0-9]{6}-[0-9]+\\.txt"$RUN_USER"'/printer_data/config/printer.cfg' "$TMP/archive.list"
grep -Fxq 'usr/local/bin/klipper_mcu' "$TMP/archive.list"
grep -Fxq 'etc/systemd/system/klipper-mcu.service' "$TMP/archive.list"

RESTORE="$TMP/restore"
mkdir -p "$RESTORE"
tar -xzf "$ARCHIVE" -C "$RESTORE"
cmp "$FIXTURE$HOME_VIRTUAL/printer_data/config/printer.cfg" "$RESTORE$HOME_VIRTUAL/printer_data/config/printer.cfg"
cmp "$FIXTURE$HOME_VIRTUAL/klipper/src/klippy.py" "$RESTORE$HOME_VIRTUAL/klipper/src/klippy.py"
cmp "$FIXTURE/usr/local/bin/klipper_mcu" "$RESTORE/usr/local/bin/klipper_mcu"
cmp "$FIXTURE/etc/systemd/system/klipper-mcu.service" "$RESTORE/etc/systemd/system/klipper-mcu.service"

# Missing mandatory file: fail closed and do not produce a backup archive.
BAD="$TMP/bad-root"
mkdir -p "$BAD$HOME_VIRTUAL/printer_data" "$BAD$HOME_VIRTUAL/klipper"
cp -a "$FIXTURE$HOME_VIRTUAL/printer_data/." "$BAD$HOME_VIRTUAL/printer_data/"
cp -a "$FIXTURE$HOME_VIRTUAL/klipper/." "$BAD$HOME_VIRTUAL/klipper/"
cp -a "$FIXTURE/etc" "$BAD/" 
mkdir -p "$BAD/usr/local/bin"
# Deliberately omit /usr/local/bin/klipper_mcu.
rc=0
sudo env CI=true BACKUP_TEST_MODE=1 BACKUP_TEST_ROOT="$BAD" \
  BACKUP_TEST_HOME="$HOME_VIRTUAL" SUDO_USER="$RUN_USER" \
  bash "$ROOT/scripts/backup_full.sh" >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$BAD$HOME_VIRTUAL/backups/ender3-v2/"*-full-backup-*.tar.gz ]]

echo "PASS: backup archive checksum, permissions, extraction, file recovery and fail-closed checks."
 "$TMP/archive.list"
grep -Fxq 'home/'"$RUN_USER"'/printer_data/config/printer.cfg' "$TMP/archive.list"
grep -Fxq 'usr/local/bin/klipper_mcu' "$TMP/archive.list"
grep -Fxq 'etc/systemd/system/klipper-mcu.service' "$TMP/archive.list"

RESTORE="$TMP/restore"
mkdir -p "$RESTORE"
tar -xzf "$ARCHIVE" -C "$RESTORE"
cmp "$FIXTURE$HOME_VIRTUAL/printer_data/config/printer.cfg" "$RESTORE$HOME_VIRTUAL/printer_data/config/printer.cfg"
cmp "$FIXTURE$HOME_VIRTUAL/klipper/src/klippy.py" "$RESTORE$HOME_VIRTUAL/klipper/src/klippy.py"
cmp "$FIXTURE/usr/local/bin/klipper_mcu" "$RESTORE/usr/local/bin/klipper_mcu"
cmp "$FIXTURE/etc/systemd/system/klipper-mcu.service" "$RESTORE/etc/systemd/system/klipper-mcu.service"

# Missing mandatory file: fail closed and do not produce a backup archive.
BAD="$TMP/bad-root"
mkdir -p "$BAD$HOME_VIRTUAL/printer_data" "$BAD$HOME_VIRTUAL/klipper"
cp -a "$FIXTURE$HOME_VIRTUAL/printer_data/." "$BAD$HOME_VIRTUAL/printer_data/"
cp -a "$FIXTURE$HOME_VIRTUAL/klipper/." "$BAD$HOME_VIRTUAL/klipper/"
cp -a "$FIXTURE/etc" "$BAD/" 
mkdir -p "$BAD/usr/local/bin"
# Deliberately omit /usr/local/bin/klipper_mcu.
rc=0
sudo env CI=true BACKUP_TEST_MODE=1 BACKUP_TEST_ROOT="$BAD" \
  BACKUP_TEST_HOME="$HOME_VIRTUAL" SUDO_USER="$RUN_USER" \
  bash "$ROOT/scripts/backup_full.sh" >/dev/null 2>&1 || rc=$?
[[ "$rc" -ne 0 ]]
[[ ! -e "$BAD$HOME_VIRTUAL/backups/ender3-v2/"*-full-backup-*.tar.gz ]]

echo "PASS: backup archive checksum, permissions, extraction, file recovery and fail-closed checks."
