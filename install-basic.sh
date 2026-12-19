#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="$HOME/.config/rickroll-popup"
CONFIG_PATH="$CONFIG_DIR/config.ini"
DATA_DIR="$HOME/.local/share/rickroll-popup"
VIDEO_PATH="$DATA_DIR/rickroll.mp4"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MIN=20
MAX=90
VOL=70
AUTO=45
VIDEO_URL="https://fs.jv.ax/chaosbox/Rick%20Astley%20-%20Never%20Gonna%20Give%20You%20Up%20%28Official%20Video%29%20%284K%20Remaster%29%20%5BdQw4w9WgXcQ%5D.mp4"

REQUIRED_PKGS=(git curl fakeroot libnewt python tk mpv)

if [[ $EUID -eq 0 ]]; then
    echo "Don't run this with sudo/as root." >&2
    exit 1
fi

if ! command -v pacman >/dev/null 2>&1; then
    echo "pacman not found; this script is meant for Arch Linux." >&2
    exit 1
fi

missing=()
for pkg in "${REQUIRED_PKGS[@]}"; do
    pacman -Qi "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
done

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "Installing missing Arch packages: ${missing[*]}"
    sudo pacman -Syu --needed "${missing[@]}"
else
    echo "All required packages already installed (${REQUIRED_PKGS[*]})."
fi

mkdir -p "$DATA_DIR"
if [[ ! -f "$VIDEO_PATH" ]]; then
    echo "Downloading video into $VIDEO_PATH ..."
    curl -fL --progress-bar -o "$VIDEO_PATH" "$VIDEO_URL"
fi

mkdir -p "$CONFIG_DIR"
cat > "$CONFIG_PATH" <<EOF
[rickroll]
min_interval_minutes = $MIN
max_interval_minutes = $MAX
volume = $VOL
auto_close_seconds = $AUTO
video_url = $VIDEO_PATH
EOF
echo "Wrote $CONFIG_PATH"

echo "Building and installing with makepkg -si ..."
(cd "$REPO_DIR" && makepkg -si --noconfirm)

systemctl --user import-environment DISPLAY XAUTHORITY WAYLAND_DISPLAY 2>/dev/null || true

if systemctl --user is-active --quiet rickroll-popup.service; then
    systemctl --user restart rickroll-popup.service
    echo "Service restarted."
else
    systemctl --user enable --now rickroll-popup.service
    echo "Service enabled and started."
fi
echo "It'll pop up randomly every ${MIN}-${MAX} minutes."
