[🇬🇧 English](README.md) | [🇹🇷 Türkçe](README.tr.md)

# CachyOS + KDE Plasma 6 — Nova Glass Dotfiles

![Version](https://img.shields.io/badge/version-v1.1.0-9CD1C6)

Custom **CachyOS (Arch Linux) + KDE Plasma 6 (Wayland)** desktop setup featuring Material You dynamic theming, custom **Nova iNiR** glassmorphic plasmoids, **Nova Glass** multi-monitor synced SDDM login theme, lockscreen/logout shell overrides, and quality-of-life gaming & desktop utilities.

### What's New in `v1.1.0`
- **SDDM Nova Glass Multi-Monitor Sync (`sddm/nova-glass/`):** Live password, show/hide toggle, user, and session synchronization across multiple monitors via SDDM's shared `ThemeConfig` (`QQmlPropertyMap`), plus automatic focus on active screen.
- **Race-Free Wallpaper & Material You Boot (`systemd/`, `bin/skwd-material-you-bridge`):** `skwd-walld` waits for `org.kde.plasmashell` D-Bus readiness before applying wallpaper; `kde-material-you-colors` starts after `skwd-walld`; bridge deduplicates double events to eliminate boot stutter.

> **Privacy & Security:** This repository contains **zero** secrets, tokens, API keys, private IPs, or personal credentials. Optional integrations (weather coordinates, Nextcloud CalDAV, remote host monitoring) are configured strictly via environment variables or local `.env` files excluded by `.gitignore`.

## Structure

```text
cachyos-kde-dotfiles/
├── plasmoids/                  # 14 custom com.nova.inir.* Plasma 6 widgets
│   ├── com.nova.inir.agenda        # CalDAV agenda & tasks glass card
│   ├── com.nova.inir.batteries     # System & Bluetooth/gamepad battery monitor
│   ├── com.nova.inir.clock         # Minimal glass clock
│   ├── com.nova.inir.date          # Date pill widget
│   ├── com.nova.inir.hub           # Control hub (weather, calendar, notes, status)
│   ├── com.nova.inir.jp            # Japanese word / learning card
│   ├── com.nova.inir.launcher      # App launcher pill
│   ├── com.nova.inir.lyrics        # Live synced lyrics (LRCLIB)
│   ├── com.nova.inir.media         # Media player controls
│   ├── com.nova.inir.netmon        # Network throughput monitor
│   ├── com.nova.inir.sidebar.right # Quick settings & control sidebar
│   ├── com.nova.inir.sysmon        # CPU / RAM / GPU system monitor
│   ├── com.nova.inir.visualizer    # Audio spectrum visualizer
│   └── com.nova.inir.visualizer.top# Top-edge audio visualizer
├── shells/                     # KDE Plasma desktop shell overrides
│   └── org.kde.plasma.desktop/contents/
│       ├── lockscreen/             # Nova Glass lockscreen QML
│       └── logout/                 # Nova Glass logout/power overlay QML
├── bin/                        # Desktop daemons & helper scripts (~/.local/bin)
│   ├── nova-inir-daemon.py         # Local HTTP bridge (127.0.0.1:8799) for Nova widgets
│   ├── steam-controller-watcher.py # Auto-exits Steam Big Picture when controller disconnects
│   ├── skwd-material-you-bridge    # Syncs wallpaper & lockscreen with kde-material-you-colors
│   ├── steam                       # Wayland/systemd-scope Steam launcher wrapper
│   └── agy-crash                   # systemd-coredump diagnostic helper
├── systemd/                    # User systemd unit files (~/.config/systemd/user)
│   ├── nova-inir-daemon.service
│   ├── steam-controller-watcher.service
│   ├── kde-material-you-colors.service
│   └── skwd-material-you.service
├── config/                     # KDE Plasma 6 & desktop app configs (~/.config)
│   ├── kdeglobals
│   ├── kwinrc
│   ├── kwinrulesrc
│   ├── plasmashellrc
│   ├── kglobalshortcutsrc
│   ├── brave-flags.conf            # Wayland + Vulkan flags for Brave
│   ├── kde-material-you-colors/config.conf
│   └── MangoHud/MangoHud.conf
└── install.sh                  # Automated installer with automatic backups
```

## Installation

```bash
chmod +x install.sh
./install.sh
```

`install.sh` automatically backs up any existing config files to `~/.dotfiles-backup-YYYYMMDD-HHMMSS/` before copying.

### Enable Services

```bash
systemctl --user enable --now nova-inir-daemon.service
systemctl --user enable --now steam-controller-watcher.service
systemctl --user enable --now kde-material-you-colors.service
systemctl --user enable --now skwd-material-you.service
```

### Optional Configuration (Environment Variables)

Customize `nova-inir-daemon.py` via systemd drop-ins (`systemctl --user edit nova-inir-daemon.service`):

- `NOVA_WEATHER_CITY` — City label (default: `Istanbul, TR`)
- `NOVA_WEATHER_LAT` / `NOVA_WEATHER_LON` — Coordinates for Open-Meteo weather
- `NOVA_PI_HOST` — Optional SSH host alias for remote homelab status
- `NOVA_CALDAV_DOMAIN` — Domain suffix for generated CalDAV event UIDs (default: `nova.local`)
- `~/.config/nova-nextcloud.env` — Optional local file (`NC_CALDAV_URL`, `NC_USER`, `NC_PASS`) for Nextcloud CalDAV agenda integration
