#!/usr/bin/env bash
set -euo pipefail

REPO_NAME="rickroll"
REPO_SERVER="https://raw.githubusercontent.com/Java-Coffee1/rick/main/repo"
CONFIG_DIR="$HOME/.config/rickroll-popup"
CONFIG_PATH="$CONFIG_DIR/config.ini"

if [[ $EUID -eq 0 ]]; then
    echo "Don't run this with sudo/as root." >&2
    exit 1
fi

if ! command -v pacman >/dev/null 2>&1; then
    echo "pacman not found; this script is meant for Arch Linux." >&2
    exit 1
fi

if ! grep -q "^\[$REPO_NAME\]$" /etc/pacman.conf; then
    echo "Adding [$REPO_NAME] repo to /etc/pacman.conf ..."
    printf '\n[%s]\nSigLevel = Optional TrustAll\nServer = %s\n' "$REPO_NAME" "$REPO_SERVER" \
        | sudo tee -a /etc/pacman.conf >/dev/null
else
    echo "[$REPO_NAME] repo already present in /etc/pacman.conf."
fi

sudo pacman -Sy --needed --noconfirm rickroll-popup

mkdir -p "$CONFIG_DIR"
if [[ ! -f "$CONFIG_PATH" ]]; then
    cat > "$CONFIG_PATH" <<'EOF'
[rickroll]
min_interval_minutes = 20
max_interval_minutes = 90
volume = 130
auto_close_seconds = 45
video_url = https://www.youtube.com/watch?v=dQw4w9WgXcQ
EOF
    echo "Wrote $CONFIG_PATH"
fi

systemctl --user import-environment DISPLAY XAUTHORITY WAYLAND_DISPLAY 2>/dev/null || true

if systemctl --user is-active --quiet rickroll-popup.service; then
    systemctl --user restart rickroll-popup.service
    echo "Service restarted."
else
    systemctl --user enable --now rickroll-popup.service
    echo "Service enabled and started."
fi
echo "It'll pop up randomly every 20-90 minutes."
