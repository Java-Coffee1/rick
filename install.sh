#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="$HOME/.config/rickroll-popup"
CONFIG_PATH="$CONFIG_DIR/config.ini"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Hardcoded fallback defaults (mirrors config.ini.example / rickroll-popup.py)
DEF_MIN=20
DEF_MAX=90
DEF_VOL=70
DEF_AUTO=45
DEF_URL="https://www.youtube.com/watch?v=dQw4w9WgXcQ"

ensure_whiptail() {
    if command -v whiptail >/dev/null 2>&1; then
        return
    fi
    echo "whiptail not found (needed for the config menu)."
    read -r -p "Install it now via 'sudo pacman -S --needed libnewt'? [y/N] " reply
    if [[ "$reply" =~ ^[Yy]$ ]]; then
        sudo pacman -S --needed libnewt
    else
        echo "Cannot continue without whiptail. Aborting." >&2
        exit 1
    fi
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
    ensure_whiptail

    local min max vol auto url
    min=$(read_ini_value min_interval_minutes "$DEF_MIN")
    max=$(read_ini_value max_interval_minutes "$DEF_MAX")
    vol=$(read_ini_value volume "$DEF_VOL")
    auto=$(read_ini_value auto_close_seconds "$DEF_AUTO")
    url=$(read_ini_value video_url "$DEF_URL")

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

    if whiptail --title "Build and install" --yesno "Run 'makepkg -si' now to build and install the package? (will prompt for your sudo password)" 10 70; then
        (cd "$REPO_DIR" && makepkg -si)
    else
        echo "Skipped build/install. Run 'makepkg -si' in $REPO_DIR when ready." >&2
    fi

    if command -v systemctl >/dev/null 2>&1; then
        if whiptail --title "Enable service" --yesno "Enable and start rickroll-popup.service now (systemctl --user)?" 10 70; then
            systemctl --user enable --now rickroll-popup.service
            echo "Service enabled. It'll pop up randomly every ${min}-${max} minutes."
        else
            echo "Skipped. Enable later with: systemctl --user enable --now rickroll-popup.service"
        fi
    fi
}

main "$@"
