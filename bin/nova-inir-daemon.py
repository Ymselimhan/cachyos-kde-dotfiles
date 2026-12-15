#!/usr/bin/env python3
"""Lightweight local bridge for Nova iNiR KDE Plasma 6 widgets.
Serves MPRIS2 media, synced lyrics (lrclib.net), Open-Meteo weather,
system stats (CPU/GPU/RAM/Battery), and live PipeWire FFT audio bars
on http://127.0.0.1:8799.
"""
import json
import math
import os
import re
import subprocess
import threading
import time
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import numpy as np

PORT = 8799
NUM_BARS = 48
SAMPLE_RATE = 22050
CHUNK_SAMPLES = 1024

state_lock = threading.Lock()
shared_state = {
    "media": {
        "playing": False,
        "title": "",
        "artist": "",
        "album": "",
        "artUrl": "",
        "position": 0.0,
        "length": 0.0,
        "player": "",
    },
    "lyrics": {
        "trackKey": "",
        "lines": [],
        "currentIndex": -1,
        "prevLine": "",
        "activeLine": "",
        "nextLine": "",
    },
    "weather": {
        "temp": "--",
        "desc": "Yükleniyor",
        "icon": "☁",
        "humidity": 0,
        "wind": 0,
        "city": os.environ.get("NOVA_WEATHER_CITY", "Istanbul, TR"),
        "hourly": [],
        "daily": [],
    },
    "sys": {
        "cpu": 0,
        "gpu": 0,
        "ram": 0,
        "ramUsedGb": 0.0,
        "ramTotalGb": 0.0,
        "bat": 100,
        "batStatus": "AC",
        "temp": 0,
        "avgTemp": 0,
        "desktop": 1,
        "desktopCount": 4,
        "powerProfile": "Performance",
        "refreshHz": 60,
        "wallPaused": False,
        "gameMode": False,
        "topProcs": [],
    },
    "eco": {
        "watchConnected": False,
        "watchRssi": 0,
        "watchBat": -1,
        "phoneConnected": False,
        "phoneBat": -1,
        "phoneCharging": False,
        "phoneId": "",
        "phoneName": "S21 FE",
        "tabletConnected": False,
        "tabletBat": -1,
        "tabletCharging": False,
        "tabletId": "",
        "tabletName": "Galaxy Tab",
        "piTemp": "--",
        "piOnline": False,
        "syncing": False,
        "clipboard": [],
    },
    "batteries": [],
    "calendar": [],
    "scratchpad": "",
}

wall_paused_state = False
game_mode_state = False
prev_power_profile = "Balanced"
syncing_state = False

bars_lock = threading.Lock()
shared_bars = {"bars": [0.0] * NUM_BARS, "active": False}
last_bars_request = 0.0

lyrics_cache = {}
prev_cpu_idle = 0
prev_cpu_total = 0
prev_igpu_clients = {}
prev_igpu_t = 0.0
prev_net_rx = 0
prev_net_tx = 0
prev_net_t = 0.0


def run_cmd(args, timeout=1.5):
    try:
        out = subprocess.check_output(args, stderr=subprocess.DEVNULL, timeout=timeout)
        return out.decode("utf-8", errors="ignore").strip()
    except Exception:
        return ""


def get_mpris_players():
    out = run_cmd(["qdbus6"])
    players = [line.strip() for line in out.splitlines() if line.strip().startswith("org.mpris.MediaPlayer2.")]
    return players


def poll_mpris():
    players = get_mpris_players()
    # Prefer plasma-browser-integration over raw chromium/brave because it provides artwork + artist
    players.sort(key=lambda p: (0 if "plasma-browser-integration" in p else 1, p))
    chosen = None
    chosen_status = ""
    for p in players:
        st = run_cmd(["qdbus6", p, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player.PlaybackStatus"])
        if st == "Playing":
            chosen = p
            chosen_status = st
            break
        if chosen is None and st in ("Paused", "Stopped"):
            chosen = p
            chosen_status = st

    if not chosen:
        return {
            "playing": False,
            "title": "",
            "artist": "",
            "album": "",
            "artUrl": "",
            "position": 0.0,
            "length": 0.0,
            "player": "",
        }

    meta_raw = run_cmd(["qdbus6", chosen, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player.Metadata"])
    pos_raw = run_cmd(["qdbus6", chosen, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player.Position"])
    meta = {}
    for line in meta_raw.splitlines():
        if ": " in line:
            k, v = line.split(": ", 1)
            meta[k.strip()] = v.strip()

    try:
        pos_sec = int(pos_raw) / 1_000_000.0
    except Exception:
        pos_sec = 0.0
    try:
        len_sec = int(meta.get("mpris:length", "0")) / 1_000_000.0
    except Exception:
        len_sec = 0.0

    title = meta.get("xesam:title", "")
    artist = meta.get("xesam:artist", "")
    album = meta.get("xesam:album", "")
    art_url = meta.get("mpris:artUrl", "")

    return {
        "playing": chosen_status == "Playing",
        "title": title,
        "artist": artist,
        "album": album,
        "artUrl": art_url,
        "position": pos_sec,
        "length": len_sec,
        "player": chosen,
    }


def parse_lrc(lrc_text):
    lines = []
    pattern = re.compile(r"\[(\d+):(\d+(?:\.\d+)?)\](.*)")
    for raw in lrc_text.splitlines():
        m = pattern.match(raw.strip())
        if m:
            mins = int(m.group(1))
            secs = float(m.group(2))
            txt = m.group(3).strip()
            if txt:
                lines.append({"time": mins * 60.0 + secs, "text": txt})
    lines.sort(key=lambda x: x["time"])
    return lines


def fetch_lyrics_async(track_key, artist, title):
    if track_key in lyrics_cache:
        return
    lyrics_cache[track_key] = []
    try:
        q = urllib.parse.urlencode({"artist_name": artist, "track_name": title})
        url = f"https://lrclib.net/api/get?{q}"
        req = urllib.request.Request(url, headers={"User-Agent": "NovaINiR/1.0"})
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        synced = data.get("syncedLyrics") or ""
        if synced:
            lyrics_cache[track_key] = parse_lrc(synced)
        else:
            # fallback search endpoint
            q2 = urllib.parse.urlencode({"q": f"{artist} {title}".strip()})
            req2 = urllib.request.Request(f"https://lrclib.net/api/search?{q2}", headers={"User-Agent": "NovaINiR/1.0"})
            with urllib.request.urlopen(req2, timeout=5) as resp2:
                arr = json.loads(resp2.read().decode("utf-8"))
            for item in arr:
                if item.get("syncedLyrics"):
                    lyrics_cache[track_key] = parse_lrc(item["syncedLyrics"])
                    break
    except Exception:
        pass


def poll_sys_stats(poll_gpu=False):
    global prev_cpu_idle, prev_cpu_total
    cpu_pct = shared_state["sys"]["cpu"]
    try:
        with open("/proc/stat") as f:
            parts = [int(x) for x in f.readline().split()[1:]]
        idle = parts[3] + parts[4]
        total = sum(parts)
        if prev_cpu_total > 0 and total > prev_cpu_total:
            cpu_pct = round(100.0 * (1.0 - (idle - prev_cpu_idle) / (total - prev_cpu_total)))
        prev_cpu_idle, prev_cpu_total = idle, total
    except Exception:
        pass

    ram_pct, ram_used, ram_total = 0, 0.0, 0.0
    try:
        mem = {}
        with open("/proc/meminfo") as f:
            for line in f:
                k, v = line.split(":", 1)
                mem[k.strip()] = int(v.strip().split()[0])
        total_kb = mem.get("MemTotal", 1)
        avail_kb = mem.get("MemAvailable", 0)
        used_kb = total_kb - avail_kb
        ram_pct = round(100.0 * used_kb / total_kb)
        ram_used = round(used_kb / (1024 * 1024), 1)
        ram_total = round(total_kb / (1024 * 1024), 1)
    except Exception:
        pass

    bat_pct, bat_status = 100, "AC"
    try:
        for name in os.listdir("/sys/class/power_supply"):
            if name.startswith("BAT"):
                p = f"/sys/class/power_supply/{name}"
                with open(f"{p}/capacity") as f:
                    bat_pct = int(f.read().strip())
                with open(f"{p}/status") as f:
                    bat_status = f.read().strip()
                break
    except Exception:
        pass

    temp_c = 0
    try:
        for z in sorted(os.listdir("/sys/class/thermal")):
            if z.startswith("thermal_zone"):
                tpath = f"/sys/class/thermal/{z}/type"
                with open(tpath) as f:
                    ztype = f.read().strip().lower()
                if "x86_pkg" in ztype or "acpitz" in ztype or "cpu" in ztype:
                    with open(f"/sys/class/thermal/{z}/temp") as f:
                        temp_c = round(int(f.read().strip()) / 1000.0)
                    break
    except Exception:
        pass

    avg_temp_c = temp_c
    try:
        hw_vals = []
        for h in sorted(os.listdir("/sys/class/hwmon")):
            hp = f"/sys/class/hwmon/{h}"
            try:
                with open(f"{hp}/name") as f:
                    hname = f.read().strip().lower()
            except Exception:
                continue
            if hname == "coretemp":
                for fn in sorted(os.listdir(hp)):
                    if fn.startswith("temp") and fn.endswith("_label"):
                        try:
                            with open(f"{hp}/{fn}") as f:
                                if "package" in f.read().strip().lower():
                                    with open(f"{hp}/{fn[:-6]}_input") as tf:
                                        hw_vals.append(int(tf.read().strip()) / 1000.0)
                                    break
                        except Exception:
                            pass
            elif hname == "nvme":
                for fn in sorted(os.listdir(hp)):
                    if fn.startswith("temp") and fn.endswith("_label"):
                        try:
                            with open(f"{hp}/{fn}") as f:
                                if "composite" in f.read().strip().lower():
                                    with open(f"{hp}/{fn[:-6]}_input") as tf:
                                        hw_vals.append(int(tf.read().strip()) / 1000.0)
                                    break
                        except Exception:
                            pass
            elif hname.startswith("iwlwifi"):
                try:
                    with open(f"{hp}/temp1_input") as tf:
                        hw_vals.append(int(tf.read().strip()) / 1000.0)
                except Exception:
                    pass
        if hw_vals:
            avg_temp_c = round(sum(hw_vals) / len(hw_vals))
    except Exception:
        pass

    # Never call nvidia-smi in background loop on hybrid laptops (wakes RTD3 dGPU and causes Wayland stutters)
    gpu_pct = 0

    # iGPU (Intel i915): true max engine utilization (render/video/copy) via DRM fdinfo
    global prev_igpu_clients, prev_igpu_t
    igpu_pct = shared_state["sys"].get("igpu", 0)
    try:
        uid = os.getuid()
        clients = {}
        for entry in os.scandir("/proc"):
            if not entry.name.isdigit():
                continue
            try:
                if entry.stat().st_uid != uid:
                    continue
                for fd in os.scandir(f"/proc/{entry.name}/fd"):
                    try:
                        if not os.readlink(fd.path).startswith("/dev/dri/"):
                            continue
                        with open(f"/proc/{entry.name}/fdinfo/{fd.name}", "r") as f:
                            txt = f.read()
                        if "drm-driver:\ti915" not in txt:
                            continue
                        cid = None
                        eng = {}
                        for line in txt.splitlines():
                            if line.startswith("drm-client-id:\t"):
                                cid = line.split("\t", 1)[1].strip()
                            elif line.startswith("drm-engine-"):
                                k, v = line.split(":\t", 1)
                                eng[k] = int(v.split()[0])
                        if cid and eng:
                            clients[(entry.name, cid)] = eng
                    except Exception:
                        pass
            except Exception:
                pass
        now_t = time.monotonic()
        if prev_igpu_t > 0 and now_t > prev_igpu_t:
            dt_ns = (now_t - prev_igpu_t) * 1e9
            totals = {}
            for key, eng2 in clients.items():
                eng1 = prev_igpu_clients.get(key)
                if not eng1:
                    continue
                for k, v2 in eng2.items():
                    delta = v2 - eng1.get(k, v2)
                    if delta > 0:
                        totals[k] = totals.get(k, 0) + delta
            max_busy = max(totals.values()) if totals else 0
            igpu_pct = round(max(0.0, min(100.0, max_busy * 100.0 / dt_ns)))
        prev_igpu_clients, prev_igpu_t = clients, now_t
    except Exception:
        pass

    # dGPU (NVIDIA): only query when already awake; -1 = suspended (RTD3)
    ngpu_pct = shared_state["sys"].get("ngpu", -1)
    try:
        with open("/sys/bus/pci/devices/0000:01:00.0/power/runtime_status") as f:
            ngpu_awake = f.read().strip() == "active"
        if not ngpu_awake:
            ngpu_pct = -1
        elif poll_gpu or ngpu_pct < 0:
            n_out = run_cmd(["nvidia-smi", "--query-gpu=utilization.gpu", "--format=csv,noheader,nounits"], timeout=1.5)
            if n_out.strip().isdigit():
                ngpu_pct = int(n_out.strip())
    except Exception:
        pass
    gpu_pct = max(igpu_pct, ngpu_pct)

    desktop_cur = 1
    try:
        d_out = run_cmd(["qdbus6", "org.kde.KWin", "/KWin", "currentDesktop"], timeout=0.5)
        if d_out.isdigit():
            desktop_cur = int(d_out)
    except Exception:
        pass

    power_prof = shared_state["sys"].get("powerProfile", "Performance")
    refresh_hz = shared_state["sys"].get("refreshHz", 60)
    top_procs = shared_state["sys"].get("topProcs", [])
    if poll_gpu:
        try:
            p_out = run_cmd(["asusctl", "profile", "get"], timeout=1.0)
            for line in p_out.splitlines():
                if line.startswith("Active profile:"):
                    power_prof = line.split(":", 1)[1].strip()
                    break
        except Exception:
            pass
        try:
            ks_out = run_cmd(["kscreen-doctor", "-j"], timeout=1.5)
            if ks_out:
                ks_data = json.loads(ks_out)
                for out in ks_data.get("outputs", []):
                    if not out.get("enabled"):
                        continue
                    cur_id = str(out.get("currentModeId", ""))
                    cur_mode = next((m for m in out.get("modes", []) if str(m.get("id", "")) == cur_id), None)
                    if cur_mode and isinstance(cur_mode.get("refreshRate"), (int, float)):
                        refresh_hz = round(float(cur_mode["refreshRate"]))
                        break
        except Exception:
            pass
        try:
            ps_out = run_cmd(["ps", "-u", str(os.getuid()), "-eo", "pid=,pcpu=,comm=", "--sort=-pcpu"], timeout=1.0)
            procs = []
            for line in ps_out.splitlines():
                parts = line.strip().split(None, 2)
                if len(parts) == 3 and parts[0].isdigit():
                    pid = int(parts[0])
                    if pid == os.getpid():
                        continue
                    try:
                        pcpu = round(float(parts[1]))
                    except Exception:
                        pcpu = 0
                    procs.append({"pid": pid, "cpu": pcpu, "name": parts[2][:18]})
                    if len(procs) >= 3:
                        break
            top_procs = procs
        except Exception:
            pass

    # Network throughput from /proc/net/dev (zero wakeups, exclude virtual/loopback)
    global prev_net_rx, prev_net_tx, prev_net_t
    net_down = 0.0
    net_up = 0.0
    net_rx_total = 0
    net_tx_total = 0
    net_iface = "Ağ"
    try:
        skip_prefixes = ("lo", "docker", "veth", "br-", "virbr", "tailscale", "zt", "tun", "tap", "wg")
        best_iface = ""
        best_bytes = -1
        with open("/proc/net/dev") as f:
            for line in f.readlines()[2:]:
                if ":" not in line:
                    continue
                iface, rest = line.split(":", 1)
                iface = iface.strip()
                if any(iface.startswith(p) for p in skip_prefixes):
                    continue
                cols = rest.split()
                if len(cols) >= 9:
                    rx_b = int(cols[0])
                    tx_b = int(cols[8])
                    net_rx_total += rx_b
                    net_tx_total += tx_b
                    if rx_b + tx_b > best_bytes:
                        best_bytes = rx_b + tx_b
                        best_iface = iface
        now_nt = time.monotonic()
        if prev_net_t > 0 and now_nt > prev_net_t:
            dt = now_nt - prev_net_t
            net_down = max(0.0, (net_rx_total - prev_net_rx) / dt)
            net_up = max(0.0, (net_tx_total - prev_net_tx) / dt)
        prev_net_rx, prev_net_tx, prev_net_t = net_rx_total, net_tx_total, now_nt
        if best_iface.startswith("wl"):
            net_iface = "Wi-Fi"
        elif best_iface.startswith(("en", "eth")):
            net_iface = "LAN"
        elif best_iface:
            net_iface = best_iface
    except Exception:
        pass

    return {
        "cpu": max(0, min(100, cpu_pct)),
        "gpu": max(0, min(100, gpu_pct)),
        "igpu": igpu_pct,
        "ngpu": ngpu_pct,
        "ram": max(0, min(100, ram_pct)),
        "ramUsedGb": ram_used,
        "ramTotalGb": ram_total,
        "bat": max(0, min(100, bat_pct)),
        "batStatus": bat_status,
        "temp": temp_c,
        "avgTemp": avg_temp_c,
        "desktop": desktop_cur,
        "desktopCount": 4,
        "powerProfile": power_prof,
        "refreshHz": refresh_hz,
        "wallPaused": wall_paused_state,
        "gameMode": game_mode_state,
        "topProcs": top_procs,
        "netDown": round(net_down),
        "netUp": round(net_up),
        "netRxTotal": net_rx_total,
        "netTxTotal": net_tx_total,
        "netIface": net_iface,
    }


WMO_TR = {
    0: ("Açık", "☀"),
    1: ("Az Bulutlu", "🌤"),
    2: ("Parçalı Bulutlu", "⛅"),
    3: ("Kapalı", "☁"),
    45: ("Sisli", "🌫"),
    48: ("Kırağı Sisli", "🌫"),
    51: ("Hafif Çiseleme", "🌦"),
    53: ("Çiseleme", "🌦"),
    55: ("Yoğun Çiseleme", "🌧"),
    61: ("Hafif Yağmur", "🌧"),
    63: ("Yağmurlu", "🌧"),
    65: ("Şiddetli Yağmur", "🌧"),
    71: ("Hafif Kar", "❄"),
    73: ("Kar Yağışlı", "❄"),
    75: ("Yoğun Kar", "❄"),
    80: ("Sağanak", "🌦"),
    81: ("Sağanak", "🌧"),
    95: ("Fırtına", "⛈"),
}


def weather_loop():
    while True:
        ok = False
        try:
            city = os.environ.get("NOVA_WEATHER_CITY", "Istanbul, TR")
            lat = float(os.environ.get("NOVA_WEATHER_LAT", "41.0082"))
            lon = float(os.environ.get("NOVA_WEATHER_LON", "28.9784"))

            url = f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m,precipitation_probability,weather_code&daily=temperature_2m_max,temperature_2m_min,weather_code&forecast_days=5&timezone=auto"
            req = urllib.request.Request(url, headers={"User-Agent": "NovaINiR/1.0"})
            with urllib.request.urlopen(req, timeout=8) as r:
                wdata = json.loads(r.read().decode("utf-8"))
            w = wdata.get("current", {})
            code = int(w.get("weather_code", 0))
            desc, icon = WMO_TR.get(code, ("Bulutlu", "☁"))
            hourly_list = []
            try:
                h = wdata.get("hourly", {})
                times = h.get("time", [])
                temps = h.get("temperature_2m", [])
                probs = h.get("precipitation_probability", [])
                codes = h.get("weather_code", [])
                cur_hr = time.localtime().tm_hour
                today_str = time.strftime("%Y-%m-%d")
                for i, tstr in enumerate(times):
                    if "T" in tstr and tstr.startswith(today_str):
                        hr = int(tstr.split("T")[1].split(":")[0])
                        if hr > cur_hr and len(hourly_list) < 3:
                            _, hicon = WMO_TR.get(int(codes[i]), ("", "☁"))
                            hourly_list.append({
                                "hour": f"{hr:02d}:00",
                                "temp": round(float(temps[i])),
                                "rain": int(probs[i] or 0),
                                "icon": hicon,
                            })
            except Exception:
                pass
            daily_list = []
            try:
                dy = wdata.get("daily", {})
                dtimes = dy.get("time", [])
                dmax = dy.get("temperature_2m_max", [])
                dmin = dy.get("temperature_2m_min", [])
                dcodes = dy.get("weather_code", [])
                days_tr = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
                for i, dt_str in enumerate(dtimes[:5]):
                    tm = time.strptime(dt_str, "%Y-%m-%d")
                    _, dicon = WMO_TR.get(int(dcodes[i]), ("", "☁"))
                    daily_list.append({
                        "day": "Bugün" if i == 0 else days_tr[tm.tm_wday],
                        "icon": dicon,
                        "min": round(float(dmin[i])),
                        "max": round(float(dmax[i])),
                    })
            except Exception:
                pass
            with state_lock:
                shared_state["weather"] = {
                    "temp": round(float(w.get("temperature_2m", 0))),
                    "desc": desc,
                    "icon": icon,
                    "humidity": int(w.get("relative_humidity_2m", 0)),
                    "wind": round(float(w.get("wind_speed_10m", 0)), 1),
                    "city": city,
                    "hourly": hourly_list,
                    "daily": daily_list,
                }
            ok = True
        except Exception:
            pass
        time.sleep(900 if ok else 30)


def state_loop():
    tick = 0
    while True:
        media = poll_mpris()
        sys_stats = poll_sys_stats(poll_gpu=(tick % 4 == 0))
        tick += 1

        track_key = f"{media['artist']}|{media['title']}".strip("|")
        if media["title"] and track_key not in lyrics_cache:
            threading.Thread(target=fetch_lyrics_async, args=(track_key, media["artist"], media["title"]), daemon=True).start()

        lines = lyrics_cache.get(track_key, []) if track_key else []
        idx = -1
        pos = media["position"]
        for i, item in enumerate(lines):
            if item["time"] <= pos + 0.35:
                idx = i
            else:
                break

        prev_line = lines[idx - 1]["text"] if idx > 0 else ""
        active_line = lines[idx]["text"] if 0 <= idx < len(lines) else ""
        next_line = lines[idx + 1]["text"] if 0 <= idx + 1 < len(lines) else ""

        with state_lock:
            shared_state["media"] = media
            shared_state["sys"] = sys_stats
            shared_state["lyrics"] = {
                "trackKey": track_key,
                "lines": [],
                "currentIndex": idx,
                "prevLine": prev_line,
                "activeLine": active_line,
                "nextLine": next_line,
            }
        time.sleep(2.0)


def audio_loop():
    """Capture PipeWire default sink monitor via parec and compute smooth FFT bars."""
    smoothed = np.zeros(NUM_BARS, dtype=np.float32)
    window = np.hanning(CHUNK_SAMPLES).astype(np.float32)
    freqs = np.fft.rfftfreq(CHUNK_SAMPLES, 1.0 / SAMPLE_RATE)
    # Logarithmic frequency bins within Nyquist (50 Hz to 8.5 kHz so all bars stay alive)
    edges = np.geomspace(50.0, 8500.0, NUM_BARS + 1)
    bin_indices = []
    for i in range(NUM_BARS):
        idx = np.where((freqs >= edges[i]) & (freqs < edges[i + 1]))[0]
        if len(idx) == 0:
            nearest = int(np.argmin(np.abs(freqs - edges[i])))
            idx = np.array([nearest])
        bin_indices.append(idx)

    proc = None
    while True:
        try:
            # Pause capture when no widget has polled /api/bars recently OR when media is idle & no sound
            if time.time() - last_bars_request > 4.0:
                if proc is not None:
                    proc.terminate()
                    proc = None
                time.sleep(0.8)
                continue

            if proc is None or proc.poll() is not None:
                mon = "@DEFAULT_MONITOR@"
                proc = subprocess.Popen(
                    [
                        "parec",
                        "--device",
                        mon,
                        "--format=s16le",
                        "--channels=1",
                        f"--rate={SAMPLE_RATE}",
                        "--latency-msec=30",
                    ],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                )

            raw = proc.stdout.read(CHUNK_SAMPLES * 2)
            if not raw or len(raw) < CHUNK_SAMPLES * 2:
                time.sleep(0.05)
                continue

            samples = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
            rms = float(np.sqrt(np.mean(samples * samples)))
            spectrum = np.abs(np.fft.rfft(samples * window)) / (CHUNK_SAMPLES / 2.0)

            vals = np.zeros(NUM_BARS, dtype=np.float32)
            for i, idx in enumerate(bin_indices):
                mag = float(np.mean(spectrum[idx]))
                # Boost higher frequencies gently and log-scale
                boost = 1.0 + (i / NUM_BARS) * 2.2
                v = math.log1p(mag * 45.0 * boost) / 3.2
                vals[i] = min(1.0, max(0.0, v))

            # Fast attack, crisp real-time decay (no extra sleep — parec read paces naturally at ~46ms!)
            smoothed = np.where(vals > smoothed, smoothed * 0.25 + vals * 0.75, smoothed * 0.65 + vals * 0.35)
            active = bool(rms > 0.0012 or np.max(smoothed) > 0.025)

            with bars_lock:
                shared_bars["bars"] = [round(float(x), 3) for x in smoothed]
                shared_bars["active"] = active
        except Exception:
            if proc is not None:
                try:
                    proc.terminate()
                except Exception:
                    pass
                proc = None
            time.sleep(0.5)


_apps_cache = {"ts": 0.0, "apps": []}


def get_installed_apps():
    now = time.time()
    if _apps_cache["apps"] and now - _apps_cache["ts"] < 60:
        return _apps_cache["apps"]

    seen = {}
    dirs = [
        Path.home() / ".local/share/applications",
        Path("/usr/share/applications"),
    ]
    for d in dirs:
        if not d.exists():
            continue
        for f in sorted(d.glob("*.desktop")):
            if f.name in seen:
                continue
            try:
                txt = f.read_text(errors="ignore")
            except Exception:
                continue
            in_main = False
            name = ""
            icon = "application-x-executable"
            nodisplay = False
            hidden = False
            app_type = ""
            exec_cmd = ""
            for line in txt.splitlines():
                line = line.strip()
                if line.startswith("["):
                    in_main = (line == "[Desktop Entry]")
                    continue
                if not in_main or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                if k == "Name" and not name:
                    name = v
                elif k == "Name[tr]":
                    name = v
                elif k == "Icon":
                    icon = v
                elif k == "NoDisplay" and v.lower() == "true":
                    nodisplay = True
                elif k == "Hidden" and v.lower() == "true":
                    hidden = True
                elif k == "Type":
                    app_type = v
                elif k == "Exec":
                    exec_cmd = v
            if app_type == "Application" and name and exec_cmd and not nodisplay and not hidden:
                seen[f.name] = {
                    "id": f.name,
                    "name": name,
                    "icon": icon,
                    "path": str(f),
                }

    apps = sorted(seen.values(), key=lambda x: x["name"].lower())
    _apps_cache["ts"] = now
    _apps_cache["apps"] = apps
    return apps


def get_controls_state():
    vol, muted = 50, False
    try:
        out = subprocess.check_output(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], text=True, timeout=2).strip()
        muted = "MUTED" in out
        parts = out.split()
        if len(parts) >= 2:
            vol = min(100, max(0, round(float(parts[1]) * 100)))
    except Exception:
        pass

    bri = 80
    try:
        cur = float(subprocess.check_output(["brightnessctl", "g"], text=True, timeout=2).strip())
        mx = float(subprocess.check_output(["brightnessctl", "m"], text=True, timeout=2).strip())
        if mx > 0:
            bri = min(100, max(5, round(cur * 100.0 / mx)))
    except Exception:
        pass

    wifi = False
    try:
        wifi = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, timeout=2).strip() == "enabled"
    except Exception:
        pass

    bt = False
    try:
        bt = "Powered: yes" in subprocess.check_output(["bluetoothctl", "show"], text=True, timeout=2)
    except Exception:
        pass

    prof = "Performance"
    try:
        out = subprocess.check_output(["asusctl", "profile", "get"], text=True, timeout=2)
        for line in out.splitlines():
            if line.startswith("Active profile:"):
                prof = line.split(":", 1)[1].strip()
                break
    except Exception:
        pass

    return {
        "volume": vol,
        "muted": muted,
        "brightness": bri,
        "wifi": wifi,
        "bluetooth": bt,
        "powerProfile": prof,
        "user": os.environ.get("USER", "user"),
    }


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def _send_json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        global last_bars_request
        if self.path == "/api/state":
            with state_lock:
                self._send_json(shared_state)
        elif self.path == "/api/batteries":
            with state_lock:
                self._send_json({"batteries": shared_state.get("batteries", [])})
        elif self.path == "/api/bars":
            last_bars_request = time.time()
            with bars_lock:
                self._send_json(shared_bars)
        elif self.path == "/api/controls":
            self._send_json(get_controls_state())
        elif self.path == "/api/apps":
            self._send_json({"apps": get_installed_apps()})
        else:
            self._send_json({"ok": True})

    def do_POST(self):
        global wall_paused_state, game_mode_state, prev_power_profile, syncing_state
        if self.path == "/api/scratchpad":
            try:
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(length) if length > 0 else b"{}"
                payload = json.loads(raw.decode("utf-8"))
                txt = str(payload.get("text", ""))[:500]
                sp = Path.home() / ".cache" / "nova-scratchpad.txt"
                sp.write_text(txt, encoding="utf-8")
                with state_lock:
                    shared_state["scratchpad"] = txt
                self._send_json({"ok": True, "scratchpad": txt})
            except Exception as e:
                self._send_json({"ok": False, "error": str(e)}, 400)
        elif self.path == "/api/pi5/backup":
            try:
                subprocess.Popen(
                    ["ssh", "-o", "ConnectTimeout=3", "-o", "BatchMode=yes", os.environ.get("NOVA_PI_HOST", "pi5"), "sudo -n systemctl start --no-block sistem-yedekle.service"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                )
                self._send_json({"ok": True})
            except Exception as e:
                self._send_json({"ok": False, "error": str(e)}, 500)
        elif self.path.startswith("/api/control/power-set/"):
            prof = self.path.rsplit("/", 1)[-1]
            if prof in ("Quiet", "Balanced", "Performance"):
                subprocess.Popen(["asusctl", "profile", "set", prof], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                with state_lock:
                    shared_state["sys"]["powerProfile"] = prof
                self._send_json({"ok": True, "profile": prof})
            else:
                self._send_json({"ok": False}, 400)
        elif self.path.startswith("/api/control/refresh/"):
            hz = self.path.rsplit("/", 1)[-1]
            if hz in ("60", "144"):
                target_hz = float(hz)
                cmds = []
                try:
                    ks_raw = subprocess.check_output(["kscreen-doctor", "-j"], text=True, timeout=3)
                    ks_data = json.loads(ks_raw)
                    for out in ks_data.get("outputs", []):
                        if not out.get("enabled"):
                            continue
                        modes = out.get("modes", [])
                        cur_id = str(out.get("currentModeId", ""))
                        cur_mode = next((m for m in modes if str(m.get("id", "")) == cur_id), None)
                        cur_size = cur_mode.get("size") if cur_mode else None
                        candidates = [
                            m for m in modes
                            if (not cur_size or m.get("size") == cur_size)
                            and isinstance(m.get("refreshRate"), (int, float))
                        ]
                        if candidates:
                            best = min(candidates, key=lambda m: abs(float(m["refreshRate"]) - target_hz))
                            if abs(float(best["refreshRate"]) - target_hz) <= 3.0:
                                cmds.append(f"output.{out['name']}.mode.{best['id']}")
                except Exception:
                    pass
                if not cmds:
                    cmds = [f"output.eDP-1.mode.1920x1080@{hz}"]
                subprocess.Popen(["kscreen-doctor", *cmds], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                with state_lock:
                    shared_state["sys"]["refreshHz"] = int(hz)
                self._send_json({"ok": True, "hz": hz, "applied": cmds})
            else:
                self._send_json({"ok": False}, 400)
        elif self.path == "/api/calendar/refresh":
            evs = fetch_calendar_once()
            self._send_json({"ok": True, "calendar": evs})
        elif self.path == "/api/calendar/add":
            try:
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(length) if length > 0 else b"{}"
                payload = json.loads(raw.decode("utf-8"))
                date_str = str(payload.get("date", "")).strip()
                time_str = str(payload.get("time", "")).strip()
                title = str(payload.get("title", "")).strip()
                ok, err = add_calendar_event(date_str, time_str, title)
                evs = fetch_calendar_once() if ok else shared_state.get("calendar", [])
                self._send_json({"ok": ok, "error": err, "calendar": evs}, 200 if ok else 400)
            except Exception as e:
                self._send_json({"ok": False, "error": str(e)}, 400)
        elif self.path == "/api/calendar/toggle":
            try:
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(length) if length > 0 else b"{}"
                payload = json.loads(raw.decode("utf-8"))
                href = str(payload.get("href", "")).strip()
                uid = str(payload.get("uid", "")).strip()
                new_done = False
                with state_lock:
                    for ev in shared_state.get("calendar", []):
                        if (href and ev.get("href") == href) or (uid and ev.get("uid") == uid):
                            new_done = not bool(ev.get("done", False))
                            ev["done"] = new_done
                            t = ev.get("title", "")
                            if new_done and not t.startswith("✅ "):
                                ev["title"] = "✅ " + t
                            elif not new_done and t.startswith("✅ "):
                                ev["title"] = t[2:]
                            break
                    evs = list(shared_state.get("calendar", []))

                def _bg_toggle():
                    try:
                        ok, _, _ = toggle_calendar_done(href, uid)
                        if not ok:
                            fetch_calendar_once()
                    except Exception:
                        fetch_calendar_once()

                threading.Thread(target=_bg_toggle, daemon=True).start()
                self._send_json({"ok": True, "done": new_done, "calendar": evs})
            except Exception as e:
                self._send_json({"ok": False, "error": str(e)}, 400)
        elif self.path == "/api/desktop/add":
            try:
                cnt_out = subprocess.check_output(
                    ["qdbus6", "org.kde.KWin", "/VirtualDesktopManager", "org.kde.KWin.VirtualDesktopManager.count"],
                    text=True, timeout=2
                ).strip()
                cnt = int(cnt_out) if cnt_out.isdigit() else 4
                if cnt < 8:
                    subprocess.Popen(
                        ["qdbus6", "org.kde.KWin", "/VirtualDesktopManager", "createDesktop", str(cnt), f"Masaüstü {cnt + 1}"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
            except Exception:
                pass
            self._send_json({"ok": True})
        elif self.path.startswith("/api/desktop/remove/"):
            desk_id = self.path[len("/api/desktop/remove/"):].strip()
            if desk_id:
                subprocess.Popen(
                    ["qdbus6", "org.kde.KWin", "/VirtualDesktopManager", "removeDesktop", desk_id],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            self._send_json({"ok": True})
        elif self.path.startswith("/api/desktop/"):
            num = self.path.split("/")[-1]
            if num.isdigit():
                subprocess.Popen(
                    ["qdbus6", "org.kde.KWin", "/KWin", "setCurrentDesktop", num],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            self._send_json({"ok": True})
        elif self.path == "/api/timer/done":
            subprocess.Popen(
                ["notify-send", "-a", "Nova Now Bar", "-i", "chronometer", "⏱ Süre Doldu!", "Now Bar sayacı tamamlandı."],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            for snd in [
                "/usr/share/sounds/ocean/stereo/alarm-clock-elapsed.oga",
                "/usr/share/sounds/ocean/stereo/complete.oga",
                "/usr/share/sounds/freedesktop/stereo/complete.oga",
            ]:
                if os.path.exists(snd):
                    subprocess.Popen(["pw-play", snd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    break
            self._send_json({"ok": True})
        elif self.path.startswith("/api/media/seek/"):
            sec_str = self.path.split("/")[-1]
            try:
                target_sec = float(sec_str)
                with state_lock:
                    player = shared_state["media"].get("player", "")
                    cur_pos = float(shared_state["media"].get("position", 0.0))
                if player:
                    delta_us = int((target_sec - cur_pos) * 1_000_000)
                    subprocess.Popen(
                        ["qdbus6", player, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player.Seek", str(delta_us)],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                    with state_lock:
                        shared_state["media"]["position"] = target_sec
            except Exception:
                pass
            self._send_json({"ok": True})
        elif self.path.startswith("/api/media/"):
            action = self.path.split("/")[-1]
            with state_lock:
                player = shared_state["media"].get("player", "")
            method_map = {
                "playpause": "PlayPause",
                "next": "Next",
                "prev": "Previous",
            }
            if player and action in method_map:
                subprocess.Popen(
                    ["qdbus6", player, "/org/mpris/MediaPlayer2", f"org.mpris.MediaPlayer2.Player.{method_map[action]}"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            self._send_json({"ok": True})
        elif self.path.startswith("/api/launch/"):
            app_id = urllib.parse.unquote(self.path.split("/api/launch/", 1)[1]).strip()
            for app in get_installed_apps():
                if app["id"] == app_id:
                    subprocess.Popen(
                        ["kioclient", "exec", app["path"]],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                    break
            self._send_json({"ok": True})
        elif self.path.startswith("/api/control/"):
            parts = self.path.split("/")[3:]
            cmd = parts[0] if parts else ""
            arg = parts[1] if len(parts) > 1 else ""
            if cmd == "volume" and arg.isdigit():
                v = max(0, min(100, int(arg)))
                subprocess.Popen(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{v}%"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "volume-step":
                if arg == "up":
                    subprocess.Popen(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                elif arg == "down":
                    subprocess.Popen(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "mute":
                subprocess.Popen(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "brightness" and arg.isdigit():
                v = max(5, min(100, int(arg)))
                subprocess.Popen(["brightnessctl", "s", f"{v}%"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "wifi":
                cur = get_controls_state()["wifi"]
                subprocess.Popen(["nmcli", "radio", "wifi", "off" if cur else "on"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "bluetooth":
                cur = get_controls_state()["bluetooth"]
                subprocess.Popen(["bluetoothctl", "power", "off" if cur else "on"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "power":
                subprocess.Popen(["asusctl", "profile", "next"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "toggle-layout":
                subprocess.Popen([str(Path.home() / ".local/bin/kde-power-refresh"), "toggle"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "settings":
                subprocess.Popen(["systemsettings"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "lock":
                subprocess.Popen(["loginctl", "lock-session"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif cmd == "logout":
                subprocess.Popen(["qdbus6", "org.kde.LogoutPrompt", "/LogoutPrompt", "promptAll"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self._send_json({"ok": True})
        elif self.path.startswith("/api/wall/"):
            action = self.path.split("/")[-1]
            if action == "random":
                subprocess.Popen(["skwd-helm", "random"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif action == "next":
                subprocess.Popen(["skwd-helm", "next"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif action == "toggle-pause":
                wall_paused_state = not wall_paused_state
                subprocess.Popen(["skwd-helm", "pause" if wall_paused_state else "resume"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                with state_lock:
                    shared_state["sys"]["wallPaused"] = wall_paused_state
            self._send_json({"ok": True, "wallPaused": wall_paused_state})
        elif self.path.startswith("/api/kill/"):
            pid_str = self.path.split("/")[-1]
            if pid_str.isdigit():
                pid = int(pid_str)
                if pid > 100 and pid != os.getpid():
                    try:
                        os.kill(pid, 15)
                    except Exception:
                        pass
            self._send_json({"ok": True})
        elif self.path == "/api/gamemode/toggle":
            game_mode_state = not game_mode_state
            if game_mode_state:
                with state_lock:
                    prev_power_profile = shared_state["sys"].get("powerProfile", "Balanced")
                wall_paused_state = True
                subprocess.Popen(["skwd-helm", "pause"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.Popen(["asusctl", "profile", "set", "Performance"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                wall_paused_state = False
                subprocess.Popen(["skwd-helm", "resume"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.Popen(["asusctl", "profile", "set", prev_power_profile or "Balanced"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            with state_lock:
                shared_state["sys"]["gameMode"] = game_mode_state
                shared_state["sys"]["wallPaused"] = wall_paused_state
            self._send_json({"ok": True, "gameMode": game_mode_state})
        elif self.path == "/api/agysync":
            def _do_sync():
                global syncing_state
                syncing_state = True
                with state_lock:
                    shared_state["eco"]["syncing"] = True
                ok = False
                try:
                    res = subprocess.run([str(Path.home() / ".local/bin/agy-sync")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
                    ok = (res.returncode == 0)
                except Exception:
                    ok = False
                syncing_state = False
                with state_lock:
                    shared_state["eco"]["syncing"] = False
                subprocess.Popen(
                    ["notify-send", "-a", "Nova Hub", "-i", "emblem-synchronized" if ok else "dialog-error",
                     "agy-sync Tamamlandı" if ok else "agy-sync Hatası",
                     "PC ↔ Raspberry Pi 5 eksiksiz eşitlendi." if ok else "Pi 5 senkronizasyonu tamamlanamadı."],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                )
            if not syncing_state:
                threading.Thread(target=_do_sync, daemon=True).start()
            self._send_json({"ok": True, "syncing": True})
        elif self.path.startswith("/api/clipboard/copy/"):
            idx_str = self.path.split("/")[-1]
            if idx_str.isdigit():
                idx = int(idx_str)
                with state_lock:
                    clips = shared_state["eco"].get("clipboard", [])
                    text = clips[idx]["full"] if 0 <= idx < len(clips) else ""
                if text:
                    subprocess.Popen(["qdbus6", "org.kde.klipper", "/klipper", "setClipboardContents", text], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self._send_json({"ok": True})
        elif self.path.startswith("/api/kdeconnect/ring/"):
            dev_id = self.path.split("/")[-1].strip()
            if dev_id and re.match(r"^[a-zA-Z0-9_-]+$", dev_id):
                subprocess.Popen(["kdeconnect-cli", "-d", dev_id, "--ring"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self._send_json({"ok": True})
        elif self.path.startswith("/api/phone/ring"):
            with state_lock:
                dev_id = shared_state["eco"].get("phoneId", "")
            if dev_id:
                subprocess.Popen(["kdeconnect-cli", "-d", dev_id, "--ring"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self._send_json({"ok": True})
        else:
            self._send_json({"error": "not found"}, 404)


_LEVEL_PCT_MAP = {
    "critical": 5,
    "low": 20,
    "normal": 55,
    "high": 85,
    "full": 100,
}

_KIND_ORDER = {
    "laptop": 0,
    "gamepad": 1,
    "phone": 2,
    "watch": 3,
    "tablet": 4,
    "audio": 5,
    "mouse": 6,
    "keyboard": 7,
    "other": 8,
}


def _classify_battery(dev_path: str, up_type: str, model: str, native_path: str) -> tuple[str, str]:
    low = f"{dev_path} {up_type} {model} {native_path}".lower()
    if any(k in low for k in ("gaming-input", "gaming_input", "xbox", "xpad", "gip", "gamepower", "force", "controller", "gamepad", "dualshock", "dualsense", "sony_controller", "nintendo", "joy-con", "pro controller", "8bitdo")):
        name = model.strip() or "Xbox / Oyun Kolu"
        if "xbox" in low and "xbox" not in name.lower():
            name = f"Xbox Kolu ({name})"
        return "gamepad", name
    if "bat0" in low or "bat1" in low or "battery_bat" in low or "a32-k55" in low:
        return "laptop", "Laptop (ASUS TUF)"
    if "wearable" in low or "watch" in low or "a0_b0_bd_85_77_6b" in low:
        return "watch", "Galaxy Watch 7"
    if "phone" in low or "s21 fe" in low or "sm-g990" in low or "00_2b_70_e8_7b_f6" in low:
        return "phone", "Galaxy S21 FE"
    if "tablet" in low or "tab s" in low or "sm-x400" in low:
        return "tablet", "Galaxy Tab S10"
    if any(k in low for k in ("headset", "headphone", "speaker", "buds", "airpods", "earbud", "audio", "wh-", "wf-")):
        return "audio", model.strip() or "Kulaklık"
    if "mouse" in low:
        return "mouse", model.strip() or "Fare"
    if "keyboard" in low:
        return "keyboard", model.strip() or "Klavye"
    return "other", model.strip() or os.path.basename(native_path or dev_path) or "Cihaz"


def collect_batteries(
    phone_conn: bool, phone_bat: int, phone_chg: bool,
    tab_conn: bool, tab_bat: int, tab_chg: bool,
    watch_conn: bool, watch_bat: int,
) -> list[dict]:
    """Collect battery percentages for all connected devices (Laptop, Xbox/gamepads, Watch, Phone, Tablet, BT/USB peripherals)."""
    items: list[dict] = []
    seen_native: set[str] = set()
    seen_kinds_single: dict[str, int] = {}

    # 1. UPower devices (covers laptop, BT/HID Xbox & PS controllers, watches, phones, headsets, mice, keyboards)
    try:
        up_devs = run_cmd(["upower", "-e"], timeout=1.5).splitlines()
        for dev in up_devs:
            dev = dev.strip()
            if not dev or "line_power_" in dev or dev.endswith("DisplayDevice"):
                continue
            info = run_cmd(["upower", "-i", dev], timeout=1.0)
            if not info:
                continue
            model = ""
            native_path = ""
            up_type = ""
            state = ""
            pct = -1
            present = True
            for ln in info.splitlines():
                s = ln.strip()
                if s.startswith("model:"):
                    model = s.split(":", 1)[1].strip()
                elif s.startswith("native-path:"):
                    native_path = s.split(":", 1)[1].strip()
                elif s.startswith("state:"):
                    state = s.split(":", 1)[1].strip().lower()
                elif s.startswith("present:"):
                    present = s.split(":", 1)[1].strip().lower() != "no"
                elif s.startswith("percentage:"):
                    m = re.search(r"(\d+)", s)
                    if m:
                        pct = int(m.group(1))
                elif s.startswith("battery-level:") and pct < 0:
                    lvl = s.split(":", 1)[1].strip().lower()
                    if lvl in _LEVEL_PCT_MAP:
                        pct = _LEVEL_PCT_MAP[lvl]
                elif s in ("battery", "gaming-input", "wearable", "phone", "tablet", "headset", "headphones", "speakers", "mouse", "keyboard", "touchpad", "pen"):
                    up_type = s
            if not present or pct < 0:
                continue
            kind, name = _classify_battery(dev, up_type, model, native_path)
            if native_path:
                seen_native.add(os.path.basename(native_path).lower())
            charging = state == "charging"
            plugged = state in ("charging", "fully-charged", "pending-charge")
            entry = {
                "id": dev,
                "name": name,
                "kind": kind,
                "pct": max(0, min(100, pct)),
                "charging": charging,
                "plugged": plugged,
                "source": "upower",
            }
            if kind in ("laptop", "phone", "watch", "tablet"):
                seen_kinds_single[kind] = len(items)
            items.append(entry)
    except Exception:
        pass

    # 2. Direct /sys/class/power_supply/* fallback (catches USB / 2.4GHz / xpad / xpadneo / hid-playstation controllers)
    try:
        ps_root = Path("/sys/class/power_supply")
        if ps_root.is_dir():
            for ps in sorted(ps_root.iterdir()):
                ps_name = ps.name.lower()
                if ps_name in seen_native or ps_name.startswith(("acad", "ac", "ucsi-source")):
                    continue
                cap_file = ps / "capacity"
                lvl_file = ps / "capacity_level"
                pct = -1
                if cap_file.is_file():
                    raw = cap_file.read_text(encoding="utf-8", errors="ignore").strip()
                    if raw.isdigit():
                        pct = int(raw)
                elif lvl_file.is_file():
                    lvl = lvl_file.read_text(encoding="utf-8", errors="ignore").strip().lower()
                    pct = _LEVEL_PCT_MAP.get(lvl, -1)
                if pct < 0:
                    continue
                model = ""
                for mf in ("model_name", "device/name"):
                    p = ps / mf
                    if p.is_file():
                        model = p.read_text(encoding="utf-8", errors="ignore").strip()
                        if model:
                            break
                status = ""
                sf = ps / "status"
                if sf.is_file():
                    status = sf.read_text(encoding="utf-8", errors="ignore").strip().lower()
                kind, name = _classify_battery(ps.name, "", model, ps.name)
                if kind == "laptop" and "laptop" in seen_kinds_single:
                    continue
                items.append({
                    "id": f"sysfs:{ps.name}",
                    "name": name,
                    "kind": kind,
                    "pct": max(0, min(100, pct)),
                    "charging": status == "charging",
                    "plugged": status in ("charging", "full", "not charging"),
                    "source": "sysfs",
                })
    except Exception:
        pass

    # 3. Merge KDE Connect exact battery for S21 FE & Galaxy Tab S10 Lite (overrides coarse BT 10% steps)
    if phone_conn and phone_bat >= 0:
        entry = {
            "id": "kdeconnect:phone",
            "name": "Galaxy S21 FE",
            "kind": "phone",
            "pct": max(0, min(100, phone_bat)),
            "charging": phone_chg,
            "plugged": phone_chg,
            "source": "kdeconnect",
        }
        if "phone" in seen_kinds_single:
            items[seen_kinds_single["phone"]] = entry
        else:
            seen_kinds_single["phone"] = len(items)
            items.append(entry)

    if tab_conn and tab_bat >= 0:
        entry = {
            "id": "kdeconnect:tablet",
            "name": "Galaxy Tab S10",
            "kind": "tablet",
            "pct": max(0, min(100, tab_bat)),
            "charging": tab_chg,
            "plugged": tab_chg,
            "source": "kdeconnect",
        }
        if "tablet" in seen_kinds_single:
            items[seen_kinds_single["tablet"]] = entry
        else:
            seen_kinds_single["tablet"] = len(items)
            items.append(entry)

    if watch_conn and watch_bat >= 0 and "watch" not in seen_kinds_single:
        items.append({
            "id": "upower:watch7",
            "name": "Galaxy Watch 7",
            "kind": "watch",
            "pct": max(0, min(100, watch_bat)),
            "charging": False,
            "plugged": False,
            "source": "upower",
        })
        seen_kinds_single["watch"] = len(items) - 1

    # 3b. Persist last known Watch 7 battery & prioritize live watch-relay telemetry
    _wcache = Path.home() / ".cache" / "nova-watch-bat.json"
    _wdata = {}
    try:
        if _wcache.is_file():
            _wdata = json.loads(_wcache.read_text(encoding="utf-8"))
    except Exception:
        _wdata = {}
    _now = time.time()
    _relay_fresh = (
        _wdata.get("source") == "watch-relay"
        and isinstance(_wdata.get("pct"), int)
        and (_now - float(_wdata.get("ts", 0))) < 1800
    )
    if _relay_fresh:
        _entry = {
            "id": "watch-relay:watch7",
            "name": "Galaxy Watch 7",
            "kind": "watch",
            "pct": max(0, min(100, int(_wdata["pct"]))),
            "charging": bool(_wdata.get("charging", False)),
            "plugged": bool(_wdata.get("charging", False)),
            "source": "watch-relay",
        }
        if "watch" in seen_kinds_single:
            items[seen_kinds_single["watch"]] = _entry
        else:
            seen_kinds_single["watch"] = len(items)
            items.append(_entry)
    elif "watch" in seen_kinds_single:
        _wentry = items[seen_kinds_single["watch"]]
        _cur_pct = int(_wentry["pct"])
        _prev_pct = _wdata.get("pct")
        _chg = bool(_wentry.get("charging", False))
        if isinstance(_prev_pct, int):
            if _cur_pct > _prev_pct:
                _chg = True
            elif _cur_pct < _prev_pct:
                _chg = False
            elif _wdata.get("charging") and (_now - float(_wdata.get("ts", 0))) < 1800:
                _chg = True
        _wentry["charging"] = _chg
        _wentry["plugged"] = _chg
        try:
            _wcache.write_text(json.dumps({"pct": _cur_pct, "charging": _chg, "ts": _now, "source": "upower"}), encoding="utf-8")
        except Exception:
            pass
    elif watch_conn and isinstance(_wdata.get("pct"), int) and (_now - float(_wdata.get("ts", 0))) < 7200:
        _chg = bool(_wdata.get("charging", False))
        items.append({
            "id": "upower:watch7",
            "name": "Galaxy Watch 7",
            "kind": "watch",
            "pct": max(0, min(100, int(_wdata["pct"]))),
            "charging": _chg,
            "plugged": _chg,
            "source": "bt-cache",
        })
        seen_kinds_single["watch"] = len(items) - 1

    # 4. Connected gamepads without battery telemetry (e.g. XInput 045e:028e clones / BT clones that don't emit HID 0x04)
    try:
        has_gp_battery = any(x["kind"] == "gamepad" for x in items)
        if not has_gp_battery:
            txt = Path("/proc/bus/input/devices").read_text(encoding="utf-8", errors="ignore")
            for block in txt.split("\n\n"):
                if "js" not in block:
                    continue
                m_js = re.search(r"\b(js\d+)\b", block)
                if not m_js:
                    continue
                m_name = re.search(r'^N:\s*Name="([^"]+)"', block, re.M)
                m_bus = re.search(r"Bus=([0-9a-fA-F]+)", block)
                raw_name = m_name.group(1) if m_name else "Oyun Kolu"
                bus = (m_bus.group(1) if m_bus else "").lower()
                conn_tag = "BT" if bus == "0005" else "2.4G/USB"
                clean_name = raw_name.replace("Microsoft X-Box 360 pad", "Xbox 360 Kolu")
                items.append({
                    "id": f"input:{m_js.group(1)}",
                    "name": f"{clean_name} ({conn_tag})",
                    "kind": "gamepad",
                    "pct": -1,
                    "charging": False,
                    "plugged": False,
                    "source": "input",
                })
    except Exception:
        pass

    # Number multiple gamepads cleanly (e.g. "Xbox Kolu #1", "Xbox Kolu #2") if identical names
    gp_indices = [i for i, x in enumerate(items) if x["kind"] == "gamepad"]
    if len(gp_indices) > 1:
        names = [items[i]["name"] for i in gp_indices]
        if len(set(names)) < len(names):
            for n, idx in enumerate(gp_indices, 1):
                items[idx]["name"] = f"{items[idx]['name']} #{n}"

    items.sort(key=lambda x: (_KIND_ORDER.get(x["kind"], 99), x["name"].lower()))
    return items


def eco_loop():
    """Poll Samsung ecosystem (S21 FE via KDE Connect/UPower, Watch 7 via proximity/UPower), Pi 5 temp, and Klipper."""
    tick = 0
    pi_temp = "--"
    pi_online = False
    pi_services = {"adisyon": False, "nextcloud": False, "immich": False, "tunnel": False}
    try:
        sp = Path.home() / ".cache" / "nova-scratchpad.txt"
        if sp.is_file():
            with state_lock:
                shared_state["scratchpad"] = sp.read_text(encoding="utf-8")[:500]
    except Exception:
        pass
    while True:
        watch_conn = False
        watch_rssi = 0
        watch_bat = -1
        phone_conn = False
        phone_bat = -1
        phone_chg = False
        phone_id = ""
        phone_name = "S21 FE"
        tab_conn = False
        tab_bat = -1
        tab_chg = False
        tab_id = ""
        tab_name = "Galaxy Tab"

        try:
            with urllib.request.urlopen("http://127.0.0.1:8765/api/proximity", timeout=1.0) as r:
                pdata = json.loads(r.read().decode("utf-8"))
                rssi = pdata.get("rssi")
                if isinstance(rssi, (int, float)) and rssi < 0:
                    watch_conn = True
                    watch_rssi = int(rssi)
        except Exception:
            pass

        # UPower Bluetooth battery for Watch 7 and S21 FE fallback
        try:
            up_devs = run_cmd(["upower", "-e"], timeout=1.5).splitlines()
            for dev in up_devs:
                if "dev_" in dev or "bluez" in dev:
                    info = run_cmd(["upower", "-i", dev], timeout=1.0)
                    pct = -1
                    for ln in info.splitlines():
                        if "percentage:" in ln:
                            m = re.search(r"(\d+)", ln)
                            if m:
                                pct = int(m.group(1))
                    if "A0_B0_BD_85_77_6B" in dev or "Watch7" in info:
                        watch_bat = pct
                        if pct >= 0:
                            watch_conn = True
                    elif "00_2B_70_E8_7B_F6" in dev or "S21 FE" in info:
                        if phone_bat < 0 and pct >= 0:
                            phone_bat = pct
                            phone_conn = True
        except Exception:
            pass

        # KDE Connect live battery, charging, and reachability for Galaxy S21 FE & Galaxy Tab
        try:
            devs = run_cmd(["qdbus6", "org.kde.kdeconnect", "/modules/kdeconnect", "org.kde.kdeconnect.daemon.devices"], timeout=1.0).splitlines()
            for d in devs:
                d = d.strip()
                if not d:
                    continue
                dname = run_cmd(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}", "org.kde.kdeconnect.device.name"], timeout=0.8)
                dtype = run_cmd(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}", "org.kde.kdeconnect.device.type"], timeout=0.8)
                reach = run_cmd(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}", "org.kde.kdeconnect.device.isReachable"], timeout=0.8)
                is_tab = (dtype == "tablet") or ("SM-X" in dname) or ("Tab" in dname)
                bat_val = -1
                is_chg = False
                if reach == "true":
                    ch = run_cmd(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}/battery", "org.kde.kdeconnect.device.battery.charge"], timeout=0.8)
                    chg = run_cmd(["qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{d}/battery", "org.kde.kdeconnect.device.battery.isCharging"], timeout=0.8)
                    if ch.lstrip("-").isdigit() and int(ch) >= 0:
                        bat_val = int(ch)
                    is_chg = (chg == "true")
                if is_tab:
                    tab_id = d
                    tab_conn = (reach == "true")
                    if bat_val >= 0:
                        tab_bat = bat_val
                    tab_chg = is_chg
                else:
                    phone_id = d
                    if reach == "true":
                        phone_conn = True
                        if bat_val >= 0:
                            phone_bat = bat_val
                        phone_chg = is_chg
        except Exception:
            pass

        if tick % 5 == 0:
            try:
                out = run_cmd(
                    ["ssh", "-o", "ConnectTimeout=2", "-o", "BatchMode=yes", os.environ.get("NOVA_PI_HOST", "pi5"), "vcgencmd measure_temp && docker ps --format '{{.Names}}'"],
                    timeout=3.5,
                )
                if "temp=" in out:
                    lines = out.splitlines()
                    pi_temp = lines[0].split("temp=", 1)[1].replace("'", "°").strip()
                    pi_online = True
                    names = set(l.strip() for l in lines[1:] if l.strip())
                    pi_services = {
                        "adisyon": "adisyon-pos" in names,
                        "nextcloud": "nextcloud-nextcloud-1" in names,
                        "immich": "immich_migrated-immich-1" in names,
                        "tunnel": "cloudflared_migrated-cloudflared-1" in names,
                    }
                else:
                    pi_online = False
            except Exception:
                pi_online = False

        clips = []
        for i in range(6):
            if len(clips) >= 3:
                break
            item = run_cmd(["qdbus6", "org.kde.klipper", "/klipper", "getClipboardHistoryItem", str(i)], timeout=0.6)
            if item and not item.startswith("▨"):
                clean = " ".join(item.split())
                if clean:
                    clips.append({"label": clean[:28], "full": item})

        batteries = collect_batteries(
            phone_conn, phone_bat, phone_chg,
            tab_conn, tab_bat, tab_chg,
            watch_conn, watch_bat,
        )

        with state_lock:
            shared_state["batteries"] = batteries
            shared_state["eco"] = {
                "watchConnected": watch_conn,
                "watchRssi": watch_rssi,
                "watchBat": watch_bat,
                "phoneConnected": phone_conn,
                "phoneBat": phone_bat,
                "phoneCharging": phone_chg,
                "phoneId": phone_id,
                "phoneName": phone_name,
                "tabletConnected": tab_conn,
                "tabletBat": tab_bat,
                "tabletCharging": tab_chg,
                "tabletId": tab_id,
                "tabletName": tab_name,
                "piTemp": pi_temp,
                "piOnline": pi_online,
                "piServices": pi_services,
                "syncing": syncing_state,
                "clipboard": clips,
            }
        tick += 1
        time.sleep(6.0)


def _load_nc_env():
    env_path = Path.home() / ".config" / "nova-nextcloud.env"
    if not env_path.is_file():
        return {}
    env = {}
    for ln in env_path.read_text(encoding="utf-8").splitlines():
        ln = ln.strip()
        if ln and not ln.startswith("#") and "=" in ln:
            k, v = ln.split("=", 1)
            env[k.strip()] = v.strip()
    return env


def fetch_calendar_once():
    import base64
    from datetime import datetime, timezone, timedelta

    env = _load_nc_env()
    url = env.get("NC_CALDAV_URL", "").rstrip("/") + "/"
    user, pw = env.get("NC_USER", ""), env.get("NC_PASS", "")
    if not (url.startswith("http") and user and pw):
        return shared_state.get("calendar", [])

    body = (
        '<?xml version="1.0" encoding="utf-8" ?>'
        '<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
        '<d:prop><d:getetag/><c:calendar-data/></d:prop>'
        '<c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT"/></c:comp-filter></c:filter>'
        '</c:calendar-query>'
    ).encode("utf-8")
    try:
        tok = base64.b64encode(f"{user}:{pw}".encode("utf-8")).decode("ascii")
        req = urllib.request.Request(
            url,
            data=body,
            method="REPORT",
            headers={
                "Authorization": f"Basic {tok}",
                "Depth": "1",
                "Content-Type": "application/xml; charset=utf-8",
                "User-Agent": "Nova-Hub-CalDAV/1.0",
            },
        )
        with urllib.request.urlopen(req, timeout=15) as r:
            xml_txt = r.read().decode("utf-8", errors="replace")
        import xml.etree.ElementTree as ET
        events = []
        items = []
        try:
            root_el = ET.fromstring(xml_txt)
            ns = {"d": "DAV:", "c": "urn:ietf:params:xml:ns:caldav"}
            for resp in root_el.findall("d:response", ns):
                href = (resp.findtext("d:href", "", ns) or "").strip()
                cd = resp.find(".//c:calendar-data", ns)
                ics = cd.text if cd is not None and cd.text else ""
                for blk in re.findall(r"BEGIN:VEVENT.*?END:VEVENT", ics, re.S):
                    items.append((href, blk))
        except Exception:
            for blk in re.findall(r"BEGIN:VEVENT.*?END:VEVENT", xml_txt, re.S):
                items.append(("", blk))
        for href, blk in items:
            unfolded = re.sub(r"\r?\n[ \t]", "", blk)
            sm = re.search(r"SUMMARY[^:]*:([^\r\n]+)", unfolded)
            dt = re.search(r"DTSTART[^:]*:([^\r\n]+)", unfolded)
            um = re.search(r"UID:([^\r\n]+)", unfolded)
            if not dt:
                continue
            raw_dt = dt.group(1).strip()
            uid = um.group(1).strip() if um else ""
            title = (sm.group(1).strip() if sm else "Etkinlik").replace("\\,", ",").replace("\\n", " ")
            done = bool(re.search(r"^X-NOVA-DONE:\s*1\b", unfolded, re.M)) or title.startswith("✅ ")
            m_dt = re.match(r"^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})\d{0,2}(Z)?)?", raw_dt)
            if not m_dt:
                continue
            y, mo, da, hh, mm, is_z = m_dt.groups()
            if hh and mm and is_z:
                dt_obj = datetime(int(y), int(mo), int(da), int(hh), int(mm), tzinfo=timezone.utc) + timedelta(hours=3)
                date_str = dt_obj.strftime("%Y-%m-%d")
                time_str = dt_obj.strftime("%H:%M")
            else:
                date_str = f"{y}-{mo}-{da}"
                time_str = f"{hh}:{mm}" if (hh and mm) else "Tüm gün"
            events.append({"uid": uid, "href": href, "date": date_str, "time": time_str, "title": title, "done": done})
        events.sort(key=lambda e: (e["date"], e["time"]))
        with state_lock:
            shared_state["calendar"] = events
        return events
    except Exception:
        return shared_state.get("calendar", [])


def toggle_calendar_done(href: str, uid: str = ""):
    import base64
    from urllib.parse import urljoin

    env = _load_nc_env()
    base = env.get("NC_CALDAV_URL", "").rstrip("/") + "/"
    user, pw = env.get("NC_USER", ""), env.get("NC_PASS", "")
    if not (base.startswith("http") and user and pw):
        return False, "Nextcloud ayarı eksik", False
    target_url = urljoin(base, href) if href else (f"{base}{uid}.ics" if uid else "")
    if not target_url:
        return False, "Etkinlik adresi eksik", False

    tok = base64.b64encode(f"{user}:{pw}".encode("utf-8")).decode("ascii")
    headers = {
        "Authorization": f"Basic {tok}",
        "User-Agent": "Nova-Hub-CalDAV/1.0",
    }
    req_get = urllib.request.Request(target_url, method="GET", headers=headers)
    with urllib.request.urlopen(req_get, timeout=15) as r:
        ics = r.read().decode("utf-8", errors="replace")

    unfolded = re.sub(r"\r?\n[ \t]", "", ics)
    sm = re.search(r"^(SUMMARY[^:]*:)([^\r\n]*)", unfolded, re.M)
    is_done = bool(re.search(r"^X-NOVA-DONE:\s*1\b", unfolded, re.M)) or (bool(sm) and sm.group(2).startswith("✅ "))
    new_done = not is_done

    updated = re.sub(r"\r?\nX-NOVA-DONE:[^\r\n]*", "", unfolded)
    if sm:
        prefix, val = sm.group(1), sm.group(2)
        if new_done:
            new_val = val if val.startswith("✅ ") else ("✅ " + val)
        else:
            new_val = val[2:] if val.startswith("✅ ") else val
        updated = re.sub(r"^SUMMARY[^:]*:[^\r\n]*", lambda _: f"{prefix}{new_val}", updated, count=1, flags=re.M)
    if new_done:
        updated = re.sub(r"(\r?\n)END:VEVENT", r"\1X-NOVA-DONE:1\1END:VEVENT", updated, count=1)

    req_put = urllib.request.Request(
        target_url,
        data=updated.encode("utf-8"),
        method="PUT",
        headers={**headers, "Content-Type": "text/calendar; charset=utf-8"},
    )
    with urllib.request.urlopen(req_put, timeout=15) as r:
        if r.status in (200, 201, 204):
            return True, "", new_done
        return False, f"HTTP {r.status}", is_done


def add_calendar_event(date_str: str, time_str: str, title: str):
    import base64, uuid
    from datetime import datetime, timezone, timedelta

    if not title or not re.match(r"^\d{4}-\d{2}-\d{2}$", date_str):
        return False, "Geçersiz tarih veya başlık"
    env = _load_nc_env()
    base = env.get("NC_CALDAV_URL", "").rstrip("/")
    user, pw = env.get("NC_USER", ""), env.get("NC_PASS", "")
    if not (base.startswith("http") and user and pw):
        return False, "Nextcloud ayarı eksik"

    uid = f"nova-hub-{uuid.uuid4().hex[:16]}@{os.environ.get('NOVA_CALDAV_DOMAIN', 'nova.local')}"
    now_utc = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    if time_str and re.match(r"^\d{2}:\d{2}$", time_str):
        dt_start = datetime.strptime(f"{date_str} {time_str}", "%Y-%m-%d %H:%M")
        dt_end = dt_start + timedelta(minutes=60)
        start_line = f"DTSTART;TZID=Europe/Istanbul:{dt_start.strftime('%Y%m%dT%H%M%S')}"
        end_line = f"DTEND;TZID=Europe/Istanbul:{dt_end.strftime('%Y%m%dT%H%M%S')}"
    else:
        d_obj = datetime.strptime(date_str, "%Y-%m-%d")
        d_next = d_obj + timedelta(days=1)
        start_line = f"DTSTART;VALUE=DATE:{d_obj.strftime('%Y%m%d')}"
        end_line = f"DTEND;VALUE=DATE:{d_next.strftime('%Y%m%d')}"

    ics = (
        "BEGIN:VCALENDAR\r\n"
        "VERSION:2.0\r\n"
        "PRODID:-//Nova Hub//CalDAV//TR\r\n"
        "BEGIN:VEVENT\r\n"
        f"UID:{uid}\r\n"
        f"DTSTAMP:{now_utc}\r\n"
        f"{start_line}\r\n"
        f"{end_line}\r\n"
        f"SUMMARY:{title}\r\n"
        "END:VEVENT\r\n"
        "END:VCALENDAR\r\n"
    ).encode("utf-8")

    tok = base64.b64encode(f"{user}:{pw}".encode("utf-8")).decode("ascii")
    req = urllib.request.Request(
        f"{base}/{uid}.ics",
        data=ics,
        method="PUT",
        headers={
            "Authorization": f"Basic {tok}",
            "Content-Type": "text/calendar; charset=utf-8",
            "User-Agent": "Nova-Hub-CalDAV/1.0",
        },
    )
    with urllib.request.urlopen(req, timeout=15) as r:
        if r.status in (200, 201, 204):
            return True, ""
        return False, f"HTTP {r.status}"


def calendar_loop():
    """Poll Nextcloud CalDAV every 5 minutes and cache upcoming/current-month events."""
    while True:
        fetch_calendar_once()
        time.sleep(300.0)


def main():
    threading.Thread(target=weather_loop, daemon=True).start()
    threading.Thread(target=state_loop, daemon=True).start()
    threading.Thread(target=eco_loop, daemon=True).start()
    threading.Thread(target=audio_loop, daemon=True).start()
    threading.Thread(target=calendar_loop, daemon=True).start()
    srv = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    srv.serve_forever()


if __name__ == "__main__":
    main()
