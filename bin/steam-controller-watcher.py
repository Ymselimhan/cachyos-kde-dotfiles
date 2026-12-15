#!/usr/bin/env python3
"""Exit Steam Big Picture Mode automatically when the last physical gamepad disconnects."""

import glob
import os
import subprocess
import sys
import time


def real_joysticks() -> list[str]:
    """Return currently connected physical (non-virtual) /dev/input/js* devices."""
    found = []
    for path in sorted(glob.glob("/dev/input/js*")):
        name = os.path.basename(path)
        sys_dev = f"/sys/class/input/{name}"
        try:
            real_path = os.path.realpath(sys_dev)
        except OSError:
            continue
        # Ignore Steam Input / uinput virtual gamepads (keep Bluetooth uhid controllers under /devices/virtual/misc/uhid/)
        if "/devices/virtual/input/" in real_path:
            continue
        found.append(name)
    return found


def steam_is_running() -> bool:
    res = subprocess.run(
        ["pgrep", "-x", "steamwebhelper"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def game_is_running() -> bool:
    """Return True if a Steam/Proton game is currently running so we never kill an active game."""
    for pattern in ("SteamLaunch AppId=", "wineserver"):
        res = subprocess.run(
            ["pgrep", "-f", pattern],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if res.returncode == 0:
            return True
    return False


def exit_big_picture() -> None:
    if not steam_is_running():
        return
    if game_is_running():
        print("[steam-controller-watcher] Oyun açık -> sadece Big Picture kapatılıyor...", flush=True)
        try:
            subprocess.Popen(
                ["/usr/lib/steam/steam", "-ifrunning", "steam://close/bigpicture"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except Exception as exc:
            print(f"[steam-controller-watcher] Hata: {exc}", file=sys.stderr, flush=True)
        return

    print("[steam-controller-watcher] Son fiziksel kol kapandı -> Steam normal ölçekle yeniden başlatılıyor...", flush=True)
    try:
        subprocess.run(
            ["/usr/lib/steam/steam", "-ifrunning", "steam://close/bigpicture"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
        time.sleep(0.5)
        subprocess.run(
            ["/usr/lib/steam/steam", "-shutdown"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        for _ in range(20):
            if not steam_is_running():
                break
            time.sleep(0.5)
        subprocess.Popen(
            [os.path.expanduser("~/.local/bin/steam")],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception as exc:
        print(f"[steam-controller-watcher] Hata: {exc}", file=sys.stderr, flush=True)


def main() -> None:
    print(f"[steam-controller-watcher] Başlatıldı. Mevcut fiziksel kollar: {real_joysticks()}", flush=True)
    proc = subprocess.Popen(
        ["udevadm", "monitor", "--udev", "--subsystem-match=input", "--property"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        bufsize=1,
    )

    event: dict[str, str] = {}
    last_trigger = 0.0

    assert proc.stdout is not None
    for raw_line in proc.stdout:
        line = raw_line.strip()
        if not line:
            # End of one udev event block
            action = event.get("ACTION", "")
            devpath = event.get("DEVPATH", "")
            devname = event.get("DEVNAME", "")
            is_joy = event.get("ID_INPUT_JOYSTICK") == "1" or devname.startswith("/dev/input/js")

            if action == "remove" and is_joy and "/devices/virtual/input/" not in devpath:
                now = time.monotonic()
                if now - last_trigger > 1.5:
                    # Wait briefly for multi-node controller teardown to settle
                    time.sleep(0.6)
                    remaining = real_joysticks()
                    if not remaining:
                        last_trigger = time.monotonic()
                        exit_big_picture()
                    else:
                        print(f"[steam-controller-watcher] Kol kapandı ama bağlı kalan var: {remaining}", flush=True)
            event.clear()
            continue

        if "=" in line:
            k, v = line.split("=", 1)
            event[k] = v


if __name__ == "__main__":
    main()
