#!/usr/bin/env bash
#
# firmware_manager.sh — isolated Klipper build profiles for Manta E3EZ and CB1.
# This tool only configures/builds and archives artifacts. It never flashes,
# installs, restarts services, or changes the live Klipper executable.
#
set -Eeuo pipefail
export LC_ALL=C
umask 077

HOME_DIR="${HOME:-/home/biqu}"
KLIPPER_DIR="${KLIPPER_DIR:-$HOME_DIR/klipper}"
ROOT="${FIRMWARE_ROOT:-$HOME_DIR/klipper-firmware}"
PROFILES="$ROOT/profiles"
WORKTREES="$ROOT/worktrees"
ARTIFACTS="$ROOT/artifacts"
MANIFESTS="$ROOT/manifests"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
section() { printf '\n========== %s =========\n' "$1"; }

usage() {
    cat <<'HELP'
Uso:
  ./firmware_manager.sh --status
  ./firmware_manager.sh --configure manta
  ./firmware_manager.sh --configure cb1
  ./firmware_manager.sh --build manta
  ./firmware_manager.sh --build cb1

--configure <perfil>
  Crea un worktree Klipper aislado y abre make menuconfig.
  Guarda el .config propio del perfil después de validar sus opciones.

--build <perfil>
  Restaura el .config del perfil en su worktree aislado, compila y archiva
  el artefacto con versión, commit y SHA256. No instala ni flashea nada.

Perfiles:
  manta: STM32G0B1, bootloader 8 KiB, cristal 8 MHz, USB PA11/PA12.
  cb1:   Linux process, 50 MHz, USB VID 0x1d50 / PID 0x614e.

El perfil CB1 parte como referencia de ~/migration-backup/klipper/.config.
Debe revisarse y guardarse mediante --configure cb1 antes de compilar.
HELP
}

profile_paths() {
    case "$1" in
        manta)
            PROFILE="$PROFILES/manta-stm32g0b1"
            WT="$WORKTREES/manta-stm32g0b1"
            ART="$ARTIFACTS/manta"
            ;;
        cb1)
            PROFILE="$PROFILES/cb1-linux"
            WT="$WORKTREES/cb1-linux"
            ART="$ARTIFACTS/cb1"
            ;;
        *) die "Perfil desconocido: $1" ;;
    esac
    CONFIG="$PROFILE/.config"
    META="$PROFILE/source-commit"
}

init_dirs() {
    mkdir -p "$PROFILES" "$WORKTREES" "$ARTIFACTS" "$MANIFESTS"
    chmod 700 "$ROOT" "$PROFILES" "$WORKTREES" "$ARTIFACTS" "$MANIFESTS"
}

check_source() {
    [[ -e "$KLIPPER_DIR/.git" ]] || die "No se encuentra el repositorio Klipper: $KLIPPER_DIR"
    git -C "$KLIPPER_DIR" rev-parse --verify HEAD >/dev/null 2>&1 ||
        die "No se puede determinar el commit del repositorio Klipper."
    local dirty
    dirty="$(git -C "$KLIPPER_DIR" status --porcelain)"
    [[ -z "$dirty" ]] || die "El repositorio Klipper tiene cambios locales. No se creará un worktree ambiguo."
}

ensure_worktree() {
    local commit existing
    commit="$(git -C "$KLIPPER_DIR" rev-parse HEAD)"
    if [[ -e "$WT/.git" ]]; then
        existing="$(git -C "$WT" rev-parse HEAD)"
        [[ "$existing" == "$commit" ]] ||
            die "El worktree usa otro commit ($existing); origen actual $commit. No se actualizará automáticamente."
    else
        [[ ! -e "$WT" ]] || die "La ruta del worktree existe pero no es un worktree Git: $WT"
        git -C "$KLIPPER_DIR" worktree add --detach "$WT" "$commit" ||
            die "No se pudo crear el worktree aislado."
    fi
}

validate_config() {
    local profile="$1" cfg="$2"
    [[ -s "$cfg" ]] || die "No existe una configuración válida: $cfg"
    case "$profile" in
        manta)
            grep -qx 'CONFIG_MACH_STM32=y' "$cfg" || die "Manta: falta CONFIG_MACH_STM32=y"
            grep -qx 'CONFIG_MACH_STM32G0B1=y' "$cfg" || die "Manta: falta CONFIG_MACH_STM32G0B1=y"
            grep -qx 'CONFIG_STM32_FLASH_START_2000=y' "$cfg" || die "Manta: bootloader de 8 KiB no seleccionado"
            grep -qx 'CONFIG_STM32_CLOCK_REF_8M=y' "$cfg" || die "Manta: cristal externo de 8 MHz no seleccionado"
            grep -qx 'CONFIG_STM32_USB_PA11_PA12=y' "$cfg" || die "Manta: USB PA11/PA12 no seleccionado"
            ;;
        cb1)
            grep -qx 'CONFIG_MACH_LINUX=y' "$cfg" || die "CB1: falta CONFIG_MACH_LINUX=y"
            grep -qx 'CONFIG_CLOCK_FREQ=50000000' "$cfg" || die "CB1: CLOCK_FREQ debe ser 50000000"
            grep -Eqi '^CONFIG_USB_VENDOR_ID=(0x1d50|7504)$' "$cfg" || die "CB1: USB VID inesperado"
            grep -Eqi '^CONFIG_USB_DEVICE_ID=(0x614e|24846)$' "$cfg" || die "CB1: USB PID inesperado"
            grep -qx 'CONFIG_USB_SERIAL_NUMBER="12345"' "$cfg" || die "CB1: número de serie USB inesperado"
            ;;
    esac
}

configure_profile() {
    local profile="$1"
    init_dirs
    check_source
    profile_paths "$profile"
    mkdir -p "$PROFILE" "$ART"
    ensure_worktree

    if [[ ! -s "$CONFIG" ]]; then
        if [[ "$profile" == cb1 ]]; then
            local seed="$HOME_DIR/migration-backup/klipper/.config"
            [[ -s "$seed" ]] || die "No se encuentra el .config de referencia CB1: $seed"
            cp -- "$seed" "$WT/.config"
            echo "Se ha copiado el .config histórico CB1 como punto de partida; revísalo en menuconfig."
        fi
    else
        cp -- "$CONFIG" "$WT/.config"
    fi

    section "CONFIGURACIÓN $profile"
    echo "Worktree aislado: $WT"
    echo "Se abrirá menuconfig. Guarda y sal para validar y conservar el perfil."
    (cd "$WT" && make menuconfig) || die "make menuconfig falló o fue cancelado."
    [[ -s "$WT/.config" ]] || die "menuconfig no produjo .config."
    validate_config "$profile" "$WT/.config"
    install -m 600 "$WT/.config" "$CONFIG"
    git -C "$WT" rev-parse HEAD > "$META"
    sha256sum "$CONFIG" > "$PROFILE/config.sha256"
    echo "Perfil $profile guardado y validado."
    cat "$PROFILE/config.sha256"
}

build_profile() {
    local profile="$1" commit version stamp out_file artifact_dir artifact_name
    init_dirs
    check_source
    profile_paths "$profile"
    [[ -s "$CONFIG" && -s "$META" ]] || die "Perfil $profile no configurado. Ejecuta primero --configure $profile."
    ensure_worktree
    commit="$(git -C "$WT" rev-parse HEAD)"
    [[ "$(cat "$META")" == "$commit" ]] || die "El commit del perfil no coincide con su worktree."
    validate_config "$profile" "$CONFIG"

    # Preserve the worktree's own .config and output directory; profiles never
    # share the live ~/klipper/.config or ~/klipper/out directory.
    install -m 600 "$CONFIG" "$WT/.config"
    section "COMPILACIÓN $profile"
    echo "Commit: $commit"
    echo "Configuración: $(sha256sum "$CONFIG" | awk '{print $1}')"
    (cd "$WT" && make) || die "La compilación de $profile ha fallado."

    if [[ "$profile" == manta ]]; then
        out_file="$WT/out/klipper.bin"
        [[ -s "$out_file" ]] || die "No se encontró out/klipper.bin tras compilar Manta."
        artifact_name="klipper-manta-stm32g0b1.bin"
    else
        out_file="$WT/out/klipper.elf"
        [[ -s "$out_file" ]] || die "No se encontró out/klipper.elf tras compilar CB1."
        artifact_name="klipper-mcu-cb1"
    fi

    version="$(git -C "$WT" describe --always --dirty)"
    stamp="$(date '+%Y%m%d-%H%M%S')-${BASHPID}"
    artifact_dir="$ART/$stamp-$version"
    mkdir -p -- "$ART"
    chmod 700 "$ART"
    [[ ! -e "$artifact_dir" && ! -L "$artifact_dir" ]] ||
        die "El directorio de artefacto ya existe; no se sobrescribirá: $artifact_dir"
    mkdir -m 700 -- "$artifact_dir"
    if [[ "$profile" == cb1 ]]; then
        install -m 700 "$out_file" "$artifact_dir/$artifact_name"
    else
        install -m 600 "$out_file" "$artifact_dir/$artifact_name"
    fi
    install -m 600 "$CONFIG" "$artifact_dir/.config"
    {
        printf 'profile=%s\n' "$profile"
        printf 'source_commit=%s\n' "$commit"
        printf 'source_version=%s\n' "$version"
        printf 'built_at=%s\n' "$(date --iso-8601=seconds)"
        printf 'config_sha256=%s\n' "$(sha256sum "$CONFIG" | awk '{print $1}')"
        printf 'artifact=%s\n' "$artifact_name"
        printf 'artifact_sha256=%s\n' "$(sha256sum "$artifact_dir/$artifact_name" | awk '{print $1}')"
    } > "$artifact_dir/manifest.txt"
    chmod 600 "$artifact_dir/manifest.txt"
    sha256sum "$artifact_dir/$artifact_name" "$artifact_dir/.config" > "$artifact_dir/SHA256SUMS"

    # Prepare all pointer changes before promotion. Promote current first;
    # if updating previous then fails, roll current back to its old target.
    local previous_tmp="$ART/.previous.${BASHPID}"
    local current_tmp="$ART/.current.${BASHPID}"
    local old_current_tmp="$ART/.current-rollback.${BASHPID}"
    local had_current=0
    if [[ -e "$ART/previous" && ! -L "$ART/previous" ]]; then
        die "ART/previous existe y no es un enlace simbólico; no se sobrescribirá."
    fi
    ln -s "$artifact_dir" "$current_tmp" ||
        die "No se pudo preparar el enlace current."
    if [[ -L "$ART/current" ]]; then
        had_current=1
        ln -s "$(readlink "$ART/current")" "$old_current_tmp" ||
            { rm -f -- "$current_tmp"; die "No se pudo preparar el rollback de current."; }
        ln -s "$(readlink "$ART/current")" "$previous_tmp" ||
            { rm -f -- "$current_tmp" "$old_current_tmp"; die "No se pudo preparar el enlace previous."; }
    elif [[ -e "$ART/current" ]]; then
        rm -f -- "$current_tmp"
        die "ART/current existe y no es un enlace simbólico; no se sobrescribirá."
    fi

    mv -Tf "$current_tmp" "$ART/current" ||
        { rm -f -- "$current_tmp" "$previous_tmp" "$old_current_tmp"; die "No se pudo promover el nuevo artefacto a current."; }

    if (( had_current == 1 )); then
        if ! mv -Tf "$previous_tmp" "$ART/previous"; then
            if mv -Tf "$old_current_tmp" "$ART/current"; then
                rm -f -- "$previous_tmp"
                die "No se pudo actualizar previous; current se ha restaurado al artefacto anterior."
            else
                echo "CRÍTICO: falló la actualización de previous y también el rollback de current." >&2
                die "Revisa manualmente los enlaces current y previous en $ART."
            fi
        fi
    fi
    rm -f -- "$old_current_tmp"
    echo "BUILD COMPLETADO: artefacto archivado; no instalado ni flasheado."
    printf 'Artefacto: %s\n' "$artifact_dir/$artifact_name"
    cat "$artifact_dir/manifest.txt"
}

show_status() {
    for profile in manta cb1; do
        profile_paths "$profile"
        echo "[$profile]"
        if [[ -s "$CONFIG" ]]; then
            sha256sum "$CONFIG"
            [[ ! -f "$META" ]] || printf 'source_commit=%s\n' "$(cat "$META")"
        else
            echo "Perfil aún no configurado."
        fi
        if [[ -L "$ART/current" ]]; then
            printf 'current=%s\n' "$(readlink -f "$ART/current")"
            [[ ! -f "$ART/current/manifest.txt" ]] || cat "$ART/current/manifest.txt"
        else
            echo "Sin artefacto current."
        fi
        echo
    done
}

case "${1:-}" in
    --help|-h) usage ;;
    --status)
        [[ $# -eq 1 ]] || die "Argumentos adicionales no permitidos."
        init_dirs
        show_status
        ;;
    --configure)
        [[ $# -eq 2 ]] || die "Uso: --configure manta|cb1"
        configure_profile "$2"
        ;;
    --build)
        [[ $# -eq 2 ]] || die "Uso: --build manta|cb1"
        build_profile "$2"
        ;;
    *) usage; exit 2 ;;
esac
