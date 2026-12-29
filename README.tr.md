[🇬🇧 English](README.md) | [🇹🇷 Türkçe](README.tr.md)

# CachyOS + KDE Plasma 6 — Nova Glass Dotfiles

![Sürüm](https://img.shields.io/badge/s%C3%BCr%C3%BCm-v1.1.0-9CD1C6)

Material You dinamik tema, özel **Nova iNiR** cam (glassmorphism) plasmoid'leri, çoklu monitör senkronlu **Nova Glass** SDDM giriş ekranı, özelleştirilmiş kilit/çıkış ekranları ve oyun/masaüstü yardımcı servislerini içeren **CachyOS (Arch Linux) + KDE Plasma 6 (Wayland)** yapılandırma paketi.

### `v1.1.0` Yenilikleri
- **SDDM Nova Glass Çift Monitör Senkronizasyonu (`sddm/nova-glass/`):** SDDM'nin ortak `ThemeConfig` (`QQmlPropertyMap`) nesnesi üzerinden iki monitör arasında anlık şifre, göster/gizle, kullanıcı ve oturum senkronizasyonu + aktif monitör otomatik odaklama.
- **Takılmasız Açılış Duvar Kağıdı ve Material You (`systemd/`, `bin/skwd-material-you-bridge`):** `skwd-walld` artık `org.kde.plasmashell` D-Bus üzerinde hazır olana kadar bekler; `kde-material-you-colors` çift tema yenilemesini önlemek için `skwd-walld` sonrasında başlar ve köprü çift event'leri debounce ile süzer.

> **Mahremiyet ve Güvenlik:** Bu depo **hiçbir** şifre, token, API anahtarı, özel IP veya kişisel kimlik bilgisi içermez. Hava durumu konumu, Nextcloud CalDAV ve uzak sunucu durumu gibi isteğe bağlı entegrasyonlar yalnızca ortam değişkenleri veya `.gitignore` ile hariç tutulan yerel `.env` dosyaları üzerinden yapılandırılır.

## Klasör Yapısı

```text
cachyos-kde-dotfiles/
├── plasmoids/                  # 14 adet özel com.nova.inir.* Plasma 6 widget'ı
│   ├── com.nova.inir.agenda        # CalDAV ajanda ve görevler cam kartı
│   ├── com.nova.inir.batteries     # Sistem, Bluetooth ve oyun kolu pil göstergesi
│   ├── com.nova.inir.clock         # Minimal cam saat
│   ├── com.nova.inir.date          # Tarih kartı
│   ├── com.nova.inir.hub           # Kontrol merkezi (hava durumu, takvim, notlar, durum)
│   ├── com.nova.inir.jp            # Japonca kelime / öğrenme kartı
│   ├── com.nova.inir.launcher      # Uygulama başlatıcı hapı
│   ├── com.nova.inir.lyrics        # Senkronize şarkı sözleri (LRCLIB)
│   ├── com.nova.inir.media         # Medya oynatıcı kontrolleri
│   ├── com.nova.inir.netmon        # Ağ hızı izleyici
│   ├── com.nova.inir.sidebar.right # Hızlı ayarlar ve kontrol yan çubuğu
│   ├── com.nova.inir.sysmon        # CPU / RAM / GPU sistem monitörü
│   ├── com.nova.inir.visualizer    # Ses spektrumu görselleştirici
│   └── com.nova.inir.visualizer.top# Üst kenar ses görselleştirici
├── shells/                     # KDE Plasma masaüstü kabuk özelleştirmeleri
│   └── org.kde.plasma.desktop/contents/
│       ├── lockscreen/             # Nova Glass kilit ekranı QML
│       └── logout/                 # Nova Glass çıkış/güç menüsü QML
├── bin/                        # Masaüstü daemon'ları ve yardımcı betikler (~/.local/bin)
│   ├── nova-inir-daemon.py         # Nova widget'ları için yerel HTTP köprüsü (127.0.0.1:8799)
│   ├── steam-controller-watcher.py # Oyun kolu kapanınca Steam Big Picture'dan otomatik çıkar
│   ├── skwd-material-you-bridge    # Duvar kağıdı ve kilit ekranını kde-material-you-colors ile eşitler
│   ├── steam                       # Wayland / systemd-scope Steam başlatıcı sarmalayıcısı
│   └── agy-crash                   # systemd-coredump çökme analiz yardımcısı
├── systemd/                    # Kullanıcı systemd servis dosyaları (~/.config/systemd/user)
│   ├── nova-inir-daemon.service
│   ├── steam-controller-watcher.service
│   ├── kde-material-you-colors.service
│   └── skwd-material-you.service
├── config/                     # KDE Plasma 6 ve uygulama yapılandırmaları (~/.config)
│   ├── kdeglobals
│   ├── kwinrc
│   ├── kwinrulesrc
│   ├── plasmashellrc
│   ├── kglobalshortcutsrc
│   ├── brave-flags.conf            # Brave için Wayland + Vulkan bayrakları
│   ├── kde-material-you-colors/config.conf
│   └── MangoHud/MangoHud.conf
└── install.sh                  # Otomatik yedeklemeli kurulum betiği
```

## Kurulum

```bash
chmod +x install.sh
./install.sh
```

`install.sh`, mevcut yapılandırma dosyalarınızın üzerine yazmadan önce otomatik olarak `~/.dotfiles-backup-YYYYAAGG-SSDDSS/` klasörüne yedek alır.

### Servisleri Etkinleştirme

```bash
systemctl --user enable --now nova-inir-daemon.service
systemctl --user enable --now steam-controller-watcher.service
systemctl --user enable --now kde-material-you-colors.service
systemctl --user enable --now skwd-material-you.service
```

### İsteğe Bağlı Yapılandırma (Ortam Değişkenleri)

`nova-inir-daemon.py` ayarlarını systemd override (`systemctl --user edit nova-inir-daemon.service`) ile özelleştirebilirsiniz:

- `NOVA_WEATHER_CITY` — Şehir etiketi (varsayılan: `Istanbul, TR`)
- `NOVA_WEATHER_LAT` / `NOVA_WEATHER_LON` — Open-Meteo hava durumu koordinatları
- `NOVA_PI_HOST` — Uzak sunucu durumu için isteğe bağlı SSH host takma adı
- `NOVA_CALDAV_DOMAIN` — CalDAV etkinlik UID alan adı soneki (varsayılan: `nova.local`)
- `~/.config/nova-nextcloud.env` — Nextcloud CalDAV ajanda entegrasyonu için yerel dosya (`NC_CALDAV_URL`, `NC_USER`, `NC_PASS`)
