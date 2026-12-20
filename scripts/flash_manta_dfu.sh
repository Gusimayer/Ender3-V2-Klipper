#!/usr/bin/env bash
#
# flash_manta_dfu.sh — flash a verified Manta E3EZ STM32G0B1 build over USB DFU.
# Klipper's flash_usb.py requests the bootloader over the running virtual USB
# serial port; dfu-util then writes the image. No SD card or button is required.
#
set -Eeuo pipefail
export LC_ALL=C
umask 077

HOME_DIR="${HOME:-/home/biqu}"
FIRMWARE_ROOT="${FIRMWARE_ROOT:-$HOME_DIR/klipper-firmware}"
KLIPPER_DIR="${KLIPPER_DIR:-$HOME_DIR/klipper}"
MANTA_WT="$FIRMWARE_ROOT/worktrees/manta-stm32g0b1"
PROFILE="$FIRMWARE_ROOT/profiles/manta-stm32g0b1"
ARTIFACTS="$FIRMWARE_ROOT/artifacts/manta"
SERIAL_BY_ID_DIR="${MANTA_SERIAL_BY_ID_DIR:-/dev/serial/by-id}"
MOONRAKER="${MOONRAKER_URL:-http://127.0.0.1:7125}"
# EXIT traps run after flash() returns; keep this flag in global scope.
KLIPPER_STOPPED=0

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'HELP'
Uso:
  bash scripts/flash_manta_dfu.sh --check /ruta/al/klipper-manta-stm32g0b1.bin
  bash scripts/flash_manta_dfu.sh --flash /ruta/al/klipper-manta-stm32g0b1.bin

--check:
  Comprueba artefacto, worktree, MCU USB, dfu-util, permisos y estado Klipper.
  No detiene servicios ni escribe firmware.

--flash:
  Repite las comprobaciones, detiene Klipper temporalmente, ejecuta:
    make flash FLASH_DEVICE=/dev/serial/by-id/usb-Klipper_stm32g0b1xx_...
  y espera a que la Manta vuelva a enumerarse y Klipper vuelva a READY.
  El CB1 y su firmware MCU no se modifican.
HELP
}

manifest_value() {
    local key="$1" file="$2"
    awk -F= -v wanted="$key" '$1 == wanted {sub(/^[^=]*=/, ""); print; exit}' "$file"
}

find_manta_device() {
    local -a devices=()
    [[ -d "$SERIAL_BY_ID_DIR" ]] || die "No existe $SERIAL_BY_ID_DIR."
    mapfile -t devices < <(
        find "$SERIAL_BY_ID_DIR" -maxdepth 1 -type l \
            -name 'usb-Klipper_stm32g0b1xx*' -print 2>/dev/null | sort
    )
    (("${#devices[@]}" == 1)) ||
        die "Se esperaba exactamente una Manta STM32G0B1 en $SERIAL_BY_ID_DIR; detectadas: ${#devices[@]}."
    MANTA_DEVICE="${devices[0]}"
    MANTA_TTY="$(readlink -f -- "$MANTA_DEVICE")"
    [[ -c "$MANTA_TTY" ]] || die "El dispositivo Manta no apunta a un puerto serie válido: $MANTA_DEVICE"
    [[ -r "$MANTA_DEVICE" && -w "$MANTA_DEVICE" ]] ||
        die "El usuario no tiene acceso de lectura/escritura a $MANTA_DEVICE; revisa el grupo dialout."
}

check_runtime() {
    local service info stats
    for service in klipper klipper-mcu moonraker; do
        [[ "$(systemctl is-active "$service" 2>/dev/null || true)" == active ]] ||
            die "$service no está activo; se cancela antes del flasheo."
    done
    info="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/info")" ||
        die "Moonraker no responde en /printer/info."
    python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin).get("result",{}).get("state")=="ready" else 1)' <<< "$info" ||
        die "Klipper no está READY."
    stats="$(curl --fail --silent --show-error --max-time 5 "$MOONRAKER/printer/objects/query?print_stats=state")" ||
        die "No se pudo consultar print_stats."
    python3 -c 'import json,sys; s=json.load(sys.stdin).get("result",{}).get("status",{}).get("print_stats",{}).get("state"); sys.exit(0 if s in ("standby","complete","cancelled") else 1)' <<< "$stats" ||
        die "La impresora está imprimiendo, pausada o en estado ambiguo."
}

check_artifact() {
    local artifact="$1" current artifact_dir expected_hash actual_hash config_hash
    local source_commit worktree_commit live_commit

    [[ -f "$artifact" && -s "$artifact" ]] || die "No existe el artefacto Manta indicado."
    artifact="$(readlink -f -- "$artifact")"
    current="$(readlink -f -- "$ARTIFACTS/current/klipper-manta-stm32g0b1.bin" 2>/dev/null || true)"
    [[ -n "$current" && "$artifact" == "$current" ]] ||
        die "El artefacto indicado no es el artefacto 'current' validado del perfil Manta."
    artifact_dir="$(dirname -- "$artifact")"
    [[ -s "$artifact_dir/manifest.txt" && -s "$artifact_dir/.config" && -s "$artifact_dir/SHA256SUMS" ]] ||
        die "Faltan manifiesto, configuración o checksums junto al artefacto."

    [[ "$(manifest_value profile "$artifact_dir/manifest.txt")" == manta ]] ||
        die "El manifiesto no identifica el perfil manta."
    [[ "$(manifest_value artifact "$artifact_dir/manifest.txt")" == klipper-manta-stm32g0b1.bin ]] ||
        die "El manifiesto identifica un artefacto distinto."

    expected_hash="$(manifest_value artifact_sha256 "$artifact_dir/manifest.txt")"
    actual_hash="$(sha256sum "$artifact" | awk '{print $1}')"
    [[ "$expected_hash" =~ ^[a-f0-9]{64}$ && "$actual_hash" == "$expected_hash" ]] ||
        die "El SHA256 del artefacto no coincide con su manifiesto."

    config_hash="$(sha256sum "$artifact_dir/.config" | awk '{print $1}')"
    [[ "$config_hash" == "$(manifest_value config_sha256 "$artifact_dir/manifest.txt")" ]] ||
        die "La configuración archivada no coincide con el manifiesto."
    [[ -s "$PROFILE/.config" && -s "$MANTA_WT/.config" ]] ||
        die "Falta la configuración activa del perfil o del worktree."
    cmp -s "$PROFILE/.config" "$artifact_dir/.config" &&
        cmp -s "$MANTA_WT/.config" "$artifact_dir/.config" ||
        die "La configuración del perfil/worktree difiere de la usada para compilar."

    [[ -s "$MANTA_WT/out/klipper.bin" ]] || die "No existe el binario compilado en el worktree Manta."
    [[ "$(sha256sum "$MANTA_WT/out/klipper.bin" | awk '{print $1}')" == "$expected_hash" ]] ||
        die "out/klipper.bin no coincide con el artefacto archivado; no se ejecutará make flash."

    source_commit="$(manifest_value source_commit "$artifact_dir/manifest.txt")"
    worktree_commit="$(git -C "$MANTA_WT" rev-parse HEAD 2>/dev/null)" ||
        die "No se puede identificar el commit del worktree Manta."
    live_commit="$(git -C "$KLIPPER_DIR" rev-parse HEAD 2>/dev/null)" ||
        die "No se puede identificar el commit del Klipper activo."
    [[ "$source_commit" == "$worktree_commit" && "$source_commit" == "$live_commit" ]] ||
        die "El artefacto y el repositorio Klipper no pertenecen al mismo commit."
    [[ -z "$(git -C "$KLIPPER_DIR" status --porcelain)" ]] ||
        die "El repositorio Klipper activo tiene cambios locales; no se flashea."

    grep -qx 'CONFIG_MACH_STM32G0B1=y' "$artifact_dir/.config" ||
        die "El artefacto no tiene configuración STM32G0B1."
    grep -qx 'CONFIG_STM32_FLASH_START_2000=y' "$artifact_dir/.config" ||
        die "El artefacto no tiene offset de bootloader de 8 KiB."
    grep -qx 'CONFIG_STM32_CLOCK_REF_8M=y' "$artifact_dir/.config" ||
        die "El artefacto no tiene cristal de 8 MHz."
    grep -qx 'CONFIG_STM32_USB_PA11_PA12=y' "$artifact_dir/.config" ||
        die "El artefacto no tiene USB en PA11/PA12."
    printf 'Artefacto Manta validado: %s\n' "$artifact"
    printf 'SHA256: %s\n' "$actual_hash"
}

preflight() {
    local command
    [[ "$EUID" -ne 0 ]] || die "Ejecuta este script como usuario biqu, no con sudo delante."
    for command in make git sudo systemctl curl python3 find readlink sha256sum dfu-util timeout awk grep tee chmod date sleep seq dirname; do
        command -v "$command" >/dev/null || die "Falta el comando requerido: $command"
    done
    check_artifact "$ARTIFACT"
    find_manta_device
    check_runtime
    sudo -v
    sudo dfu-util --version >/dev/null 2>&1 ||
        die "dfu-util no está disponible mediante sudo. Instala el paquete dfu-util y repite."
    printf 'Manta detectada: %s -> %s\n' "$MANTA_DEVICE" "$MANTA_TTY"
    printf 'DFU preflight: CORRECTO\n'
}

wait_for_ready() {
    local attempt device info stats state
    for attempt in $(seq 1 60); do
        device="$(find "$SERIAL_BY_ID_DIR" -maxdepth 1 -type l \
            -name 'usb-Klipper_stm32g0b1xx*' -print -quit 2>/dev/null || true)"
        if [[ -n "$device" && -c "$(readlink -f -- "$device" 2>/dev/null || true)" ]]; then
            info="$(curl --fail --silent --show-error --max-time 3 "$MOONRAKER/printer/info" 2>/dev/null || true)"
            state="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("result",{}).get("state",""))' <<< "$info" 2>/dev/null || true)"
            if [[ "$state" == ready ]]; then
                stats="$(curl --fail --silent --show-error --max-time 3 "$MOONRAKER/printer/objects/query?print_stats=state" 2>/dev/null || true)"
                if python3 -c 'import json,sys; s=json.load(sys.stdin).get("result",{}).get("status",{}).get("print_stats",{}).get("state"); sys.exit(0 if s in ("standby","complete","cancelled") else 1)' <<< "$stats" 2>/dev/null; then
                    printf 'Manta reenumerada: %s\n' "$device"
                    echo "Moonraker confirma Klipper READY y la impresora sigue inactiva."
                    return 0
                fi
            fi
        fi
        sleep 1
    done
    die "La Manta no ha recuperado comunicación READY en 60 segundos. No se actualizará el CB1; conserva el log y revisa la recuperación."
}

flash() {
    local flash_log flash_status service
    mkdir -p "$FIRMWARE_ROOT/update-logs"
    chmod 700 "$FIRMWARE_ROOT/update-logs"
    flash_log="$FIRMWARE_ROOT/update-logs/manta-dfu-$(date '+%Y%m%d-%H%M%S')-$$.log"

    cleanup() {
        local rc=$?
        trap - EXIT
        if (( KLIPPER_STOPPED == 1 )); then
            if sudo systemctl start klipper; then
                echo "Se ha intentado recuperar el servicio Klipper tras una salida inesperada." >&2
            else
                echo "CRÍTICO: no se pudo volver a iniciar Klipper automáticamente." >&2
                (( rc != 0 )) || rc=1
            fi
        fi
        exit "$rc"
    }
    trap cleanup EXIT

    echo "Deteniendo temporalmente Klipper para liberar el puerto USB de la Manta..."
    sudo systemctl stop klipper || die "No se pudo detener Klipper."
    KLIPPER_STOPPED=1
    sleep 2

    echo "Ejecutando make flash sobre el artefacto verificado..."
    echo "Registro: $flash_log"
    set +e
    timeout --signal=INT --kill-after=5 90s make -C "$MANTA_WT" flash "FLASH_DEVICE=$MANTA_DEVICE" 2>&1 | tee "$flash_log"
    flash_status="${PIPESTATUS[0]}"
    set -e

    if (( flash_status != 0 )); then
        if grep -Fq 'File downloaded successfully' "$flash_log" &&
           grep -Fq 'Error during download get_status' "$flash_log"; then
            echo "AVISO DFU: BIGTREETECH documenta este get_status posterior a 'File downloaded successfully'; se validará la reconexión antes de considerar el paso correcto."
        else
            echo "make flash terminó con código $flash_status; consulta $flash_log" >&2
            sudo systemctl start klipper || die "Fallo DFU y tampoco se pudo reiniciar Klipper."
            KLIPPER_STOPPED=0
            die "No se acepta el resultado de make flash; se conserva el estado MANTA_DFU_FLASHING."
        fi
    fi

    sudo systemctl start klipper || die "No se pudo iniciar Klipper después de DFU."
    KLIPPER_STOPPED=0
    wait_for_ready
    for service in klipper klipper-mcu moonraker; do
        [[ "$(systemctl is-active "$service" 2>/dev/null || true)" == active ]] ||
            die "$service no quedó activo después del flasheo."
    done
    printf 'DFU MANTA COMPLETADO Y VERIFICADO.\n'
    printf 'Log: %s\n' "$flash_log"
}

[[ $# -eq 2 ]] || { usage; exit 2; }
MODE="$1"
ARTIFACT="$2"
case "$MODE" in
    --check)
        preflight
        ;;
    --flash)
        preflight
        flash
        ;;
    --help|-h)
        usage
        ;;
    *)
        usage
        exit 2
        ;;
esac
