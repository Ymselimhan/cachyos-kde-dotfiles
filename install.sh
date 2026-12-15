#!/usr/bin/env bash
# CachyOS + KDE Plasma 6 (Nova Glass) Dotfiles Installer
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"

echo "==> Installing CachyOS + KDE Plasma 6 Nova dotfiles from: $REPO_DIR"
echo "==> Existing config files will be backed up to: $BACKUP_DIR"
mkdir -p "$BACKUP_DIR"

# 1. Plasmoids
echo "[1/5] Installing Nova plasmoids..."
mkdir -p "$HOME/.local/share/plasma/plasmoids"
cp -r "$REPO_DIR"/plasmoids/com.nova.* "$HOME/.local/share/plasma/plasmoids/"

# 2. Plasma desktop shell overrides (Nova Glass lockscreen & logout)
echo "[2/5] Installing Nova Glass lockscreen & logout shell overrides..."
mkdir -p "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents"
cp -r "$REPO_DIR/shells/org.kde.plasma.desktop/contents/lockscreen" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/"
cp -r "$REPO_DIR/shells/org.kde.plasma.desktop/contents/logout" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/"

# 3. User scripts
echo "[3/5] Installing ~/.local/bin scripts..."
mkdir -p "$HOME/.local/bin"
cp "$REPO_DIR"/bin/* "$HOME/.local/bin/"
chmod +x "$HOME/.local/bin/nova-inir-daemon.py" \
         "$HOME/.local/bin/steam-controller-watcher.py" \
         "$HOME/.local/bin/skwd-material-you-bridge" \
         "$HOME/.local/bin/steam" \
         "$HOME/.local/bin/agy-crash" 2>/dev/null || true

# 4. Systemd user units
echo "[4/5] Installing systemd user services..."
mkdir -p "$HOME/.config/systemd/user"
cp "$REPO_DIR"/systemd/*.service "$HOME/.config/systemd/user/"
systemctl --user daemon-reload

# 5. KDE & desktop configs (with backup)
echo "[5/5] Installing KDE Plasma & application configs..."
mkdir -p "$HOME/.config/kde-material-you-colors" "$HOME/.config/MangoHud"

copy_with_backup() {
    local src="$1"
    local dst="$2"
    if [ -f "$dst" ]; then
        mkdir -p "$BACKUP_DIR/$(dirname "${dst#$HOME/}")"
        cp "$dst" "$BACKUP_DIR/${dst#$HOME/}"
    fi
    cp "$src" "$dst"
}

for cfg in kdeglobals kwinrc kwinrulesrc plasmashellrc brave-flags.conf kglobalshortcutsrc; do
    if [ -f "$REPO_DIR/config/$cfg" ]; then
        copy_with_backup "$REPO_DIR/config/$cfg" "$HOME/.config/$cfg"
    fi
done

if [ -f "$REPO_DIR/config/MangoHud/MangoHud.conf" ]; then
    copy_with_backup "$REPO_DIR/config/MangoHud/MangoHud.conf" "$HOME/.config/MangoHud/MangoHud.conf"
fi

if [ -f "$REPO_DIR/config/kde-material-you-colors/config.conf" ]; then
    copy_with_backup "$REPO_DIR/config/kde-material-you-colors/config.conf" "$HOME/.config/kde-material-you-colors/config.conf"
    # Expand $HOME placeholder to actual user home path for kde-material-you-colors
    sed -i "s|\$HOME|$HOME|g" "$HOME/.config/kde-material-you-colors/config.conf"
fi

echo ""
echo "==> Done!"
echo "Next steps:"
echo "  1. Enable user services you want:"
echo "       systemctl --user enable --now nova-inir-daemon.service"
echo "       systemctl --user enable --now steam-controller-watcher.service"
echo "       systemctl --user enable --now kde-material-you-colors.service"
echo "       systemctl --user enable --now skwd-material-you.service"
echo "  2. (Optional) Configure weather location via environment variables in nova-inir-daemon.service:"
echo "       NOVA_WEATHER_CITY, NOVA_WEATHER_LAT, NOVA_WEATHER_LON"
echo "  3. (Optional) For Nextcloud CalDAV agenda, create ~/.config/nova-nextcloud.env (never commit!)."
echo "  4. Reload KWin & Plasma:"
echo "       qdbus6 org.kde.KWin /KWin reconfigure"
echo "       systemctl --user restart plasma-plasmashell"
