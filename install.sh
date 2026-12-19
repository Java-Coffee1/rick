#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="$HOME/.config/rickroll-popup"
CONFIG_PATH="$CONFIG_DIR/config.ini"
DATA_DIR="$HOME/.local/share/rickroll-popup"
VIDEO_PATH="$DATA_DIR/rickroll.mp4"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_URL="https://git.uninsane.org/java/Rickroll.git"

# Hardcoded fallback defaults (mirrors config.ini.example / rickroll-popup.py)
DEF_MIN=20
DEF_MAX=90
DEF_VOL=70
DEF_AUTO=45
CANONICAL_URL="https://fs.jv.ax/chaosbox/Rick%20Astley%20-%20Never%20Gonna%20Give%20You%20Up%20%28Official%20Video%29%20%284K%20Remaster%29%20%5BdQw4w9WgXcQ%5D.mp4"
DEF_URL="$CANONICAL_URL"

# Arch packages this project needs: fakeroot to let makepkg build the
# package, libnewt for the whiptail menu, and the package's own runtime
# deps (python/tk/mpv) so install.sh works even before makepkg -si has
# pulled them in via the PKGBUILD. curl fetches the video directly.
REQUIRED_PKGS=(git curl fakeroot libnewt python tk mpv)

missing_pkgs() {
    local pkg missing=()
    for pkg in "${REQUIRED_PKGS[@]}"; do
        pacman -Qi "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
    done
    # printf with zero args still runs its format once, emitting a blank
    # line that mapfile would turn into a bogus "" entry; skip it instead.
    if [[ ${#missing[@]} -gt 0 ]]; then
        printf '%s\n' "${missing[@]}"
    fi
}

ensure_dependencies() {
    if ! command -v pacman >/dev/null 2>&1; then
        echo "pacman not found; this script is meant for Arch Linux." >&2
        exit 1
    fi

    local missing
    mapfile -t missing < <(missing_pkgs)
    if [[ ${#missing[@]} -eq 0 ]]; then
        echo "All required packages already installed (${REQUIRED_PKGS[*]})."
        return
    fi

    echo "Installing missing Arch packages: ${missing[*]}"
    # -Syu (not a bare -Sy) so syncing the db doesn't leave the system in a
    # partial-upgrade state when installing these alongside a stale system.
    sudo pacman -Syu --needed "${missing[@]}"
}

# Downloads the canonical rickroll once into $DATA_DIR so playback never
# needs to re-fetch it or have a file manually dropped in place.
maybe_download_video() {
    local current_url="$1"

    if [[ -f "$VIDEO_PATH" ]]; then
        return 0
    fi
    if [[ "$current_url" != "$CANONICAL_URL" ]]; then
        # user already pointed video_url at something custom; leave it alone
        return 1
    fi
    if ! command -v curl >/dev/null 2>&1; then
        echo "curl not available; will stream from the source URL at pop-up time instead." >&2
        return 1
    fi

    mkdir -p "$DATA_DIR"
    echo "Downloading video into $VIDEO_PATH ..."
    if curl -fL --progress-bar -o "$VIDEO_PATH" "$CANONICAL_URL"; then
        echo "Done."
        return 0
    fi
    echo "Download failed; will stream from the source URL at pop-up time instead." >&2
    rm -f "$VIDEO_PATH"
    return 1
}

# If this script was curl'd down on its own (no PKGBUILD next to it),
# clone the full repo into a temp dir so makepkg has something to build.
bootstrap_repo() {
    if [[ -f "$REPO_DIR/PKGBUILD" ]]; then
        return
    fi
    echo "Package sources not found next to this script; cloning $REPO_URL ..."
    local work_dir
    work_dir="$(mktemp -d /tmp/rickroll-popup-src.XXXXXX)"
    git clone --depth=1 "$REPO_URL" "$work_dir"
    REPO_DIR="$work_dir"
    echo "Using sources in $REPO_DIR"
}

# Pull current values out of an existing config.ini, falling back to defaults.
read_ini_value() {
    local key="$1" default="$2"
    if [[ -f "$CONFIG_PATH" ]]; then
        local val
        val=$(grep -E "^\s*${key}\s*=" "$CONFIG_PATH" | tail -n1 | cut -d'=' -f2- | sed 's/^[[:space:]]*//;s/[[:space:]]*$//') || true
        if [[ -n "$val" ]]; then
            echo "$val"
            return
        fi
    fi
    echo "$default"
}

main() {
    if [[ $EUID -eq 0 ]]; then
        echo "Don't run this with sudo/as root:" >&2
        echo "  - makepkg refuses to build packages as root" >&2
        echo "  - the config and systemd service are per-user and need to target YOUR user" >&2
        echo "Just run: ./install.sh  (it calls sudo itself for the pacman install step)" >&2
        exit 1
    fi

    ensure_dependencies
    bootstrap_repo

    if ! command -v whiptail >/dev/null 2>&1; then
        echo "whiptail is still missing; cannot show the config menu. Aborting." >&2
        exit 1
    fi

    local min max vol auto url
    min=$(read_ini_value min_interval_minutes "$DEF_MIN")
    max=$(read_ini_value max_interval_minutes "$DEF_MAX")
    vol=$(read_ini_value volume "$DEF_VOL")
    auto=$(read_ini_value auto_close_seconds "$DEF_AUTO")
    url=$(read_ini_value video_url "$DEF_URL")

    if maybe_download_video "$url"; then
        url="$VIDEO_PATH"
    fi

    while true; do
        local form_out
        if ! form_out=$(whiptail --backtitle "rickroll-popup" \
            --title "Configure rickroll-popup" \
            --form "Tune the vars, then <Save>. Esc/<Cancel> aborts." \
            20 70 5 \
            "Min interval (minutes):"    1 1 "$min"  1 30 10 0 \
            "Max interval (minutes):"    2 1 "$max"  2 30 10 0 \
            "Volume (0-130):"            3 1 "$vol"  3 30 10 0 \
            "Auto-close timeout (sec):"  4 1 "$auto" 4 30 10 0 \
            "Video URL:"                 5 1 "$url"  5 30 50 200 \
            3>&1 1>&2 2>&3); then
            echo "Cancelled. No changes made." >&2
            exit 1
        fi

        { IFS= read -r min; IFS= read -r max; IFS= read -r vol; IFS= read -r auto; IFS= read -r url; } <<< "$form_out"

        local err=""
        [[ "$min" =~ ^[0-9]+$ ]] && (( min >= 1 )) || err+="Min interval must be a whole number >= 1."$'\n'
        [[ "$max" =~ ^[0-9]+$ ]] && (( max >= min )) || err+="Max interval must be a whole number >= min interval."$'\n'
        [[ "$vol" =~ ^[0-9]+$ ]] && (( vol >= 0 && vol <= 130 )) || err+="Volume must be a whole number from 0 to 130."$'\n'
        [[ "$auto" =~ ^[0-9]+$ ]] && (( auto >= 5 )) || err+="Auto-close timeout must be a whole number >= 5."$'\n'
        [[ -n "$url" ]] || err+="Video URL cannot be empty."$'\n'

        if [[ -n "$err" ]]; then
            whiptail --title "Fix these first" --msgbox "$err" 15 70
            continue
        fi
        break
    done

    mkdir -p "$CONFIG_DIR"
    cat > "$CONFIG_PATH" <<EOF
[rickroll]
min_interval_minutes = $min
max_interval_minutes = $max
volume = $vol
auto_close_seconds = $auto
video_url = $url
EOF
    echo "Wrote $CONFIG_PATH"

    echo "Building and installing with makepkg -si ..."
    (cd "$REPO_DIR" && makepkg -si --noconfirm)

    systemctl --user import-environment DISPLAY XAUTHORITY WAYLAND_DISPLAY 2>/dev/null || true

    if systemctl --user is-active --quiet rickroll-popup.service; then
        systemctl --user restart rickroll-popup.service
        echo "Service restarted with the new settings."
    else
        systemctl --user enable --now rickroll-popup.service
        echo "Service enabled and started."
    fi
    echo "It'll pop up randomly every ${min}-${max} minutes."
}

main "$@"
